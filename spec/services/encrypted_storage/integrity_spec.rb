require "rails_helper"
require_relative "../../support/authentication_data"
require_relative "../../support/encrypted_storage_data"

RSpec.describe EncryptedStorage::Integrity::Execution do
  include AuthenticationData
  include EncryptedStorageData
  include ActiveSupport::Testing::TimeHelpers

  let(:policy) { EncryptedStorage::Integrity::Policy.new }
  let(:object) { rf023_object(rf023_deposit, state: "replicating") }
  let(:bytes) { "a".b * 86 }
  let(:primary) { object.replicas.find_by!(storage_role: "primary") }
  let(:secondary) { object.replicas.find_by!(storage_role: "secondary") }
  let(:adapters) { { primary.id => instance_double(Storage::S3Adapter), secondary.id => instance_double(Storage::S3Adapter) } }
  let(:copies) { {} }

  before do
    [ primary, secondary ].zip(%i[encrypted_repair_primary encrypted_repair_secondary]).each do |replica, name|
      rf023_verify(replica, object)
      copies[key(replica)] = bytes.dup
      adapter = adapters.fetch(replica.id)
      allow(Storage::Registry).to receive(:fetch).with(name).and_return(Storage::Service.new(adapter))
      allow(adapter).to receive(:head) do |location|
        info(read_bytes(location), location)
      end
      allow(adapter).to receive(:read) do |location, &reader|
        body = read_bytes(location)
        consume = reader.call
        body.bytes.each_slice(9) { |chunk| consume.call(chunk.pack("C*"), body.bytesize) }
        info(body, location)
      end
      allow(adapter).to receive(:put) do |location, file, _, _, create_only:|
        raise Storage::Errors::ObjectAlreadyExistsError if copies.key?(location)
        expect(create_only).to be(true)
        copies[location] = file.read
        info(copies[location], location)
      end
    end
    object.update!(state: "redundant_verified", redundancy_verified_at: Time.current)
  end

  def key(replica)
    replica.reload.key_for(replica.selected_transfer_id)
  end

  def read_bytes(location)
    copies.fetch(location) { raise Storage::Errors::ObjectNotFoundError }
  end

  def info(body, location)
    Storage::Results::ObjectInfo.new(key: location, size: body.bytesize, content_type: "application/octet-stream",
      etag: "opaque", version_id: nil, last_modified: nil)
  end

  def run(replica, kind = "integrity")
    described_class.new(replica.id, kind, policy).call
    replica.reload
  end

  def integrity_due(replica)
    replica.update!(next_integrity_check_at: 1.second.ago)
  end

  it "seeds only completed attempts and validates a HEAD without attesting the bytes" do
    incomplete = rf023_object(rf023_deposit)
    expect(incomplete.replicas.pluck(:next_integrity_check_at)).to eq([ nil, nil ])
    expect(adapters.fetch(primary.id)).not_to receive(:read)
    expect(run(primary, "existence")).to have_attributes(health_state: "verification_pending",
      last_existence_check_at: be_present, last_integrity_check_at: nil, last_successful_integrity_check_at: nil)
  end

  it "uses a conclusive read for mismatched size and HEAD 404" do
    copies[key(primary)] = bytes[0...-1]
    expect(run(primary, "existence")).to have_attributes(health_state: "corrupted", observed_size: 85)
    copies.delete(key(secondary))
    expect(run(secondary, "existence")).to have_attributes(health_state: "missing", conclusive_state: "missing")
  end

  {
    "cabeçalho" => ->(data) { data.setbyte(0, 0); data },
    "nonce" => ->(data) { data.setbyte(55, 0); data },
    "ciphertext" => ->(data) { data.setbyte(67, 0); data },
    "tag" => ->(data) { data.setbyte(85, 0); data },
    "truncamento" => ->(data) { data[0...-1] },
    "sufixo" => ->(data) { data + "x" }
  }.each do |field, corrupt|
    it "detecta divergência em #{field} pelo digest ou tamanho observado" do
      expected = object.envelope_sha256
      copies[key(primary)] = corrupt.call(bytes.dup)
      replica = run(primary)
      expect(replica.health_state).to eq("corrupted")
      expect(replica.observed_sha256).to eq(Digest::SHA256.digest(copies[key(replica)]))
      expect(object.reload.envelope_sha256).to eq(expected)
    end
  end

  [ Storage::Errors::TimeoutError, Storage::Errors::AccessDeniedError, Storage::Errors::StorageUnavailableError,
    Storage::Errors::IncompleteReadError ].each do |error|
    it "preserves conclusive evidence after #{error.name.demodulize}" do
      expect(run(primary).health_state).to eq("healthy")
      old_success = primary.last_successful_integrity_check_at
      integrity_due(primary)
      allow(adapters.fetch(primary.id)).to receive(:read) do |_, &consumer|
        consumer.call.call(bytes[0, 5], bytes.bytesize)
        raise error
      end

      expect(run(primary)).to have_attributes(health_state: "unavailable", conclusive_state: "healthy",
        last_successful_integrity_check_at: old_success, observed_sha256: object.envelope_sha256)
      expect(EncryptedStorageIncident.active.where(category: "copy_corrupted")).to be_empty
    end
  end

  %w[primary secondary].each do |role|
    it "repairs #{role} at a new location using exactly the authenticated digest of the source" do
      target, source = role == "primary" ? [ primary, secondary ] : [ secondary, primary ]
      previous_id = target.selected_transfer_id
      old_location = key(target)
      copies[old_location] = "b" * bytes.bytesize
      expect(run(target).health_state).to eq("corrupted")
      expect(run(source).health_state).to eq("healthy")
      expect(EncryptedStorage::Integrity::Health.new(object, policy, Time.current).state).to eq("recovery_required")

      expect(run(target, "repair").health_state).to eq("healthy")
      expect(target.selected_transfer_id).not_to eq(previous_id)
      expect(copies.fetch(key(target))).to eq(bytes)
      expect(copies.fetch(old_location)).to eq("b" * bytes.bytesize)
      expect(target.transfers.find(target.selected_transfer_id)).to have_attributes(replaces_transfer_id: previous_id,
        replaced_health_state: "corrupted", replaced_observed_sha256: Digest::SHA256.digest("b" * bytes.bytesize))
      expect(EncryptedStorage::Integrity::Health.new(object.reload, policy, Time.current).state).to eq("healthy")
      expect(EncryptedStorageIncident.active.where(encrypted_object: object)).to be_empty
      expect(object.state).to eq("redundant_verified")
    end
  end

  {
    %w[corrupted corrupted] => "critical",
    %w[missing missing] => "critical",
    %w[missing corrupted] => "critical",
    %w[unavailable unavailable] => "unknown",
    %w[corrupted unavailable] => "critical"
  }.each do |states, health|
    it "classifies #{states.join(' / ')} without manufacturing a recovery source" do
      [ primary, secondary ].zip(states).each do |replica, state|
        case state
        when "missing" then copies.delete(key(replica))
        when "corrupted" then copies[key(replica)] = "z" * bytes.bytesize
        when "unavailable" then allow(adapters.fetch(replica.id)).to receive(:read).and_raise(Storage::Errors::TimeoutError)
        end
        expect(run(replica).health_state).to eq(state)
        expect(adapters.fetch(replica.id)).not_to receive(:put)
      end
      [ primary, secondary ].each { |replica| run(replica, "repair") }
      expect(EncryptedStorage::Integrity::Health.new(object, policy, Time.current).state).to eq(health)
      expect(EncryptedStorageIncident.active.find_by(category: "no_verified_source")&.severity).to eq("critical")
      expect(object.reload.envelope_sha256).to eq(Digest::SHA256.digest(bytes))
    end
  end

  it "refuses to transfer bytes when a previously healthy source diverges after its last check" do
    expect(run(primary).health_state).to eq("healthy")
    copies[key(primary)] = "z" * bytes.bytesize
    copies.delete(key(secondary))
    run(secondary)
    expect(adapters.fetch(secondary.id)).not_to receive(:put)

    run(secondary, "repair")
    expect(primary.reload.health_state).to eq("corrupted")
    expect(secondary.transfers.count).to eq(1)
    expect(EncryptedStorageIncident.active.find_by(category: "no_verified_source")&.severity).to eq("critical")
  end

  it "reconciles an uncertain write without a second PUT" do
    copies.delete(key(secondary))
    run(secondary)
    allow(adapters.fetch(secondary.id)).to receive(:put).once do |location, file, **|
      copies[location] = file.read
      raise Storage::Errors::OperationOutcomeUnknownError
    end
    run(secondary, "repair")
    expect(secondary.transfers.count).to eq(2)
    expect(EncryptedStorageIncident.active.find_by(category: "repair_failed").error_code).to eq("write_outcome_unknown")
    travel policy.transient + 1 do
      expect(run(secondary, "repair").health_state).to eq("healthy")
    end
    expect(secondary.transfers.count).to eq(2)
  end

  it "persists the recheck delay before an interrupted third repair" do
    copies.delete(key(secondary))
    run(secondary)
    secondary.update!(repair_attempts: 2)
    expect(adapters.fetch(primary.id)).to receive(:read).and_raise(RuntimeError, "interrupted worker")
    expect { run(secondary, "repair") }.to raise_error(RuntimeError, "interrupted worker")
    expect(secondary.reload.repair_attempts).to eq(3)
    expect(secondary.repair_due_at).to be > (policy.reassessment - 1).seconds.from_now

    travel EncryptedStorage::Integrity::Policy::LEASE + 1.second do
      expect(run(secondary, "repair").repair_attempts).to eq(3)
    end
  end

  it "rejects a late result after lease expiry and keeps observations fenced by the selected location" do
    location = key(secondary)
    allow(adapters.fetch(secondary.id)).to receive(:read).with(location) do |_, &reader|
      current = secondary.reload
      current.update!(work_until: 1.second.ago, work_token: SecureRandom.uuid)
      reader.call.call(bytes, bytes.bytesize)
      info(bytes, location)
    end
    expect(run(secondary)).to have_attributes(last_integrity_check_at: nil, health_state: "verification_pending")
  end

  it "leaves the health of a newly selected location intact when a check of the old location finishes" do
    previous = secondary.selected_transfer_id
    old_location = key(secondary)
    allow(adapters.fetch(secondary.id)).to receive(:read).with(old_location) do |_, &reader|
      current = secondary.reload
      current.update!(work_kind: "repair", conclusive_state: "corrupted")
      replacement = current.transfers.create!(replaces_transfer_id: previous)
      current.update!(selected_transfer_id: replacement.id, health_state: "healthy", conclusive_state: "healthy")
      reader.call.call("b" * bytes.bytesize, bytes.bytesize)
      info(bytes, old_location)
    end

    expect(run(secondary)).to have_attributes(health_state: "healthy", observed_sha256: nil)
    expect(secondary.selected_transfer_id).not_to eq(previous)
  end

  it "keeps the RF023 verification protected from a direct candidate swap" do
    candidate = primary.transfers.create!(replaces_transfer_id: primary.selected_transfer_id)
    expect do
      EncryptedObject.transaction(requires_new: true) do
        primary.update!(selected_transfer_id: candidate.id, verified_sha256: Digest::SHA256.digest(bytes))
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /invalid corrective selection/)
  end

  it "never checks or repairs a superseded envelope or resolves an incident without evidence" do
    EncryptedStorage::Integrity::Incidents.open("verification_overdue", severity: "warning",
      object_id: object.id, role: "secondary")
    object.update!(state: "superseded", invalidated_at: Time.current)
    expect(adapters.fetch(secondary.id)).not_to receive(:read)
    run(secondary)
    run(secondary, "repair")
    expect(secondary.next_integrity_check_at).to be_nil
    expect(EncryptedStorageIncident.active.where(encrypted_object: object, category: "verification_overdue")).to exist
  end
end
