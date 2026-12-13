module Mfa
  class Configuration
    def self.enabled?(env: ENV, environment: Rails.env)
      %w[development test].include?(environment) && env["CUSTOMER_MFA_ENABLED"] == "true"
    end

    def self.key
      key = ENV["CUSTOMER_MFA_ENCRYPTION_KEY"]
      other_keys = ENV.values_at("AUTH_RATE_LIMIT_HMAC_SECRET", "CONTACT_VERIFICATION_HMAC_SECRET",
        "CONTACT_VERIFICATION_DELIVERY_SECRET", "SECRET_KEY_BASE")
      unless enabled? && key.is_a?(String) && /\A[0-9a-f]{64}\z/.match?(key) && !other_keys.include?(key)
        raise Authentication::Configuration::Invalid
      end

      [ key ].pack("H*")
    end

    def self.ttl
      Authentication::Configuration.integer(ENV, "CUSTOMER_MFA_TTL_SECONDS", 300, 30..300)
    end

    def self.max_attempts
      Authentication::Configuration.integer(ENV, "CUSTOMER_MFA_MAX_ATTEMPTS", 5, 1..5)
    end

    def self.retention
      Authentication::Configuration.integer(ENV, "CUSTOMER_MFA_RETENTION_SECONDS", 604_800, 3600..2_592_000)
    end
  end
end
