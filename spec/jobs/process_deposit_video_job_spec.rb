require "rails_helper"
require_relative "../support/deposit_video_data"

RSpec.describe ProcessDepositVideoJob do
  include DepositVideoData
  include ActiveSupport::Testing::TimeHelpers

  let(:fixture) { Rails.root.join("spec/fixtures/deposit_videos/valid.webm") }
  let(:deposit) { video_deposit(User.create!(name: "Titular sintético")) }
  let(:video) do
    now = Time.current
    store_video_fixture(deposit, uploaded_at: now, expires_at: now + 24.hours, status: "validated",
      byte_size: fixture.size, content_type: "video/webm", video_profile: DepositVideos::Profile::ID,
      compatibility_status: "transcoding_required", validation_started_at: now, validated_at: now,
      duration_ms: 250, width: 32, height: 24, video_codec: "vp9", frame_rate: 12, container_format: "webm")
  end
  let(:source) { instance_double(Storage::Service) }
  let(:storage) { instance_double(Storage::Service) }
  let(:request) { DepositVideos::ProcessingRequest.new(video.deposit) }
  let(:record) { request.enqueue }
  let(:job) { SolidQueue::Job.find_by!(active_job_id: record.processing_job_id) }

  before do
    allow(Storage::Registry).to receive(:fetch).with(:video_validation).and_return(source)
    allow(Storage::Registry).to receive(:fetch).with(:video_processing).and_return(storage)
  end

  def download
    allow(source).to receive(:get_object) do |key:, max_bytes:, directory:, &consume|
      expect(key).to eq(video.storage_key)
      expect(max_bytes).to eq(fixture.size)
      expect(File.stat(directory).mode & 0o777).to eq(0o700)
      @directory = directory
      Tempfile.create("fixture", directory, binmode: true) do |file|
        IO.copy_stream(fixture, file)
        file.rewind
        consume.call(file, instance_double(Storage::Results::ObjectInfo, size: file.size))
      end
    end
  end

  def confirm_result
    allow(storage).to receive(:put_object) do |key:, body:, content_type:, expected_size:|
      expect(key).to start_with("temporary/processed-videos/#{deposit.id}/#{record.id}/")
      expect(body.size).to eq(expected_size)
      expect(body.read(8).byteslice(4, 4)).to eq("ftyp")
      @candidate = key
      @result = instance_double(Storage::Results::ObjectInfo, size: expected_size, content_type:, etag: '"result"')
    end
    allow(storage).to receive(:head_object) { @result }
  end

  it "valida o resultado gerado pelo FFmpeg, confirma a gravação e preserva o original" do
    download
    confirm_result
    expiry = video.expires_at
    ActiveJob::Base.execute(job.arguments)
    expect(record.reload).to have_attributes(status: "processed", attempt_count: 1,
      output_storage_key: @candidate, output_duration_ms: 250, output_width: 32, output_height: 24,
      output_video_codec: "h264", output_audio_codec: nil, output_frame_rate: 12)
    expect(video.reload).to have_attributes(expires_at: expiry, status: "validated")
    expect(File).not_to exist(@directory)
    expect(deposit.reload.status).to eq("draft")
  end

  it "agenda uma tentativa adicional após falha transitória e encerra o ciclo se a falha se repetir" do
    initial = job
    allow(source).to receive(:get_object).and_raise(Storage::Errors::TimeoutError)
    freeze_time(with_usec: true) do
      ActiveJob::Base.execute(initial.arguments)
      retry_job = SolidQueue::Job.where(active_job_id: record.processing_job_id).where.not(id: initial.id).sole
      expect(retry_job.scheduled_at).to be_within(0.000001).of(60.seconds.from_now)
      expect(record.reload).to have_attributes(status: "queued", attempt_count: 1)
      travel 60.seconds
      ActiveJob::Base.execute(retry_job.arguments)
    end
    expect(record.reload).to have_attributes(status: "processing_failed", attempt_count: 2,
      processing_error_code: "source_storage_unavailable")
    expect(SolidQueue::Job.where(active_job_id: record.processing_job_id).count).to eq(2)
  end

  it "recusa a tentativa acima do orçamento temporário antes de ler o original" do
    configuration = DepositVideos::ProcessingConfiguration.new("VIDEO_PROCESSING_TEMPORARY_BYTES" => "1")
    expect(source).not_to receive(:get_object)
    processing = described_class.new(record.id)
    processing.job_id = record.processing_job_id
    DepositVideos::Processing.new(record.id, processing, configuration:).call
    expect(record.reload).to have_attributes(status: "processing_failed", processing_error_code: "temporary_storage_limit")
  end

  it "preserva o original e omite a referência de um PUT indeterminado" do
    download
    allow(storage).to receive(:put_object).and_raise(Storage::Errors::OperationOutcomeUnknownError)
    expect(storage).not_to receive(:delete_processed_video)
    ActiveJob::Base.execute(job.arguments)
    expect(record.reload).to have_attributes(status: "processing_failed", output_storage_key: nil,
      processing_error_code: "output_storage_unavailable")
    expect(video.reload.status).to eq("validated")
  end

  it "não repete falha definitiva se o original estiver ausente" do
    allow(source).to receive(:get_object).and_raise(Storage::Errors::ObjectNotFoundError)
    ActiveJob::Base.execute(job.arguments)
    expect(record.reload).to have_attributes(status: "processing_failed", attempt_count: 1,
      processing_error_code: "source_object_missing")
    expect(SolidQueue::Job.where(active_job_id: record.processing_job_id).count).to eq(1)
  end

  it "ignora o trabalho cancelado antes da aquisição" do
    initial = job
    request.cancel
    expect(source).not_to receive(:get_object)
    ActiveJob::Base.execute(initial.arguments)
    expect(record.reload).to have_attributes(status: "cancelled", attempt_count: 0)
  end

  it "compensa somente o candidato quando o titular cancela antes da publicação" do
    download
    confirm_result
    allow(storage).to receive(:head_object) do
      request.cancel
      @result
    end
    expect(storage).to receive(:delete_processed_video) { |key:| expect(key).to eq(@candidate) }
    ActiveJob::Base.execute(job.arguments)
    expect(record.reload).to have_attributes(status: "cancelled", output_storage_key: nil)
    expect(File).not_to exist(@directory)
  end

  it "descarta resultado se o prazo expirar antes da publicação" do
    download
    confirm_result
    allow(storage).to receive(:head_object) do
      travel_to(video.expires_at, with_usec: true)
      @result
    end
    expect(storage).to receive(:delete_processed_video) { |key:| expect(key).to eq(@candidate) }
    ActiveJob::Base.execute(job.arguments)
    expect(record.reload).to have_attributes(status: "cancelled", output_storage_key: nil)
  end

  it "descarta resultado quando a versão é substituída durante a confirmação" do
    download
    confirm_result
    stale_id = record.id
    allow(storage).to receive(:head_object) do
      DepositVideo.transaction do
        record.destroy!
        video.destroy!
        @replacement = store_video_fixture(deposit)
      end
      @result
    end
    expect(storage).to receive(:delete_processed_video) { |key:| expect(key).to eq(@candidate) }
    ActiveJob::Base.execute(job.arguments)
    expect(DepositVideoProcessing.find_by(id: stale_id)).to be_nil
    expect(@replacement.reload.processing).to be_nil
  end
end
