class EncryptedObjectIntegrityJob < ApplicationJob
  queue_as :encrypted_integrity

  def perform(replica_id)
    policy = EncryptedStorage::Integrity::Policy.validate_worker!
    EncryptedStorage::Integrity::Execution.new(replica_id, work_kind, policy).call
  end

  private

  def work_kind = "integrity"
end
