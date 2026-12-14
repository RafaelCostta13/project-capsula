module CapsuleCryptography
  class KeyCustody
    class Unavailable < StandardError; end
    class ConfigurationUnavailable < Unavailable; end
    class Conflict < StandardError; end
    class InvalidInput < StandardError; end

    class RecoveredKey
      def initialize(bytes)
        @bytes = bytes
      end

      def with_bytes
        raise Unavailable unless @bytes.bytesize == 32

        yield @bytes
      end

      def inspect
        "#<#{self.class}>"
      end
      alias_method :to_s, :inspect

      def as_json(*)
        {}
      end

      def marshal_dump
        raise TypeError, "A chave exige acesso explícito"
      end
    end

    ALGORITHM = "AES-256-KWP"
    CIPHER = "id-aes256-wrap-pad"
    FORMAT = 1
    ENVIRONMENTS = { "DEV" => 1, "STAGING" => 2, "PROD" => 3 }.freeze
    UUID = /\A[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/
    HEX_32 = /\A[0-9a-f]{64}\z/
    FIELDS = %w[capsule_key capsule_uuid crypto_version environment format_version key_generation master_id salt].freeze

    def self.validate_input!(input)
      unless input.keys.sort == FIELDS && %w[crypto_version format_version key_generation].all? { |field| input[field].eql?(1) } &&
          ENVIRONMENTS.key?(input["environment"]) && UUID.match?(input["capsule_uuid"].to_s) &&
          Configuration.valid_master_id?(input["master_id"]) &&
          %w[salt capsule_key].all? { |field| input[field].is_a?(String) && HEX_32.match?(input[field]) }
        raise InvalidInput
      end
    end

    def self.parameters!(uuid)
      raise Administration::Flow::CapsuleNotFound unless UUID.match?(uuid) && Capsule.exists?(id: uuid)

      CapsuleKeyParameter.find_by(capsule_id: uuid) || raise(Administration::Flow::CapsuleParametersMissing)
    end

    def self.status(parameters, record = nil)
      { capsule_uuid: parameters.capsule_id, status: record ? "provisioned_unconfirmed" : "not_provisioned",
        crypto_version: parameters.crypto_version, key_generation: parameters.key_generation,
        provisioned_at: record&.created_at&.iso8601 }
    end

    def self.with_secrets
      raise Unavailable unless ApiProfile.custody? && Rails.env.local?

      with_verified_secrets { |custody| yield custody }
    end

    def self.with_verified_secrets
      secrets = CustodySecrets.new
      custody = new(secrets)
      custody.verify_continuity!
      yield custody
    ensure
      secrets&.clear
    end
    private_class_method :with_verified_secrets

    def self.recover(uuid)
      synthetic = ApiProfile.current == SyntheticExecution::PROFILE
      if synthetic
        SyntheticExecution.validate!
      else
        raise Unavailable unless ApiProfile.custody? && Rails.env.local?
      end

      with_verified_secrets do |custody|
        parameters = parameters!(uuid)
        raise Unavailable if synthetic && parameters.master_id != SyntheticExecution::MASTER_ID

        record = CapsuleOperationalKey.find_by!(capsule_key_parameter: parameters)
        custody.with_recovered_key(parameters, record) { |material| yield material, parameters, record }
      end
    rescue ActiveRecord::ActiveRecordError, Administration::Flow::CapsuleNotFound, Administration::Flow::CapsuleParametersMissing
      raise Unavailable, cause: nil
    end

    def initialize(secrets)
      @secrets = secrets
    end

    def inspect
      "#<#{self.class}>"
    end

    def as_json(*)
      {}
    end

    def verify_continuity!
      state = CapsuleKeyCustodyState.find_by(id: 1)
      unless state&.kek_id == @secrets.kek_id &&
          secure_compare(state.kek_check, @secrets.kek_check) && secure_compare(state.identity_check, @secrets.identity_check)
        raise ConfigurationUnavailable
      end
    end

    def provision(parameters, key_hex)
      raise Unavailable unless parameters.environment == "DEV"

      lock_association(parameters.id)
      key = [ key_hex ].pack("H*")
      existing = CapsuleOperationalKey.find_by(capsule_key_parameter: parameters)
      if existing
        with_recovered_key(parameters, existing) do |material|
          material.with_bytes { |bytes| raise Conflict unless secure_compare(key, bytes) }
        end
        return [ existing, false ]
      end

      identity = @secrets.identity(key)
      raise Conflict if CapsuleOperationalKey.exists?(key_identity: identity)

      cleartext = header(parameters) << key
      record = CapsuleOperationalKey.new(capsule_key_parameter: parameters, key_identity: identity,
        wrapped_key: @secrets.wrap(cleartext), kek_id: @secrets.kek_id, wrap_algorithm: ALGORITHM,
        wrap_format_version: FORMAT, created_at: Time.current)
      with_recovered_key(parameters, record) do |material|
        material.with_bytes { |bytes| raise Unavailable unless secure_compare(key, bytes) }
      end
      persist!(record)
      [ record, true ]
    ensure
      key&.clear
      cleartext&.clear
    end

    def with_recovered_key(parameters, record)
      unless parameters.environment == "DEV" && record.capsule_key_parameter_id == parameters.id &&
          record.kek_id == @secrets.kek_id && record.wrap_algorithm == ALGORITHM && record.wrap_format_version == FORMAT
        raise Unavailable
      end

      expected = header(parameters)
      plaintext = @secrets.unwrap(record.wrapped_key)
      unless plaintext.bytesize == expected.bytesize + 32 && secure_compare(plaintext.byteslice(0, expected.bytesize), expected)
        raise Unavailable
      end

      key = plaintext.byteslice(-32, 32)
      raise Unavailable unless secure_compare(@secrets.identity(key), record.key_identity)

      yield RecoveredKey.new(key)
    ensure
      key&.clear
      plaintext&.clear
    end

    private

    # Match the whole prefix against the canonical encoding of RF019. A changed
    # length, version, field or trailing byte cannot produce a matching record.
    def header(parameters)
      master = parameters.master_id
      unless UUID.match?(parameters.capsule_id) && Configuration.valid_master_id?(master) &&
          parameters.salt.bytesize == 32 && parameters.crypto_version == 1 && parameters.key_generation == 1
        raise Unavailable
      end

      [ "CPKW", FORMAT, ENVIRONMENTS.fetch(parameters.environment), parameters.capsule_id.delete("-"),
        parameters.salt, parameters.crypto_version, parameters.key_generation, master.bytesize ].pack("a4CCH32a32NNn") << master.b
    end

    def secure_compare(left, right)
      ActiveSupport::SecurityUtils.secure_compare(left, right)
    end

    def lock_association(id)
      lock = Digest::SHA256.digest("capsule/key-custody/v1/#{id}").unpack1("q>")
      CapsuleOperationalKey.with_connection do |connection|
        connection.execute("SELECT pg_advisory_xact_lock(#{lock})")
      end
    end

    def persist!(record)
      columns = %w[capsule_key_parameter_id wrapped_key key_identity kek_id wrap_algorithm wrap_format_version created_at]
      binds = columns.map do |name|
        ActiveRecord::Relation::QueryAttribute.new(name, record[name], record.class.type_for_attribute(name))
      end
      sql = <<~SQL
        INSERT INTO public.capsule_operational_keys
        (capsule_key_parameter_id, wrapped_key, key_identity, kek_id, wrap_algorithm, wrap_format_version, created_at)
        VALUES ($1, $2, $3, $4, $5, $6, $7) ON CONFLICT DO NOTHING RETURNING id
      SQL
      result = record.class.with_connection { |connection| connection.exec_query(sql, "Capsule key provisioning", binds, prepare: true) }
      raise Conflict if result.empty?
    rescue ActiveRecord::ActiveRecordError
      raise Unavailable, cause: nil
    end
  end
end
