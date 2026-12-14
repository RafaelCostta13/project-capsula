module CapsuleCryptography
  class NonceConnection
    ROLES = %w[migrate operator reserve read].freeze

    attr_reader :authority_id, :environment, :epoch, :options

    def initialize(role, env: ENV)
      @environment = Rails.env.test? ? "TEST" : "DEV"
      @authority_id = env["NONCE_AUTHORITY_ID"]
      @epoch = env["NONCE_AUTHORITY_EPOCH"]
      database = env["NONCE_DB_NAME"]
      host = env["NONCE_DB_HOST"]
      port = Integer(env.fetch("NONCE_DB_PORT"), 10)
      expected_database = "capsule_nonces_#{Rails.env}"
      username = "capsule_nonce_#{role}"
      password = env["NONCE_DB_PASSWORD"]

      unless Rails.env.local? && ROLES.include?(role) && environment == env["NONCE_AUTHORITY_ENVIRONMENT"] &&
          env["NONCE_POLICY_VERSION"] == NoncePolicy::VERSION.to_s && database == expected_database &&
          host.present? && port.between?(1, 65_535) && password.present? && KeyCustody::UUID.match?(authority_id.to_s) &&
          (role == "read" || KeyCustody::UUID.match?(epoch.to_s)) &&
          [ host, port.to_s ] != [ env.fetch("DB_HOST", "localhost"), env.fetch("DB_PORT", "5432") ]
        raise NonceAuthority::Unavailable
      end

      @options = { host:, port:, dbname: database, user: username, password:, connect_timeout: 2 }
    rescue KeyError, ArgumentError
      raise NonceAuthority::Unavailable, cause: nil
    end

    def open
      db = PG.connect(**options)
      db.exec("SET statement_timeout = '5s'")
      db.exec("SET lock_timeout = '4s'")
      yield db
    rescue PG::Error => error
      state = error.result&.error_field(PG::Result::PG_DIAG_SQLSTATE)
      raise NonceAuthority::Conflict, cause: nil if state == "P0022"

      raise NonceAuthority::Unavailable, cause: nil
    ensure
      db.finish if db && !db.finished?
    end

    def inspect
      "#<#{self.class}>"
    end

    def as_json(*)
      {}
    end
  end
end
