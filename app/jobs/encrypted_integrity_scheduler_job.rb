class EncryptedIntegritySchedulerJob < ApplicationJob
  queue_as :encrypted_integrity_schedule

  def perform
    policy = EncryptedStorage::Integrity::Policy.validate_worker!
    EncryptedStorage::Integrity::Scheduler.new(policy).call
  end
end
