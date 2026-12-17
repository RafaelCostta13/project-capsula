require "rails_helper"
require_relative "../support/administration_data"

RSpec.describe "Integridade do armazenamento administrativo", type: :request do
  include AdministrationData
  include ActiveSupport::Testing::TimeHelpers

  let(:health_path) { "/api/v1/admin/storage/health" }
  let(:incidents_path) { "/api/v1/admin/storage/incidents" }

  before do
    host! "localhost"
    stub_administration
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

  it "exige sessão com MFA e a permissão de leitura" do
    get health_path
    expect(response).to have_http_status(:unauthorized)
    sign_in(enabled_admin(role: "capsule_publisher"), mfa: false)
    get incidents_path
    expect(response).to have_http_status(:unauthorized)
    sign_in(enabled_admin(role: "capsule_operator"))
    get incidents_path
    expect(response).to have_http_status(:forbidden)
  end

  it "mostra quando os dados estão ausentes, atuais e desatualizados" do
    sign_in(enabled_admin(role: "capsule_publisher"))
    get health_path
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include("stale" => true, "indicators" => nil, "updated_at" => nil)
    control = EncryptedStorageControl.find("scheduler")
    data = { "monitored_envelopes" => 12, "healthy" => 8 }
    control.update!(collected_at: Time.current, last_scheduler_at: Time.current, indicators: data)
    get health_path
    expect(response.parsed_body).to include("stale" => false, "indicators" => data)
    expect(response.headers["Cache-Control"]).to eq("no-store")
    travel 4.minutes
    get health_path
    expect(response.parsed_body).to include("stale" => true, "indicators" => data)
  end

  it "filtra, pagina, consulta um incidente e mantém o acesso restrito à API administrativa" do
    sign_in(enabled_admin(role: "capsule_publisher"))
    incidents = EncryptedStorage::Integrity::Incidents
    incidents.open("storage_unavailable", severity: "high", role: "secondary")
    old = EncryptedStorageIncident.active.first!
    incidents.open("authorization_failed", severity: "high", role: "secondary")
    incidents.open("copy_corrupted", severity: "critical", role: "primary")
    incidents.resolve("storage_unavailable", role: "secondary")

    get incidents_path, params: { limit: 1, severity: "high" }
    expect(response).to have_http_status(:ok)
    cursor = response.parsed_body.fetch("next_cursor")
    first_id = response.parsed_body.fetch("incidents").first.fetch("id")
    get incidents_path, params: { limit: 1, severity: "high", cursor: }
    expect(response.parsed_body.fetch("incidents").first.fetch("id")).not_to eq(first_id)
    expect(response.parsed_body.fetch("next_cursor")).to be_nil

    get incidents_path, params: { state: "resolved", category: "storage_unavailable", storage_role: "secondary" }
    expect(response.parsed_body.fetch("incidents").pluck("id")).to eq([ old.id ])
    get "#{incidents_path}/#{old.id}"
    expect(response.parsed_body).to include("state" => "resolved", "resolved_at" => be_present)
    expect(response.body).not_to include("envelope_sha256", "storage_key", "capsule_key", "nonce")
    get "#{incidents_path}/#{SecureRandom.uuid}"
    expect(response).to have_http_status(:not_found)
    get incidents_path, params: { cursor: "!", limit: 101 }
    expect(response).to have_http_status(:unprocessable_entity)
    get "#{incidents_path}?state=open&state=resolved"
    expect(response).to have_http_status(:bad_request)
    allow(ApiProfile).to receive(:current).and_return("public")
    Rails.application.reload_routes!
    get health_path
    expect(response).to have_http_status(:not_found)
  end
end
