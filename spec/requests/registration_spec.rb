require "rails_helper"
require_relative "../support/authentication_data"

RSpec.describe "Cadastro restrito de clientes", type: :request do
  include AuthenticationData
  include ActiveSupport::Testing::TimeHelpers

  let(:configuration) { Authentication::Configuration.new(env: authentication_environment) }
  let(:session_cookie) { "capsule_registration_session_dev" }
  let(:csrf_cookie) { "capsule_registration_csrf_dev" }
  let(:payload) do
    { name: "Cliente Sintético", password: AuthenticationData::PASSWORD, adult_declared: true,
      emails: %w[Cliente+Tag@example.invalid Segundo@example.invalid], whatsapp: "+12025550101" }
  end
  let(:headers) { { "Origin" => AuthenticationData::ORIGIN, "Content-Type" => "application/json", "X-Capsule-Client" => "web" } }

  before do
    host! "localhost"
    config = configuration
    allow(Authentication::Configuration).to receive(:new).and_return(config)
    allow(Registration::Flow).to receive(:enabled?).and_call_original
    allow(Registration::Flow).to receive(:enabled?).with(no_args).and_return(true)
  end

  def signup(data = payload, request_headers = headers)
    post "/api/v1/registration", params: JSON.generate(data), headers: request_headers
  end

  def resume(address, password = payload[:password])
    post "/api/v1/registration/resume", params: JSON.generate(email: address, password: password), headers: headers
  end

  def update_contacts(data = nil, csrf: cookies[csrf_cookie], origin: AuthenticationData::ORIGIN, **fields)
    request_headers = { "Origin" => origin, "Content-Type" => "application/json" }
    request_headers["X-CSRF-Token"] = csrf if csrf
    patch "/api/v1/registration/contacts", params: JSON.generate(data || fields), headers: request_headers
  end

  def registration
    response.parsed_body.fetch("registration")
  end

  def shutdown(csrf: cookies[csrf_cookie])
    delete "/api/v1/registration/session", headers: { "Origin" => AuthenticationData::ORIGIN, "X-CSRF-Token" => csrf.to_s }
  end

  it "persiste UUID, credencial, autodeclaração e dois contatos canônicos numa sessão separada" do
    expect { signup }.to change(User, :count).by(1).and change(UserEmail, :count).by(2)
      .and change(UserPhone, :count).by(1).and change(RegistrationSession, :count).by(1)
    expect(response).to have_http_status(:created)
    expect(response.headers["Cache-Control"]).to eq("no-store")
    account = User.find(registration.fetch("user_id"))
    expect(account.registration_status).to eq("pending_verification")
    expect(account.adult_declared_at).to be_present
    expect(account.registration_completed_at).to be_nil
    expect(account.authenticate(payload[:password])).to eq(account)
    expect(account.password_digest).not_to include(payload[:password])
    expect(account.user_emails.pluck(:email)).to contain_exactly("cliente+tag@example.invalid", "segundo@example.invalid")
    expect(account.user_emails.pluck(:verified_at)).to eq([ nil, nil ])
    expect(account.user_phone).to have_attributes(phone_number: payload[:whatsapp], verified_at: nil)
    issued = account.registration_sessions.sole
    token = cookies[session_cookie]
    csrf = cookies[csrf_cookie]
    expect(issued.token_digest).to eq(Digest::SHA256.hexdigest(token))
    expect(issued.csrf_token_digest).to eq(Digest::SHA256.hexdigest(csrf))
    expect(token).not_to eq(csrf)
    expect(response.body).not_to include(token, csrf, account.password_digest)
    expect(response.request.filtered_parameters).not_to include("emails", "password", "whatsapp")
    expect(UserSession.count).to eq(0)
    expect(Array(response.headers["Set-Cookie"]).join("\n")).to match(/capsule_registration_session_dev=[^\n]+httponly/i)
    cookies["capsule_session_dev"] = token

    get "/api/v1/auth/me"
    expect(response).to have_http_status(:unauthorized)
    expect(account.id).to match(/\A[\da-f-]{36}\z/)
  end

  it "aceita cinco e-mails e rejeita 1, 6, inválidos e duplicados normalizados" do
    five = Array.new(5) { |i| "teste#{i}@example.invalid" }
    [ [ five.first ], five + [ "outro@example.invalid" ], [ "n@", five.first ],
      [ five.first, " #{five.first.upcase} " ] ].each do |invalid|
      signup(payload.merge(emails: invalid))
      expect(response).to have_http_status(:unprocessable_content)
    end
    signup(payload.merge(emails: five))
    expect(response).to have_http_status(:created)
    expect(registration.dig("contacts", "emails").size).to eq(5)
  end

  it "valida campos obrigatórios, formatos e maioridade sem aceitar atributos executáveis" do
    [ payload.except(:name), payload.except(:password), payload.except(:adult_declared), payload.except(:whatsapp),
      payload.merge(name: "  "), payload.merge(name: "x" * 151), payload.merge(password: "short"),
      payload.merge(password: "ü" * 37), payload.merge(adult_declared: false), payload.merge(adult_declared: "true"),
      payload.merge(adult_declared: 1), payload.merge(adult_declared: nil), payload.merge(whatsapp: "12025550101"),
      payload.merge(verified_at: Time.current), payload.merge(registration_status: "active"),
      payload.merge(user_id: SecureRandom.uuid), payload.merge(password_digest: "unexpected") ].each do |invalid|
      signup(invalid)
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig("error", "code")).to eq("invalid_registration_data")
    end
    expect(User.count).to eq(0)
    expect(AuthenticationRateLimit.count).to eq(0)
  end

  it "mantém sessão restrita mesmo após verificação manual em infraestrutura de teste" do
    signup
    account = User.find(registration.fetch("user_id"))
    account.user_emails.update_all(verified_at: Time.current)
    account.user_phone.update!(verified_at: Time.current)
    post "/api/v1/auth/login", params: JSON.generate(email: payload[:emails].first, password: payload[:password]), headers: headers
    expect(response).to have_http_status(:unauthorized)
    expect(UserSession.count).to eq(0)
  end

  it "retorna conflito indistinto e não deixa identidade parcialmente persistida" do
    other = User.create!(name: "Outra conta")
    other.user_emails.create!(email: "segundo@example.invalid")

    expect { signup }.not_to change(User, :count)
    expect(response).to have_http_status(:conflict)
    expect(response.parsed_body.dig("error", "code")).to eq("registration_conflict")
    expect(response.body).not_to include(other.id, "segundo@example.invalid")
    expect(UserEmail.count).to eq(1)
    expect(UserPhone.count).to eq(0)
    expect(RegistrationSession.count).to eq(0)
    expect(AuthenticationRateLimit.count).to eq(1)
  end

  it "consulta só o cadastro corrente e retoma por e-mail alternativo com rotação" do
    signup
    profile = registration
    original = cookies[session_cookie]
    get "/api/v1/registration/me"
    expect(registration).to eq(profile)
    get "/api/v1/registration/me", params: { user_id: SecureRandom.uuid }
    expect(response).to have_http_status(:bad_request)

    resume(" SEGUNDO@example.invalid ")
    expect(response).to have_http_status(:ok)
    expect(registration).to eq(profile)
    expect(cookies[session_cookie]).not_to eq(original)
    expect(UserSession.count).to eq(0)
    expect(UserEmail.where.not(verified_at: nil)).to be_empty
    cookies[session_cookie] = original
    get "/api/v1/registration/me"
    expect(response).to have_http_status(:unauthorized)
  end

  it "uniformiza retomada inválida para senha, reserva inexistente, estrutura incompleta e admin" do
    signup
    admin = AdminUser.create!(name: "Admin sintético", email: "admin@example.invalid", password: payload[:password])
    incomplete = eligible_user
    candidates = [ [ payload[:emails].first, "senha incorreta" ], [ "inexistente@example.invalid", payload[:password] ],
      [ incomplete.user_emails.first.email, payload[:password] ], [ admin.email, payload[:password] ] ]
    candidates.each do |address, password|
      resume(address, password)
      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body).to eq("error" => { "code" => "invalid_credentials", "message" => "Credenciais inválidas." })
    end
  end

  it "substitui campos pendentes, preserva UUIDs pertinentes e revoga a sessão anterior" do
    signup
    profile = registration
    old_token = cookies[session_cookie]
    old_csrf = cookies[csrf_cookie]
    kept = profile.dig("contacts", "emails").first
    phone = profile.dig("contacts", "whatsapp")
    update_contacts(password: payload[:password], version: profile.fetch("version"),
      emails: [ kept.fetch("email"), "novo@example.invalid" ], whatsapp: "+12025550102")

    expect(response).to have_http_status(:ok)
    expect(registration.fetch("user_id")).to eq(profile.fetch("user_id"))
    expect(registration.fetch("version")).to eq(1)
    expect(registration.dig("contacts", "emails")).to include(kept)
    expect(registration.dig("contacts", "whatsapp")).to include("id" => phone.fetch("id"), "phone_number" => "+12025550102", "verified" => false)
    expect(cookies[session_cookie]).not_to eq(old_token)
    expect(cookies[csrf_cookie]).not_to eq(old_csrf)
    expect(RegistrationSession.find_by!(token_digest: Digest::SHA256.hexdigest(old_token)).revoked_at).to be_present
    update_contacts(password: payload[:password], version: 0, whatsapp: "+12025550103")
    expect(response).to have_http_status(:conflict)
  end

  it "protege contatos verificados, reservas de terceiros e campos fora do contrato" do
    signup
    account = User.find(registration.fetch("user_id"))
    verified = account.user_emails.find_by!(email: "cliente+tag@example.invalid")
    verified.update!(verified_at: Time.current)
    account.user_phone.update!(verified_at: Time.current)
    other = User.create!(name: "Outra conta")
    other.user_emails.create!(email: "reserva@example.invalid")
    base = { version: 0, password: payload[:password] }

    [ { emails: %w[novo@example.invalid segundo@example.invalid] }, { whatsapp: "+12025550103" },
      { emails: [ verified.email, "reserva@example.invalid" ] } ].each do |fields|
      update_contacts(base.merge(fields))
      expect(response).to have_http_status(:conflict)
    end
    update_contacts(base.merge(password: "senha errada", emails: [ verified.email, "novo@example.invalid" ]))
    expect(response).to have_http_status(:unauthorized)
    update_contacts(base.merge(whatsapp: nil, verified_at: Time.current))
    expect(response).to have_http_status(:unprocessable_content)
    expect(account.reload.registration_version).to eq(0)
    expect(account.user_emails.count).to eq(2)
    expect(account.user_phone.phone_number).to eq(payload[:whatsapp])
  end

  it "rejeita contextos CSRF externos, sessão normal e digest apresentado como token" do
    signup
    account = eligible_user
    normal, normal_token, normal_csrf = Authentication::CustomerSessions.new(configuration).issue(account)
    data = { version: 0, password: payload[:password], whatsapp: "+12025550103" }
    _, _, _, other_csrf = Registration::Flow.new(configuration).create(
      name: "Outro cadastro sintético", password: payload[:password],
      emails: %w[outra1@example.invalid outra2@example.invalid], whatsapp: payload[:whatsapp]
    )
    [ nil, normal_csrf, other_csrf, Authentication::SessionToken.generate ].each do |value|
      update_contacts(data, csrf: value)
      expect(response).to have_http_status(:forbidden)
    end
    update_contacts(data, origin: "http://127.0.0.1:5173")
    expect(response).to have_http_status(:forbidden)
    [ normal_token, RegistrationSession.find_by!(token_digest: Digest::SHA256.hexdigest(cookies[session_cookie])).token_digest, Authentication::SessionToken.generate ].each do |value|
      cookies[session_cookie] = value
      get "/api/v1/registration/me"
      expect(response).to have_http_status(:unauthorized)
    end
    expect(normal.reload.revoked_at).to be_nil
  end

  it "encerra sessão de forma idempotente e preserva o cadastro e contatos" do
    signup
    user = User.find(registration.fetch("user_id"))
    old = cookies[session_cookie]
    shutdown(csrf: nil)
    expect(response).to have_http_status(:forbidden)
    shutdown
    expect(response).to have_http_status(:no_content)
    expect(Array(response.headers["Set-Cookie"]).join("\n")).to include("max-age=0")
    shutdown
    expect(response).to have_http_status(:no_content)
    cookies[session_cookie] = old
    get "/api/v1/registration/me"
    expect(response).to have_http_status(:unauthorized)
    expect(user.reload.user_emails.count).to eq(2)
  end

  it "bloqueia origem, formato, corpo grande e escopo fora de DEV/test" do
    signup(payload, headers.except("Origin"))
    expect(response).to have_http_status(:forbidden)
    signup(payload, headers.merge("Origin" => "null"))
    expect(response).to have_http_status(:forbidden)
    signup(payload, headers.except("X-Capsule-Client"))
    expect(response).to have_http_status(:forbidden)
    signup(payload, headers.merge("Content-Type" => "text/plain"))
    expect(response).to have_http_status(:unsupported_media_type)
    post "/api/v1/registration", params: "{", headers: headers
    expect(response).to have_http_status(:bad_request)
    post "/api/v1/registration", params: "x" * 8193, headers: headers
    expect(response).to have_http_status(413)
    expect(Registration::Flow.enabled?(env: { "REGISTRATION_ENABLED" => "true" }, environment: "production")).to be false
    expect(Registration::Flow.enabled?(env: {}, environment: "development")).to be false
    allow(Registration::Flow).to receive(:enabled?).with(no_args).and_return(false)
    signup
    expect(response).to have_http_status(:not_found)
  end

  it "autoriza só preflight explícito e emite cookies Secure em HTTPS" do
    options "/api/v1/registration/contacts", headers: { "Origin" => AuthenticationData::ORIGIN,
      "Access-Control-Request-Method" => "PATCH", "Access-Control-Request-Headers" => "Content-Type, X-CSRF-Token" }
    expect(response).to have_http_status(:no_content)
    expect(response.headers["Access-Control-Allow-Origin"]).to eq(AuthenticationData::ORIGIN)
    expect(response.headers["Access-Control-Allow-Methods"]).to eq("PATCH")
    https!
    signup
    expect(response).to have_http_status(:created)
    cookie_headers = Array(response.headers["Set-Cookie"]).join("\n")
    expect(cookie_headers).to match(/__Host-capsule_registration_session=[^\n]+secure[^\n]+httponly/i)
    expect(cookie_headers).not_to include("domain=")
  end

  it "aplica cinco tentativas de criação por IP sem consumir cotas do login" do
    signup
    expect(response).to have_http_status(:created)
    4.times { signup; expect(response).to have_http_status(:conflict) }
    signup
    expect(response).to have_http_status(:too_many_requests)
    expect(response.headers["Retry-After"].to_i).to be_between(1, 900)
    expect(AuthenticationRateLimit.pluck(:scope)).to eq([ "registration_create_ip" ])

    5.times do
      resume(payload[:emails].first, "senha incorreta")
      expect(response).to have_http_status(:unauthorized)
    end
    resume(payload[:emails].first)
    expect(response).to have_http_status(:too_many_requests)
    expect(AuthenticationRateLimit.pluck(:scope)).to contain_exactly("registration_create_ip", "registration_resume_ip", "registration_resume_identity")
  end

  it "falha fechada quando o limitador de cadastro está indisponível" do
    allow(Authentication::RateLimiter).to receive(:new).and_raise(ActiveRecord::ConnectionNotEstablished)
    expect { signup }.not_to change(User, :count)
    expect(response).to have_http_status(:service_unavailable)
    expect(response.parsed_body.dig("error", "code")).to eq("authentication_unavailable")
  end
end
