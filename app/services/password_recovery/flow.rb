module PasswordRecovery
  class Flow
    class Invalid < StandardError; end

    def initialize(authentication)
      @authentication = authentication
      @limiter = Authentication::RateLimiter.new(authentication)
      @challenges = ContactVerification::Challenges.new(ContactVerification::Configuration.new)
    end

    def start(email:, ip:)
      limit!(:start, ip:, identity: email)
      token, csrf = [ Authentication::SessionToken.generate, Authentication::SessionToken.generate ]
      request = PasswordRecoveryRequest.create!(kind: "password_reset", identity_digest: identity_digest(email),
        token_digest: Authentication::SessionToken.digest(token), csrf_token_digest: Authentication::SessionToken.digest(csrf),
        expires_at: Time.current + Configuration.ttl)
      [ request, token, csrf ]
    end

    def issue(request, email:, ip:)
      limit!(:issue, ip:, identity: request.identity_digest, contact: email, request_id: request.id)
      candidate = UserEmail.find_by(email:) if request.user_id.nil? && same_identity?(request, email)
      id = with_owner(request, candidate:) do |current, user, now|
        contact = user.user_emails.lock.find_by(email:)
        next unless contact&.verified_at

        if current.anchor_email_id.nil?
          next unless same_identity?(current, email)

          current.update!(user: user, anchor_email: contact)
        end
        next if contact.id == current.anchor_email_id && !same_identity?(current, email)

        proofs = current_proofs(current, user, now)
        next if proofs.any? { |proof| proof.user_email_id == contact.id }
        next unless contact.id == current.anchor_email_id || anchor_proven?(current, proofs)

        @challenges.issue(user:, contact:, channel: "email", now:, recovery_request: current).id
      rescue ContactVerification::Challenges::RateLimited
        nil
      end
      id || SecureRandom.uuid
    end

    def confirm(request, id:, code:, ip:)
      limit!(:confirm, ip:, identity: request.identity_digest, request_id: request.id)
      with_owner(request) do |current, user, now|
        challenge = current.challenges.lock.find_by(id: id)
        next false unless challenge&.delivered_at && challenge.usable_at?(now)

        proofs = current_proofs(current, user, now)
        next false unless challenge.user_email_id == current.anchor_email_id || anchor_proven?(current, proofs)

        contact = challenge.current_contact
        next false unless contact && @challenges.recipient_matches?(challenge, contact)

        @challenges.consume(challenge, contact:, code:, now:)
      end
    end

    def complete(request, password:, personal_code:, ip:)
      limit!(:complete, ip:, identity: request.identity_digest, request_id: request.id)
      with_owner(request) do |current, user, now|
        proofs = current_proofs(current, user, now)
        next false unless anchor_proven?(current, proofs)

        recovery_code = matching_personal_code(user, personal_code) if personal_code
        next false unless personal_code ? recovery_code.present? : proofs.size >= 2

        user.update!(password: password)
        finished_at = Time.current
        live_proofs = proofs.select { |proof| proof.expires_at > finished_at }
        unless current.active_at?(finished_at) && anchor_proven?(current, live_proofs) && (recovery_code || live_proofs.size >= 2)
          raise Invalid
        end

        finish(current, user, recovery_code, finished_at)
        true
      end
    end

    private

    def limit!(operation, **subjects)
      wait = @limiter.reserve_recovery(operation, **subjects)
      raise ContactVerification::Challenges::RateLimited, wait if wait
    end

    def identity_digest(email)
      OpenSSL::HMAC.hexdigest("SHA256", @authentication.hmac_key, "password_recovery_identity\0#{email}")
    end

    def same_identity?(request, email)
      ActiveSupport::SecurityUtils.secure_compare(request.identity_digest, identity_digest(email))
    end

    def with_owner(request, candidate: nil)
      user = request.user || candidate&.user
      return unless user

      user.with_lock(requires_new: true) do
        current = PasswordRecoveryRequest.lock.find_by(id: request.id, kind: "password_reset")
        now = Time.current
        next unless current&.active_at?(now) && (current.user_id.nil? || current.user_id == user.id)
        next unless Eligibility.allowed?(user)

        yield current, user, now
      end
    end

    def current_proofs(request, user, now)
      request.challenges.where("expires_at > ?", now).where.not(consumed_at: nil).order(:user_email_id).lock
        .select do |proof|
        contact = user.user_emails.lock.find_by(id: proof.user_email_id)
        contact&.verified_at && @challenges.recipient_matches?(proof, contact) &&
          (contact.id != request.anchor_email_id || same_identity?(request, contact.email))
      end.uniq(&:user_email_id)
    end

    def anchor_proven?(request, proofs)
      proofs.any? { |proof| proof.user_email_id == request.anchor_email_id }
    end

    def matching_personal_code(user, value)
      digest = Authentication::SessionToken.digest(value)
      record = PersonalRecoveryCode.current.lock.find_by(user:)
      record if digest && record && ActiveSupport::SecurityUtils.secure_compare(record.code_digest, digest)
    end

    def finish(request, user, recovery_code, now)
      method = recovery_code ? "email_and_code" : "two_emails"
      request.update!(completed_at: now, completion_method: method)
      recovery_code&.update!(consumed_at: now)
      PersonalRecoveryCode.current.where(user:).update_all(revoked_at: now)
      UserSession.revoke_all(user, now: now)
      RegistrationSession.revoke_all(user, now: now)
      CustomerMfaContext.revoke_all(user, now:)

      verified_emails = user.user_emails.where.not(verified_at: nil).order(:id).lock.to_a
      identities = verified_emails.map { |email| identity_digest(email.email) }
      others = PasswordRecoveryRequest.where(user:).or(PasswordRecoveryRequest.where(user: nil, identity_digest: identities))
      others.where(completed_at: nil, revoked_at: nil).where(created_at: ..now).update_all(revoked_at: now)
      discarded = others.or(PasswordRecoveryRequest.where(id: request.id)).select(:id)
      ContactVerificationChallenge.where(recovery_request_id: discarded).open.update_all(revoked_at: now, delivery_payload: nil)
      enqueue_notices(request, verified_emails)
    end

    def enqueue_notices(request, verified_emails)
      verified_emails.each do |email|
        notice = PasswordRecoveryNotification.create!(recovery_request: request, user_id: request.user_id, user_email: email)
        raise ContactVerification::Challenges::EnqueueFailed unless PasswordRecoveryNotificationJob.perform_later(notice.id)
      end
    rescue SolidQueue::Job::EnqueueError
      raise ContactVerification::Challenges::EnqueueFailed, cause: nil
    end
  end
end
