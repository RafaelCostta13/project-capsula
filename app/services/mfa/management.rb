module Mfa
  class Management
    class Invalid < StandardError; end

    def initialize(authentication, session)
      @authentication = authentication
      @session = session
    end

    def status
      with_source do |_, _, _, credential|
        { enabled: credential.present?, recovery_codes_remaining: credential ? Factors.current_codes(credential).count : 0 }
      end
    end

    def issue_email(email:, purpose:, ip:)
      limit!(:mfa_email, ip:, contact: email)
      with_source do |user, kind, now, credential|
        raise Invalid unless (purpose == "mfa_disable") == credential.present?

        EmailProofs.new.issue(user, @session, kind, purpose:, email:, now:)
      end
    end

    def setup(password:, challenge_id:, code:, ip:)
      limit!(:mfa_manage, ip:)
      with_source do |user, kind, now, credential|
        next if credential || !Authentication::Credentials.matches?(user, password)

        label = EmailProofs.new.consume(user, @session, kind, purpose: "mfa_setup", id: challenge_id, code:, now:)
        pending(user, kind, label, now, nil) if label
      end
    end

    def replace(password:, totp:, recovery_code:, ip:)
      limit!(:mfa_manage, ip:)
      with_source do |user, kind, now, credential|
        next unless credential && Authentication::Credentials.matches?(user, password)
        next unless Factors.consume(credential, totp:, recovery_code:, now:)

        pending(user, kind, user.id, now, credential)
      end
    end

    def confirm(setup_id:, totp:, ip:)
      limit!(:mfa_manage, ip:, request_id: setup_id)
      with_source do |user, kind, now, credential|
        context = CustomerMfaContext.open.lock.find_by(id: setup_id, user:, purpose: %w[setup replace],
          source_kind: kind, source_session_id: @session.id)
        next unless context&.usable_at?(now) && context.credential_id == credential&.id &&
          context.primary_digest == SignIn.primary_digest(user)

        secret = Totp.decrypt(context, purpose: context.purpose)
        step = Totp.verify(secret, totp, now:)
        unless step
          context.reject_attempt!(now)
          next
        end

        context.update!(consumed_at: now, secret_ciphertext: nil)
        retire(credential, now) if credential
        fresh = CustomerMfaCredential.create!(user:, id: context.id, last_totp_step: step,
          secret_ciphertext: Totp.encrypt(secret, user_id: user.id, id: context.id, purpose: "active"))
        codes = Factors.new_codes(fresh, now:)
        revoke_security_contexts(user, now)
        Events.record(user, credential ? "mfa_replaced" : "mfa_activated")
        codes
      end
    end

    def renew(password:, totp:, ip:)
      limit!(:mfa_manage, ip:)
      with_source do |user, _, now, credential|
        next unless credential && Authentication::Credentials.matches?(user, password)
        next unless Factors.consume(credential, totp:, recovery_code: nil, now:)

        codes = Factors.new_codes(credential, now:)
        Events.record(user, "mfa_codes_renewed")
        codes
      end
    end

    def disable(password:, challenge_id:, code:, totp:, ip:)
      limit!(:mfa_manage, ip:)
      with_source do |user, kind, now, credential|
        next unless credential && Authentication::Credentials.matches?(user, password)
        step = Factors.totp_step(credential, totp, now:)
        next unless step && EmailProofs.new.consume(user, @session, kind, purpose: "mfa_disable", id: challenge_id, code:, now:)

        credential.update!(last_totp_step: step)
        retire(credential, now)
        revoke_security_contexts(user, now)
        Events.record(user, "mfa_disabled")
        true
      end
    end

    def issue_proof(totp:, ip:)
      limit!(:mfa_manage, ip:)
      with_source do |_, kind, now, credential|
        next unless credential && Factors.consume(credential, totp:, recovery_code: nil, now:)

        Grants.issue(@session, source_kind: kind, credential:, now:)
      end
    end

    private

    def with_source
      Configuration.key
      user = @session.user
      user.with_lock(requires_new: true) do
        kind = PasswordRecovery::PersonalCodes.authorized_source(@session, user)
        now = Time.current
        active = @session.class.active_at(now, @authentication.idle_timeout).where(id: @session.id, user:).lock.exists?
        raise Invalid unless kind && active && PasswordRecovery::Eligibility.allowed?(user)

        yield user, kind, now, CustomerMfaCredential.active.lock.find_by(user:)
      end
    end

    def pending(user, kind, label, now, credential)
      CustomerMfaContext.open.where(user:, purpose: %w[setup replace]).update_all(revoked_at: now, secret_ciphertext: nil)
      id = SecureRandom.uuid
      purpose = credential ? "replace" : "setup"
      secret = Totp.generate
      context = CustomerMfaContext.create!(id:, user:, credential:, purpose:, primary_digest: SignIn.primary_digest(user),
        source_kind: kind, source_session_id: @session.id, expires_at: [ @session.expires_at, now + Configuration.ttl ].min,
        secret_ciphertext: Totp.encrypt(secret, user_id: user.id, id:, purpose:))
      { id: id, secret: secret, otpauth_uri: Totp.provision(secret, label), expires_at: context.expires_at.iso8601 }
    end

    def retire(credential, now)
      Factors.current_codes(credential).update_all(revoked_at: now)
      credential.update!(retired_at: now, secret_ciphertext: nil)
    end

    def revoke_security_contexts(user, now)
      UserSession.revoke_all(user, now:)
      RegistrationSession.revoke_all(user, now:)
      CustomerMfaContext.revoke_all(user, now:)
      email_proofs = PasswordRecoveryRequest.where(user:, kind: %w[recovery_code mfa_setup mfa_disable], completed_at: nil, revoked_at: nil)
      ids = email_proofs.lock.pluck(:id)
      email_proofs.update_all(revoked_at: now)
      ContactVerificationChallenge.where(recovery_request_id: ids).open.update_all(revoked_at: now, delivery_payload: nil)
    end

    def limit!(operation, **subjects)
      wait = Authentication::RateLimiter.new(@authentication).reserve_recovery(operation, identity: @session.user_id, **subjects)
      raise ContactVerification::Challenges::RateLimited, wait if wait
    end
  end
end
