require "rotp"

module Mfa
  class Totp
    FORMAT = /\A[0-9]{6}\z/
    INTERVAL = 30

    def self.generate
      ROTP::Base32.random(20)
    end

    def self.encrypt(secret, user_id:, id:, purpose:, domain: "customer", key: Configuration.key)
      cipher(key).encrypt_and_sign(secret, purpose: binding_label(domain, user_id, id, purpose))
    end

    def self.decrypt(record, purpose:, domain: "customer", key: Configuration.key, owner_id: record.user_id)
      secret = cipher(key).decrypt_and_verify(record.secret_ciphertext, purpose: binding_label(domain, owner_id, record.id, purpose))
      return secret if secret.is_a?(String) && /\A[A-Z2-7]{32}\z/.match?(secret)

      raise Authentication::Configuration::Invalid
    rescue ActiveSupport::MessageEncryptor::InvalidMessage
      raise Authentication::Configuration::Invalid, cause: nil
    end

    def self.verify(secret, code, now:, after: nil)
      return unless code.is_a?(String) && FORMAT.match?(code)

      generator(secret).verify(code, at: now, drift_behind: INTERVAL, drift_ahead: INTERVAL, after: after)
    end

    def self.provision(secret, label, issuer: "Capsule API")
      generator(secret, issuer:).provisioning_uri(label)
    end

    def self.generator(secret, issuer: "Capsule API")
      ROTP::TOTP.new(secret, issuer:, digits: 6, interval: INTERVAL, digest: "sha1")
    end

    def self.cipher(key)
      ActiveSupport::MessageEncryptor.new(key, cipher: "aes-256-gcm", serializer: :json)
    end

    def self.binding_label(domain, user_id, id, purpose)
      "#{domain}-mfa/#{user_id}/#{id}/#{purpose}"
    end

    private_class_method :generator, :cipher, :binding_label
  end
end
