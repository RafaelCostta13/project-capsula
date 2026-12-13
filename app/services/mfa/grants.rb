module Mfa
  module Grants
    PURPOSE = "password_recovery_code".freeze

    def self.issue(session, source_kind:, credential:, now:)
      token = Authentication::SessionToken.generate
      CustomerMfaContext.create!(user: session.user, credential:, purpose: PURPOSE,
        primary_digest: SignIn.primary_digest(session.user), token_digest: Authentication::SessionToken.digest(token),
        source_kind:, source_session_id: session.id, expires_at: [ session.expires_at, now + Configuration.ttl ].min)
      token
    end

    def self.consume_for_recovery!(user, session, source_kind, token, now:)
      credential = CustomerMfaCredential.active.lock.find_by(user:)
      return unless credential

      Totp.decrypt(credential, purpose: "active")
      digest = Authentication::SessionToken.digest(token)
      proof = CustomerMfaContext.open.lock.find_by(user:, credential:, purpose: PURPOSE, token_digest: digest,
        source_kind:, source_session_id: session.id) if digest

      unless proof&.usable_at?(now) && proof.primary_digest == SignIn.primary_digest(user)
        raise PasswordRecovery::Flow::Invalid
      end

      proof.update!(consumed_at: now)
    end
  end
end
