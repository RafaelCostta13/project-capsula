require "rails_helper"
require_relative "../support/administration_data"

RSpec.describe "Custódia de Capsule Keys", type: :request do
  include AdministrationData
  include ActiveSupport::Testing::TimeHelpers

  let(:actor) { enabled_admin(role: "capsule_publisher") }
  let(:capsule) { Capsule.create!(name: "Cápsula sintética", created_by_admin: actor.first) }
  let(:parameters) { CapsuleKeyParameter.create_for!(capsule) }
  let(:key) { "00" + "8c" * 31 }
  let(:payload) { JSON.parse(parameters.export_json).merge("capsule_key" => key) }
  let(:path) { "/api/v1/admin/capsules/#{capsule.id}/crypto/key" }
  let(:auth) { "/api/v1/admin/auth" }

  around do |example|
    Dir.mktmpdir do |directory|
      @kek_path = File.join(directory, "kek")
      @identity_path = File.join(directory, "identity")
      write_secret(@kek_path, "k" * 32)
      write_secret(@identity_path, "i" * 32)
      example.run
    end
  end

  before do
    host! "localhost"
    stub_administration
    stub_capsule_crypto
    allow(ENV).to receive(:[]).with("CAPSULE_KEK_FILE").and_return(@kek_path)
    allow(ENV).to receive(:[]).with("CAPSULE_KEY_IDENTITY_SECRET_FILE").and_return(@identity_path)
    allow(ENV).to receive(:[]).with("CAPSULE_KEK_ID").and_return("rf020-test")
    profile("admin")
    travel_to(Time.utc(2026, 12, 14, 12))
    secrets = CapsuleCryptography::CustodySecrets.new
    CapsuleKeyCustodyState.create!(id: 1, kek_id: secrets.kek_id, kek_check: secrets.kek_check, identity_check: secrets.identity_check)
    secrets.clear
  end

  after do
    allow(ApiProfile).to receive(:current).and_call_original
    Rails.application.reload_routes!
  end

  def write_secret(path, bytes)
    File.write(path, bytes, mode: "wb", perm: 0o600)
  end

  def profile(value)
    allow(ApiProfile).to receive(:current).and_return(value)
    Rails.application.reload_routes!
  end

  def send_json(url, body, csrf: cookies["capsule_admin_csrf_dev"], proof: nil, origin: AdministrationData::ORIGIN)
    post url, params: body.is_a?(String) ? body : JSON.generate(body), headers: {
      "Origin" => origin, "Content-Type" => "application/json", "X-Capsule-Client" => "web",
      "X-CSRF-Token" => csrf, "X-Admin-Authorization" => proof
    }.compact
  end

  def sign_in(account = actor)
    send_json("#{auth}/login", email_payload(account))
    expect(response).to have_http_status(:accepted)
    send_json("#{auth}/mfa", { totp: totp_for(account.last) }, csrf: cookies["capsule_admin_context_csrf_dev"])
    expect(response).to have_http_status(:ok)
  end

  def email_payload(account)
    { email: account.first.email, password: AdministrationData::NEW_PASSWORD }
  end

  def issue_proof(uuid = capsule.id, purpose: "capsule_key_provision")
    profile("admin")
    travel 30.seconds
    body = { purpose:, password: AdministrationData::NEW_PASSWORD, totp: totp_for(actor.last) }
    body[:capsule_uuid] = uuid if purpose == "capsule_key_provision"
    send_json("#{auth}/proofs", body)
    expect(response).to have_http_status(:created)
    response.parsed_body.fetch("authorization_token")
  end

  def submit(proof, body: payload, target: path, **options)
    profile("custody") unless ApiProfile.custody?
    send_json(target, body, proof:, **options)
  end

  it "consulta estado, provisiona com zero inicial, consome a prova e repete com autorização nova" do
    sign_in
    parameters
    get "#{path}/status"
    expect(response.parsed_body).to include("status" => "not_provisioned", "provisioned_at" => nil)
    proof = issue_proof
    submit(proof)
    expect(response).to have_http_status(:created)
    expect(response.headers["Cache-Control"]).to eq("no-store")
    expect(response.parsed_body.keys).to contain_exactly(*%w[capsule_uuid status crypto_version key_generation provisioned_at])
    expect(response.parsed_body).to include("status" => "provisioned_unconfirmed")
    record = CapsuleOperationalKey.sole
    event = AdminAuditEvent.find_by!(action: "capsule_key_provisioned")
    expect(event).to have_attributes(resource_id: capsule.id, admin_user_id: actor.first.id,
      correlation_id: response.headers.fetch("X-Admin-Correlation-ID"), field_changes: { "kek_id" => "rf020-test" })
    expect(record.wrapped_key.include?([ key ].pack("H*"))).to be false
    recovered = CapsuleCryptography::KeyCustody.recover(capsule.id) do |material|
      expect(material.with_bytes { |bytes| bytes.unpack1("H*") == key }).to be true
      expect(material.to_json).to eq("{}")
      expect(material.inspect).to eq("#<CapsuleCryptography::KeyCustody::RecoveredKey>")
      expect { Marshal.dump(material) }.to raise_error(TypeError)
      material
    end
    expect { recovered.with_bytes { raise "Liberou bytes" } }.to raise_error(CapsuleCryptography::KeyCustody::Unavailable)

    submit(proof)
    expect(response).to have_http_status(:forbidden)
    submit(issue_proof)
    expect(response).to have_http_status(:ok)
    expect(CapsuleOperationalKey.sole.attributes == record.attributes).to be true
    submit(issue_proof, body: payload.merge("capsule_key" => "7f" * 32))
    expect(response).to have_http_status(:conflict)

    profile("admin")
    get "#{path}/status"
    expect(response.parsed_body).to include("status" => "provisioned_unconfirmed")
  end

  it "rejeita reutilização em outra cápsula e divergências históricas" do
    sign_in
    submit(issue_proof)
    expect(response).to have_http_status(:created)
    other = Capsule.create!(name: "Outra cápsula", created_by_admin: actor.first)
    other_fields = JSON.parse(CapsuleKeyParameter.create_for!(other).export_json).merge("capsule_key" => key)
    other_path = "/api/v1/admin/capsules/#{other.id}/crypto/key"
    submit(issue_proof(other.id), target: other_path, body: other_fields)
    expect(response).to have_http_status(:conflict)
    expect(response.body).not_to include(capsule.id)
    submit(issue_proof, body: payload.merge("master_id" => "cápsula divergente"))
    expect(response).to have_http_status(:conflict)
    expect(CapsuleOperationalKey.count).to eq(1)
  end

  it "diferencia cápsula ausente e associação ausente" do
    sign_in
    missing = SecureRandom.uuid
    submit(issue_proof(missing), target: "/api/v1/admin/capsules/#{missing}/crypto/key")
    expect(response).to have_http_status(:not_found)
    legacy = Capsule.create!(name: "Cápsula legada", created_by_admin: actor.first)
    submit(issue_proof(legacy.id), body: payload, target: "/api/v1/admin/capsules/#{legacy.id}/crypto/key")
    expect(response).to have_http_status(:conflict)
    expect(response.parsed_body.dig("error", "code")).to eq("crypto_parameters_missing")
  end

  it "recusa UTF-8 inválido, BOM, duplicatas, corpo grande e tipos não canônicos" do
    sign_in
    proof = issue_proof
    json = JSON.generate(payload)
    [ "\uFEFF#{json}", "#{json}{}", "[]", json.sub(/\{/, '{"format_version":1,'), "{\"value\":\"\xff\"}".b ].each do |raw|
      submit(proof, body: raw)
      expect(response).to have_http_status(:bad_request)
    end
    submit(proof, body: json.b.ljust(4097))
    expect(response).to have_http_status(:content_too_large)
    [ payload.except("capsule_key"), payload.merge("master" => "forbidden"), payload.merge("kek" => "forbidden"),
      payload.merge("format_version" => 1.0), payload.merge("salt" => "AA" * 32),
      payload.merge("capsule_key" => "8C" * 32), payload.merge("capsule_key" => "0x#{key}"),
      payload.merge("capsule_key" => key[0, 63]), payload.merge("capsule_key" => "#{key} "),
      payload.merge("capsule_key" => [ key ].pack("H*").then { |bytes| Base64.strict_encode64(bytes) }) ].each do |invalid|
      submit(proof, body: invalid)
      expect(response).to have_http_status(:unprocessable_content)
    end
    submit(proof, body: json.b.ljust(4096))
    expect(response).to have_http_status(:created)
  end

  it "exige sessão completa, CSRF, origem e prova vinculada à operação e à cápsula" do
    submit(nil)
    expect(response).to have_http_status(:unauthorized)
    profile("admin")
    send_json("#{auth}/login", email_payload(actor))
    submit(nil)
    expect(response).to have_http_status(:unauthorized)
    profile("admin")
    send_json("#{auth}/mfa", { totp: totp_for(actor.last) }, csrf: cookies["capsule_admin_context_csrf_dev"])
    expect(response).to have_http_status(:ok)
    submit(nil)
    expect(response).to have_http_status(:forbidden)
    submit(issue_proof(purpose: "capsule_terms_update"))
    expect(response).to have_http_status(:forbidden)
    submit(issue_proof(SecureRandom.uuid))
    expect(response).to have_http_status(:forbidden)
    proof = issue_proof
    submit(proof, csrf: "invalido")
    expect(response).to have_http_status(:forbidden)
    allow(Rails.logger).to receive(:info).and_call_original
    submit(proof, origin: "https://example.invalid")
    expect(response).to have_http_status(:forbidden)
    correlation = response.headers.fetch("X-Admin-Correlation-ID")
    expect(Rails.logger).to have_received(:info).with(JSON.generate(action: "capsule_key_request_rejected",
      capsule_uuid: capsule.id, status: 403, correlation_id: correlation, occurred_at: Time.current.iso8601))
    travel(Administration::Configuration.context_ttl + 1.second)
    submit(proof)
    expect(response).to have_http_status(:forbidden)
    expect(CapsuleOperationalKey.count).to eq(0)
  end

  it "restringe a permissão aos publicadores e isola as rotas por perfil" do
    sign_in(enabled_admin(role: "capsule_operator"))
    get "#{path}/status"
    expect(response).to have_http_status(:forbidden)
    travel 30.seconds
    send_json("#{auth}/proofs", { purpose: "capsule_key_provision", capsule_uuid: capsule.id,
      password: AdministrationData::NEW_PASSWORD, totp: totp_for(actor.last) })
    expect(response).to have_http_status(:forbidden)
    post path
    expect(response).to have_http_status(:not_found)

    profile("public")
    post path
    expect(response).to have_http_status(:not_found)
    get "#{path}/status"
    expect(response).to have_http_status(:not_found)
    profile("custody")
    get "#{path}/status"
    expect(response).to have_http_status(:not_found)
    get "#{auth}/me"
    expect(response).to have_http_status(:not_found)
  end

  it "recusa segredos trocados e recupera após restauração dos arquivos" do
    sign_in
    submit(issue_proof)
    expect(response).to have_http_status(:created)
    protected_value = CapsuleOperationalKey.sole.wrapped_key
    proof = issue_proof
    File.binwrite(@kek_path, "x" * 32)
    submit(proof)
    expect(response).to have_http_status(:service_unavailable)
    expect { CapsuleCryptography::KeyCustody.recover(capsule.id) { raise "Liberou bytes" } }
      .to raise_error(CapsuleCryptography::KeyCustody::Unavailable)
    File.binwrite(@kek_path, "k" * 32)
    File.binwrite(@identity_path, "x" * 32)
    submit(proof)
    expect(response).to have_http_status(:service_unavailable)
    File.binwrite(@identity_path, "i" * 32)
    submit(proof)
    expect(response).to have_http_status(:ok)
    expect(CapsuleOperationalKey.sole.wrapped_key == protected_value).to be true
  end

  it "reverte a escrita e mantém a prova em falhas de encapsulamento, persistência e auditoria" do
    sign_in
    proof = issue_proof
    allow_any_instance_of(CapsuleCryptography::CustodySecrets).to receive(:wrap).and_raise(CapsuleCryptography::KeyCustody::Unavailable)
    submit(proof)
    expect(response).to have_http_status(:service_unavailable)
    expect(CapsuleOperationalKey.count).to eq(0)

    allow_any_instance_of(CapsuleCryptography::CustodySecrets).to receive(:wrap).and_call_original
    allow_any_instance_of(CapsuleCryptography::KeyCustody).to receive(:persist!).and_raise(ActiveRecord::StatementInvalid)
    submit(proof)
    expect(response).to have_http_status(:service_unavailable)
    expect(CapsuleOperationalKey.count).to eq(0)

    allow_any_instance_of(CapsuleCryptography::KeyCustody).to receive(:persist!).and_call_original
    allow(AdminAuditEvent).to receive(:create!).and_wrap_original do |method, **attributes|
      raise ActiveRecord::StatementInvalid if attributes[:action] == "capsule_key_provisioned"

      method.call(**attributes)
    end
    submit(proof)
    expect(response).to have_http_status(:service_unavailable)
    expect(CapsuleOperationalKey.count).to eq(0)
    expect(AdminAuthContext.find_by!(purpose: "capsule_key_provision").consumed_at).to be_nil
  end
end
