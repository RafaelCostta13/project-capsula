require "rails_helper"
require_relative "../support/customer_mfa_data"

RSpec.describe "MFA de clientes", type: :request do
  include CustomerMfaData
  include ActiveSupport::Testing::TimeHelpers

  let(:path) { "/api/v1/auth/mfa" }
  let(:account) { eligible_user }
  let(:emails) { account.user_emails.order(:email).pluck(:email) }
  let(:normal_csrf) { "capsule_csrf_dev" }
  let(:registration_csrf) { "capsule_registration_csrf_dev" }
  let(:mfa_csrf) { "capsule_mfa_csrf_dev" }
  let(:recovery_csrf) { "capsule_recovery_csrf_dev" }
  let(:password) { AuthenticationData::PASSWORD }
  let(:headers) { { "Origin" => AuthenticationData::ORIGIN, "Content-Type" => "application/json", "X-Capsule-Client" => "web" } }

  before do
    host! "localhost"
    stub_mfa_environment
    travel_to(Time.utc(2026, 12, 11, 8, 0, 0))
  end

  def submit(endpoint, payload, csrf: nil)
    post endpoint, params: JSON.generate(payload), headers: headers.merge("X-CSRF-Token" => (cookies[csrf] if csrf))
  end

  def primary(email = emails.first, credential = password, route: "/api/v1/auth/login")
    submit(route, { email:, password: credential })
  end

  def mfa_finish(factor)
    submit("#{path}/complete", factor, csrf: mfa_csrf)
  end

  def email_proof(email, purpose, csrf)
    submit("#{path}/email_challenges", { email:, purpose: }, csrf:)
    expect(response).to have_http_status(:accepted)
    id = response.parsed_body.dig("challenge", "id")
    { challenge_id: id, code: delivered_code(id) }
  end

  def enrollment(csrf: normal_csrf, email: emails.first)
    proof = email_proof(email, "mfa_setup", csrf)
    submit("#{path}/setup", proof.merge(password: password), csrf:)
    expect(response).to have_http_status(:created)
    response.parsed_body.fetch("setup")
  end

  def confirm_setup(setup, csrf: normal_csrf)
    submit("#{path}/setup/confirm", { setup_id: setup.fetch("id"), totp: totp_at(setup.fetch("secret")) }, csrf:)
    expect(response).to have_http_status(:created)
    response.parsed_body.fetch("recovery_codes")
  end

  it "exige senha, e-mail e confirmação, cifra o segredo e invalida a sessão de origem" do
    primary
    expect(response).to have_http_status(:ok)
    first_session = cookies["capsule_session_dev"]
    get path
    expect(response.parsed_body).to eq("mfa" => { "enabled" => false, "recovery_codes_remaining" => 0 })
    submit("#{path}/setup", { password:, challenge_id: SecureRandom.uuid, code: "000000" }, csrf: normal_csrf)
    expect(response).to have_http_status(:unprocessable_content)
    setup = enrollment
    secret = setup.fetch("secret")
    expect(secret).to match(/\A[A-Z2-7]{32}\z/)
    expect(setup.fetch("otpauth_uri")).to start_with("otpauth://totp/")
    expect(response.headers["Cache-Control"]).to eq("no-store")
    expect(CustomerMfaContext.find(setup.fetch("id")).secret_ciphertext).not_to include(secret)
    expect(CustomerMfaCredential.count).to eq(0)

    codes = confirm_setup(setup)
    credential = CustomerMfaCredential.active.sole
    expect(codes.uniq.size).to eq(10)
    expect(credential.secret_ciphertext).not_to include(secret)
    expect(CustomerMfaContext.find(setup.fetch("id")).secret_ciphertext).to be_nil
    expect(CustomerMfaRecoveryCode.pluck(:code_digest)).to match_array(codes.map { |code| Digest::SHA256.hexdigest(code) })
    cookies["capsule_session_dev"] = first_session
    get "/api/v1/auth/me"
    expect(response).to have_http_status(:unauthorized)

    primary
    expect(response).to have_http_status(:accepted)
    expect(response.parsed_body).to eq("status" => "mfa_required")
    get "/api/v1/auth/me"
    expect(response).to have_http_status(:unauthorized)
    mfa_finish({ totp: totp_at(secret) })
    expect(response).to have_http_status(:unprocessable_content)
    travel 30.seconds
    mfa_finish({ totp: totp_at(secret) })
    expect(response).to have_http_status(:ok)
    get path
    expect(response.parsed_body).to eq("mfa" => { "enabled" => true, "recovery_codes_remaining" => 10 })
  end

  it "vincula a configuração à sessão original e descarta a carga quando expira" do
    primary
    setup = enrollment
    primary
    fields = { setup_id: setup.fetch("id"), totp: totp_at(setup.fetch("secret")) }
    submit("#{path}/setup/confirm", fields, csrf: normal_csrf)
    expect(response).to have_http_status(:unprocessable_content)
    travel 301.seconds
    AuthenticationCleanupJob.perform_now
    expect(CustomerMfaContext.find(setup.fetch("id"))).to have_attributes(revoked_at: be_present, secret_ciphertext: nil)
    expect(CustomerMfaCredential.active).to be_empty
  end

  it "isola retomada cadastral e preserva o bloqueio comercial" do
    user, _, token, csrf = complete_registration_fixture
    cookies["capsule_registration_session_dev"] = token
    cookies[registration_csrf] = csrf
    email = user.user_emails.first.email
    setup = enrollment(csrf: registration_csrf, email:)
    codes = confirm_setup(setup, csrf: registration_csrf)
    primary(email, route: "/api/v1/registration/resume")
    expect(response).to have_http_status(:accepted)
    get "/api/v1/registration/me"
    expect(response).to have_http_status(:unauthorized)
    mfa_finish({ mfa_recovery_code: codes.first })
    expect(response.parsed_body.dig("registration", "status")).to eq("contacts_verified")
    expect(UserSession.count).to eq(0)
    primary(email)
    expect(response).to have_http_status(:unauthorized)
    primary(email, route: "/api/v1/registration/resume")
    mfa_finish({ mfa_recovery_code: codes.first })
    expect(response).to have_http_status(:unprocessable_content)
    expect(CustomerMfaNotification.where(event: "mfa_code_used").count).to eq(2)
  end

  it "renova códigos apenas com TOTP e substitui o dispositivo sem desproteger o titular" do
    primary
    setup = enrollment
    original_codes = confirm_setup(setup)
    secret = setup.fetch("secret")
    travel 30.seconds
    primary
    mfa_finish({ totp: totp_at(secret) })
    expect(response).to have_http_status(:ok)
    submit("#{path}/recovery_codes", { password: }, csrf: normal_csrf)
    expect(response).to have_http_status(:unprocessable_content)
    travel 30.seconds
    submit("#{path}/recovery_codes", { password:, totp: totp_at(secret) }, csrf: normal_csrf)
    expect(response).to have_http_status(:created)
    current_codes = response.parsed_body.fetch("recovery_codes")
    expect(current_codes & original_codes).to be_empty

    old_credential = CustomerMfaCredential.active.sole
    submit("#{path}/replacement", { password:, mfa_recovery_code: current_codes.first }, csrf: normal_csrf)
    expect(response).to have_http_status(:created)
    abandoned = response.parsed_body.fetch("setup")
    expect(old_credential.reload.retired_at).to be_nil
    travel 30.seconds
    submit("#{path}/replacement", { password:, totp: totp_at(secret) }, csrf: normal_csrf)
    expect(response).to have_http_status(:created)
    replacement = response.parsed_body.fetch("setup")
    expect(CustomerMfaContext.find(abandoned.fetch("id"))).to have_attributes(revoked_at: be_present, secret_ciphertext: nil)
    expect(old_credential.reload.retired_at).to be_nil
    confirm_setup(replacement)
    expect(old_credential.reload).to have_attributes(retired_at: be_present, secret_ciphertext: nil)
    expect(CustomerMfaRecoveryCode.current.where(credential: old_credential)).to be_empty
    primary
    mfa_finish({ mfa_recovery_code: current_codes.last })
    expect(response).to have_http_status(:unprocessable_content)
    travel 30.seconds
    mfa_finish({ totp: totp_at(replacement.fetch("secret")) })
    expect(response).to have_http_status(:ok)
  end

  it "desativa com senha, TOTP e prova de e-mail exclusiva e revoga contextos" do
    primary
    setup = enrollment
    codes = confirm_setup(setup)
    primary
    mfa_finish({ mfa_recovery_code: codes.first })
    expect(response).to have_http_status(:ok)
    source = cookies["capsule_session_dev"]
    primary
    context = CustomerMfaContext.open.find_by!(purpose: "login")
    proof = email_proof(emails.last, "mfa_disable", normal_csrf)
    submit("#{path}/disable", proof.merge(password:, mfa_recovery_code: codes.last), csrf: normal_csrf)
    expect(response).to have_http_status(:unprocessable_content)
    travel 30.seconds
    submit("#{path}/disable", proof.merge(password:, totp: totp_at(setup.fetch("secret"))), csrf: normal_csrf)
    expect(response).to have_http_status(:no_content)
    expect(CustomerMfaCredential.active).to be_empty
    expect(context.reload.revoked_at).to be_present
    expect(CustomerMfaRecoveryCode.current).to be_empty
    cookies["capsule_session_dev"] = source
    get "/api/v1/auth/me"
    expect(response).to have_http_status(:unauthorized)
    primary
    expect(response).to have_http_status(:ok)
  end

  it "exige prova TOTP recente para código do RF008 e preserva MFA após recuperar a senha" do
    _, secret = active_credential(account)
    primary
    mfa_finish({ totp: totp_at(secret) })
    expect(response).to have_http_status(:ok)
    recovery = "/api/v1/auth/recovery"
    submit("#{recovery}/code/challenges", { email: emails.first }, csrf: normal_csrf)
    id = response.parsed_body.dig("challenge", "id")
    fields = { challenge_id: id, code: delivered_code(id), password: password }
    submit("#{recovery}/code", fields, csrf: normal_csrf)
    expect(response).to have_http_status(:unprocessable_content)
    travel 30.seconds
    submit("#{path}/proofs", { purpose: "password_recovery_code", totp: totp_at(secret) }, csrf: normal_csrf)
    expect(response).to have_http_status(:created)
    proof = response.parsed_body.fetch("mfa_proof")
    submit("#{recovery}/code", fields.merge(mfa_proof: proof), csrf: normal_csrf)
    expect(response).to have_http_status(:created)
    personal = response.parsed_body.fetch("recovery_code")
    expect(CustomerMfaContext.find_by!(purpose: "password_recovery_code").consumed_at).to be_present

    primary
    intermediate = cookies["capsule_mfa_session_dev"]
    intermediate_csrf = cookies[mfa_csrf]
    submit(recovery, { email: emails.last })
    submit("#{recovery}/challenges", { email: emails.last }, csrf: recovery_csrf)
    id = response.parsed_body.dig("challenge", "id")
    submit("#{recovery}/challenges/#{id}/confirm", { code: delivered_code(id) }, csrf: recovery_csrf)
    expect(response).to have_http_status(:no_content)
    submit("#{recovery}/complete", { password: PasswordRecoveryData::NEW_PASSWORD, personal_code: personal }, csrf: recovery_csrf)
    expect(response).to have_http_status(:no_content)
    cookies["capsule_mfa_session_dev"] = intermediate
    cookies[mfa_csrf] = intermediate_csrf
    mfa_finish({ totp: totp_at(secret) })
    expect(response).to have_http_status(:unauthorized)
    expect(Mfa::Totp.decrypt(CustomerMfaCredential.active.sole, purpose: "active")).to eq(secret)
    primary(emails.first, PasswordRecoveryData::NEW_PASSWORD)
    expect(response).to have_http_status(:accepted)
  end

  it "permite reduzir a cota por contexto sem elevar o máximo de cinco" do
    _, secret = active_credential(account)
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with("CUSTOMER_MFA_MAX_ATTEMPTS", "5").and_return("1")
    valid_codes = [ -30, 0, 30 ].map { |offset| totp_at(secret, Time.current + offset) }
    wrong = ([ "000000", "999999", "111111", "222222" ] - valid_codes).first
    primary
    mfa_finish({ totp: wrong })
    expect(response).to have_http_status(:unprocessable_content)
    expect(CustomerMfaContext.sole).to have_attributes(attempts_count: 1, revoked_at: be_present)
    mfa_finish({ totp: totp_at(secret) })
    expect(response).to have_http_status(:unauthorized)
  end

  it "aplica CSRF, janela de cinco minutos, cinco tentativas e falha fechada" do
    _, secret = active_credential(account)
    primary
    submit("#{path}/complete", { totp: totp_at(secret) })
    expect(response).to have_http_status(:forbidden)
    candidates = [ "000000", "999999", "111111", "222222" ]
    valid = [ -30, 0, 30 ].map { |offset| totp_at(secret, Time.current + offset) }
    wrong = (candidates - valid).first
    5.times do
      mfa_finish({ totp: wrong })
      expect(response).to have_http_status(:unprocessable_content)
    end
    expect(CustomerMfaContext.sole).to have_attributes(attempts_count: 5, revoked_at: be_present)
    mfa_finish({ totp: totp_at(secret) })
    expect(response).to have_http_status(:unauthorized)

    primary
    travel 301.seconds
    mfa_finish({ totp: totp_at(secret) })
    expect(response).to have_http_status(:unauthorized)
    allow(ENV).to receive(:[]).with("CUSTOMER_MFA_ENCRYPTION_KEY").and_return("")
    primary
    expect(response).to have_http_status(:service_unavailable)
    allow(ENV).to receive(:[]).with("CUSTOMER_MFA_ENABLED").and_return("false")
    primary
    expect(response).to have_http_status(:service_unavailable)
    expect(UserSession.count).to eq(0)
  end
end
