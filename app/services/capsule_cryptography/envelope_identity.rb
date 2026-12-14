module CapsuleCryptography
  class EnvelopeIdentity
    VERSION = 1
    PURPOSES = { "video" => 1, "message" => 2 }.freeze

    attr_reader :capsule_id, :deposit_id, :object_uuid, :purpose, :aad, :crypto_version, :key_generation

    def initialize(capsule_id:, deposit_id:, object_id:, purpose:, crypto_version:, key_generation:)
      uuids = [ capsule_id, deposit_id, object_id ]
      unless uuids.all? { |id| id.is_a?(String) && KeyCustody::UUID.match?(id) } &&
          PURPOSES.key?(purpose) && crypto_version.eql?(VERSION) && key_generation.eql?(VERSION)
        raise ArgumentError, "Identidade de envelope inválida"
      end

      @capsule_id, @deposit_id, @object_uuid = uuids.map { |id| id.dup.freeze }
      @purpose = purpose.dup.freeze
      @crypto_version = crypto_version
      @key_generation = key_generation
      @aad = [ VERSION, crypto_version, key_generation, *uuids.map { |id| id.delete("-") }, PURPOSES.fetch(purpose) ]
        .pack("CCNH32H32H32C").freeze
      freeze
    end

    def envelope_version = VERSION
  end
end
