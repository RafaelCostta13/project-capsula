module CapsuleCryptography
  class NonceAuthority
    class Unavailable < StandardError; end
    class Conflict < StandardError; end
    class BudgetExceeded < StandardError; end

    class Reference
      def self.load(uuid, expected:)
        parameters = KeyCustody.parameters!(uuid)
        unless parameters.environment == "DEV" && JSON.parse(parameters.export_json) == expected
          raise Conflict
        end

        custody = CapsuleOperationalKey.select(:key_identity).find_by(capsule_key_parameter: parameters)
        from_custody(parameters, custody)
      rescue Administration::Flow::CapsuleNotFound, Administration::Flow::CapsuleParametersMissing
        raise Conflict, cause: nil
      end

      def self.from_custody(parameters, custody)
        raise Conflict unless custody&.key_identity&.bytesize == 32

        new(parameters.capsule_id, custody.key_identity, parameters.crypto_version, parameters.key_generation)
      end

      private_class_method :new

      def initialize(uuid, identity, version, generation)
        @arguments = [ uuid.dup.freeze, "\\x#{identity.unpack1('H*')}".freeze, version, generation ].freeze
        freeze
      end

      attr_reader :arguments

      def inspect
        "#<#{self.class}>"
      end

      def as_json(*)
        {}
      end
    end

    def self.custody_check
      state = CapsuleKeyCustodyState.select(:identity_check).find_by(id: 1)
      raise Unavailable unless state&.identity_check&.bytesize == 32

      "\\x#{state.identity_check.unpack1('H*')}"
    end

    def self.open_for_validation
      unless ApiProfile.current == "nonce_validation" && ENV["NONCE_VALIDATION_ENABLED"] == "true"
        raise Unavailable
      end

      configuration = NonceConnection.new("reserve")
      configuration.open { |db| yield new(db, configuration) }
    end

    def self.open_for_encryption
      SyntheticExecution.validate!
      configuration = NonceConnection.new("reserve")
      configuration.open { |db| yield new(db, configuration) }
    end

    def self.status(uuid)
      raise Administration::Flow::CapsuleNotFound unless KeyCustody::UUID.match?(uuid) && Capsule.exists?(id: uuid)

      parameters = CapsuleKeyParameter.find_by(capsule_id: uuid)
      unless parameters && CapsuleOperationalKey.exists?(capsule_key_parameter: parameters)
        return { capsule_uuid: uuid, status: "not_provisioned" }
      end

      configuration = NonceConnection.new("read")
      row = configuration.open do |db|
        db.exec_params("SELECT * FROM nonce_authority.status($1, $2, $3)", [ configuration.authority_id, configuration.environment, uuid ]).first
      end
      raise Unavailable unless row

      result = { capsule_uuid: uuid, status: row.fetch("status") }
      return result unless row["policy_version"]

      operations = Integer(row.fetch("reserved_operations"))
      blocks = Integer(row.fetch("consumed_blocks"))
      result.merge(policy_version: Integer(row.fetch("policy_version")), reserved_operations: operations,
        maximum_operations: NoncePolicy::MAX_OPERATIONS, remaining_operations: NoncePolicy::MAX_OPERATIONS - operations,
        consumed_blocks: blocks, maximum_blocks: NoncePolicy::MAX_BLOCKS, remaining_blocks: NoncePolicy::MAX_BLOCKS - blocks,
        operations_percent: operations * 100 / NoncePolicy::MAX_OPERATIONS,
        blocks_percent: blocks * 100 / NoncePolicy::MAX_BLOCKS, capacity_level: row.fetch("capacity_level"))
    end

    def initialize(db, configuration)
      @db = db
      @writer = [ configuration.authority_id, configuration.epoch, configuration.environment, self.class.custody_check ].freeze
      @failed = false
    end
    private_class_method :new

    def reserve(reference:, purpose:, plaintext_bytes:)
      raise Unavailable if @failed
      raise Conflict unless reference.is_a?(Reference)
      raise ArgumentError, "Finalidade criptográfica inválida" unless %w[video message].include?(purpose)

      NoncePolicy.blocks(plaintext_bytes)
      @db.exec("BEGIN")
      row = @db.exec_params("SELECT nonce_authority.reserve($1, $2, $3, $4, $5, $6, $7, $8, $9, $10) AS counter",
        [ *@writer, *reference.arguments, purpose, plaintext_bytes ]).first
      @db.exec("COMMIT")
      raise BudgetExceeded unless row&.fetch("counter")

      NoncePolicy.nonce(Integer(row.fetch("counter")))
    rescue PG::Error
      # A lost commit response burns the value. Discard this client and reconcile
      # the authority before a new authorized session proceeds.
      @failed = true
      @db.finish unless @db.finished?
      Rails.logger.warn("nonce_authority_reservation_failed")
      raise Unavailable, cause: nil
    end

    def inspect
      "#<#{self.class}>"
    end

    def as_json(*)
      {}
    end
  end
end
