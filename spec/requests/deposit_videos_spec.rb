require "rails_helper"
require_relative "../support/authentication_data"
require_relative "../support/deposit_video_data"

RSpec.describe "Recebimento temporário de vídeos", type: :request do
  include AuthenticationData
  include DepositVideoData
  include ActiveSupport::Testing::TimeHelpers

  let(:owner) { eligible_user }
  let(:deposit) { video_deposit(owner) }
  let(:path) { "/api/v1/deposits/#{deposit.id}/video" }
  let(:storage) { instance_double(Storage::Service) }

  before do
    host! "localhost"
    configuration = Authentication::Configuration.new(env: authentication_environment)
    allow(Authentication::Configuration).to receive(:new).and_return(configuration)
    allow(Storage::Registry).to receive(:fetch).with(:temporary_videos).and_return(storage)
  end

  def sign_in(user = owner)
    post "/api/v1/auth/login", params: { email: user.user_emails.first.email, password: AuthenticationData::PASSWORD },
      as: :json, headers: { "Origin" => AuthenticationData::ORIGIN, "X-Capsule-Client" => "web" }
    expect(response).to have_http_status(:ok)
  end

  def put_video(data = DepositVideoData::MP4, url: path, headers: {}, parts: nil)
    body, content_type = multipart_video(data, parts:)
    put url, params: body, headers: { "Content-Type" => content_type, "Origin" => AuthenticationData::ORIGIN,
      "X-CSRF-Token" => cookies["capsule_csrf_dev"] }.merge(headers)
  end

  def confirm_storage(data, type)
    allow(storage).to receive(:put_object) do |key:, body:, content_type:, expected_size:|
      expect(key).to start_with("temporary/videos/#{deposit.id}/")
      expect(body).to be_a(File)
      expect(body.read).to eq(data)
      expect(content_type).to eq(type)
      expect(expected_size).to eq(data.bytesize)
      Storage::Results::ObjectInfo.new(key:, size: expected_size, content_type:, etag: "test", last_modified: nil, version_id: nil)
    end
    allow(storage).to receive(:head_object) do |key:|
      Storage::Results::ObjectInfo.new(key:, size: data.bytesize, content_type: type, etag: "test", last_modified: nil, version_id: nil)
    end
  end

  it "recebe e substitui um arquivo privado com metadados derivados pelo servidor" do
    sign_in
    get path
    expect(response).to have_http_status(:not_found)
    confirm_storage(DepositVideoData::MP4, "video/mp4")

    put_video
    expect(response).to have_http_status(:created)
    expect(response.headers["Cache-Control"]).to eq("no-store")
    result = response.parsed_body.fetch("video")
    expect(result.keys).to contain_exactly(*%w[id deposit_id status content_type byte_size uploaded_at expires_at])
    expect(result).to include("status" => "uploaded", "deposit_id" => deposit.id, "content_type" => "video/mp4")
    first = DepositVideo.find(result.fetch("id"))
    expect(first.expires_at - first.uploaded_at).to eq(24.hours)
    expect(result.values_at("uploaded_at", "expires_at")).to all(end_with("Z"))
    expect(deposit.reload.status).to eq("draft")

    get path
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.fetch("video")).to include(result)
    expect(response.parsed_body.fetch("video").values_at(*Api::V1::DepositsController::VIDEO_VALIDATION_FIELDS.map(&:to_s))).to all(be_nil)
    expect(response.headers["Cache-Control"]).to eq("no-store")

    travel 30.seconds do
      confirm_storage(DepositVideoData::WEBM, "video/webm")
      expect(storage).to receive(:delete_temporary_video).with(key: first.storage_key) do
        expect(DepositVideo.exists?(first.id)).to be false
      end
      put_video(DepositVideoData::WEBM)
      expect(response).to have_http_status(:ok)
      second = DepositVideo.find(response.parsed_body.dig("video", "id"))
      expect(second.id).not_to eq(first.id)
      expect(second.expires_at).to be > first.expires_at
      expect(second.expires_at - second.uploaded_at).to eq(24.hours)
    end
  end

  it "agenda nova validação para o titular e bloqueia agendamento concorrente ou antes do intervalo" do
    video = store_video_fixture(deposit, status: "validation_failed", validation_error_code: "storage_unavailable")
    url = "#{path}/validation"

    post url, headers: { "Origin" => AuthenticationData::ORIGIN }
    expect(response).to have_http_status(:unauthorized)
    sign_in
    headers = { "Origin" => AuthenticationData::ORIGIN, "X-CSRF-Token" => cookies["capsule_csrf_dev"] }
    post url, headers: headers.merge("X-CSRF-Token" => "incorreto")
    expect(response).to have_http_status(:forbidden)
    post url, headers: headers.merge("Origin" => "http://localhost:5174")
    expect(response).to have_http_status(:forbidden)
    post(url, params: "unexpected", headers:)
    expect(response).to have_http_status(:bad_request)

    other = video_deposit(eligible_user)
    store_video_fixture(other)
    post("/api/v1/deposits/#{other.id}/video/validation", headers:)
    expect(response).to have_http_status(:not_found)

    expiry = video.expires_at
    post(url, headers:)
    expect(response).to have_http_status(:accepted)
    expect(response.headers["Cache-Control"]).to eq("no-store")
    queue_job = SolidQueue::Job.find_by!(active_job_id: video.reload.validation_job_id)
    expect(queue_job.arguments.fetch("arguments")).to eq([ video.id ])
    expect(queue_job.queue_name).to eq("video_validation")

    post(url, headers:)
    expect(response).to have_http_status(:conflict)
    queue_job.update!(finished_at: Time.current)
    post(url, headers:)
    expect(response).to have_http_status(:conflict)
    travel_to(video.validation_requested_at + 60.seconds, with_usec: true) do
      post(url, headers:)
      expect(response).to have_http_status(:accepted)
    end
    expect(video.reload.expires_at).to eq(expiry)
  end

  it "responde ao upload mesmo se não conseguir agendar e registra o motivo no GET" do
    sign_in
    confirm_storage(DepositVideoData::MP4, "video/mp4")
    allow(SolidQueue::Job).to receive(:enqueue).and_raise(SolidQueue::Job::EnqueueError)
    put_video
    expect(response).to have_http_status(:created)
    expect(response.parsed_body.dig("video", "status")).to eq("uploaded")

    get path
    expect(response.parsed_body.fetch("video")).to include("status" => "uploaded",
      "validation_error_code" => "validation_enqueue_failed")
    post "#{path}/validation", headers: { "Origin" => AuthenticationData::ORIGIN,
      "X-CSRF-Token" => cookies["capsule_csrf_dev"] }
    expect(response).to have_http_status(:service_unavailable)
  end

  it "protege titularidade, elegibilidade da sessão, origem e CSRF antes do armazenamento" do
    expect(storage).not_to receive(:put_object)
    get path
    expect(response).to have_http_status(:unauthorized)
    put_video
    expect(response).to have_http_status(:unauthorized)
    sign_in
    put_video(headers: { "X-CSRF-Token" => "errado" })
    expect(response).to have_http_status(:forbidden)
    put_video(headers: { "Origin" => "http://localhost:5174" })
    expect(response).to have_http_status(:forbidden)
    options path, headers: { "Origin" => AuthenticationData::ORIGIN, "Access-Control-Request-Method" => "PUT",
      "Access-Control-Request-Headers" => "content-type, x-csrf-token" }
    expect(response).to have_http_status(:no_content)
    expect(response.headers["Access-Control-Allow-Methods"]).to eq("PUT")

    other = video_deposit(eligible_user)
    store_video_fixture(other)
    missing_path = "/api/v1/deposits/#{SecureRandom.uuid}/video"
    other_path = "/api/v1/deposits/#{other.id}/video"
    get missing_path
    expect(response).to have_http_status(:not_found)
    missing = response.parsed_body
    get other_path
    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body).to eq(missing)
    put_video(url: other_path)
    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body).to eq(missing)

    owner.user_phone.update!(verified_at: nil)
    put_video
    expect(response).to have_http_status(:unauthorized)
  end

  it "rejeita mídia incompatível, ausente, campos extras, repetição e multipart truncado" do
    sign_in
    expect(storage).not_to receive(:put_object)
    [ "", "um texto", "\xff\xd8\xff".b, DepositVideoData::MP4.sub("isom", "M4A ") ].each do |data|
      put_video(data)
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig("error", "code")).to eq("invalid_video")
    end
    file = [ "video", "original.mp4", DepositVideoData::MP4 ]
    [ [], [ [ "video", nil, "texto" ] ], [ file, [ "expires_at", nil, "0" ] ], [ file, file ] ].each do |parts|
      put_video(parts:)
      expect(response).to have_http_status(:unprocessable_content)
    end
    put_video(headers: { "Content-Type" => "application/json" })
    expect(response).to have_http_status(:unsupported_media_type)
    put_video(headers: { "Content-Type" => "multipart/form-data; boundary=incorreto" })
    expect(response).to have_http_status(:bad_request)
  end

  it "aplica o limite real do arquivo no recebimento antes de chamar S3" do
    sign_in
    stub_const("Storage::Service::MAX_BYTES", DepositVideoData::MP4.bytesize)
    expect(storage).not_to receive(:put_object)
    put_video(DepositVideoData::MP4 + "x")
    expect(response).to have_http_status(:content_too_large)
    expect(response.parsed_body.dig("error", "code")).to eq("payload_too_large")
  end

  it "recusa cápsula fora da janela ou suspensa e mantém consulta dos metadados até o vencimento" do
    sign_in
    expect(storage).not_to receive(:put_object)
    video = store_video_fixture(deposit)
    allow(Capsule).to receive(:today).and_return(deposit.capsule.opening_date - 1)
    put_video
    expect(response).to have_http_status(:conflict)
    deposit.capsule.update!(state: "suspended")
    put_video
    expect(response).to have_http_status(:conflict)
    get path
    expect(response).to have_http_status(:ok)
    travel_to(video.expires_at, with_usec: true) do
      sign_in
      get path
      expect(response).to have_http_status(:not_found)
    end
    expect(video.reload.status).to eq("uploaded")
  end

  it "preserva a referência anterior se a confirmação do novo objeto falhar" do
    sign_in
    previous = store_video_fixture(deposit)
    confirm_storage(DepositVideoData::MP4, "video/mp4")
    allow(storage).to receive(:head_object).and_raise(Storage::Errors::ConnectionError)
    expect(storage).to receive(:delete_temporary_video).with(key: a_string_starting_with("temporary/videos/#{deposit.id}/")) do |key:|
      expect(key).not_to eq(previous.storage_key)
    end
    put_video
    expect(response).to have_http_status(:service_unavailable)
    expect(response.parsed_body.dig("error", "code")).to eq("video_storage_unavailable")
    expect(DepositVideo.find_by!(deposit_id: deposit.id)).to eq(previous)
  end

  it "desfaz a substituição no PostgreSQL e compensa somente o objeto novo quando a persistência falha" do
    sign_in
    previous = store_video_fixture(deposit)
    confirm_storage(DepositVideoData::MP4, "video/mp4")
    allow(DepositVideo).to receive(:create!).and_raise(ActiveRecord::StatementInvalid)
    expect(storage).to receive(:delete_temporary_video) do |key:|
      expect(key).not_to eq(previous.storage_key)
    end
    put_video
    expect(response).to have_http_status(:service_unavailable)
    expect(DepositVideo.find_by!(deposit_id: deposit.id)).to eq(previous)
  end

  it "registra resultados indeterminados sem expor caminhos ou dados do arquivo" do
    sign_in
    allow(storage).to receive(:put_object).and_raise(Storage::Errors::OperationOutcomeUnknownError)
    allow(storage).to receive(:delete_temporary_video).and_raise(Storage::Errors::TimeoutError)
    allow(Rails.logger).to receive(:warn).and_call_original
    expect(Rails.logger).to receive(:warn).with(/\Adeposit_video_cleanup reason=put_unconfirmed video_id=[\da-f-]{36}\z/)
    expect(Rails.logger).to receive(:warn).with(/\Adeposit_video_cleanup reason=uncommitted video_id=[\da-f-]{36}\z/)
    put_video
    expect(response).to have_http_status(:service_unavailable)
    expect(DepositVideo.where(deposit_id: deposit.id)).to be_empty
  end

  it "retira os endpoints de vídeo em STAGING e do perfil administrativo" do
    environment = Rails.env
    allow(Rails).to receive(:env).and_return(ActiveSupport::EnvironmentInquirer.new("staging"))
    get path
    expect(response).to have_http_status(:not_found)
    put_video
    expect(response).to have_http_status(:not_found)

    allow(Rails).to receive(:env).and_return(environment)
    allow(ApiProfile).to receive(:current).and_return("admin")
    Rails.application.reload_routes!
    get path
    expect(response).to have_http_status(:not_found)
    expect(Rails.application.routes.routes.map { |route| route.path.spec.to_s }).not_to include("/api/v1/deposits/:deposit_id/video")
  ensure
    allow(Rails).to receive(:env).and_return(environment)
    allow(ApiProfile).to receive(:current).and_call_original
    Rails.application.reload_routes!
  end
end
