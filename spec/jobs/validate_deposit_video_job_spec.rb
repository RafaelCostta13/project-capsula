require "rails_helper"
require_relative "../support/deposit_video_data"

RSpec.describe ValidateDepositVideoJob do
  include DepositVideoData
  include ActiveSupport::Testing::TimeHelpers

  let(:deposit) { video_deposit(User.create!(name: "Titular sintético")) }
  let(:video) { store_video_fixture(deposit) }
  let(:storage) { instance_double(Storage::Service) }

  before do
    allow(Storage::Registry).to receive(:fetch).with(:video_validation).and_return(storage)
  end

  def queue_job
    DepositVideos::ValidationRequest.after_upload(video.id)
    SolidQueue::Job.find_by!(active_job_id: video.reload.validation_job_id)
  end

  def download(file_name = "valid.mp4")
    allow(storage).to receive(:get_object) do |key:, max_bytes:, directory:, digest:, &consume|
      expect(key).to eq(video.storage_key)
      expect(max_bytes).to eq(video.byte_size)
      expect(File.stat(directory).mode & 0o777).to eq(0o700)
      File.open(Rails.root.join("spec/fixtures/deposit_videos", file_name), "rb") do |source|
        Tempfile.create("fixture", directory, binmode: true) do |file|
          IO.copy_stream(source, file)
          file.rewind
          digest.update(file.read)
          file.rewind
          @directory = directory
          yield if block_given?
          consume.call(file, instance_double(Storage::Results::ObjectInfo, size: file.size))
        end
      end
    end
  end

  def media_size(name)
    Rails.root.join("spec/fixtures/deposit_videos", name).size
  end

  context "com arquivo válido" do
    let(:video) { store_video_fixture(deposit, byte_size: media_size("valid.mp4")) }

    it "valida e ignora outra execução do mesmo job enquanto a primeira possui a tentativa" do
      job = queue_job
      download do
        expect(video.reload.status).to eq("validating")
        ActiveJob::Base.execute(job.arguments)
      end
      expiry = video.expires_at
      ActiveJob::Base.execute(job.arguments)
      expect(storage).to have_received(:get_object).once
      expect(video.reload).to have_attributes(status: "validated", width: 32, height: 24, video_codec: "h264",
        audio_codec: "aac", container_format: "mp4", expires_at: expiry, validation_job_id: nil)
      expect(video.content_sha256).to eq(Digest::SHA256.file(Rails.root.join("spec/fixtures/deposit_videos/valid.mp4")).hexdigest)
      expect(video.validated_at).to be >= video.validation_started_at
      expect(File).not_to exist(@directory)
      expect(deposit.reload.status).to eq("draft")
    end

    it "classifica um resultado legado conservando a validação original" do
      now = Time.current
      video.update!(status: "validated", validation_started_at: now, validated_at: now, duration_ms: 250,
        width: 32, height: 24, frame_rate: 29.970030, video_codec: "h264", audio_codec: "aac", container_format: "mp4")
      timestamp = video.reload.validated_at
      DepositVideos::ValidationRequest.manual(deposit)
      queued = SolidQueue::Job.find_by!(active_job_id: video.reload.validation_job_id)
      download
      ActiveJob::Base.execute(queued.arguments)
      expect(video.reload).to have_attributes(status: "validated", video_profile: DepositVideos::Profile::ID,
        compatibility_status: "compatible", validated_at: timestamp, validation_job_id: nil)
    end

    it "preenche o SHA-256 de um original já classificado e mantém o prazo e a data de validação" do
      now = Time.current
      video.update!(status: "validated", validation_started_at: now, validated_at: now, duration_ms: 250,
        width: 32, height: 24, frame_rate: 29.970030, video_codec: "h264", audio_codec: "aac", container_format: "mp4",
        video_profile: DepositVideos::Profile::ID, compatibility_status: "compatible")
      timestamp, deadline = [ video.reload.validated_at, video.expires_at ]
      DepositVideos::ValidationRequest.manual(deposit)
      queued = SolidQueue::Job.find_by!(active_job_id: video.reload.validation_job_id)
      download
      ActiveJob::Base.execute(queued.arguments)

      expect(storage).to have_received(:get_object).once
      expect(video.reload).to have_attributes(content_sha256: Digest::SHA256.file(Rails.root.join("spec/fixtures/deposit_videos/valid.mp4")).hexdigest,
        validated_at: timestamp, expires_at: deadline, compatibility_status: "compatible", validation_job_id: nil)
    end

    it "descarta resultado se o UUID tiver sido substituído durante a análise" do
      job = queue_job
      download do
        video.destroy!
        @replacement = store_video_fixture(deposit)
      end

      ActiveJob::Base.execute(job.arguments)
      expect(@replacement.reload).to have_attributes(status: "uploaded", validated_at: nil)
      expect(File).not_to exist(@directory)
    end

    it "descarta resultado se o prazo terminar durante a análise" do
      job = queue_job
      deadline = video.expires_at
      download { travel_to(deadline, with_usec: true) }
      ActiveJob::Base.execute(job.arguments)
      expect(video.reload).to have_attributes(validated_at: nil, expires_at: deadline)
      expect(File).not_to exist(@directory)
    end
  end

  it "agenda somente uma retentativa transitória após 60 segundos" do
    job = queue_job
    allow(storage).to receive(:get_object).and_raise(Storage::Errors::TimeoutError)

    freeze_time do
      ActiveJob::Base.execute(job.arguments)
      retry_job = SolidQueue::Job.where(active_job_id: job.active_job_id).where.not(id: job.id).sole
      expect(retry_job.scheduled_at).to eq(60.seconds.from_now)
      expect(video.reload).to have_attributes(status: "validation_failed", validation_error_code: "storage_unavailable")
      travel 60.seconds
      ActiveJob::Base.execute(retry_job.arguments)
      expect(storage).to have_received(:get_object).twice
      expect(SolidQueue::Job.where(active_job_id: job.active_job_id).count).to eq(2)
      expect(video.reload.validation_job_id).to be_nil
    end
  end

  it "encerra o ciclo na ausência do objeto" do
    job = queue_job
    allow(storage).to receive(:get_object).and_raise(Storage::Errors::ObjectNotFoundError)
    ActiveJob::Base.execute(job.arguments)
    expect(video.reload).to have_attributes(status: "validation_failed", validation_error_code: "storage_object_missing",
      validation_job_id: nil)
    expect(SolidQueue::Job.where(active_job_id: job.active_job_id).count).to eq(1)
  end

  it "rejeita arquivo truncado sem retry e remove o diretório de trabalho" do
    job = queue_job
    allow(storage).to receive(:get_object) do |**options, &consume|
      @directory = options.fetch(:directory)
      Tempfile.create("truncated", @directory, binmode: true) do |file|
        file.write(DepositVideoData::MP4)
        file.rewind
        consume.call(file, instance_double(Storage::Results::ObjectInfo, size: file.size))
      end
    end
    ActiveJob::Base.execute(job.arguments)
    expect(video.reload).to have_attributes(status: "rejected", validation_error_code: "invalid_media")
    expect(SolidQueue::Job.where(active_job_id: job.active_job_id).count).to eq(1)
    expect(File).not_to exist(@directory)
  end

  it "só recupera execução antiga que a fila já encerrou" do
    job = queue_job
    video.update!(status: "validating", validation_started_at: 4.minutes.ago)
    expect { DepositVideos::ValidationRequest.manual(deposit) }.to raise_error(DepositVideos::ValidationRequest::Conflict)
    SolidQueue::FailedExecution.create!(job:, error: { "exception_class" => "SolidQueue::Processes::ProcessPrunedError" })
    DepositVideos::ValidationRequest.manual(deposit)
    expect(video.reload).to have_attributes(status: "validation_failed", validation_error_code: "validation_interrupted")
    expect(video.validation_job_id).not_to eq(job.active_job_id)
  end
end
