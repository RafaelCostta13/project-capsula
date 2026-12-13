require "rails_helper"
require_relative "../support/password_recovery_data"

RSpec.describe "Recuperação de senha e código pessoal", type: :request do
  include PasswordRecoveryData
  include ActiveSupport::Testing::TimeHelpers

  let(:path) { "/api/v1/auth/recovery" }
  let(:account) { eligible_user }
  let(:emails) { account.user_emails.order(:email).pluck(:email) }
  let(:request_headers) do
    { "Origin" => AuthenticationData::ORIGIN, "Content-Type" => "application/json", "X-Capsule-Client" => "web" }
  end

  before do
    host! "localhost"
    stub_recovery_environment
  end

  def post_json(endpoint, body, csrf: cookies["capsule_recovery_csrf_dev"], headers: request_headers)
    post endpoint, params: JSON.generate(body), headers: headers.merge("X-CSRF-Token" => csrf)
  end

  def open_recovery(email)
    post_json(path, { email: email }, csrf: nil)
    expect(response).to have_http_status(:accepted)
  end

  def ask_code(email, prefix: path, csrf: cookies["capsule_recovery_csrf_dev"])
    post_json("#{prefix}/challenges", { email: email }, csrf:)
    expect(response).to have_http_status(:accepted)
    response.parsed_body.dig("challenge", "id")
  end

  def confirm_email(email)
    id = ask_code(email)
    post_json("#{path}/challenges/#{id}/confirm", { code: delivered_code(id) })
    expect(response).to have_http_status(:no_content)
    id
  end

  def normal_login(email, password = AuthenticationData::PASSWORD)
    post_json("/api/v1/auth/login", { email: email, password: password }, csrf: nil)
  end

  it "usa dois e-mails distintos e preserva a conta ao revogar todos os contextos" do
    normal_login(emails.first)
    old_session = cookies["capsule_session_dev"]
    code = PersonalRecoveryCode.create!(user: account, code_digest: "a" * 64)
    open_recovery(emails.last)
    older = PasswordRecoveryRequest.last
    open_recovery(emails.first)
    original = account.attributes.slice("id", "adult_declared_at", "registration_status", "registration_completed_at")
    old_contacts = account.user_emails.order(:id).pluck(:id, :email, :verified_at)
    expect(ContactVerificationChallenge.exists?(ask_code(emails.last))).to be false
    confirm_email(emails.first)
    expect(ContactVerificationChallenge.exists?(ask_code(emails.first))).to be false
    post_json("#{path}/complete", { password: PasswordRecoveryData::NEW_PASSWORD })
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_recovery_proof")

    confirm_email(emails.last)
    post_json("#{path}/complete", { password: PasswordRecoveryData::NEW_PASSWORD })
    expect(response).to have_http_status(:no_content)
    expect(cookies["capsule_recovery_session_dev"]).to be_blank
    expect(account.reload.attributes.slice(*original.keys)).to eq(original)
    expect(account.user_emails.order(:id).pluck(:id, :email, :verified_at)).to eq(old_contacts)
    expect(code.reload.revoked_at).to be_present
    expect(older.reload.revoked_at).to be_present
    expect(PasswordRecoveryRequest.find_by!(completion_method: "two_emails").completed_at).to be_present
    expect(PasswordRecoveryNotification.count).to eq(2)
    expect(UserSession.where(user: account, revoked_at: nil)).to be_empty
    cookies["capsule_session_dev"] = old_session
    get "/api/v1/auth/me"
    expect(response).to have_http_status(:unauthorized)
    normal_login(emails.first)
    expect(response).to have_http_status(:unauthorized)
    normal_login(emails.first, PasswordRecoveryData::NEW_PASSWORD)
    expect(response).to have_http_status(:ok)
  end

  it "emite, substitui e consome código pessoal com e-mail verificado e senha" do
    normal_login(emails.first)
    csrf = cookies["capsule_csrf_dev"]
    id = ask_code(emails.first, prefix: "#{path}/code", csrf:)
    otp = delivered_code(id)
    fields = { challenge_id: id, code: otp, password: AuthenticationData::PASSWORD }
    post_json("#{path}/code", fields.merge(password: "senha incorreta"), csrf:)
    expect(response).to have_http_status(:unprocessable_content)
    post_json("#{path}/code", fields, csrf:)
    expect(response).to have_http_status(:created)
    first_value = response.parsed_body.fetch("recovery_code")
    expect(response.headers["Cache-Control"]).to eq("no-store")
    expect(PersonalRecoveryCode.current.sole.code_digest).to eq(Digest::SHA256.hexdigest(first_value))
    post_json("#{path}/code", fields, csrf:)
    expect(response).to have_http_status(:unprocessable_content)

    id = ask_code(emails.last, prefix: "#{path}/code", csrf:)
    post_json("#{path}/code", fields.merge(challenge_id: id, code: delivered_code(id)), csrf:)
    expect(response).to have_http_status(:created)
    second_value = response.parsed_body.fetch("recovery_code")
    expect(first_value).not_to eq(second_value)
    travel 61.seconds
    open_recovery(emails.first)
    post_json("#{path}/complete", { password: PasswordRecoveryData::NEW_PASSWORD, personal_code: second_value })
    expect(response).to have_http_status(:unprocessable_content)
    confirm_email(emails.first)
    post_json("#{path}/complete", { password: PasswordRecoveryData::NEW_PASSWORD, personal_code: first_value })
    expect(response).to have_http_status(:unprocessable_content)
    post_json("#{path}/complete", { password: PasswordRecoveryData::NEW_PASSWORD, personal_code: second_value })
    expect(response).to have_http_status(:no_content)
    expect(PersonalRecoveryCode.current).to be_empty
    expect(PersonalRecoveryCode.find_by!(code_digest: Digest::SHA256.hexdigest(second_value)).consumed_at).to be_present
  end

  it "admite contacts_verified pelo contexto restrito e mantém o bloqueio comercial" do
    user, session, token, csrf = complete_registration_fixture
    cookies["capsule_registration_session_dev"] = token
    email, other = user.user_emails.order(:email).pluck(:email)
    id = ask_code(email, prefix: "#{path}/code", csrf:)
    post_json("#{path}/code", { challenge_id: id, code: delivered_code(id), password: AuthenticationData::PASSWORD }, csrf:)
    expect(response).to have_http_status(:created)
    before = user.registration_completed_at
    travel 61.seconds
    open_recovery(email)
    confirm_email(email)
    confirm_email(other)
    post_json("#{path}/complete", { password: PasswordRecoveryData::NEW_PASSWORD })
    expect(response).to have_http_status(:no_content)
    expect(session.reload.revoked_at).to be_present
    expect(user.reload).to have_attributes(registration_status: "contacts_verified", registration_completed_at: before)
    normal_login(email, PasswordRecoveryData::NEW_PASSWORD)
    expect(response).to have_http_status(:unauthorized)
    post_json("/api/v1/registration/resume", { email: email, password: PasswordRecoveryData::NEW_PASSWORD }, csrf: nil)
    expect(response).to have_http_status(:ok)
  end

  it "uniformiza a abertura e a emissão para conta inelegível, desconhecida e elegível" do
    pending = create_verification_account(Registration::Flow.new(Authentication::Configuration.new))[1].user.user_emails.first
    addresses = [ pending.email, "inexistente@example.invalid", emails.first ]
    bodies = addresses.map do |email|
      open_recovery(email)
      expect(response.headers["Cache-Control"]).to eq("no-store")
      expect(response.headers["Set-Cookie"].to_s.downcase).to include("capsule_recovery_session_dev", "httponly")
      expect(PasswordRecoveryRequest.last.user_id).to be_nil
      response.parsed_body
    end
    expect(bodies.uniq).to eq([ { "status" => "accepted" } ])
    expect(ContactVerificationChallenge.count).to eq(0)
    open_recovery(pending.email)
    fake = ask_code(pending.email)
    expect(ContactVerificationChallenge.exists?(fake)).to be false
    post_json("#{path}/challenges/#{fake}/confirm", { code: "000000" })
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_recovery_proof")

    open_recovery(emails.first)
    confirm_email(emails.first)
    foreign = eligible_user.user_emails.first.email
    expect(ContactVerificationChallenge.exists?(ask_code(foreign))).to be false
  end

  it "restringe cookies, origem, CSRF, preflight e campos sensíveis" do
    open_recovery(emails.first)
    post_json("#{path}/challenges", { email: emails.first }, csrf: nil)
    expect(response).to have_http_status(:forbidden)
    post_json("#{path}/challenges", { email: emails.first }, headers: request_headers.merge("Origin" => "http://localhost:3999"))
    expect(response).to have_http_status(:forbidden)
    post_json("#{path}/code/challenges", { email: emails.first })
    expect(response).to have_http_status(:unauthorized)
    get "/api/v1/auth/me"
    expect(response).to have_http_status(:unauthorized)
    get "/api/v1/registration/me"
    expect(response).to have_http_status(:unauthorized)
    options "#{path}/challenges", headers: { "Origin" => AuthenticationData::ORIGIN,
      "Access-Control-Request-Method" => "POST", "Access-Control-Request-Headers" => "Content-Type, X-CSRF-Token" }
    expect(response).to have_http_status(:no_content)

    post_json("#{path}/complete", { password: PasswordRecoveryData::NEW_PASSWORD, personal_code: nil, user_id: account.id })
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.request.filtered_parameters.keys).not_to include("password", "personal_code")
    allow(ENV).to receive(:[]).with("PASSWORD_RECOVERY_ENABLED").and_return("false")
    post_json(path, { email: emails.first })
    expect(response).to have_http_status(:not_found)
  end

  it "aplica limites, expiração, reenvio e separação de finalidades" do
    travel_to(Time.utc(2026, 12, 11, 8, 0, 0))
    allow(ContactVerification::Code).to receive(:generate).and_return("071209")
    open_recovery(emails.first)
    first = ask_code(emails.first)
    expect(delivered_code(first)).to eq("071209")
    expect(ContactVerificationChallenge.exists?(ask_code(emails.first))).to be false
    travel 61.seconds
    second = ask_code(emails.first)
    delivered_code(second)
    post_json("#{path}/challenges/#{first}/confirm", { code: "071209" })
    expect(response).to have_http_status(:unprocessable_content)
    5.times { post_json("#{path}/challenges/#{second}/confirm", { code: "000000" }) }
    expect(ContactVerificationChallenge.find(second)).to have_attributes(attempts_count: 5, revoked_at: be_present)
    travel 61.seconds
    third = ask_code(emails.first)
    delivered_code(third)
    normal_login(emails.first)
    post_json("#{path}/code", { challenge_id: third, code: "071209", password: AuthenticationData::PASSWORD },
      csrf: cookies["capsule_csrf_dev"])
    expect(response).to have_http_status(:unprocessable_content)
    travel 601.seconds
    post_json("#{path}/challenges/#{third}/confirm", { code: "071209" })
    expect(response).to have_http_status(:unprocessable_content)
    4.times { open_recovery(emails.first) }
    post_json(path, { email: emails.first })
    expect(response).to have_http_status(:too_many_requests)
    expect(response.headers["Retry-After"].to_i).to be_positive
    travel 1801.seconds
    post_json("#{path}/challenges", { email: emails.first })
    expect(response).to have_http_status(:unauthorized)
  end
end
