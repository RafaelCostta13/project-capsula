require "rails_helper"

RSpec.describe CapsuleCryptography::ApprovedVideo do
  let(:deposit_id) { SecureRandom.uuid }
  let(:video_id) { SecureRandom.uuid }
  let(:object_id) { SecureRandom.uuid }
  let(:processing_id) { SecureRandom.uuid }
  let(:approval_id) { SecureRandom.uuid }
  let(:approval) { instance_double(DepositVideoApproval, id: approval_id) }
  let(:processing) { instance_double(DepositVideoProcessing, id: processing_id) }
  let(:video) { instance_double(DepositVideo, id: video_id, processing:, approval:) }
  let(:key) { "temporary/processed-videos/#{deposit_id}/#{processing_id}/#{object_id}" }
  let(:identity) { { content_version_id: object_id, source: "processed", content_sha256: "a" * 64 } }
  let(:content) { instance_double(DepositVideos::FinalContent, key:, identity:, size: 64) }
  let(:authorization) { -> { true } }

  before do
    allow(DepositVideo).to receive(:find_by).with(deposit_id:).and_return(video)
    allow(DepositVideos::FinalContent).to receive(:select).with(video, processing).and_return(content)
    allow(content).to receive(:approved?).with(approval).and_return(true)
  end

  def select_video = described_class.new(deposit_id:, object_id:, authorization:)

  it "accepts the approved processing revision and binds its storage key to the processing record" do
    selected = select_video
    expect(selected.size).to eq(64)
    expect(selected.sha256).to eq("a" * 64)
    expect { selected.verify_current! }.not_to raise_error
    allow(content).to receive(:key).and_return("temporary/processed-videos/#{deposit_id}/#{video_id}/#{object_id}")
    expect { selected.verify_current! }.to raise_error(CapsuleCryptography::EnvelopeV1::Failure, "video_revision_not_approved")
  end

  it "rejects an unapproved revision and detects an approval replaced with the same bytes" do
    selected = select_video
    allow(content).to receive(:approved?).with(approval).and_return(false)
    expect { select_video }.to raise_error(CapsuleCryptography::EnvelopeV1::Failure, "video_revision_not_approved")
    allow(content).to receive(:approved?).with(approval).and_return(true)
    allow(approval).to receive(:id).and_return(SecureRandom.uuid)
    expect { selected.verify_current! }.to raise_error(CapsuleCryptography::EnvelopeV1::Failure, "video_revision_changed")
  end
end
