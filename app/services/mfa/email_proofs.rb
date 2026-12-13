module Mfa
  class EmailProofs
    def self.purpose?(value)
      %w[mfa_setup mfa_disable].include?(value)
    end

    def initialize
      @challenges = ContactVerification::Challenges.new(ContactVerification::Configuration.new)
    end

    def issue(user, session, source_kind, purpose:, email:, now:)
      contact = user.user_emails.lock.find_by(email:)
      raise Management::Invalid unless contact&.verified_at

      request = PasswordRecoveryRequest.create!(user:, anchor_email: contact, kind: purpose,
        source_kind:, source_session_id: session.id, expires_at: [ session.expires_at, now + Configuration.ttl ].min)
      challenge = @challenges.issue(user:, contact:, channel: "email", now:, recovery_request: request)
      old_requests = PasswordRecoveryRequest.where(user:, kind: purpose, completed_at: nil, revoked_at: nil).where.not(id: request.id)
      ids = old_requests.lock.pluck(:id)
      old_requests.update_all(revoked_at: now)
      ContactVerificationChallenge.where(recovery_request_id: ids).open.update_all(revoked_at: now, delivery_payload: nil)
      challenge.id
    end

    def consume(user, session, source_kind, purpose:, id:, code:, now:)
      candidate = ContactVerificationChallenge.find_by(id:, user:, purpose:)
      return false unless candidate

      request = PasswordRecoveryRequest.lock.find_by(id: candidate.recovery_request_id, user:, kind: purpose,
        source_session_id: session.id, source_kind:)
      return false unless request&.active_at?(now)

      challenge = request.challenges.lock.find_by(id: id)
      return false unless challenge&.delivered_at && challenge.usable_at?(now)

      contact = challenge.current_contact
      return false unless contact && @challenges.recipient_matches?(challenge, contact)
      return false unless @challenges.consume(challenge, contact:, code:, now:)

      request.update!(completed_at: now, completion_method: "mfa_email_proved")
      contact.email
    end
  end
end
