require "rails_helper"
require_relative "../support/administration_data"

RSpec.describe "Autenticação administrativa no perfil privado", type: :request do
  include AdministrationData
  include ActiveSupport::Testing::TimeHelpers

  let(:origin) { AdministrationData::ORIGIN }
  let(:path) { "/api/v1/admin/auth" }
  let(:context_csrf) { "capsule_admin_context_csrf_dev" }
  let(:session_csrf) { "capsule_admin_csrf_dev" }

  before do
    host! "localhost"
    stub_administration
    Rails.application.reload_routes!
    travel_to(Time.utc(2026, 12, 11, 8, 0, 0))
  end

  after do
    allow(ApiProfile).to receive(:current).and_call_original
    Rails.application.reload_routes!
  end

  def submit(action, body, csrf: nil, request_origin: origin)
    post "#{path}/#{action}", params: JSON.generate(body), headers: {
      "Origin" => request_origin, "Content-Type" => "application/json", "X-Capsule-Client" => "web",
      "X-CSRF-Token" => (cookies[csrf] if csrf)
    }
  end

  def primary(admin, password = AdministrationData::NEW_PASSWORD)
    submit("login", { email: admin.email, password: password })
    expect(response).to have_http_status(:accepted)
    expect(response.headers["Cache-Control"]).to eq("no-store")
  end

  def login_with_totp(admin, secret)
    primary(admin)
    submit("mfa", { totp: totp_for(secret) }, csrf: context_csrf)
    expect(response).to have_http_status(:ok)
  end

  def obtain_proof(secret, purpose, password = AdministrationData::NEW_PASSWORD)
    submit("proofs", { password: password, purpose: purpose, totp: totp_for(secret) }, csrf: session_csrf)
    expect(response).to have_http_status(:created)
    response.parsed_body.fetch("authorization_token")
  end

  it "requer autorização inicial independente, senha substituta e confirmação; exige novo login" do
    allow(ApiProfile).to receive(:database_role!).with("capsule_provision")
    authorization = Administration::Provisioning.new.create(email: "admin-rf010@example.invalid", name: "Admin sintético",
      role: "security_operator", password: AdministrationData::PASSWORD)
    admin = AdminUser.find_by!(email: "admin-rf010@example.invalid")
    primary(admin, AdministrationData::PASSWORD)
    expect(response.parsed_body).to eq("status" => "provisioning_required")
    get "#{path}/me"
    expect(response).to have_http_status(:unauthorized)
    expect(AdminSession.count).to eq(0)
    new_password = AdministrationData::NEW_PASSWORD
    submit("provision/setup", { password: new_password, provisioning_token: Authentication::SessionToken.generate }, csrf: context_csrf)
    expect(response).to have_http_status(:unauthorized)
    submit("provision/setup", { password: new_password, provisioning_token: authorization }, csrf: context_csrf)
    expect(response).to have_http_status(:created)
    secret = response.parsed_body.dig("setup", "secret")
    expect(AdminAuthContext.open.sole.secret_ciphertext).not_to include(secret)
    expect(AdminAuthContext.open.sole.proposed_password_digest).not_to include(new_password)
    submit("context/confirm", { totp: totp_for(secret) }, csrf: context_csrf)
    expect(response).to have_http_status(:created)
    expect(response.parsed_body.fetch("recovery_codes").uniq.size).to eq(10)
    expect(AdminSession.count).to eq(0)
    expect(admin.reload).to have_attributes(status: "enabled", provisioning_digest: nil)
    expect(AdminAuditEvent.where(action: "mfa_activated", admin_user: admin)).to exist
    submit("login", { email: admin.email, password: AdministrationData::PASSWORD })
    expect(response).to have_http_status(:unauthorized)

    primary(admin)
    submit("mfa", { totp: totp_for(secret) }, csrf: context_csrf)
    expect(response).to have_http_status(:unauthorized)
    travel 30.seconds
    submit("mfa", { totp: totp_for(secret) }, csrf: context_csrf)
    expect(response).to have_http_status(:ok)
    get "#{path}/me"
    expect(response.parsed_body.dig("admin", "id")).to eq(admin.id)
    expect(AdminSession.sole.mfa_verified_at).to be_present
  end

  it "limita o código de recuperação à configuração do novo autenticador e nunca emite sessão" do
    admin, credential, = enabled_admin
    recovery_code = Administration::Factors.generate_codes(credential, Time.current).first
    primary(admin)
    submit("mfa", { recovery_code: recovery_code }, csrf: context_csrf)
    expect(response.parsed_body).to eq("status" => "authenticator_recovery")
    expect(AdminSession.count).to eq(0)
    expect(AdminMfaCode.current.count).to eq(9)
    get "#{path}/me"
    expect(response).to have_http_status(:unauthorized)
    submit("context/setup", {}, csrf: context_csrf)
    secret = response.parsed_body.dig("setup", "secret")
    expect(credential.reload.retired_at).to be_nil
    submit("context/confirm", { totp: totp_for(secret) }, csrf: context_csrf)
    expect(response).to have_http_status(:created)
    expect(AdminSession.count).to eq(0)
    expect(credential.reload).to have_attributes(retired_at: be_present, secret_ciphertext: nil)
    expect(AdminMfaCode.current.where(credential: credential)).to be_empty
    expect(AdminAuditEvent.where(action: %w[recovery_code_used authenticator_replaced], admin_user: admin).count).to eq(2)

    travel 30.seconds
    login_with_totp(admin, secret)
  end

  it "vincula provas ao propósito e à sessão; altera senha e renova códigos somente com reautenticação" do
    admin, credential, secret = enabled_admin
    Administration::Factors.generate_codes(credential, Time.current)
    login_with_totp(admin, secret)
    travel 30.seconds
    proof = obtain_proof(secret, "renew_codes")
    changed = AdministrationData::CHANGED_PASSWORD
    submit("password", { authorization_token: proof, password: changed }, csrf: session_csrf)
    expect(response).to have_http_status(:forbidden)
    submit("recovery_codes", { authorization_token: proof }, csrf: session_csrf)
    expect(response).to have_http_status(:created)
    submit("recovery_codes", { authorization_token: proof }, csrf: session_csrf)
    expect(response).to have_http_status(:forbidden)
    expect(AdminMfaCode.current.count).to eq(10)

    travel 30.seconds
    proof = obtain_proof(secret, "password_change")
    previous = cookies["capsule_admin_session_dev"]
    submit("password", { authorization_token: proof, password: changed }, csrf: session_csrf)
    expect(response).to have_http_status(:no_content)
    cookies["capsule_admin_session_dev"] = previous
    get "#{path}/me"
    expect(response).to have_http_status(:unauthorized)
    expect(admin.reload.authenticate(changed)).to eq(admin)
    expect(AdminAuditEvent.where(action: %w[password_changed codes_renewed]).count).to eq(2)
  end

  it "permite substituir pelo fluxo de sessão completa, mantendo a credencial anterior até confirmar" do
    admin, credential, secret = enabled_admin
    login_with_totp(admin, secret)
    travel 30.seconds
    proof = obtain_proof(secret, "authenticator")
    submit("authenticator", { authorization_token: proof }, csrf: session_csrf)
    expect(response).to have_http_status(:created)
    setup = response.parsed_body.fetch("setup")
    expect(credential.reload.retired_at).to be_nil
    submit("authenticator/confirm", { setup_token: setup.fetch("setup_token"), totp: totp_for(setup.fetch("secret")) }, csrf: session_csrf)
    expect(response).to have_http_status(:created)
    get "#{path}/me"
    expect(response).to have_http_status(:unauthorized)
    expect(credential.reload.retired_at).to be_present
    expect(AdminAuditEvent.where(action: "authenticator_replaced").count).to eq(1)
  end

  it "nega por padrão, isola clientes da superfície privada e revalida desabilitação" do
    admin, _, secret = enabled_admin(role: "identity_reader")
    user = User.create!(name: "Cliente sintético", password: AdministrationData::NEW_PASSWORD)
    ordinary, token, = Authentication::CustomerSessions.new(administrative_config).issue(user)
    cookies["capsule_admin_session_dev"] = token
    get "#{path}/me"
    expect(response).to have_http_status(:unauthorized)
    post "/api/v1/auth/login"
    expect(response).to have_http_status(:not_found)
    get "/api/v1/registration/me"
    expect(response).to have_http_status(:not_found)
    expect(Rails.application.routes.routes.map { |route| route.path.spec.to_s }).not_to include("/api/v1/auth/login")

    login_with_totp(admin, secret)
    travel 30.seconds
    submit("proofs", { password: AdministrationData::NEW_PASSWORD, purpose: "renew_codes", totp: totp_for(secret) }, csrf: session_csrf)
    expect(response).to have_http_status(:forbidden)
    expect(AdminAuditEvent.where(admin_user: admin, outcome: "denied")).to exist
    expect(Administration::Policy.permits?(admin, "undeclared")).to be false
    primary(admin)
    allow(ApiProfile).to receive(:database_role!).with("capsule_provision")
    Administration::Provisioning.new.disable(email: admin.email)
    expect(admin.reload.status).to eq("disabled")
    expect(AdminSession.where(revoked_at: nil)).to be_empty
    expect(AdminAuthContext.open).to be_empty
    get "#{path}/me"
    expect(response).to have_http_status(:unauthorized)
    submit("mfa", { totp: totp_for(secret) }, csrf: context_csrf)
    expect(response).to have_http_status(:unauthorized)
    expect(ordinary.reload.revoked_at).to be_nil
  end

  it "conta operações autorizadas como atividade sem prorrogar a expiração absoluta" do
    admin, _, secret = enabled_admin
    login_with_totp(admin, secret)
    issued = AdminSession.sole.expires_at
    expect(issued).to eq(8.hours.from_now)
    travel 1790.seconds
    obtain_proof(secret, "password_change")
    travel 12.seconds
    get "#{path}/me"
    expect(response).to have_http_status(:ok)
    expect(AdminSession.sole.expires_at).to eq(issued)
    travel_to(issued)
    get "#{path}/me"
    expect(response).to have_http_status(:unauthorized)
  end

  it "registra atividade autorizada mesmo dentro do primeiro minuto" do
    admin, _, secret = enabled_admin(role: "capsule_operator")
    login_with_totp(admin, secret)
    travel 1.second
    get "/api/v1/admin/capsules"
    expect(response).to have_http_status(:ok)
    expect(AdminSession.sole.last_seen_at).to eq(Time.current)
    travel 1799.seconds
    get "#{path}/me"
    expect(response).to have_http_status(:ok)
    travel 1.second
    get "#{path}/me"
    expect(response).to have_http_status(:unauthorized)
  end

  it "confirma sessão sem renovar a inatividade, inclusive no segundo anterior ao vencimento" do
    admin, _, secret = enabled_admin(role: "identity_reader")
    login_with_totp(admin, secret)
    last_seen = AdminSession.sole.last_seen_at
    travel 1799.seconds
    get "#{path}/me"
    expect(response).to have_http_status(:ok)
    expect(AdminSession.sole.last_seen_at).to eq(last_seen)
    travel 1.second
    get "#{path}/me"
    expect(response).to have_http_status(:unauthorized)
    expect(AdminSession.sole.last_seen_at).to eq(last_seen)
  end

  it "compartilha 60 consultas por titular entre sessões e retoma na janela seguinte" do
    admin, _, secret = enabled_admin(role: "identity_reader")
    login_with_totp(admin, secret)
    first = cookies["capsule_admin_session_dev"]
    travel 30.seconds
    login_with_totp(admin, secret)
    limits = AdminRateLimit.where.not(scope: "session_query_identity").pluck(:id, :attempts_count)
    second = cookies["capsule_admin_session_dev"]
    60.times do |i|
      cookies["capsule_admin_session_dev"] = i.even? ? first : second
      get "#{path}/me"
      expect(response).to have_http_status(:ok)
    end
    get "#{path}/me", headers: { "Origin" => origin }
    expect(response).to have_http_status(:too_many_requests)
    expect(response.headers["Retry-After"]).to eq("30")
    expect(response.headers["Access-Control-Expose-Headers"]).to eq("Retry-After")
    get "#{path}/me", headers: { "Origin" => "http://localhost:5173" }
    expect(response).to have_http_status(:forbidden)
    expect(response.headers["Access-Control-Expose-Headers"]).to be_nil
    expect(AdminRateLimit.where.not(scope: "session_query_identity").pluck(:id, :attempts_count)).to match_array(limits)
    travel 30.seconds
    get "#{path}/me"
    expect(response).to have_http_status(:ok)
  end

  it "limita consultas inválidas por IP sem bloquear outra identidade válida na mesma origem" do
    30.times do
      get "#{path}/me"
      expect(response).to have_http_status(:unauthorized)
    end
    get "#{path}/me"
    expect(response).to have_http_status(:too_many_requests)
    expect(response.headers["Access-Control-Expose-Headers"]).to be_nil

    admin, _, secret = enabled_admin
    login_with_totp(admin, secret)
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with("ADMIN_SESSION_QUERY_LIMIT", "60").and_return("1")
    get "#{path}/me"
    expect(response).to have_http_status(:ok)
    get "#{path}/me"
    expect(response).to have_http_status(:too_many_requests)
  end

  it "protege Origin e CSRF e aplica prazo de contexto, inatividade e falha fechada" do
    admin, _, secret = enabled_admin
    submit("login", { email: admin.email, password: AdministrationData::NEW_PASSWORD }, request_origin: "http://localhost:5173")
    expect(response).to have_http_status(:forbidden)
    primary(admin)
    submit("mfa", { totp: totp_for(secret) })
    expect(response).to have_http_status(:forbidden)
    travel 301.seconds
    submit("mfa", { totp: totp_for(secret) }, csrf: context_csrf)
    expect(response).to have_http_status(:unauthorized)
    login_with_totp(admin, secret)
    travel 1800.seconds
    get "#{path}/me"
    expect(response).to have_http_status(:unauthorized)
    allow(Administration::Configuration).to receive(:key).and_raise(Authentication::Configuration::Invalid)
    submit("login", { email: admin.email, password: AdministrationData::NEW_PASSWORD })
    expect(response).to have_http_status(:service_unavailable)
  end
end
