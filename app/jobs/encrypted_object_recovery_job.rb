class EncryptedObjectRecoveryJob < ApplicationJob
  queue_as :encrypted_replication

  def perform
    EncryptedStorage::Preservation.recover_due
  end
end
