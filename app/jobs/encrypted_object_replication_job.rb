class EncryptedObjectReplicationJob < ApplicationJob
  queue_as :encrypted_replication
  self.enqueue_after_transaction_commit = false

  def perform(encrypted_object_id)
    EncryptedStorage::Preservation.replicate(encrypted_object_id)
  end
end
