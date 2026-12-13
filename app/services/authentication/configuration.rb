require "uri"

module Authentication
  class Configuration
    class Invalid < StandardError; end

    attr_reader :session_ttl, :idle_timeout, :touch_interval, :ip_limit, :ip_window,
      :identity_limit, :identity_window, :origins

    def initialize(env: ENV, environment: Rails.env)
      @env = env
      @local = %w[development test].include?(environment)
      @session_ttl = self.class.integer(env, "AUTH_USER_SESSION_TTL_SECONDS", 86_400, 2..604_800)
      @idle_timeout = self.class.integer(env, "AUTH_USER_IDLE_TIMEOUT_SECONDS", 3_600, 2..@session_ttl)
      @touch_interval = self.class.integer(env, "AUTH_SESSION_TOUCH_INTERVAL_SECONDS", 60, 1..[ 60, @idle_timeout - 1 ].min)
      @ip_limit = self.class.integer(env, "AUTH_LOGIN_IP_MAX_ATTEMPTS", 30, 1..1_000)
      @identity_limit = self.class.integer(env, "AUTH_LOGIN_IDENTITY_MAX_ATTEMPTS", 5, 1..100)
      @ip_window = self.class.integer(env, "AUTH_LOGIN_IP_WINDOW_SECONDS", 900, 1..86_400)
      @identity_window = self.class.integer(env, "AUTH_LOGIN_IDENTITY_WINDOW_SECONDS", 900, 1..86_400)
      @cookie_secure = env.fetch("AUTH_COOKIE_SECURE", "true")
      raise Invalid unless %w[true false].include?(@cookie_secure) && (@local || @cookie_secure == "true")

      @origins = env.fetch("AUTH_ALLOWED_ORIGINS", "").split(",").map(&:strip).uniq
      raise Invalid if origins.empty? || !origins.all? { |origin| valid_origin?(origin) }
    end

    def self.integer(env, name, default, range)
      value = Integer(env.fetch(name, default.to_s), 10, exception: false)
      raise Invalid unless range.cover?(value)
      value
    end

    def hmac_key
      hex = @env.fetch("AUTH_RATE_LIMIT_HMAC_SECRET", "")
      raise Invalid unless /\A[0-9a-f]{64}\z/.match?(hex)
      [ hex ].pack("H*")
    end

    def secure_cookie?(env)
      return true if env["rack.url_scheme"] == "https"
      return false if @local && @cookie_secure == "false" && local_host?(env.fetch("HTTP_HOST", ""))

      raise Invalid
    end

    private

    def local_host?(authority)
      /\A(?:localhost|127\.0\.0\.1|\[::1\])(?::[0-9]{1,5})?\z/.match?(authority)
    end

    def valid_origin?(origin)
      uri = URI.parse(origin)
      return false unless uri.is_a?(URI::HTTP) && uri.host.present? && uri.path.empty? &&
        uri.userinfo.nil? && uri.query.nil? && uri.fragment.nil? && uri.port.between?(1, 65_535)
      return false unless /\Ahttps?:\/\/[A-Za-z0-9.\-\[\]:]+\z/.match?(origin)

      uri.scheme == "https" || (@local && local_host?(origin.delete_prefix("http://")))
    rescue URI::InvalidURIError, ArgumentError
      false
    end
  end
end
