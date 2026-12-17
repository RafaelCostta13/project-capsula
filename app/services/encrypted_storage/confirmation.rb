module EncryptedStorage
  class Confirmation
    def initialize(object)
      @object = object
    end

    # Called inside the fenced state transaction, after both object reads.
    def call
      raise ActiveRecord::RecordInvalid, @object unless both_verified?
      return supersede!(@object) unless eligible?

      selected = EncryptedObject.where(deposit_id: @object.deposit_id, purpose: @object.purpose, state: "redundant_verified")
      selected = selected.where(object_uuid: @object.object_uuid) if @object.purpose == "message"
      previous = selected.first
      if previous
        return supersede!(@object) if previous.object_uuid == @object.object_uuid && previous.approval_id == @object.approval_id

        supersede!(previous)
      end

      @object.update!(state: "redundant_verified", redundancy_verified_at: Time.current)
    end

    private

    def eligible?
      Deposit.lock_participating_capsule!(@object.capsule_id)
      sql = EncryptedObject.sanitize_sql_array([ "SELECT public.lock_encrypted_revision(?::uuid)", @object.id ])
      EncryptedObject.with_connection { |connection| connection.execute(sql) }

      return false unless Deposit.exists?(id: @object.deposit_id, capsule_id: @object.capsule_id,
        user_id: @object.owner_id, status: "draft")
      return false unless CapsuleKeyParameter.exists?(capsule_id: @object.capsule_id, environment: "DEV",
        master_id: CapsuleCryptography::SyntheticExecution::MASTER_ID, crypto_version: @object.crypto_version,
        key_generation: @object.key_generation)
      return true if @object.purpose == "message"

      selection = CapsuleCryptography::ApprovedVideo.new(deposit_id: @object.deposit_id,
        object_id: @object.object_uuid, authorization: -> { })
      binding = selection.approval_binding
      binding.fetch(:id) == @object.approval_id && selection.size == @object.plaintext_size &&
        binding.fetch(:content).stringify_keys == @object.approved_content
    rescue ActiveRecord::RecordNotFound, Deposit::CapsuleUnavailable, CapsuleCryptography::EnvelopeV1::Failure
      false
    end

    def both_verified?
      replicas = @object.replicas.to_a
      replicas.size == 2 && replicas.all? do |replica|
        replica.verified? && @object.matches?(replica.verified_size, replica.verified_sha256)
      end
    end

    def supersede!(object)
      object.update!(state: "superseded", invalidated_at: Time.current)
    end
  end
end
