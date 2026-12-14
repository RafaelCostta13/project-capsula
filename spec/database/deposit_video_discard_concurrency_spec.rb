require "rails_helper"
require "timeout"
require_relative "../support/deposit_video_data"

RSpec.describe "Descarte concorrente com substituição", type: :model do
  self.use_transactional_tests = false

  include DepositVideoData

  let(:user) { User.create!(name: "Titular sintético") }
  let(:deposit) { video_deposit(user) }
  let(:capsule) { deposit.capsule }
  let(:storage) { instance_double(Storage::Service) }
  let(:reached_delete) { Queue.new }
  let(:resume_delete) { Queue.new }

  after do
    @discard&.kill&.join
    ids = DepositVideo.where(deposit_id: deposit.id).select(:id)
    DepositVideoApproval.where(deposit_video_id: ids).delete_all
    DepositVideoProcessing.where(deposit_video_id: ids).delete_all
    DepositVideo.where(deposit_id: deposit.id).delete_all
    deposit.destroy!
    cover = capsule.cover
    capsule.reload.update!(state: "draft", cover: nil)
    cover.destroy!
    capsule.destroy!
    capsule.created_by_admin.reload.destroy!
    user.reload.destroy!
  end

  it "continua restrito ao original daquela versão quando a substituição confirma em paralelo" do
    now = Time.current
    video = store_video_fixture(deposit, status: "validated", validation_started_at: now, validated_at: now,
      duration_ms: 250, width: 32, height: 24, video_codec: "vp9", frame_rate: 24, container_format: "mp4",
      video_profile: DepositVideos::Profile::ID, compatibility_status: "transcoding_required")
    id = SecureRandom.uuid
    result_key = DepositVideoProcessing.output_key(deposit.id, id)
    result = DepositVideoProcessing.create!(id:, deposit_video: video, video_profile: video.video_profile,
      operation: "transcode", status: "processed", processing_job_id: SecureRandom.uuid,
      attempt_count: 1, requested_at: now, started_at: now, completed_at: now,
      output_storage_key: result_key, output_version_id: result_key.split("/").last, output_sha256: "a" * 64,
      output_content_type: "video/mp4", output_byte_size: 20, output_duration_ms: 250,
      output_width: 32, output_height: 24, output_video_codec: "h264", output_frame_rate: 24)
    info = instance_double(Storage::Results::ObjectInfo, size: 20, content_type: "video/mp4", etag: "tag")
    allow(Storage::Registry).to receive(:fetch).with(:temporary_videos).and_return(storage)
    allow(storage).to receive(:head_object).and_return(info)
    allow(storage).to receive(:put_object).and_return(info)
    allow(storage).to receive(:delete_processed_video).with(key: result_key)
    allow(storage).to receive(:object_exists?).with(key: video.storage_key).and_return(true, false)
    allow(storage).to receive(:delete_temporary_video).with(key: video.storage_key) do
      if Thread.current == @discard
        DepositVideo.with_connection { |connection| expect(connection.transaction_open?).to be(false) }
        reached_delete << true
        resume_delete.pop
      end
    end
    allow(DepositVideos::ValidationRequest).to receive(:after_upload)

    Timeout.timeout(10) do
      @discard = Thread.new do
        DepositVideos::Approval.new(Deposit.find(deposit.id)).approve(result.output_version_id, result.output_sha256)
      end
      reached_delete.pop
      expect(video.reload.original_storage_status).to eq("discard_pending")
      replacement, replaced = Tempfile.create("rf018-test-", binmode: true) do |file|
        file.write(DepositVideoData::MP4)
        file.rewind
        DepositVideos::Upload.new(deposit).call(file)
      end
      expect(replaced).to be(true)
      resume_delete << true
      expect(@discard.value.last).to be(true)
      expect(deposit.reload.video.id).to eq(replacement.id)
      expect(DepositVideoApproval.where(deposit_video_id: [ video.id, replacement.id ])).to be_empty
      expect(storage).not_to have_received(:delete_temporary_video).with(key: replacement.storage_key)
      expect(storage).to have_received(:delete_processed_video).with(key: result_key).once
    end
  end
end
