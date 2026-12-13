module Mfa
  module Factors
    RECOVERY_FORMAT = /\Amfa-[0-9a-f]{32}\z/

    def self.new_codes(credential, now:)
      current_codes(credential).update_all(revoked_at: now)
      codes = Array.new(10) { "mfa-#{SecureRandom.hex(16)}" }
      CustomerMfaRecoveryCode.insert_all!(codes.map { |code|
        { user_id: credential.user_id, credential_id: credential.id, code_digest: Digest::SHA256.hexdigest(code), created_at: now }
      })
      codes
    end

    def self.current_codes(credential)
      CustomerMfaRecoveryCode.current.where(credential: credential, user_id: credential.user_id)
    end

    def self.totp_step(credential, code, now:)
      secret = Totp.decrypt(credential, purpose: "active")
      Totp.verify(secret, code, now:, after: credential.last_totp_step)
    end

    def self.consume(credential, totp:, recovery_code:, now:)
      if recovery_code
        Totp.decrypt(credential, purpose: "active")
        return unless RECOVERY_FORMAT.match?(recovery_code)

        saved = current_codes(credential).lock.find_by(code_digest: Digest::SHA256.hexdigest(recovery_code))
        return unless saved

        saved.update!(consumed_at: now)
        Events.record(credential.user, "mfa_code_used")
      else
        step = totp_step(credential, totp, now:)
        return unless step

        credential.update!(last_totp_step: step)
      end
      true
    end
  end
end
