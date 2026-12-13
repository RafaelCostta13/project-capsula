module ContactVerification
  class Flow
    class InvalidChallenge < StandardError; end
    class MissingContact < StandardError; end
    class AlreadyVerified < StandardError; end
    EnqueueFailed = Challenges::EnqueueFailed
    RateLimited = Challenges::RateLimited

    def initialize(authentication, configuration)
      @registration = Registration::Flow.new(authentication)
      @limiter = Authentication::RateLimiter.new(authentication)
      @challenges = Challenges.new(configuration)
    end

    def issue(session, channel:, contact_id:, ip:)
      limit!(:issue, session, ip, channel, contact_id)
      @registration.with_current_session(session, pending: true) do |user|
        contact = if channel == "email"
          user.user_emails.lock.find_by(id: contact_id)
        else
          UserPhone.lock.find_by(user: user, id: contact_id)
        end
        raise MissingContact unless contact
        raise AlreadyVerified if contact.verified_at

        now = Time.current
        challenge = @challenges.issue(user:, contact:, channel:, now:)

        { verification: { id: challenge.id, expires_at: challenge.expires_at.iso8601 } }
      end
    end

    def confirm(session, id:, code:, ip:)
      limit!(:confirm, session, ip)
      @registration.with_current_session(session) do |user|
        next false unless user.pending_registration?

        challenge = ContactVerificationChallenge.where(user: user, purpose: "registration").lock.find_by(id: id)
        now = Time.current
        unless challenge&.delivered_at && challenge.usable_at?(now) && (contact = challenge.current_contact)
          next false
        end

        wait = @limiter.reserve_verification_contact(:confirm, user_id: user.id,
          contact: "#{challenge.channel}:#{challenge.contact_id}", now: now)
        raise RateLimited, wait if wait

        confirm_code(user, challenge, contact, code, now)
      end
    end

    private

    def confirm_code(user, challenge, contact, code, now)
      return false unless @challenges.consume(challenge, contact:, code:, now:)

      contact.update!(verified_at: now)
      complete_registration(user, now)
      @registration.snapshot(user)
    end

    def complete_registration(user, now)
      return unless user.adult_declared_at && user.password_digest.present?
      return unless user.user_emails.count.between?(2, 5) && !user.user_emails.exists?(verified_at: nil)
      return unless UserPhone.where(user: user).where.not(verified_at: nil).exists?

      user.update!(registration_status: "contacts_verified", registration_completed_at: now)
    end

    def limit!(operation, session, ip, channel = nil, contact_id = nil)
      wait = @limiter.reserve_verification(operation, ip: ip, user_id: session.user_id, contact: ("#{channel}:#{contact_id}" if channel))
      raise RateLimited, wait if wait
    end
  end
end
