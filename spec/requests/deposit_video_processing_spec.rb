require "rails_helper"
require_relative "../support/authentication_data"
require_relative "../support/deposit_video_data"

RSpec.describe "Processamento de vídeos temporários", type: :request do
  include AuthenticationData
  include DepositVideoData

  let(:owner) { eligible_user }
  let(:deposit) { video_deposit(owner) }
  let(:base) { "/api/v1/deposits/#{deposit.id}/video" }
  let(:path) { "#{base}/processing" }
  let(:origin) { { "Origin" => AuthenticationData::ORIGIN } }

  before do
    host! "localhost"
    configuration = Authentication::Configuration.new(env: authentication_environment)
    allow(Authentication::Configuration).to receive(:new).and_return(configuration)
  end

  def sign_in
    post "/api/v1/auth/login", params: { email: owner.user_emails.first.email, password: AuthenticationData::PASSWORD },
      as: :json, headers: origin.merge("X-Capsule-Client" => "web")
    expect(response).to have_http_status(:ok)
    origin.merge("X-CSRF-Token" => cookies["capsule_csrf_dev"])
  end

  def validated_video(deposit, compatibility: "remux_required", **attributes)
    now = Time.current
    store_video_fixture(deposit, status: "validated", video_profile: DepositVideos::Profile::ID,
      compatibility_status: compatibility, duration_ms: 250, width: 32, height: 24, video_codec: "h264",
      frame_rate: 24, container_format: "mp4", validation_started_at: now, validated_at: now, **attributes)
  end

  it "exige sessão, origem, CSRF, titularidade e corpo sem parâmetros" do
    post path, headers: origin
    expect(response).to have_http_status(:unauthorized)

    headers = sign_in
    post path, headers: headers.except("X-CSRF-Token")
    expect(response).to have_http_status(:forbidden)
    post path, headers: headers.merge("Origin" => "http://localhost:5174")
    expect(response).to have_http_status(:forbidden)
    post path, headers:, params: { codec: "vp9" }, as: :json
    expect(response).to have_http_status(:bad_request)

    other = video_deposit(eligible_user)
    validated_video(other)
    post "/api/v1/deposits/#{other.id}/video/processing", headers: headers
    expect(response).to have_http_status(:not_found)
    expect(DepositVideoProcessing.count).to eq(0)
  end

  it "preserva original compatível e oferece pronta visualização por metadados" do
    validated_video(deposit, compatibility: "compatible", content_sha256: "a" * 64)
    headers = sign_in
    get base, headers: origin
    expect(response.parsed_body.fetch("video")).to include("ready_for_preview" => true, "processing" => nil)
        post path, headers: headers
    expect(response).to have_http_status(:conflict)
    expect(response.parsed_body.dig("error", "code")).to eq("video_already_compatible")
    expect(SolidQueue::Job.where(queue_name: "video_processing")).to be_empty
  end

  it "cria um ciclo com somente o UUID no job e permite consultar e cancelar" do
    video = validated_video(deposit)
    headers = sign_in
        post path, params: {}, as: :json, headers: headers
    expect(response).to have_http_status(:accepted)
    expect(response.headers["Cache-Control"]).to eq("no-store")
    result = response.parsed_body.fetch("processing")
    record = video.reload.processing
    expect(result).to include("id" => record.id, "operation" => "remux", "status" => "queued", "byte_size" => nil)
    expect(result.keys).not_to include("output_storage_key", "processing_job_id")
    job = SolidQueue::Job.find_by!(active_job_id: record.processing_job_id)
    expect(job.arguments.fetch("arguments")).to eq([ record.id ])

        post path, headers: headers
    expect(response).to have_http_status(:conflict)
    get path, headers: origin
    expect(response.parsed_body.fetch("processing")).to eq(result)
        post "#{path}/cancel", headers: headers
    expect(response).to have_http_status(:ok)
    expect(record.reload.status).to eq("cancelled")
        post path, headers: headers
    expect(response).to have_http_status(:too_many_requests)
    expect(response.headers["Retry-After"]).to eq("60")
  end

  it "reverte a referência quando a fila recusa o enfileiramento" do
    validated_video(deposit)
    headers = sign_in
    job = instance_double(ProcessDepositVideoJob, job_id: SecureRandom.uuid, enqueue: false)
    allow(ProcessDepositVideoJob).to receive(:new).and_return(job)
    post path, headers: headers
    expect(response).to have_http_status(:service_unavailable)
    expect(response.parsed_body.dig("error", "code")).to eq("processing_enqueue_failed")
    expect(DepositVideoProcessing.count).to eq(0)
  end

  it "recusa originais sem validação, incompatíveis ou perto da expiração" do
    headers = sign_in
    video = store_video_fixture(deposit, status: "rejected", validation_error_code: "invalid_media", validation_started_at: Time.current)
        post path, headers: headers
    expect(response.parsed_body.dig("error", "code")).to eq("video_not_validated")
    video.destroy!
    video = validated_video(deposit, compatibility: "unsupported", compatibility_error_code: "unsupported_input_codec")
        post path, headers: headers
    expect(response).to have_http_status(:unprocessable_content)
    video.destroy!
    expires_at = 599.seconds.from_now
    validated_video(deposit, expires_at:, uploaded_at: expires_at - 24.hours)
        post path, headers: headers
    expect(response.parsed_body.dig("error", "code")).to eq("processing_expiration_too_close")
    expect(DepositVideoProcessing.count).to eq(0)
  end
end
