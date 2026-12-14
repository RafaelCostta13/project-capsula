require "rails_helper"
require_relative "../support/administration_data"

RSpec.describe "Capacidade criptográfica administrativa", type: :request do
  include AdministrationData
  include ActiveSupport::Testing::TimeHelpers

  let(:actor) { enabled_admin(role: "capsule_publisher") }
  let(:capsule) { Capsule.create!(name: "Cápsula RF021", created_by_admin: actor.first) }
  let(:path) { "/api/v1/admin/capsules/#{capsule.id}/crypto/nonce-status" }

  before do
    host! "localhost"
    stub_administration
    stub_capsule_crypto
    Rails.application.reload_routes!
    travel_to Time.utc(2026, 12, 14, 12)
  end

  after do
    allow(ApiProfile).to receive(:current).and_call_original
    Rails.application.reload_routes!
  end

  def sign_in(account, mfa: true)
    headers = { "Content-Type" => "application/json", "Origin" => AdministrationData::ORIGIN, "X-Capsule-Client" => "web" }
    post "/api/v1/admin/auth/login", params: JSON.generate(email: account.first.email, password: AdministrationData::NEW_PASSWORD),
      headers: headers
    expect(response).to have_http_status(:accepted)
    return unless mfa

    post "/api/v1/admin/auth/mfa", params: JSON.generate(totp: totp_for(account.last)),
      headers: headers.merge("X-CSRF-Token" => cookies["capsule_admin_context_csrf_dev"])
    expect(response).to have_http_status(:ok)
  end

  it "exige sessão completa e permissão específica de leitura" do
    get path
    expect(response).to have_http_status(:unauthorized)
    sign_in(actor, mfa: false)
    get path
    expect(response).to have_http_status(:unauthorized)
    sign_in(enabled_admin(role: "capsule_operator"))
    get path
    expect(response).to have_http_status(:forbidden)
  end

  it "distingue cápsula ausente, chave não cadastrada e autoridade indisponível" do
    sign_in(actor)
    get path.sub(capsule.id, SecureRandom.uuid)
    expect(response).to have_http_status(:not_found)
    get path
    expect(response.parsed_body).to eq("capsule_uuid" => capsule.id, "status" => "not_provisioned")
    parameters = CapsuleKeyParameter.create_for!(capsule)
    CapsuleOperationalKey.create!(capsule_key_parameter: parameters, key_identity: "i" * 32, wrapped_key: "w" * 112,
      kek_id: "test", wrap_algorithm: "AES-256-KWP", wrap_format_version: 1, created_at: Time.current)
    allow(CapsuleCryptography::NonceConnection).to receive(:new).with("read").and_raise(CapsuleCryptography::NonceAuthority::Unavailable)
    get path
    expect(response).to have_http_status(:service_unavailable)
    expect(response.headers["Cache-Control"]).to eq("no-store")
    expect(response.parsed_body.dig("error", "code")).to eq("nonce_authority_unavailable")
    expect(response.body).not_to include("reserved_operations", "consumed_blocks")
  end

  it "projeta somente o estado e os totais autorizados pelo papel de leitura" do
    sign_in(actor)
    parameters = CapsuleKeyParameter.create_for!(capsule)
    CapsuleOperationalKey.create!(capsule_key_parameter: parameters, key_identity: "i" * 32, wrapped_key: "w" * 112,
      kek_id: "test", wrap_algorithm: "AES-256-KWP", wrap_format_version: 1, created_at: Time.current)
    connection = instance_double(CapsuleCryptography::NonceConnection, authority_id: SecureRandom.uuid, environment: "TEST")
    database = instance_double(PG::Connection)
    allow(CapsuleCryptography::NonceConnection).to receive(:new).with("read").and_return(connection)
    allow(connection).to receive(:open).and_yield(database)
    allow(database).to receive(:exec_params).and_return([ { "status" => "not_initialized", "policy_version" => nil } ])
    get path
    expect(response.parsed_body).to eq("capsule_uuid" => capsule.id, "status" => "not_initialized")
    { "active" => "warning", "suspended" => "critical", "read_only" => "normal", "exhausted" => "exhausted" }.each do |status, level|
      allow(database).to receive(:exec_params).and_return([ { "status" => status, "policy_version" => "1",
        "reserved_operations" => "1000", "consumed_blocks" => "2500005000", "capacity_level" => level } ])
      get path
      expect(response.parsed_body).to include("status" => status, "capacity_level" => level,
        "remaining_operations" => 67_107_864, "remaining_blocks" => 35_181_872_083_832)
      expect(response.parsed_body.keys).not_to include("key_identity", "nonce", "authority_id", "epoch")
    end
    allow(ApiProfile).to receive(:current).and_return("public")
    Rails.application.reload_routes!
    get path
    expect(response).to have_http_status(:not_found)
  end
end
