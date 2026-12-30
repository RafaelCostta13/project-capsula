module Administration
  module Configuration
    def self.authentication
      ttl = Authentication::Configuration.integer(ENV, "ADMIN_SESSION_TTL_SECONDS", 28_800, 2..28_800)
      Authentication::Configuration.new(env: {
        "AUTH_ALLOWED_ORIGINS" => ENV.fetch("ADMIN_AUTH_ALLOWED_ORIGINS", ""),
        "AUTH_COOKIE_SECURE" => ENV.fetch("ADMIN_AUTH_COOKIE_SECURE", "true"),
        "AUTH_RATE_LIMIT_HMAC_SECRET" => ENV.fetch("ADMIN_AUTH_RATE_LIMIT_HMAC_SECRET", ""),
        "AUTH_USER_SESSION_TTL_SECONDS" => ttl.to_s,
        "AUTH_USER_IDLE_TIMEOUT_SECONDS" => ENV.fetch("ADMIN_IDLE_TIMEOUT_SECONDS", "1800")
      })
    end

    def self.session_query_limit
      Authentication::Configuration.integer(ENV, "ADMIN_SESSION_QUERY_LIMIT", 60, 1..1_000)
    end

    def self.key
      value = ENV.fetch("ADMIN_TOTP_ENCRYPTION_KEY", "")
      rate_secret = ENV.fetch("ADMIN_AUTH_RATE_LIMIT_HMAC_SECRET", "")
      other_keys = ENV.values_at("CUSTOMER_MFA_ENCRYPTION_KEY", "CONTACT_VERIFICATION_HMAC_SECRET",
        "CONTACT_VERIFICATION_DELIVERY_SECRET", "AUTH_RATE_LIMIT_HMAC_SECRET", "SECRET_KEY_BASE")
      unless /\A[0-9a-f]{64}\z/.match?(value) && !([ rate_secret ] + other_keys).include?(value) &&
          !other_keys.include?(rate_secret)
        raise Authentication::Configuration::Invalid
      end

      [ value ].pack("H*")
    end

    def self.context_ttl
      Authentication::Configuration.integer(ENV, "ADMIN_CONTEXT_TTL_SECONDS", 300, 30..300)
    end

    def self.provision_ttl
      Authentication::Configuration.integer(ENV, "ADMIN_PROVISION_TTL_SECONDS", 1800, 60..86_400)
    end
  end
end
