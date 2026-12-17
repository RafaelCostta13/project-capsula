require "rails_helper"
require_relative "../../support/authentication_data"
require_relative "../../support/encrypted_storage_data"

RSpec.describe EncryptedStorage::Integrity::Scheduler do
  include AuthenticationData
  include EncryptedStorageData
  include ActiveSupport::Testing::TimeHelpers

  let(:policy) { EncryptedStorage::Integrity::Policy.new("INTEGRITY_BATCH" => "4") }
  let(:deposit) { rf023_deposit }

  def pair
    object = rf023_object(deposit, state: "replicating")
    object.replicas.each { |replica| rf023_verify(replica, object) }
    object.update!(state: "redundant_verified", redundancy_verified_at: Time.current)
    object.replicas.order(:storage_role).to_a
  end

  def jobs
    SolidQueue::Job.where(queue_name: "encrypted_integrity").order(:id).map do |job|
      args = job.arguments.fetch("arguments")
      expect(args.size).to eq(1)
      [ args.first, job.class_name ]
    end
  end

  it "prioritizes repair, reserves periodic work and caps outstanding jobs after a missed cycle" do
    broken, source = pair
    broken.update!(health_state: "missing", conclusive_state: "missing", repair_due_at: 4.seconds.ago,
      next_integrity_check_at: 2.hours.from_now)
    source.update!(health_state: "healthy", conclusive_state: "healthy",
      last_successful_integrity_check_at: Time.current, next_integrity_check_at: 2.hours.from_now,
      next_existence_check_at: 2.hours.from_now)
    critical, peer = pair
    peer.update!(next_existence_check_at: 1.hour.from_now, next_integrity_check_at: 1.hour.from_now)
    critical.update!(health_state: "corrupted", conclusive_state: "corrupted", next_integrity_check_at: 1.hour.ago)
    eligible = pair
    future = pair
    future.each { |replica| replica.update!(next_integrity_check_at: 1.hour.from_now, next_existence_check_at: 1.hour.from_now) }
    scheduler = described_class.new(policy)
    expect { scheduler.call }.to change { jobs.size }.from(0).to(4)
    expect(jobs.first(2)).to eq([ [ critical.id, "EncryptedObjectIntegrityJob" ], [ broken.id, "EncryptedObjectRepairJob" ] ])
    expect((jobs.map(&:first) & eligible.map(&:id))).not_to be_empty
    expect(jobs.map(&:first) & future.map(&:id)).to be_empty
    travel 30.minutes do
      expect { scheduler.call }.not_to change { jobs.size }
    end
    expect(EncryptedStorage::Integrity::Indicators.read(policy)).to include(stale: false)
  end

  it "contains a blocked storage without excluding the other storage" do
    first, second = pair
    EncryptedStorageControl.find("primary").update!(retry_at: 30.minutes.from_now)
    described_class.new(policy).call
    expect(jobs).to eq([ [ second.id, "EncryptedObjectIntegrityJob" ] ])
    expect(first.reload.dispatch_until).to be_nil
  end

  it "preserves operational indicators and records a deduplicated scheduler failure" do
    pair
    described_class.new(policy).call
    snapshot = EncryptedStorageControl.find("scheduler").indicators
    SolidQueue::Job.where(queue_name: "encrypted_integrity").destroy_all
    pair
    allow(EncryptedObjectIntegrityJob).to receive(:perform_later).and_return(false)
    2.times do
      expect { described_class.new(policy).call }.to raise_error(ActiveJob::EnqueueError)
    end
    expect(EncryptedStorageIncident.active.where(category: "scheduler_failed").pluck(:occurrences)).to eq([ 2 ])
    expect(EncryptedStorageControl.find("scheduler").indicators).to eq(snapshot)
  end

  it "validates finite frequencies and evenly offsets checks by replica" do
    expect { EncryptedStorage::Integrity::Policy.new("INTEGRITY_SCHEDULE_SECONDS" => "0") }.to raise_error(ArgumentError)
    expect { EncryptedStorage::Integrity::Policy.new("INTEGRITY_BATCH" => "0") }.to raise_error(ArgumentError)
    delays = 50.times.map { policy.periodic_delay(policy.integral, SecureRandom.uuid) }
    expect(delays.uniq.size).to be > 1
    expect(delays).to all(be_between(policy.integral * 0.9, policy.integral))
  end
end
