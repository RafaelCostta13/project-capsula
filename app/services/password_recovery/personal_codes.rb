module PasswordRecovery
  class PersonalCodes
    def initialize(authentication)
      @authentication = authentication
      @limiter = Authentication::RateLimiter.new(authentication)
      @challenges = ContactVerification::Challenges.new(ContactVerification::Configuration.new)
    end

    def issue_challenge(session, email:, ip:)
      limit!(:personal_issue, session, ip:, contact: email)
      with_source(session) do |user, kind, now|
        contact = user.user_emails.lock.find_by(email:)
        raise Flow::Invalid unless contact&.verified_at

        request = PasswordRecoveryRequest.create!(user:, anchor_email: contact, kind: "recovery_code",
          source_kind: kind, source_session_id: session.id, expires_at: [ now + Configuration.ttl, session.expires_at ].min)
        challenge = @challenges.issue(user:, contact:, channel: "email", now:, recovery_request: request)
        revoke_other_requests(user, request.id, now)
        challenge.id
      end
    end

    def issue_code(session, challenge_id:, code:, password:, ip:, mfa_proof: nil)
      limit!(:personal_complete, session, ip:, request_id: challenge_id)
      with_source(session) do |user, kind, now|
        candidate = ContactVerificationChallenge.find_by(id: challenge_id, user:, purpose: "recovery_code")
        request = PasswordRecoveryRequest.lock.find_by(id: candidate&.recovery_request_id, user:,
          source_kind: kind, source_session_id: session.id)
        next unless request&.active_at?(now)

        challenge = request.challenges.lock.find_by(id: challenge_id)
        next unless challenge&.delivered_at && challenge.usable_at?(now)

        contact = challenge.current_contact
        next unless contact && @challenges.recipient_matches?(challenge, contact)
        next unless Authentication::Credentials.matches?(user, password)

        now = Time.current
        next unless request.active_at?(now) && challenge.usable_at?(now) &&
          @challenges.consume(challenge, contact:, code:, now:)

        Mfa::Grants.consume_for_recovery!(user, session, kind, mfa_proof, now:)
        value = Authentication::SessionToken.generate
        PersonalRecoveryCode.current.where(user:).update_all(revoked_at: now)
        PersonalRecoveryCode.create!(user:, code_digest: Authentication::SessionToken.digest(value))
        request.update!(completed_at: now, completion_method: "code_issued")

        revoke_other_requests(user, request.id, now)
        value
      end
    end

    private

    def with_source(session)
      user = session.user
      user.with_lock(requires_new: true) do
        now = Time.current
        kind = self.class.authorized_source(session, user)
        active = session.class.active_at(now, @authentication.idle_timeout).where(id: session.id, user:).lock.exists?
        raise Flow::Invalid unless kind && active && Eligibility.allowed?(user)

        yield user, kind, now
      end
    end

    # The source policy is also checked by the delivery worker before sending.
    def self.authorized_source(session, user)
      if session.is_a?(UserSession) && user.registration_status == "incomplete"
        "normal"
      elsif session.is_a?(RegistrationSession) && user.registration_status == "contacts_verified" && Registration::Flow.enabled?
        "registration"
      end
    end

    def revoke_other_requests(user, current_id, now)
      others = PasswordRecoveryRequest.where(user:, kind: "recovery_code", completed_at: nil, revoked_at: nil)
        .where.not(id: current_id)
      ids = others.order(:id).lock.pluck(:id)
      others.update_all(revoked_at: now)
      ContactVerificationChallenge.where(recovery_request_id: ids).open.update_all(revoked_at: now, delivery_payload: nil)
    end

    def limit!(operation, session, **subjects)
      wait = @limiter.reserve_recovery(operation, identity: session.user_id, **subjects)
      raise ContactVerification::Challenges::RateLimited, wait if wait
    end
  end
end
