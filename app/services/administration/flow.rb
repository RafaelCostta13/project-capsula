module Administration
  class Flow
    class Invalid < StandardError; end
    class Denied < StandardError; end
    class Conflict < StandardError; end
    Issuance = Data.define(:record, :token, :csrf)

    def initialize(configuration, audit)
      @configuration = configuration
      @audit = audit
    end

    def login(email:, password:, ip:)
      reserve!(:login, ip:, identity: email)
      admin = AdminUser.find_by(email:)
      unless admin
        Authentication::Credentials.matches?(nil, password)
        @audit.record("primary_failed", outcome: "failure")
        return
      end

      admin.with_lock do
        now = Time.current
        candidate = admin if admin.status == "enabled" || provisionable?(admin, now)
        unless Authentication::Credentials.matches?(candidate, password)
          @audit.record("primary_failed", admin:, outcome: "failure")
          next
        end

        if admin.status == "pending"
          create_context(admin, "onboarding", now, deadline: admin.provisioning_expires_at)
        elsif Policy.permits?(admin, "identity")
          credential = current_credential!(admin)
          Factors.decrypt(credential, purpose: "active")
          create_context(admin, "signin", now, credential:)
        else
          @audit.record("authorization_denied", admin:, outcome: "denied")
          nil
        end
      end
    end

    def resolve_context(token)
      digest = Authentication::SessionToken.digest(token)
      return unless digest

      AdminAuthContext.open.where(stage: %w[onboarding signin repair]).find_by(token_digest: digest)
    end

    def resolve_session(token)
      digest = Authentication::SessionToken.digest(token)
      return unless digest

      AdminSession.active_at(Time.current, @configuration.idle_timeout).find_by(token_digest: digest)
    end

    def complete_signin(context, totp:, recovery_code:, ip:)
      reserve!(:factor, ip:, identity: context.admin_user_id, context: context.id)
      with_context(context, %w[signin]) do |admin, current, now|
        credential = current_credential!(admin)
        raise Invalid unless credential.id == current.credential_id

        if recovery_code
          unless Factors.consume_code(credential, recovery_code, now)
            next reject(current, now, "mfa_failed")
          end

          current.consume!(now)
          issuance = create_context(admin, "repair", now, credential:)
          @audit.record("recovery_code_used", admin:, resource: issuance.record)
          issuance
        else
          step = Factors.step(credential, totp, now:)
          next reject(current, now, "mfa_failed") unless step

          credential.update!(last_totp_step: step)
          current.consume!(now)
          issuance = issue_session(admin, credential, now)
          @audit.record("authenticated", admin:, resource: issuance.record)
          issuance
        end
      end
    end

    def initial_setup(context, provisioning_token:, password:, ip:)
      reserve!(:setup, ip:, identity: context.admin_user_id, context: context.id)
      with_context(context, %w[onboarding]) do |admin, current, _|
        now = Time.current
        next reject(current, now, "provision_proof_failed") unless provisioning_valid?(admin, provisioning_token) &&
          Authentication::PasswordPolicy.acceptable?(password) && !Authentication::Credentials.matches?(admin, password)

        digest = AdminUser.new(password:).password_digest
        pending_setup(current, admin, proposed_password_digest: digest)
      end
    end

    def repair_setup(context, ip:)
      reserve!(:setup, ip:, identity: context.admin_user_id, context: context.id)
      with_context(context, %w[repair]) do |admin, current, _|
        raise Invalid unless current_credential!(admin).id == current.credential_id

        pending_setup(current, admin)
      end
    end

    def confirm_restricted(context, totp:, ip:)
      reserve!(:confirm, ip:, identity: context.admin_user_id, context: context.id)
      with_context(context, %w[onboarding repair]) do |admin, current, now|
        confirm_device(admin, current, totp, now)
      end
    end

    def cancel_context(context, ip:)
      reserve!(:logout, ip:, identity: context.admin_user_id, context: context.id)
      with_context(context, %w[onboarding signin repair]) do |admin, current, now|
        current.update!(revoked_at: now, secret_ciphertext: nil, proposed_password_digest: nil)
        @audit.record("context_revoked", admin:, resource: current)
      end
    end

    def identity(token, ip:)
      session = resolve_session(token) || raise(Invalid)
      with_session(session, "identity", touch: false) do |admin, _, now|
        wait = rate_limiter.reserve_admin_identity(admin.id, limit: Configuration.session_query_limit, now:)
        raise ContactVerification::Challenges::RateLimited, wait if wait

        { admin: { id: admin.id, name: admin.name, email: admin.email, role: admin.role } }
      end
    rescue Invalid
      reserve!(:invalid_session_query, ip:)
      raise
    end

    def logout(session, ip:)
      reserve!(:logout, ip:, identity: session.admin_user_id)
      with_session(session, "identity") do |admin, current, now|
        AdminAuthContext.open.where(admin_session_id: current.id).update_all(revoked_at: now, secret_ciphertext: nil)
        current.update!(revoked_at: now)
        @audit.record("sessions_revoked", admin:, resource: current)
      end
    end

    def proof(session, purpose:, password:, totp:, ip:, capsule_uuid: nil)
      reserve!(:proof, ip:, identity: session.admin_user_id)
      with_session(session, purpose) do |admin, current, now|
        credential = current.credential
        step = Factors.step(credential, totp, now:) if Authentication::Credentials.matches?(admin, password)
        unless step
          @audit.record("reauth_failed", admin:, outcome: "failure")
          next
        end

        credential.update!(last_totp_step: step)
        issuance = create_context(admin, "proof", now, credential:, session: current, purpose:, capsule_uuid:)
        @audit.record("reauthenticated", admin:, resource: issuance.record)
        issuance.token
      end
    end

    def change_password(session, proof:, password:, ip:)
      reserve!(:password, ip:, identity: session.admin_user_id)
      with_session(session, "password_change") do |admin, current, now|
        authorization = authorization!(current, "password_change", proof, now)
        raise Conflict unless Authentication::PasswordPolicy.acceptable?(password)

        raise Conflict if Authentication::Credentials.matches?(admin, password)

        admin.update!(password:)
        finished_at = Time.current
        raise Denied unless authorization.active_at?(finished_at)

        authorization.consume!(finished_at)
        revoke_all(admin, finished_at)
        @audit.record("password_changed", admin:, resource: admin)
        true
      end
    end

    def renew(session, proof:, ip:)
      reserve!(:renew, ip:, identity: session.admin_user_id)
      with_session(session, "renew_codes") do |admin, current, now|
        authorization!(current, "renew_codes", proof, now).consume!(now)
        codes = Factors.generate_codes(current.credential, now)
        @audit.record("codes_renewed", admin:, resource: current.credential)
        codes
      end
    end

    def replacement(session, proof:, ip:)
      reserve!(:setup, ip:, identity: session.admin_user_id)
      with_session(session, "authenticator") do |admin, current, now|
        authorization!(current, "authenticator", proof, now).consume!(now)
        AdminAuthContext.open.where(admin_user: admin, stage: "replace").update_all(revoked_at: now, secret_ciphertext: nil)
        issuance = create_context(admin, "replace", now, credential: current.credential, session: current, purpose: "authenticator")
        pending_setup(issuance.record, admin).merge(setup_token: issuance.token)
      end
    end

    def confirm_replacement(session, setup_token:, totp:, ip:)
      reserve!(:confirm, ip:, identity: session.admin_user_id)
      with_session(session, "authenticator") do |admin, current, now|
        context = authorization!(current, "authenticator", setup_token, now, stage: "replace")
        confirm_device(admin, context, totp, now)
      end
    end

    class InvalidCapsule < StandardError; end
    class CapsuleNotFound < StandardError; end
    class CapsuleParametersMissing < StandardError; end
    class PublicationIncomplete < StandardError
      attr_reader :issues

      def initialize(issues)
        @issues = issues
        super("Cadastro incompleto para publicação")
      end
    end

    TRANSITIONS = {
      "publish" => [ %w[draft], "published" ],
      "suspend" => [ %w[published], "suspended" ],
      "resume" => [ %w[suspended], "published" ],
      "unpublish" => [ %w[published suspended], "draft" ]
    }.freeze

    def create_capsule(session, attributes, proof:)
      capsule_id = nil
      with_session(session, "capsules.create") do |admin, current, now|
        authorization = authorization!(current, Policy::CAPSULE_CREATE, proof, now)
        capsule = Capsule.new(**attributes, created_by_admin: admin)
        raise InvalidCapsule unless capsule.save
        capsule_id = capsule.id
        store_capsule_parameters!(capsule, admin, "capsule_parameters_created")
        consume_capsule_proof!(authorization)
        changes = capsule.saved_changes.slice(*Capsule::EDITABLE_FIELDS).merge("state" => [ nil, capsule.state ])
        @audit.record("capsule_created", admin:, resource: capsule, field_changes: changes)
        capsule
      end
    rescue CapsuleKeyParameter::Unavailable
      record_capsule_parameters_failure(session.admin_user, capsule_id)
      raise
    end

    def read_capsule_parameters(session, id, export: false)
      with_session(session, Policy::CAPSULE_CRYPTO_READ) do |admin, _, _|
        capsule = Capsule.find_by(id:) || raise(CapsuleNotFound)
        parameters = capsule.key_parameters || raise(CapsuleParametersMissing)
        @audit.record("capsule_parameters_exported", admin:, resource: capsule) if export
        parameters
      end
    end

    def backfill_capsule_parameters(session, id, proof:)
      with_session(session, "capsules.create") do |admin, current, now|
        raise Denied unless Rails.env.local?

        authorization = authorization!(current, Policy::PARAMETERS_BACKFILL, proof, now, capsule_uuid: id)
        capsule = Capsule.lock.find_by(id:) || raise(CapsuleNotFound)
        next capsule.key_parameters if capsule.key_parameters
        raise Conflict unless capsule.eligible_for_key_parameters_backfill?

        parameters = store_capsule_parameters!(capsule, admin, "capsule_parameters_backfilled")
        consume_capsule_proof!(authorization)
        parameters
      end
    rescue CapsuleKeyParameter::Unavailable
      record_capsule_parameters_failure(session.admin_user, id)
      raise
    rescue Conflict
      record_capsule_parameters_failure(session.admin_user, id, outcome: "denied")
      raise
    end

    def provision_capsule_key(session, id, input:, proof:)
      with_session(session, Policy::KEY_PROVISION) do |admin, current, now|
        authorization = authorization!(current, Policy::KEY_PROVISION_PROOF, proof, now, capsule_uuid: id)
        custody = CapsuleCryptography::KeyCustody
        custody.validate_input!(input)
        parameters = custody.parameters!(id)
        raise custody::Conflict unless input.except("capsule_key") == JSON.parse(parameters.export_json)
        custody.with_secrets do |vault|
          record, created = vault.provision(parameters, input.fetch("capsule_key"))
          consumed_at = Time.current
          raise Denied unless authorization.active_at?(consumed_at)

          raise Denied unless authorization.update_columns(consumed_at:)
          @audit.record(created ? "capsule_key_provisioned" : "capsule_key_repeated", admin:, resource: Capsule.new(id:),
            field_changes: { kek_id: record.kek_id })
          [ custody.status(parameters, record), created ]
        end
      end
    rescue ActiveRecord::ActiveRecordError
      raise CapsuleCryptography::KeyCustody::Unavailable, cause: nil
    end

    def update_capsule(session, id, attributes:, version:, proof:)
      with_session(session, "capsules.update") do |admin, current, _|
        capsule = current_capsule!(id, version)

        authorization = authorization!(current, Policy::CAPSULE_UPDATE, proof, Time.current, capsule_uuid: id)
        capsule.assign_attributes(attributes)
        changes = capsule.changes.slice(*Capsule::EDITABLE_FIELDS)
        next capsule if changes.empty?

        raise InvalidCapsule unless capsule.save

        consume_capsule_proof!(authorization)

        record_capsule_change("capsule_updated", admin, capsule, changes)
        capsule
      end
    end

    def transition_capsule(session, id, action:, version:, proof:, reason:)
      sources, target = TRANSITIONS.fetch(action)
      with_session(session, "capsules.#{action}") do |admin, current, _|
        capsule = current_capsule!(id, version)
        raise Conflict unless sources.include?(capsule.state)
        raise Conflict if action == "unpublish" && !capsule.editable_before_commitments?

        authorization = authorization!(current, "capsule_#{action}", proof, Time.current, capsule_uuid: id)
        verify_publication!(capsule) if target == "published"
        consume_capsule_proof!(authorization)
        changes = { "state" => [ capsule.state, target ] }
        changes["reason"] = [ nil, reason ] if reason
        if target == "published" && !capsule.first_publication
          published_at = Time.current
          CapsulePublication.create!(capsule_id: capsule.id, published_at:, currency: capsule.currency)
          capsule.association(:first_publication).reset
          changes["first_published_at"] = [ nil, published_at ]
        end
        capsule.update!(state: target)
        record_capsule_change("capsule_#{action}", admin, capsule, changes)
        if target == "published"
          cover_id = capsule.cover_id
          ActiveRecord.after_all_transactions_commit { thumbnail_files.publish(cover_id) }
        end
        capsule
      end
    end

    def replace_capsule_cover(session, id, version:, bytes:, proof:)
      with_session(session, "capsules.cover.manage", touch: false) do |_, current, _|
        current_capsule!(id, version)
        authorization!(current, Policy::COVER_REPLACE, proof, Time.current, capsule_uuid: id)
      end
      image = CoverImage.new.normalize(bytes)
      with_session(session, "capsules.cover.manage") do |admin, current, _|
        capsule = current_capsule!(id, version)
        authorization = authorization!(current, Policy::COVER_REPLACE, proof, Time.current, capsule_uuid: id)
        cover = CapsuleCover.create!(capsule:, width: image.width, height: image.height)
        thumbnail_files.write(cover.id, image.body)
        thumbnail_files.publish(cover.id) unless capsule.draft?
        consume_capsule_proof!(authorization)
        associate_cover!(admin, capsule, cover)
      end
    end

    def remove_capsule_cover(session, id, version:, proof:)
      with_session(session, "capsules.cover.manage") do |admin, current, _|
        capsule = current_capsule!(id, version)
        authorization = authorization!(current, Policy::COVER_REMOVE, proof, Time.current, capsule_uuid: id)
        raise Conflict unless capsule.draft?
        raise CapsuleNotFound unless capsule.cover

        consume_capsule_proof!(authorization)
        associate_cover!(admin, capsule, nil)
      end
    end

    def read_capsule_cover(session, id)
      id = with_session(session, "capsules.cover.manage") do
        capsule = Capsule.find_by(id:) || raise(CapsuleNotFound)
        capsule.cover_id || raise(CapsuleNotFound)
      end
      thumbnail_files.read(id)
    end

    private

    def current_capsule!(id, version)
      capsule = Capsule.lock.find_by(id:) || raise(CapsuleNotFound)
      raise Conflict unless capsule.lock_version == version

      capsule
    end

    def verify_publication!(capsule)
      issues = capsule.publication_issues
      raise PublicationIncomplete, issues if issues.present?

      raise PublicationIncomplete, { cover: :unavailable } unless thumbnail_files.present?(capsule.cover_id)
    end

    def associate_cover!(admin, capsule, cover)
      previous = capsule.cover
      capsule.update!(cover:)
      action = cover ? (previous ? "capsule_cover_replaced" : "capsule_cover_added") : "capsule_cover_removed"
      changes = { "cover" => [ previous&.metadata, cover&.metadata ], "cover_id" => [ previous&.id, cover&.id ] }
      record_capsule_change(action, admin, capsule, changes)
      capsule
    end

    def thumbnail_files
      @thumbnail_files ||= ThumbnailFiles.new
    end

    def consume_capsule_proof!(authorization)
      now = Time.current
      raise Denied unless authorization.active_at?(now)

      authorization.consume!(now)
    end

    def record_capsule_change(action, admin, capsule, changes)
      @audit.record(action, admin:, resource: capsule, field_changes: changes.merge("lock_version" => capsule.saved_change_to_lock_version))
    end

    def reserve!(operation, **subjects)
      wait = rate_limiter.reserve_admin(operation, **subjects)
      raise ContactVerification::Challenges::RateLimited, wait if wait
    end

    def rate_limiter
      @rate_limiter ||= Authentication::RateLimiter.new(@configuration, bucket_model: AdminRateLimit)
    end

    def primary_digest(admin)
      Digest::SHA256.hexdigest(admin.password_digest.to_s)
    end

    def provisionable?(admin, now)
      admin.status == "pending" && admin.provisioning_expires_at && admin.provisioning_expires_at > now
    end

    def provisioning_valid?(admin, value)
      digest = Authentication::SessionToken.digest(value)
      digest && admin.provisioning_digest && ActiveSupport::SecurityUtils.secure_compare(admin.provisioning_digest, digest)
    end

    def current_credential!(admin)
      scope = AdminMfaCredential.active
      scope = ApiProfile.custody? ? scope.select(:id) : scope.lock
      scope.find_by(admin_user: admin) || raise(Authentication::Configuration::Invalid)
    end

    def create_context(admin, stage, now, credential: nil, session: nil, purpose: nil, deadline: nil, capsule_uuid: nil)
      token = Authentication::SessionToken.generate
      csrf = Authentication::SessionToken.generate unless session
      expiry = [ now + Configuration.context_ttl, session&.expires_at, deadline ].compact.min
      record = AdminAuthContext.create!(admin_user: admin, credential:, stage:, admin_session: session, purpose:, capsule_uuid:,
        primary_digest: primary_digest(admin), token_digest: Authentication::SessionToken.digest(token),
        csrf_token_digest: Authentication::SessionToken.digest(csrf), created_at: now, expires_at: expiry)
      Issuance.new(record:, token:, csrf:)
    end

    def issue_session(admin, credential, now)
      token, csrf = Array.new(2) { Authentication::SessionToken.generate }
      record = AdminSession.create!(admin_user: admin, credential:, token_digest: Authentication::SessionToken.digest(token),
        csrf_token_digest: Authentication::SessionToken.digest(csrf), authenticated_at: now, last_seen_at: now,
        mfa_verified_at: now, expires_at: now + @configuration.session_ttl)
      Issuance.new(record:, token:, csrf:)
    end

    def with_context(context, stages)
      admin = context.admin_user
      admin.with_lock(requires_new: true) do
        current = AdminAuthContext.lock.find_by(id: context.id)
        now = Time.current
        raise Invalid unless current&.active_at?(now) && stages.include?(current.stage) && current.primary_digest == primary_digest(admin)

        eligible = current.stage == "onboarding" ? provisionable?(admin, now) : Policy.permits?(admin, "identity")
        raise Invalid unless eligible

        yield admin, current, now
      end
    end

    def with_session(session, action, touch: true)
      admin = session.admin_user
      admin.with_lock(requires_new: true) do
        now = Time.current
        current = AdminSession.active_at(now, @configuration.idle_timeout).lock.find_by(id: session.id, admin_user: admin)
        raise Invalid unless current && admin.status == "enabled" && current.credential_id.present?
        raise Denied unless Policy.permits?(admin, action)

        credential = current_credential!(admin)
        raise Invalid unless credential.id == current.credential_id

        current.update!(last_seen_at: now) if touch && current.last_seen_at < now
        yield admin, current, now
      end
    end

    public :with_session

    def store_capsule_parameters!(capsule, admin, action)
      parameters = CapsuleKeyParameter.create_for!(capsule)
      @audit.record(action, admin:, resource: capsule)
      parameters
    rescue ActiveRecord::ActiveRecordError
      raise CapsuleKeyParameter::Unavailable, "Parâmetros criptográficos indisponíveis", cause: nil
    end

    def record_capsule_parameters_failure(admin, id, outcome: "failure")
      @audit.record("capsule_parameters_failed", admin:, outcome:, resource: Capsule.new(id:))
    rescue ActiveRecord::ActiveRecordError
      Rails.logger.warn("Falha ao auditar a operação de parâmetros criptográficos da cápsula #{id}")
    end

    def authorization!(session, purpose, value, now, stage: "proof", capsule_uuid: nil)
      digest = Authentication::SessionToken.digest(value)
      scope = AdminAuthContext.lock
      scope = scope.select(:id, :consumed_at, :revoked_at, :expires_at, :attempts_count, :primary_digest) if ApiProfile.custody?
      context = scope.find_by(token_digest: digest, admin_session: session, admin_user_id: session.admin_user_id,
        credential_id: session.credential_id, purpose:, stage:, capsule_uuid:) if digest
      unless context&.active_at?(now) && context.primary_digest == primary_digest(session.admin_user)
        raise Denied
      end

      context
    end

    def pending_setup(context, admin, proposed_password_digest: nil)
      secret = Mfa::Totp.generate
      context.update!(secret_ciphertext: Factors.encrypt(secret, admin_id: admin.id, id: context.id, purpose: context.stage),
        proposed_password_digest:)
      { secret:, otpauth_uri: Mfa::Totp.provision(secret, admin.email, issuer: "Capsule Admin"), expires_at: context.expires_at.iso8601 }
    end

    def confirm_device(admin, context, code, now)
      return reject(context, now, "mfa_failed") unless context.secret_ciphertext

      secret = Factors.decrypt(context, purpose: context.stage)
      step = Mfa::Totp.verify(secret, code, now:)
      return reject(context, now, "mfa_failed") unless step

      initial = context.stage == "onboarding"
      if initial
        admin.update!(status: "enabled", password_digest: context.proposed_password_digest,
          provisioning_digest: nil, provisioning_expires_at: nil)
        @audit.record("password_changed", admin:, resource: admin)
        action = "mfa_activated"
      else
        previous = current_credential!(admin)
        raise Invalid unless previous.id == context.credential_id

        Factors.retire(previous, now)
        action = "authenticator_replaced"
      end

      context.consume!(now)
      credential = AdminMfaCredential.create!(id: context.id, admin_user: admin, last_totp_step: step,
        secret_ciphertext: Factors.encrypt(secret, admin_id: admin.id, id: context.id, purpose: "active"))
      codes = Factors.generate_codes(credential, now)
      revoke_all(admin, now)
      @audit.record(action, admin:, resource: credential)
      codes
    end

    def reject(context, now, action)
      context.reject_attempt!(now)
      @audit.record(action, admin: context.admin_user, outcome: "failure", resource: context)
      nil
    end

    def revoke_all(admin, now)
      AdminSession.revoke_all(admin, now)
      AdminAuthContext.revoke_all(admin, now)
      @audit.record("sessions_revoked", admin:, resource: admin)
    end
  end
end
