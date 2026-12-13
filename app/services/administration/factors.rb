module Administration
  module Factors
    RECOVERY_FORMAT = /\Aadm-[0-9a-f]{32}\z/

    def self.encrypt(secret, admin_id:, id:, purpose:)
      Mfa::Totp.encrypt(secret, user_id: admin_id, id:, purpose:, domain: "admin", key: Configuration.key)
    end

    def self.decrypt(record, purpose:)
      Mfa::Totp.decrypt(record, purpose:, domain: "admin", key: Configuration.key, owner_id: record.admin_user_id)
    end

    def self.step(credential, code, now:)
      secret = decrypt(credential, purpose: "active")
      Mfa::Totp.verify(secret, code, now:, after: credential.last_totp_step)
    end

    def self.codes(credential)
      AdminMfaCode.current.where(credential:, admin_user_id: credential.admin_user_id)
    end

    def self.generate_codes(credential, now)
      codes(credential).update_all(revoked_at: now)
      raw = Array.new(10) { "adm-#{SecureRandom.hex(16)}" }
      AdminMfaCode.insert_all!(raw.map do |value|
        { admin_user_id: credential.admin_user_id, credential_id: credential.id,
          code_digest: Digest::SHA256.hexdigest(value), created_at: now }
      end)
      raw
    end

    def self.consume_code(credential, value, now)
      decrypt(credential, purpose: "active")
      return false unless value.is_a?(String) && RECOVERY_FORMAT.match?(value)

      matched = codes(credential).lock.find_by(code_digest: Digest::SHA256.hexdigest(value))
      return false unless matched

      matched.update!(consumed_at: now)
      true
    end

    def self.retire(credential, now)
      codes(credential).update_all(revoked_at: now)
      credential.update!(retired_at: now, secret_ciphertext: nil)
    end
  end
end
