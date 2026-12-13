module ContactVerification
  class Configuration
    def self.enabled?(env: ENV)
      Registration::Flow.enabled?(env: env) && env["CONTACT_VERIFICATION_ENABLED"] == "true"
    end

    attr_reader :hmac_key, :delivery_key, :ttl, :max_attempts, :cooldown, :hourly_limit

    def initialize(env: ENV)
      hmac = env["CONTACT_VERIFICATION_HMAC_SECRET"].to_s
      delivery = env["CONTACT_VERIFICATION_DELIVERY_SECRET"].to_s
      unless [ hmac, delivery ].all? { |key| /\A[0-9a-f]{64}\z/.match?(key) } &&
          [ hmac, delivery, env["AUTH_RATE_LIMIT_HMAC_SECRET"] ].uniq.size == 3
        raise Authentication::Configuration::Invalid
      end

      @hmac_key = [ hmac ].pack("H*")
      @delivery_key = [ delivery ].pack("H*")
      @ttl = integer(env, "TTL_SECONDS", 600, 30..3600)
      @max_attempts = integer(env, "MAX_ATTEMPTS", 5, 1..10)
      @cooldown = integer(env, "COOLDOWN_SECONDS", 60, 1..3600)
      @hourly_limit = integer(env, "HOURLY_LIMIT", 5, 1..30)
    end

    def self.retention(env = ENV)
      Authentication::Configuration.integer(env, "CONTACT_VERIFICATION_RETENTION_SECONDS", 604_800, 3600..2_592_000)
    end

    private

    def integer(env, name, default, range)
      Authentication::Configuration.integer(env, "CONTACT_VERIFICATION_#{name}", default, range)
    end
  end
end
