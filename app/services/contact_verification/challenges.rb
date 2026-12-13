module ContactVerification
  class Challenges
    class EnqueueFailed < StandardError; end
    class RateLimited < StandardError
      attr_reader :wait

      def initialize(wait)
        @wait = wait
        super("Limite de verificação atingido")
      end
    end

    def initialize(configuration)
      @configuration = configuration
    end

    def issue(user:, contact:, channel:, now:, recovery_request: nil)
      history = ContactVerificationChallenge.for_contact(contact)
      check_delivery_limits!(history, now)
      scope = history.where(recovery_request: recovery_request)
      scope.open.update_all(revoked_at: now, delivery_payload: nil)

      attributes = channel == "email" ? { user_email: contact } : { user_phone: contact }
      expires_at = [ now + @configuration.ttl, recovery_request&.expires_at ].compact.min
      challenge = ContactVerificationChallenge.new(**attributes, id: SecureRandom.uuid, user:, channel:,
        purpose: recovery_request&.kind || "registration", recovery_request:,
        contact_version: channel == "email" ? 0 : contact.verification_version,
        issued_at: now, expires_at:, max_attempts: @configuration.max_attempts)
      code = Code.generate
      codes = Code.new(@configuration, challenge, challenge.recipient(contact))
      challenge.update!(code_digest: codes.digest(code), delivery_payload: codes.seal(code),
        recipient_digest: (codes.recipient_digest if recovery_request))
      enqueue!(challenge)
      challenge
    end

    def consume(challenge, contact:, code:, now:)
      attempts = challenge.attempts_count + 1
      codes = Code.new(@configuration, challenge, challenge.recipient(contact))
      if codes.matches?(code)
        challenge.update!(attempts_count: attempts, consumed_at: now)
        true
      else
        revoked_at = now if attempts == challenge.max_attempts
        challenge.update!(attempts_count: attempts, revoked_at: revoked_at)
        false
      end
    end

    def recipient_matches?(challenge, contact)
      codes = Code.new(@configuration, challenge, challenge.recipient(contact))
      ActiveSupport::SecurityUtils.secure_compare(challenge.recipient_digest, codes.recipient_digest)
    end

    private

    def enqueue!(challenge)
      raise EnqueueFailed unless ContactVerificationDeliveryJob.perform_later(challenge.id)
    rescue SolidQueue::Job::EnqueueError
      raise EnqueueFailed, cause: nil
    end

    def check_delivery_limits!(history, now)
      last = [ history.maximum(:issued_at), history.maximum(:delivered_at) ].compact.max
      wait = (last + @configuration.cooldown - now).ceil if last
      raise RateLimited, wait if wait&.positive?

      recent = history.where(issued_at: (now - 1.hour)..).order(issued_at: :desc).offset(@configuration.hourly_limit - 1).pick(:issued_at)
      raise RateLimited, [ (recent + 1.hour - now).ceil, 1 ].max if recent
    end
  end
end
