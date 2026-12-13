module PasswordRecovery
  class Configuration
    def self.enabled?(env: ENV, environment: Rails.env)
      %w[development test].include?(environment) && env["PASSWORD_RECOVERY_ENABLED"] == "true"
    end

    def self.ttl
      Authentication::Configuration.integer(ENV, "PASSWORD_RECOVERY_TTL_SECONDS", 1800, 60..1800)
    end

    def self.retention
      Authentication::Configuration.integer(ENV, "PASSWORD_RECOVERY_RETENTION_SECONDS", 604_800, 3600..2_592_000)
    end
  end
end
