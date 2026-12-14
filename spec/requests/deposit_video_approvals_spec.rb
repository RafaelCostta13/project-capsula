require "rails_helper"
require_relative "../support/authentication_data"
require_relative "../support/deposit_video_data"

RSpec.describe "Pré-visualização e aprovação de vídeos", type: :request do
  include AuthenticationData
  include DepositVideoData

  let(:owner) { eligible_user }
  let(:deposit) { video_deposit(owner) }
  let(:base) { "/api/v1/deposits/#{deposit.id}/video" }
  let(:origin) { { "Origin" => AuthenticationData::ORIGIN } }
  let(:storage) { instance_double(Storage::Service) }
  let(:bytes) { DepositVideoData::MP4 }
  let(:digest) { Digest::SHA256.hexdigest(bytes) }
  let(:video) { validated_video(content_sha256: digest) }

  before do
    host! "localhost"
    configuration = Authentication::Configuration.new(env: authentication_environment)
    allow(Authentication::Configuration).to receive(:new).and_return(configuration)
    allow(Storage::Registry).to receive(:fetch).with(:temporary_videos).and_return(storage)
    allow(storage).to receive(:head_object).and_return(instance_double(Storage::Results::ObjectInfo, size: bytes.bytesize, content_type: "video/mp4"))
    allow(storage).to receive(:stream_object) do |key:, size:, interval:, chunk_bytes:, &consume|
      expect(key).to eq(video.storage_key)
      expect(size).to eq(bytes.bytesize)
      expect(chunk_bytes).to eq(64.kilobytes)
      consume.call(interval ? bytes[interval] : bytes)
    end
  end

  def sign_in
    post "/api/v1/auth/login", params: { email: owner.user_emails.first.email, password: AuthenticationData::PASSWORD },
      as: :json, headers: origin.merge("X-Capsule-Client" => "web")
    expect(response).to have_http_status(:ok)
    origin.merge("X-CSRF-Token" => cookies["capsule_csrf_dev"])
  end

  def validated_video(**attributes)
    now = Time.current
    defaults = { status: "validated", video_profile: DepositVideos::Profile::ID, compatibility_status: "compatible",
      duration_ms: 250, width: 32, height: 24, video_codec: "h264", frame_rate: 24, container_format: "mp4",
      validation_started_at: now, validated_at: now }
    store_video_fixture(deposit, **defaults.merge(attributes))
  end

  def approve(headers, **attributes)
    identity = { content_version_id: video.id, content_sha256: digest }
    post "#{base}/approval", headers:, params: identity.merge(attributes), as: :json
  end

  it "responde HEAD sem download e apresenta a identidade somente ao titular" do
    video
    get "#{base}/preview"
    expect(response).to have_http_status(:unauthorized)
    sign_in
    head "#{base}/preview", headers: { "Range" => "bytes=1-2" }
    expect(response).to have_http_status(:ok)
    expect(response.body).to be_empty
    expect(response.headers.to_h).to include("content-length" => bytes.bytesize.to_s, "content-type" => "video/mp4", "etag" => %("#{digest}"),
      "cache-control" => "private, no-store", "content-disposition" => "inline", "x-content-type-options" => "nosniff")
    expect(storage).not_to have_received(:stream_object)

    get base, headers: origin
    expect(response.parsed_body.fetch("video")).to include("approval_status" => "pending", "approval" => nil,
      "preview" => a_hash_including("content_version_id" => video.id, "source" => "original", "content_sha256" => digest))
    other = video_deposit(eligible_user)
    get "/api/v1/deposits/#{other.id}/video/preview", headers: origin
    expect(response).to have_http_status(:not_found)
    get "#{base}/preview", headers: { "Origin" => "http://other.invalid" }
    expect(response).to have_http_status(:forbidden)
  end

  it "entrega intervalos exatos e aplica If-Range somente à identidade forte vigente" do
    video
    sign_in
    { "bytes=0-3" => 0..3, "bytes=3-" => 3..19, "bytes=-3" => 17..19,
      "bytes=18-100" => 18..19, "bytes=-100" => 0..19 }.each do |header, interval|
      get "#{base}/preview", headers: origin.merge("Range" => header, "If-Range" => %("#{digest}"))
      expect(response).to have_http_status(:partial_content)
      expect(response.headers["Content-Range"]).to eq("bytes #{interval.begin}-#{interval.end}/20")
      expect(response.headers["Content-Length"]).to eq(interval.size.to_s)
      expect(response.body.b).to eq(bytes[interval])
    end
    get "#{base}/preview", headers: origin.merge("Range" => "bytes=20-")
    expect(response).to have_http_status(416)
    expect(response.headers["Content-Range"]).to eq("bytes */20")

    [ "bytes=0-1,4-5", "bytes=2-1", "seconds=0-2", "bytes=a-b" ].each do |header|
      get "#{base}/preview", headers: origin.merge("Range" => header)
      expect(response).to have_http_status(:ok)
      expect(response.body.b).to eq(bytes)
    end
    get "#{base}/preview", headers: origin.merge("Range" => "bytes=1-2", "If-Range" => %(W/"#{digest}"))
    expect(response).to have_http_status(:ok)
    expect(response.body.b).to eq(bytes)
  end

  it "confirma, mantém idempotência, revoga e reaprova sem renovar a retenção" do
    deadline = video.expires_at
    headers = sign_in
    approve(headers.except("X-CSRF-Token"))
    expect(response).to have_http_status(:forbidden)
    approve(headers, content_sha256: "a" * 64)
    expect(response).to have_http_status(:conflict)
    expect(response.parsed_body.dig("error", "code")).to eq("video_version_changed")
    approve(headers, content_version_id: SecureRandom.uuid)
    expect(response).to have_http_status(:conflict)
    expect(DepositVideoApproval.count).to eq(0)

    approve(headers)
    expect(response).to have_http_status(:created)
    first = response.parsed_body
    expect(first).to include("deposit_video_id" => video.id, "content_sha256" => digest, "approval_status" => "approved")
    approve(headers)
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to eq(first)
    get "#{base}/approval", headers: origin
    expect(response.parsed_body).to eq(first)
    2.times do
      delete "#{base}/approval", headers: headers
      expect(response).to have_http_status(:no_content)
    end
    get "#{base}/approval", headers: origin
    expect(response).to have_http_status(:not_found)
    approve(headers)
    expect(response).to have_http_status(:created)
    expect(response.parsed_body.fetch("id")).not_to eq(first.fetch("id"))
    expect(video.reload.expires_at).to eq(deadline)
    expect(storage).not_to have_received(:stream_object)
  end

  it "distingue expiração, legado sem identidade e ausência de objeto no storage" do
    headers = sign_in
    legacy = validated_video
    get base, headers: origin
    expect(response.parsed_body.fetch("video")).to include("ready_for_preview" => false, "preview" => nil)
    get "#{base}/preview", headers: origin
    expect(response).to have_http_status(:conflict)
    legacy.update!(content_sha256: digest)
    allow(storage).to receive(:head_object).and_raise(Storage::Errors::ObjectNotFoundError)
    get "#{base}/preview", headers: origin
    expect(response).to have_http_status(:service_unavailable)
    expect(response.parsed_body.dig("error", "code")).to eq("video_storage_object_missing")
    expired_upload = 25.hours.ago
    legacy.delete
    validated_video(uploaded_at: expired_upload, expires_at: expired_upload + 24.hours, validation_started_at: expired_upload,
      validated_at: expired_upload + 1.minute, content_sha256: digest)
    get "#{base}/preview", headers: origin
    expect(response).to have_http_status(:not_found)
  end

  it "aplica o mesmo limite de tamanho na seleção e na aprovação" do
    video
    headers = sign_in
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with("VIDEO_PREVIEW_MAX_BYTES", "40000000").and_return("19")

    get base, headers: origin
    expect(response.parsed_body.fetch("video")).to include("ready_for_preview" => false, "preview" => nil)
    get "#{base}/preview", headers: origin
    expect(response).to have_http_status(:conflict)
    approve(headers)
    expect(response).to have_http_status(:conflict)
    expect(response.parsed_body.dig("error", "code")).to eq("video_not_approvable")
    expect(storage).not_to have_received(:head_object)
  end

  it "preserva a aprovação anterior quando o novo upload falha" do
    deadline = video.expires_at
    headers = sign_in
    approve(headers)
    expect(response).to have_http_status(:created)
    approval = response.parsed_body
    allow(storage).to receive(:put_object).and_raise(Storage::Errors::OperationOutcomeUnknownError)
    allow(storage).to receive(:delete_temporary_video)
    body, media_type = multipart_video
    put base, params: body, headers: headers.merge("Content-Type" => media_type)
    expect(response).to have_http_status(:service_unavailable)
    get "#{base}/approval", headers: origin
    expect(response.parsed_body).to eq(approval)
    expect(video.reload.expires_at).to eq(deadline)
    expect(storage).not_to have_received(:delete_temporary_video).with(key: video.storage_key)
  end

  it "reavalia a versão após o HEAD e preserva a versão substituta sem aprovação" do
    old = video
    headers = sign_in
    allow(storage).to receive(:head_object).with(key: old.storage_key) do
      old.delete
      validated_video(content_sha256: digest)
      instance_double(Storage::Results::ObjectInfo, size: bytes.bytesize, content_type: "video/mp4")
    end

    approve(headers)
    expect(response).to have_http_status(:conflict)
    expect(response.parsed_body.dig("error", "code")).to eq("video_version_changed")
    expect(DepositVideoApproval.count).to eq(0)
    expect(deposit.reload.video.id).not_to eq(old.id)
  end

  it "retorna versão alterada se a substituição remover o objeto antes da confirmação S3" do
    old = video
    headers = sign_in
    allow(storage).to receive(:head_object).with(key: old.storage_key) do
      old.delete
      validated_video(content_sha256: digest)
      raise Storage::Errors::ObjectNotFoundError
    end

    approve(headers)
    expect(response).to have_http_status(:conflict)
    expect(response.parsed_body.dig("error", "code")).to eq("video_version_changed")
  end

  it "reavalia a suspensão após o HEAD e continua permitindo preview" do
    video
    headers = sign_in
    info = instance_double(Storage::Results::ObjectInfo, size: bytes.bytesize, content_type: "video/mp4")
    allow(storage).to receive(:head_object).with(key: video.storage_key) do
      deposit.capsule.update!(state: "suspended")
      info
    end
    approve(headers)
    expect(response).to have_http_status(:conflict)
    expect(DepositVideoApproval.count).to eq(0)
    get "#{base}/preview", headers: origin
    expect(response).to have_http_status(:ok)
  end

  it "nega a aprovação se o prazo encerrar entre a verificação S3 e a escrita" do
    video
    headers = sign_in
    allow(storage).to receive(:head_object).with(key: video.storage_key) do
      uploaded = 25.hours.ago
      DepositVideo.where(id: video.id).update_all(uploaded_at: uploaded, expires_at: uploaded + 24.hours,
        validation_started_at: uploaded, validated_at: uploaded + 1.minute)
      instance_double(Storage::Results::ObjectInfo, size: bytes.bytesize, content_type: "video/mp4")
    end
    approve(headers)
    expect(response).to have_http_status(:not_found)
    expect(DepositVideoApproval.count).to eq(0)
  end

  context "com resultado processado" do
    let(:video) { validated_video(compatibility_status: "transcoding_required", video_codec: "vp9") }
    let(:result) do
      now = Time.current
      id = SecureRandom.uuid
      key = DepositVideoProcessing.output_key(deposit.id, id)
      DepositVideoProcessing.create!(id:, deposit_video: video, video_profile: video.video_profile,
        operation: "transcode", status: "processed", processing_job_id: SecureRandom.uuid,
        attempt_count: 1, requested_at: now, started_at: now, completed_at: now,
        output_storage_key: key, output_version_id: key.split("/").last, output_sha256: digest,
        output_content_type: "video/mp4", output_byte_size: bytes.bytesize, output_duration_ms: 250,
        output_width: 16, output_height: 12, output_video_codec: "h264", output_frame_rate: 24)
    end

    it "mantém pendência após DELETE indeterminado e recupera após revogação" do
      result
      headers = sign_in
      allow(storage).to receive(:object_exists?).with(key: video.storage_key).and_return(true, false)
      allow(storage).to receive(:delete_temporary_video).with(key: video.storage_key)
        .and_raise(Storage::Errors::OperationOutcomeUnknownError)
      get base, headers: origin
      expect(response.parsed_body.dig("video", "preview")).to include("width" => 16, "source" => "processed")
      expect(video.reload.original_storage_status).to eq("available")

      approve(headers, content_version_id: result.output_version_id)
      expect(response).to have_http_status(:created)
      expect(response.parsed_body).to include("source" => "processed")
      expect(video.reload.original_storage_status).to eq("discard_pending")
      delete "#{base}/approval", headers: headers
      expect(response).to have_http_status(:no_content)
      expect(DepositVideos::OriginalDiscard.new(video.id).call).to be(true)
      expect(video.reload.original_storage_status).to eq("discarded")
      expect(video.original_discarded_at).to be_present
      expect(storage).to have_received(:delete_temporary_video).once
      expect(result.reload.output_sha256).to eq(digest)
    end

    it "preenche a identidade de resultado legado sem agendar transcodificação" do
      result.update!(output_version_id: nil, output_sha256: nil)
      allow(Storage::Registry).to receive(:fetch).with(:video_processing).and_return(storage)
      allow(storage).to receive(:stream_object).with(key: result.output_storage_key, size: bytes.bytesize).and_yield(bytes)

      expect(DepositVideos::ProcessedIdentityBackfill.call(video.id)).to be(true)
      expect(result.reload).to have_attributes(output_sha256: digest, output_version_id: result.output_storage_key.split("/").last)
      expect(DepositVideos::ProcessedIdentityBackfill.call(video.id)).to be(false)
      expect(SolidQueue::Job.where(queue_name: "video_processing")).to be_empty
    end

    it "não usa o original quando o resultado está ausente" do
      result
      sign_in
      allow(storage).to receive(:head_object).with(key: result.output_storage_key).and_raise(Storage::Errors::ObjectNotFoundError)
      get "#{base}/preview", headers: origin
      expect(response).to have_http_status(:service_unavailable)
      expect(storage).not_to have_received(:head_object).with(key: video.storage_key)
    end
  end
end
