require "rails_helper"
require_relative "../../support/authentication_data"
require_relative "../../support/encrypted_storage_data"

RSpec.describe EncryptedStorage::Preservation do
  include AuthenticationData
  include EncryptedStorageData

  let(:deposit) { rf023_deposit }
  let(:object) { rf023_object(deposit) }
  let(:primary) { object.replicas.find_by!(storage_role: "primary") }
  let(:secondary) { object.replicas.find_by!(storage_role: "secondary") }
  let(:source) { instance_double(Storage::Service) }
  let(:target) { instance_double(Storage::Service) }
  let(:integrity) do
    Storage::Results::Integrity.new(size: object.envelope_size, sha256: object.envelope_sha256.unpack1("H*"), status: :ok)
  end

  before do
    allow(described_class).to receive(:validate_worker!)
    allow(Storage::Registry).to receive(:fetch).with(:encrypted_primary).and_return(source)
    allow(Storage::Registry).to receive(:fetch).with(:encrypted_secondary).and_return(target)
  end

  def snapshot(bytes = "a" * 86)
    allow(source).to receive(:get_object) do |**options, &consumer|
      options.fetch(:digest).update(bytes)
      consumer.call(StringIO.new(bytes), nil)
    end
  end

  def replicate
    EncryptedObjectReplicationJob.perform_now(object.id)
    object.reload
  end

  it "enforces immutable metadata, association and a verified pair in PostgreSQL" do
    object
    other = rf023_deposit
    expect do
      EncryptedObject.transaction(requires_new: true) { object.update_columns(envelope_sha256: "b" * 32) }
    end.to raise_error(ActiveRecord::StatementInvalid, /catalog identity is immutable/)
    expect do
      EncryptedObject.transaction(requires_new: true) { rf023_object(deposit, capsule_id: other.capsule_id) }
    end.to raise_error(ActiveRecord::InvalidForeignKey)
    expect do
      EncryptedObject.transaction(requires_new: true) { rf023_object(deposit, envelope_size: 85) }
    end.to raise_error(ActiveRecord::StatementInvalid, /encrypted_object_sizes/)
    expect do
      EncryptedObject.transaction(requires_new: true) do
        object.update!(state: "redundant_verified", redundancy_verified_at: Time.current)
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /requires two verified copies/)
  end

  it "reconciles persisted bytes after an abandoned primary write" do
    transfer = primary.transfers.create!
    object.update!(execution_token: SecureRandom.uuid, recover_at: 1.second.ago)
    expect(source).to receive(:verify_integrity).with(hash_including(key: primary.key_for(transfer.id))).and_return(integrity)
    expect(source).not_to receive(:put_object)

    expect(replicate.state).to eq("replicating")
    expect(primary.reload.selected_transfer_id).to eq(transfer.id)
    expect(SolidQueue::Job.where(class_name: "EncryptedObjectReplicationJob").count).to eq(1)
  end

  it "leaves the candidate recoverable if transactional enqueue fails" do
    transfer = primary.transfers.create!
    allow(source).to receive(:verify_integrity).and_return(integrity)
    job = instance_double(ActiveJob::ConfiguredJob, perform_later: false)
    allow(EncryptedObjectReplicationJob).to receive(:set).and_return(job)

    expect do
      EncryptedObject.transaction(requires_new: true) { replicate }
    end.to raise_error(ActiveJob::EnqueueError, "rf023_enqueue_failed")
    expect(primary.reload.selected_transfer_id).to be_nil
    expect(primary.transfers.exists?(transfer.id)).to be(true)
  end

  it "reuses an existing secondary and is idempotent on redelivery" do
    rf023_verify(primary, object)
    snapshot
    transfer = secondary.transfers.create!
    expect(target).to receive(:verify_integrity).once.and_return(integrity)
    expect(target).not_to receive(:put_object)

    expect(replicate.state).to eq("redundant_verified")
    confirmed_at = object.redundancy_verified_at
    expect(replicate.redundancy_verified_at).to eq(confirmed_at)
    expect(secondary.reload.selected_transfer_id).to eq(transfer.id)
  end

  it "blocks a same-size divergent source before any secondary write" do
    rf023_verify(primary, object)
    snapshot("b" * 86)
    expect(target).not_to receive(:put_object)

    expect(replicate.state).to eq("storage_failed")
    expect(secondary.reload.state).to eq("inconsistent")
    expect(primary.reload).to be_verified
    expect(object.recover_at).to be_nil
  end

  it "records a divergent secondary digest without overwriting that candidate" do
    rf023_verify(primary, object)
    snapshot
    secondary.transfers.create!
    observed = Storage::Results::Integrity.new(size: object.envelope_size, sha256: "b" * 64, status: :digest_mismatch)
    expect(target).to receive(:verify_integrity).and_return(observed)
    expect(target).not_to receive(:put_object)

    expect(replicate.state).to eq("storage_failed")
    expect(secondary.reload.verified_sha256).to eq([ "b" * 64 ].pack("H*"))
    expect(secondary.verified_at).to be_nil
    expect(object.envelope_sha256).to eq(Digest::SHA256.digest("a" * 86))
  end

  it "keeps both the verified primary and uncertain secondary locations after bounded failures" do
    rf023_verify(primary, object)
    snapshot
    allow(target).to receive(:verify_integrity).and_raise(Storage::Errors::ObjectNotFoundError)
    allow(target).to receive(:put_object).and_raise(Storage::Errors::OperationOutcomeUnknownError)
    3.times do
      expect(replicate.state).to eq("storage_failed")
      object.update!(recover_at: 1.second.ago) if object.recover_at
    end
    expect(secondary.reload.transfer_attempts).to eq(3)
    expect(secondary.transfers.count).to eq(3)
    expect(secondary.last_error_code).to eq("write_outcome_unknown")
    expect(object.recover_at).to be_nil
    expect(primary.reload).to be_verified
    replicate
    expect(secondary.reload.transfer_attempts).to eq(3)
  end

  it "rejects a late transfer result after the execution token has changed" do
    rf023_verify(primary, object)
    snapshot
    secondary.transfers.create!
    allow(target).to receive(:verify_integrity) do
      object.update!(execution_token: SecureRandom.uuid, recover_at: 2.minutes.from_now)
      integrity
    end

    expect(replicate.state).to eq("replicating")
    expect(secondary.reload.selected_transfer_id).to be_nil
    expect(object.redundancy_verified_at).to be_nil
  end
end
