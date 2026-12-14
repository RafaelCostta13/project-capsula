require "rails_helper"
require "timeout"
require_relative "../support/deposit_video_data"

RSpec.describe "Persistência concorrente do processamento de vídeos", type: :model do
  self.use_transactional_tests = false

  include DepositVideoData

  let(:owner) { User.create!(name: "Titular sintético") }

  def make_video(user = owner)
    deposit = video_deposit(user)
    (@deposits ||= []) << deposit
    now = Time.current
    store_video_fixture(deposit, uploaded_at: now, expires_at: now + 24.hours,
      content_type: "video/quicktime", container_format: "mov", video_codec: "h264",
      width: 32, height: 24, frame_rate: 24, duration_ms: 1000,
      status: "validated", validation_started_at: now, validated_at: now, video_profile: DepositVideos::Profile::ID,
      compatibility_status: "remux_required")
  end

  def request(video, settings = {})
    configuration = DepositVideos::ProcessingConfiguration.new(settings)
    DepositVideos::ProcessingRequest.new(Deposit.find(video.deposit_id), configuration:).enqueue
  end

  def race(*videos, **settings)
    ready = Queue.new
    start = Queue.new
    @threads = videos.map do |video|
      Thread.new do
        ready << true
        start.pop
        request(video, settings)
      rescue DepositVideos::ProcessingRequest::Failure => error
        error
      end
    end
    Timeout.timeout(10) do
      videos.size.times { ready.pop }
      videos.size.times { start << true }
      @threads.map(&:value)
    end
  end

  after do
    @threads&.each { |thread| thread.kill.join }
    @deposits&.each do |deposit|
      video = deposit.reload.video
      if (processing = video.processing)
        SolidQueue::Job.where(active_job_id: processing.processing_job_id).delete_all
        processing.destroy!
      end
      video.destroy!
      capsule = deposit.capsule
      deposit.destroy!
      cover = capsule.cover
      capsule.update!(state: "draft", cover: nil)
      cover.destroy!
      capsule.destroy!
      capsule.created_by_admin.reload.destroy!
    end
    @deposits&.map(&:user)&.uniq&.each(&:destroy!)
  end

  it "cria uma única referência e um único job sob duas conexões concorrentes" do
    video = make_video
    results = race(video, video)
    expect(results.grep(DepositVideoProcessing).size).to eq(1)
    expect(results.grep(DepositVideos::ProcessingRequest::Failure).map(&:message)).to eq([ "processing_already_active" ])
    expect(SolidQueue::Job.where(active_job_id: video.reload.processing.processing_job_id).count).to eq(1)
  end

  it "aplica o limite global atomicamente entre depósitos independentes" do
    results = race(make_video, make_video, "VIDEO_PROCESSING_GLOBAL_LIMIT" => "1")
    expect(results.grep(DepositVideoProcessing).size).to eq(1)
    expect(results.grep(DepositVideos::ProcessingRequest::Failure)).to contain_exactly(
      have_attributes(message: "processing_queue_full", status: 503, retry_after: 60))
  end

  it "aplica limite do titular mesmo com vagas globais" do
    results = race(make_video, make_video, "VIDEO_PROCESSING_USER_LIMIT" => "1")
    expect(results.grep(DepositVideoProcessing).size).to eq(1)
    expect(results.grep(DepositVideos::ProcessingRequest::Failure)).to contain_exactly(
      have_attributes(message: "processing_user_limit", status: 429, retry_after: 60))
  end

  it "recupera uma tentativa abandonada após o prazo e usa novo identificador de execução" do
    video = make_video
    abandoned = request(video)
    old_job = abandoned.processing_job_id
    before_cutoff = 30.minutes.ago
    abandoned.update!(status: "processing", started_at: before_cutoff, requested_at: before_cutoff, attempt_count: 1)
    SolidQueue::Job.where(active_job_id: old_job).delete_all
    recovered = request(video)
    expect(recovered).to have_attributes(id: abandoned.id, status: "queued", attempt_count: 0)
    expect(recovered.processing_job_id).not_to eq(old_job)
  end

  it "protege as referências e exige os campos de resultado completo para sucesso" do
    video = make_video
    record = request(video)
    expect { video.destroy! }.to raise_error(ActiveRecord::InvalidForeignKey)
    expect { record.update!(id: SecureRandom.uuid) }.to raise_error(ActiveRecord::ReadonlyAttributeError)
    expect { record.update!(status: "processed", attempt_count: 1, started_at: Time.current, completed_at: Time.current) }
      .to raise_error(ActiveRecord::StatementInvalid, /video_processing_output/)
  end
end
