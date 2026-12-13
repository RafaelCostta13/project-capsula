require "rails_helper"
require_relative "../support/authentication_data"

RSpec.describe "Autenticação pública", type: :request do
  include AuthenticationData
  include ActiveSupport::Testing::TimeHelpers

  let(:user) { eligible_user }
  let(:email) { user.user_emails.first.email }
  let(:auth_env) { authentication_environment }
  let(:configuration) { Authentication::Configuration.new(env: auth_env, environment: "test") }
  let(:login_headers) do
    { "Origin" => AuthenticationData::ORIGIN, "Content-Type" => "application/json", "X-Capsule-Client" => "web" }
  end

  before do
    host! "localhost"
    config = configuration
    allow(Authentication::Configuration).to receive(:new).and_return(config)
  end

  def login(address: email, password: AuthenticationData::PASSWORD, headers: login_headers, body: nil)
    post "/api/v1/auth/login", headers: headers, params: body || JSON.generate(email: address, password: password)
  end

  def logout(token: cookies["capsule_csrf_dev"], origin: AuthenticationData::ORIGIN)
    headers = { "Origin" => origin }
    headers["X-CSRF-Token"] = token if token
    delete "/api/v1/auth/logout", headers: headers
  end

  it "faz login por e-mail alternativo normalizado, com identidade mínima e cookies separados" do
    login(address: " #{user.user_emails.last.email.upcase} ")

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to eq("user" => { "id" => user.id, "name" => user.name })
    expect(response.headers["Cache-Control"]).to eq("no-store")
    expect(response.headers["Access-Control-Allow-Origin"]).to eq(AuthenticationData::ORIGIN)
    expect(response.headers["Access-Control-Allow-Credentials"]).to eq("true")

    token = cookies["capsule_session_dev"]
    csrf = cookies["capsule_csrf_dev"]
    expect(token).to match(Authentication::SessionToken::FORMAT)
    expect(csrf).to match(Authentication::SessionToken::FORMAT)
    expect(csrf).not_to eq(token)
    expect(user.user_sessions.sole).to have_attributes(
      token_digest: Digest::SHA256.hexdigest(token), csrf_token_digest: Digest::SHA256.hexdigest(csrf)
    )
    cookies_written = Array(response.headers["Set-Cookie"]).join("\n")
    expect(cookies_written).to match(/capsule_session_dev=[^\n]+httponly/i)
    expect(cookies_written).to include("samesite=lax")
    expect(cookies_written.downcase).not_to include("domain=")
    expect(response.body).not_to include(token, csrf)
    expect(response.request.filtered_parameters).not_to include("email", "password")

    get "/api/v1/auth/me"
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to eq("user" => { "id" => user.id, "name" => user.name })
  end

  it "em HTTPS usa cookies host-only com Secure e caminho raiz" do
    https!
    login

    expect(response).to have_http_status(:ok)
    header = Array(response.headers["Set-Cookie"]).join("\n")
    expect(header).to match(/__Host-capsule_session=[^\n]+path=\/[^\n]+secure[^\n]+httponly/i)
    expect(header).to include("__Host-capsule_csrf")
    expect(header.downcase).not_to include("domain=")
  end

  it "recusa HTTP em host externo mesmo com cabeçalho de proxy falsificado" do
    host! "external.example.invalid"
    login(headers: login_headers.merge("X-Forwarded-Proto" => "https"))

    expect(response).to have_http_status(:service_unavailable)
    expect(response.headers["Set-Cookie"]).to be_nil
  end

  it "uniformiza as respostas de senha errada, endereço desconhecido, não verificado e conta incompleta" do
    unchecked = user.user_emails.create!(email: "pendente@example.invalid")
    incomplete = eligible_user(verified: 1)
    attempts = [
      [ email, "senha errada incorreta" ],
      [ "nao-existe@example.invalid", AuthenticationData::PASSWORD ],
      [ unchecked.email, AuthenticationData::PASSWORD ],
      [ incomplete.user_emails.sole.email, AuthenticationData::PASSWORD ]
    ]
    attempts.each do |address, password|
      login(address: address, password: password)
      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body).to eq("error" => { "code" => "invalid_credentials", "message" => "Credenciais inválidas." })
      expect(response.headers["Set-Cookie"]).to be_nil
    end
  end

  it "recusa corpos inválidos ou grandes antes de reservar tentativas" do
    cases = [
      [ 400, "{", login_headers ],
      [ 400, JSON.generate(email: email, password: []), login_headers ],
      [ 400, JSON.generate(email: email, password: "x" * 73), login_headers ],
      [ 400, JSON.generate(email: email, password: AuthenticationData::PASSWORD, password_digest: "abc"), login_headers ],
      [ 413, "x" * 4_097, login_headers ],
      [ 415, "abc", login_headers.merge("Content-Type" => "text/plain") ]
    ]
    cases.each do |status, body, headers|
      login(body: body, headers: headers)
      expect(response).to have_http_status(status)
      expect(response.parsed_body.fetch("error").keys).to contain_exactly("code", "message")
    end
    expect(AuthenticationRateLimit.count).to eq(0)
  end

  it "recusa login sem origem exata ou sem cabeçalho pré-login" do
    [ nil, "null", "http://127.0.0.1:5173", "http://localhost:5173.example.invalid" ].each do |origin|
      headers = login_headers.except("Origin")
      headers["Origin"] = origin if origin
      login(headers: headers)
      expect(response).to have_http_status(:forbidden)
      expect(response.headers["Access-Control-Allow-Origin"]).to be_nil
    end
    login(headers: login_headers.except("X-Capsule-Client"))
    expect(response).to have_http_status(:forbidden)
    expect(AuthenticationRateLimit.count).to eq(0)
  end

  it "limita o preflight a origens, métodos e cabeçalhos expressamente previstos" do
    valid = { "Origin" => AuthenticationData::ORIGIN, "Access-Control-Request-Method" => "POST",
      "Access-Control-Request-Headers" => "Content-Type, X-Capsule-Client" }
    options "/api/v1/auth/login", headers: valid
    expect(response).to have_http_status(:no_content)
    expect(response.headers["Access-Control-Allow-Methods"]).to eq("POST")
    expect(response.headers["Access-Control-Allow-Headers"]).to eq("content-type, x-capsule-client")
    expect(response.headers["Access-Control-Allow-Origin"]).to eq(AuthenticationData::ORIGIN)
    expect(response.headers["Vary"]).to include("Origin")

    [ { "Origin" => "null" }, { "Access-Control-Request-Method" => "PUT" },
      { "Access-Control-Request-Headers" => "Authorization" } ].each do |changes|
      options "/api/v1/auth/login", headers: valid.merge(changes)
      expect(response).to have_http_status(:forbidden)
      expect(response.headers["Access-Control-Allow-Origin"]).to be_nil
    end
  end

  it "nega sessão ausente, token desconhecido, digest e identidade fornecida pelo cliente" do
    get "/api/v1/auth/me"
    expect(response).to have_http_status(:unauthorized)
    cookies["capsule_session_dev"] = Authentication::SessionToken.generate
    get "/api/v1/auth/me"
    expect(response.parsed_body.dig("error", "code")).to eq("authentication_required")
    login
    get "/api/v1/auth/me", params: { user_id: SecureRandom.uuid }
    expect(response).to have_http_status(:bad_request)
    cookies["capsule_session_dev"] = user.user_sessions.sole.token_digest
    get "/api/v1/auth/me"
    expect(response).to have_http_status(:unauthorized)
  end

  it "rotaciona sessão e CSRF no novo login e revoga somente a sessão apresentada" do
    login
    old_token, old_csrf = [ cookies["capsule_session_dev"], cookies["capsule_csrf_dev"] ]
    old_session = user.user_sessions.sole
    other, = Authentication::CustomerSessions.new(configuration).issue(user)
    login
    expect(cookies["capsule_session_dev"]).not_to eq(old_token)
    expect(cookies["capsule_csrf_dev"]).not_to eq(old_csrf)
    expect(old_session.reload.revoked_at).to be_present
    expect(other.reload.revoked_at).to be_nil

    logout(token: old_csrf)
    expect(response).to have_http_status(:forbidden)
    replacement = cookies["capsule_session_dev"]
    cookies["capsule_session_dev"] = old_token
    get "/api/v1/auth/me"
    expect(response).to have_http_status(:unauthorized)
    cookies["capsule_session_dev"] = replacement
    get "/api/v1/auth/me"
    expect(response).to have_http_status(:ok)
  end

  it "exige origem e CSRF de logout e limpa cookies de modo idempotente" do
    login
    session = user.user_sessions.sole
    original = cookies["capsule_session_dev"]
    other, _token, other_csrf = Authentication::CustomerSessions.new(configuration).issue(user)
    [ nil, "inválido", other_csrf ].each do |csrf|
      logout(token: csrf)
      expect(response).to have_http_status(:forbidden)
      expect(session.reload.revoked_at).to be_nil
    end
    logout(origin: "http://127.0.0.1:5173")
    expect(response).to have_http_status(:forbidden)
    logout
    expect(response).to have_http_status(:no_content)
    expect(Array(response.headers["Set-Cookie"]).join("\n")).to match(/capsule_session_dev=[^\n]+max-age=0/i)
    expect(session.reload.revoked_at).to be_present
    expect(other.reload.revoked_at).to be_nil
    cookies["capsule_session_dev"] = original
    get "/api/v1/auth/me"
    expect(response).to have_http_status(:unauthorized)
    logout(token: nil)
    expect(response).to have_http_status(:no_content)
  end

  it "reavalia elegibilidade e expiração por inatividade" do
    login
    travel_to(user.user_sessions.sole.last_seen_at + 1.hour + 1.second) do
      get "/api/v1/auth/me"
      expect(response).to have_http_status(:unauthorized)
    end
    user.user_phone.update!(verified_at: nil)
    get "/api/v1/auth/me"
    expect(response).to have_http_status(:unauthorized)
  end

  it "nega login antes do BCrypt se o PostgreSQL do limitador falhar" do
    allow(Authentication::RateLimiter).to receive(:new).and_raise(ActiveRecord::ConnectionNotEstablished)
    expect(Authentication::CustomerSessions).not_to receive(:new)

    login
    expect(response).to have_http_status(:service_unavailable)
    expect(response.parsed_body.dig("error", "code")).to eq("authentication_unavailable")
  end

  it "nega autenticação sem segredo de HMAC, sem criar sessão" do
    config = Authentication::Configuration.allocate
    config.send(:initialize, env: auth_env.except("AUTH_RATE_LIMIT_HMAC_SECRET"), environment: "test")
    allow(Authentication::Configuration).to receive(:new).and_return(config)

    login
    expect(response).to have_http_status(:service_unavailable)
    expect(UserSession.count).to eq(0)
  end

  it "responde 429 com Retry-After e ignora cabeçalhos falsificados de IP" do
    5.times do |index|
      login(address: " #{email.upcase} ", password: "incorreta",
        headers: login_headers.merge("X-Forwarded-For" => "203.0.113.#{index + 1}", "X-Real-IP" => "192.0.2.6"))
      expect(response).to have_http_status(:unauthorized)
    end
    login
    expect(response).to have_http_status(:too_many_requests)
    expect(response.parsed_body.dig("error", "code")).to eq("too_many_attempts")
    expect(Integer(response.headers["Retry-After"])).to be_between(1, 900)
    expect(AuthenticationRateLimit.where(scope: "user_ip").sole.attempts_count).to eq(6)
    expect(AuthenticationRateLimit.where(scope: "user_identity").sole.attempts_count).to eq(5)
  end

  it "não expõe autenticação administrativa" do
    admin = AdminUser.create!(name: "Admin Sintético", email: "admin@example.invalid", password: AuthenticationData::PASSWORD)
    login(address: admin.email)
    expect(response).to have_http_status(:unauthorized)
    post "/api/v1/admin/auth/login"
    expect(response).to have_http_status(:not_found)
    expect(AdminSession.count).to eq(0)
  end
end
