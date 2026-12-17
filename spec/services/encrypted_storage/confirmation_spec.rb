require "rails_helper"
require_relative "../../support/authentication_data"
require_relative "../../support/encrypted_storage_data"

RSpec.describe EncryptedStorage::Confirmation do
  include ActiveSupport::Testing::TimeHelpers
  include AuthenticationData
  include EncryptedStorageData

  let(:deposit) { rf023_deposit }
  let(:video) do
    now = Time.current.change(usec: 0)
    id = SecureRandom.uuid
    DepositVideo.create!(id:, deposit:, storage_key: DepositVideo.storage_key_for(deposit.id, id),
      byte_size: 3, content_type: "video/mp4", uploaded_at: now, expires_at: now + 24.hours,
      status: "validated", validated_at: now, validation_started_at: now, video_codec: "h264", container_format: "mp4",
      compatibility_status: "compatible", video_profile: DepositVideos::Profile::ID, content_sha256: "a" * 64,
      duration_ms: 1_000, width: 320, height: 240, frame_rate: 24)
  end
  let(:content) { DepositVideos::FinalContent.select(video, nil) }
  let(:approval) { DepositVideoApproval.create!(**content.identity, id: SecureRandom.uuid, approved_at: Time.current) }

  def build_attempt(**attributes)
    object = rf023_object(deposit, purpose: "video", object_uuid: video.id,
      approval_id: approval.id, approved_content: content.identity.merge(storage_key: content.key), **attributes)
    object.update!(state: "replicating")
    object.replicas.each { |replica| rf023_verify(replica, object) }
    object
  end

  def confirm(object)
    object.with_lock { described_class.new(object).call }
    object.reload
  end

  it "selects only one attempt for the current approval and keeps the original" do
    first = build_attempt
    expect(confirm(first).state).to eq("redundant_verified")
    expect(confirm(build_attempt).state).to eq("superseded")
    expect(video.reload.original_storage_status).to eq("available")
    expect(deposit.reload.status).to eq("draft")
  end

  it "supersedes an attempt after revocation and a new approval of identical bytes" do
    attempt = build_attempt
    DepositVideos::Approval.new(deposit).revoke
    expect(confirm(attempt).state).to eq("superseded")

    old_binding = build_attempt
    DepositVideoApproval.create!(**content.identity, id: SecureRandom.uuid, approved_at: Time.current)
    expect(confirm(old_binding).state).to eq("superseded")
  end

  it "supersedes a replaced revision even if both copies match" do
    attempt = build_attempt
    DepositVideos::Approval.new(deposit).revoke
    video.delete
    expect(confirm(attempt).state).to eq("superseded")
  end

  it "rejects a divergent historical binding or an expired review" do
    attempt = build_attempt(approved_content: content.identity.merge(storage_key: "divergent"))
    expect(confirm(attempt).state).to eq("superseded")

    attempt = build_attempt
    travel_to(video.expires_at + 1.second) { expect(confirm(attempt).state).to eq("superseded") }
  end
end
