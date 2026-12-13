module Mfa
  class SignIn
    Pending = Data.define(:context, :token, :csrf)

    # Call while holding the user lock that protects primary credential validation.
    def self.begin_if_required(user, purpose:)
      credential = CustomerMfaCredential.active.find_by(user:)
      return unless credential

      Totp.decrypt(credential, purpose: "active")
      token, csrf = Array.new(2) { Authentication::SessionToken.generate }
      context = CustomerMfaContext.create!(user:, credential:, purpose:, primary_digest: primary_digest(user),
        token_digest: Authentication::SessionToken.digest(token), csrf_token_digest: Authentication::SessionToken.digest(csrf),
        expires_at: Time.current + Configuration.ttl)
      Pending.new(context:, token:, csrf:)
    end

    def self.primary_digest(user)
      Digest::SHA256.hexdigest(user.password_digest.to_s)
    end

    def initialize(authentication)
      @authentication = authentication
    end

    def self.resolve(token)
      digest = Authentication::SessionToken.digest(token)
      return unless digest

      now = Time.current
      CustomerMfaContext.open.where(purpose: %w[login registration], expires_at: (now...))
        .where("attempts_count < ?", Configuration.max_attempts).find_by(token_digest: digest)
    end

    def complete(context, totp:, recovery_code:, ip:, previous_token:)
      wait = Authentication::RateLimiter.new(@authentication).reserve_recovery(:mfa_sign_in,
        ip:, identity: context.user_id, request_id: context.id)
      raise ContactVerification::Challenges::RateLimited, wait if wait

      user = context.user
      user.with_lock(requires_new: true) do
        current = CustomerMfaContext.lock.find_by(id: context.id)
        now = Time.current
        next unless current&.usable_at?(now) && current.primary_digest == self.class.primary_digest(user)

        credential = CustomerMfaCredential.active.lock.find_by(id: current.credential_id, user:)
        next unless credential && eligible?(current, user)

        unless Factors.consume(credential, totp:, recovery_code:, now:)
          current.reject_attempt!(now)
          next
        end

        current.update!(consumed_at: now)
        if current.purpose == "login"
          [ "login", Authentication::CustomerSessions.new(@authentication).issue(user, previous_token:) ]
        else
          [ "registration", Registration::Flow.new(@authentication).issue_after_primary(user) ]
        end
      end
    end

    private

    def eligible?(context, user)
      if context.purpose == "login"
        Authentication::CustomerSessions.new(@authentication).eligible?(user)
      else
        Registration::Flow.enabled? && user.restricted_registration?
      end
    end
  end
end
