require "rails_helper"
require_relative "../support/contact_verification_data"

RSpec.describe "Verificação cadastral de contatos", type: :request do
  include ContactVerificationData
  include ActiveSupport::Testing::TimeHelpers

  let(:registration) { Registration::Flow.new(Authentication::Configuration.new) }
  let(:path) { "/api/v1/registration/verifications" }
  let(:headers) { { "Origin" => AuthenticationData::ORIGIN, "Content-Type" => "application/json" } }
  let(:email) { account.user_emails.first }
  let(:account) { establish_session }

  before do
    host! "localhost"
    stub_verification_environment
    @deliveries = []
    allow(ContactVerification::SimulatedDelivery).to receive(:deliver).and_wrap_original do |original, **message|
      @deliveries << message
      original.call(**message)
    end
  end

  def establish_session
    _, session, token, csrf = create_verification_account(registration)
    cookies["capsule_registration_session_dev"] = token
    @csrf = csrf
    session.user
  end

  def submit(endpoint, body, csrf: @csrf, origin: AuthenticationData::ORIGIN)
    post endpoint, params: JSON.generate(body), headers: headers.merge("Origin" => origin, "X-CSRF-Token" => csrf)
  end

  def request_code(contact, channel = "email")
    submit(path, { channel: channel, contact_id: contact.id })
    expect(response).to have_http_status(:accepted)
    response.parsed_body.dig("verification", "id")
  end

  def confirm_code(id, code)
    submit("#{path}/#{id}/confirm", { code: code })
  end

  def deliver(id)
    ContactVerificationDeliveryJob.perform_now(id)
    @deliveries.last.fetch(:code)
  end

  it "verifica cada contato, preserva o contexto restrito e bloqueia login normal após a conclusão" do
    contacts = account.user_emails.map { |contact| [ contact, "email" ] } + [ [ account.user_phone, "whatsapp" ] ]
    contacts.each_with_index do |(contact, channel), index|
      id = request_code(contact, channel)
      expect(response.headers["Cache-Control"]).to eq("no-store")
      expect(response.parsed_body.fetch("verification").keys).to contain_exactly("id", "expires_at")
      code = deliver(id)
      expect(@deliveries.last.fetch(:channel)).to eq(channel)
      confirm_code(id, code)
      expect(response).to have_http_status(:ok)
      expect(response.request.filtered_parameters).not_to include("code")
      expect(contact.reload.verified_at).to be_present
      expect(account.reload.registration_completed_at.present?).to eq(index == 2)
    end
    expect(account.registration_status).to eq("contacts_verified")
    token = cookies["capsule_registration_session_dev"]
    get "/api/v1/registration/me"
    expect(response.parsed_body.dig("registration", "status")).to eq("contacts_verified")
    expect(response.parsed_body.dig("registration", "contacts", "emails")).to all(include("verified" => true))
    login = { email: email.email, password: AuthenticationData::PASSWORD }
    login_headers = headers.merge("X-Capsule-Client" => "web")
    post "/api/v1/auth/login", params: JSON.generate(login), headers: login_headers
    expect(response).to have_http_status(:unauthorized)
    expect(UserSession.count).to eq(0)
    expect(cookies["capsule_registration_session_dev"]).to eq(token)
    post "/api/v1/registration/resume", params: JSON.generate(login), headers: login_headers
    expect(response.parsed_body.dig("registration", "status")).to eq("contacts_verified")
    expect(cookies["capsule_registration_session_dev"]).not_to eq(token)
    submit(path, { channel: "email", contact_id: email.id }, csrf: cookies["capsule_registration_csrf_dev"])
    expect(response).to have_http_status(:conflict)
  end

  it "protege terceiros, origem, CSRF, finalidade de sessão e destinatário persistido" do
    foreign = create_verification_account(registration)[1].user.user_emails.first
    account
    foreign_target = { channel: "email", contact_id: foreign.id }
    submit(path, foreign_target, csrf: nil)
    expect(response).to have_http_status(:forbidden)
    submit(path, foreign_target, origin: "http://localhost:3999")
    expect(response).to have_http_status(:forbidden)
    submit(path, foreign_target)
    expect(response).to have_http_status(:not_found)
    submit(path, { channel: "email", contact_id: email.id, email: foreign.email })
    expect(response).to have_http_status(:unprocessable_content)
    id = request_code(email)
    code = deliver(id)
    other = establish_session
    confirm_code(id, code)
    expect(response).to have_http_status(:unprocessable_content)
    expect(ContactVerificationChallenge.find(id).attempts_count).to eq(0)
    expect(other.user_emails.where.not(verified_at: nil)).to be_empty
    cookies["capsule_session_dev"] = cookies["capsule_registration_session_dev"]
    cookies.delete("capsule_registration_session_dev")
    submit(path, foreign_target)
    expect(response).to have_http_status(:unauthorized)
  end

  it "respeita cooldown e cinco envios por hora, invalidando desafios anteriores" do
    id = request_code(email)
    code = deliver(id)
    submit(path, { channel: "email", contact_id: email.id })
    expect(response).to have_http_status(:too_many_requests)
    expect(response.headers["Retry-After"].to_i).to be_between(1, 60)
    newer = nil
    4.times do
      travel 61.seconds
      newer = request_code(email)
      expect(newer).not_to eq(id)
    end
    expect(ContactVerificationChallenge.find(id).revoked_at).to be_present
    expect(ContactVerificationChallenge.open.sole.id).to eq(newer)
    confirm_code(id, code)
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_verification")
    travel 61.seconds
    submit(path, { channel: "email", contact_id: email.id })
    expect(response).to have_http_status(:too_many_requests)
    expect(ContactVerificationChallenge.count).to eq(5)
  end

  it "preserva zeros, limita erros e rejeita códigos consumidos ou expirados" do
    allow(SecureRandom).to receive(:random_number).and_call_original
    allow(SecureRandom).to receive(:random_number).with(1_000_000).and_return(42)
    id = request_code(email)
    expect(deliver(id)).to eq("000042")
    confirm_code(id, 42)
    expect(response).to have_http_status(:unprocessable_content)
    expect(ContactVerificationChallenge.find(id).attempts_count).to eq(0)
    5.times do
      confirm_code(id, "000043")
      expect(response.parsed_body.dig("error", "code")).to eq("invalid_verification")
    end
    confirm_code(id, "000042")
    expect(ContactVerificationChallenge.find(id)).to have_attributes(attempts_count: 5, consumed_at: nil)
    expect(email.reload.verified_at).to be_nil

    travel 61.seconds
    id = request_code(email)
    deliver(id)
    confirm_code(id, "000042")
    expect(response).to have_http_status(:ok)
    confirm_code(id, "000042")
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_verification")

    id = request_code(account.user_phone, "whatsapp")
    deliver(id)
    travel 601.seconds
    confirm_code(id, "000042")
    expect(response).to have_http_status(:unprocessable_content)
    expect(account.user_phone.reload.verified_at).to be_nil
  end

  it "invalida desafios de e-mail removido e do WhatsApp substituído com o mesmo UUID" do
    mail_id = request_code(email)
    phone = account.user_phone
    phone_id = request_code(phone, "whatsapp")
    code = deliver(phone_id)
    preserved = account.user_emails.where.not(id: email.id).sole.email
    patch "/api/v1/registration/contacts",
      params: JSON.generate(version: 0, password: AuthenticationData::PASSWORD, emails: [ preserved, "novo@example.invalid" ],
        whatsapp: "+12025550102"), headers: headers.merge("X-CSRF-Token" => @csrf)
    expect(response).to have_http_status(:ok)
    @csrf = cookies["capsule_registration_csrf_dev"]
    expect(ContactVerificationChallenge.exists?(mail_id)).to be false
    expect(ContactVerificationChallenge.find(phone_id)).to have_attributes(delivery_payload: nil, revoked_at: be_present)
    expect(phone.reload).to have_attributes(verification_version: 1, verified_at: nil)
    confirm_code(phone_id, code)
    expect(response).to have_http_status(:unprocessable_content)
    expect(phone.reload.verified_at).to be_nil
    expect { ContactVerificationDeliveryJob.perform_now(mail_id) }.not_to change(@deliveries, :size)
  end

  it "aplica preflight, configuração fechada e opção explícita de habilitação" do
    options path, headers: { "Origin" => AuthenticationData::ORIGIN, "Access-Control-Request-Method" => "POST",
      "Access-Control-Request-Headers" => "Content-Type, X-CSRF-Token" }
    expect(response).to have_http_status(:no_content)
    expect(response.headers["Access-Control-Allow-Origin"]).to eq(AuthenticationData::ORIGIN)
    data = { channel: "email", contact_id: email.id }
    allow(ENV).to receive(:[]).with("CONTACT_VERIFICATION_HMAC_SECRET").and_return("")
    submit(path, data)
    expect(response).to have_http_status(:service_unavailable)
    allow(ENV).to receive(:[]).with("CONTACT_VERIFICATION_ENABLED").and_return("false")
    submit(path, data)
    expect(response).to have_http_status(:not_found)
    expect(response.headers["Cache-Control"]).to eq("no-store")
    expect(ContactVerificationChallenge.count).to eq(0)
  end
end
