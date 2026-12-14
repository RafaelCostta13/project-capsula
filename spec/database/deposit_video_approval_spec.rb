require "rails_helper"
require_relative "../support/deposit_video_data"
require Rails.root.join("db/migrate/20261213100000_add_deposit_video_approvals")

RSpec.describe DepositVideoApproval do
  include DepositVideoData

  let(:deposit) { video_deposit(User.create!(name: "Titular sintético")) }
  let(:video) { store_video_fixture(deposit) }

  def approval_attributes(**overrides)
    { id: SecureRandom.uuid, deposit_video_id: video.id, content_version_id: video.id,
      source: "original", video_profile: DepositVideos::Profile::ID, content_sha256: "a" * 64,
      byte_size: 10, approved_at: Time.current }.merge(overrides)
  end

  def rejected(error, &operation)
    expect { described_class.transaction(requires_new: true, &operation) }.to raise_error(error)
  end

  it "restringe tamanho, digest, origem, unicidade e exclusão do vídeo" do
    video
    [ { content_sha256: "A" * 64 }, { byte_size: 40_000_001 }, { source: "unexpected" },
      { content_version_id: SecureRandom.uuid } ].each do |overrides|
      rejected(ActiveRecord::StatementInvalid) { described_class.create!(**approval_attributes(**overrides)) }
    end
    described_class.create!(**approval_attributes)
    rejected(ActiveRecord::RecordNotUnique) { described_class.create!(**approval_attributes) }
    rejected(ActiveRecord::InvalidForeignKey) { video.delete }
  end

  it "recusa rollback que descartaria uma aprovação vigente" do
    described_class.create!(**approval_attributes)
    expect { AddDepositVideoApprovals.new.down }.to raise_error(ActiveRecord::IrreversibleMigration)
    expect(described_class.exists?(deposit_video_id: video.id)).to be(true)
  end

  it "vincula o resultado à tentativa exata e impede associação a outro vídeo" do
    now = Time.current
    output_id = SecureRandom.uuid
    processing_id = SecureRandom.uuid
    processing = DepositVideoProcessing.create!(id: processing_id, deposit_video: video,
      video_profile: DepositVideos::Profile::ID, operation: "transcode", status: "processed",
      output_storage_key: "temporary/processed-videos/#{deposit.id}/#{processing_id}/#{output_id}",
      output_byte_size: 10, output_content_type: "video/mp4", output_duration_ms: 100, output_width: 16, output_height: 16,
      output_video_codec: "h264", output_frame_rate: 24, processing_job_id: SecureRandom.uuid, attempt_count: 1,
      requested_at: now, started_at: now, completed_at: now, output_version_id: output_id, output_sha256: "a" * 64)
    approval = approval_attributes(source: "processed", deposit_video_processing_id: processing.id, content_version_id: output_id)
    rejected(ActiveRecord::InvalidForeignKey) { described_class.create!(**approval.merge(content_version_id: SecureRandom.uuid)) }
    other = store_video_fixture(video_deposit(deposit.user))
    rejected(ActiveRecord::InvalidForeignKey) { described_class.create!(**approval.merge(deposit_video_id: other.id)) }
    described_class.create!(**approval)
    rejected(ActiveRecord::InvalidForeignKey) { processing.delete }
  end
end
