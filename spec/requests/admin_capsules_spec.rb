require "rails_helper"
require_relative "../support/administration_data"

RSpec.describe "Cápsulas administrativas", type: :request do
  include AdministrationData
  include ActiveSupport::Testing::TimeHelpers

  let(:path) { "/api/v1/admin/capsules" }
  let(:auth) { "/api/v1/admin/auth" }
  let(:actor) { enabled_admin(role: "capsule_operator") }
  let(:future_date) { "2026-12-12" }

  before do
    host! "localhost"
    stub_administration
    stub_capsule_crypto
    Rails.application.reload_routes!
    travel_to(Time.utc(2026, 12, 12, 2))
  end

  after do
    allow(ApiProfile).to receive(:current).and_call_original
    Rails.application.reload_routes!
  end

  def send_json(method, url, body, csrf: "capsule_admin_csrf_dev")
    public_send(method, url, params: JSON.generate(body), headers: {
      "Origin" => AdministrationData::ORIGIN, "Content-Type" => "application/json",
      "X-Capsule-Client" => "web", "X-CSRF-Token" => cookies[csrf]
    })
  end

  def sign_in(admin, _, secret)
    send_json(:post, "#{auth}/login", { email: admin.email, password: AdministrationData::NEW_PASSWORD })
    expect(response).to have_http_status(:accepted)
    send_json(:post, "#{auth}/mfa", { totp: totp_for(secret) }, csrf: "capsule_admin_context_csrf_dev")
    expect(response).to have_http_status(:ok)
  end

  def create_capsule(**fields)
    send_json(:post, path, { name: "Projeto sintético", authorization_token: authorize("capsule_create") }.merge(fields))
    expect(response).to have_http_status(:created)
    response.parsed_body.fetch("capsule")
  end

  def authorize(purpose, uuid = nil)
    travel 30.seconds
    send_json(:post, "#{auth}/proofs", { password: AdministrationData::NEW_PASSWORD,
      purpose:, totp: totp_for(actor.last) }.merge(uuid ? { capsule_uuid: uuid } : {}))
    expect(response).to have_http_status(:created)
    response.parsed_body.fetch("authorization_token")
  end

  it "rejeita criação sem prova, com finalidade errada e com prova já consumida" do
    sign_in(*actor)
    body = { name: "Rascunho com prova" }
    send_json(:post, path, body)
    expect(response).to have_http_status(:forbidden)
    wrong = authorize("capsule_update", SecureRandom.uuid)
    send_json(:post, path, body.merge(authorization_token: wrong))
    expect(response).to have_http_status(:forbidden)
    proof = authorize("capsule_create")
    send_json(:post, path, body.merge(authorization_token: proof))
    expect(response).to have_http_status(:created)
    id = response.parsed_body.dig("capsule", "id")
    send_json(:post, path, body.merge(authorization_token: proof))
    expect(response).to have_http_status(:forbidden)

    send_json(:patch, "#{path}/#{id}", { name: "Outra cápsula", lock_version: 0, authorization_token: wrong })
    expect(response).to have_http_status(:forbidden)
    expect(Capsule.sole.name).to eq("Rascunho com prova")
  end

  it "recusa senha incorreta, TOTP repetido e prova vencida de criação" do
    sign_in(*actor)
    credentials = { purpose: "capsule_create", password: AdministrationData::NEW_PASSWORD, totp: totp_for(actor.last) }
    send_json(:post, "#{auth}/proofs", credentials)
    expect(response).to have_http_status(:unauthorized)
    travel 30.seconds
    send_json(:post, "#{auth}/proofs", credentials.merge(password: "Senha incorreta sintética", totp: totp_for(actor.last)))
    expect(response).to have_http_status(:unauthorized)
    proof = authorize("capsule_create")
    travel 300.seconds
    send_json(:post, path, { name: "Prova expirada", authorization_token: proof })
    expect(response).to have_http_status(:forbidden)
    expect(Capsule.count).to be_zero
  end

  it "cria rascunhos incompletos ou com preço exato, autoria da sessão e auditoria correlacionada" do
    sign_in(*actor)
    draft = create_capsule
    expect(draft).to include("state" => "draft", "created_by_admin_id" => actor.first.id,
      "opening_date" => nil, "price_cents" => nil, "currency" => nil, "lock_version" => 0)
    capsule = create_capsule(description: "Texto simples", opening_date: future_date, price_cents: Capsule::MAX_INTEGER, currency: "BRL")
    expect(Capsule.find(capsule.fetch("id"))).to have_attributes(price_cents: Capsule::MAX_INTEGER, opening_date: Date.iso8601(future_date))
    expect(capsule.keys).to contain_exactly(*%w[id name description opening_date price_cents currency state lock_version
      created_by_admin_id created_at updated_at first_published_at last_participation_date cover publication_issues commercially_available])
    event = AdminAuditEvent.find_by!(action: "capsule_created", correlation_id: response.headers.fetch("X-Admin-Correlation-ID"))
    expect(event).to have_attributes(action: "capsule_created", admin_user: actor.first, resource_id: capsule.fetch("id"))
    expect(event.field_changes).to include("price_cents" => [ nil, Capsule::MAX_INTEGER ], "state" => [ nil, "draft" ])
  end

  it "recusa datas inválidas ou passadas no calendário paulista, preços ambíguos e campos reservados" do
    sign_in(*actor)
    values = [ { name: "" }, { name: 123 }, { description: "<i>texto</i>" }, { opening_date: "2026-12-11" },
      { opening_date: "2027-02-29" }, { opening_date: "2027-1-01" }, { opening_date: false },
      { price_cents: 1.0, currency: "BRL" }, { price_cents: "100", currency: "BRL" }, { price_cents: -1 },
      { price_cents: 0 }, { price_cents: 2**63, currency: "BRL" }, { price_cents: 1 }, { currency: "USD" },
      { created_by_admin_id: actor.first.id }, { state: "draft" }, { lock_version: 0 } ]
    proof = authorize("capsule_create")
    values.each do |fields|
      send_json(:post, path, { name: "Rascunho sintético", authorization_token: proof }.merge(fields))
      expect(response.status).to eq(422), fields.inspect
    end
    expect(Capsule.count).to eq(0)
  end

  it "lista com busca literal, filtros e desempate estável, e consulta por UUID" do
    sign_in(*actor)
    matching = 2.times.map { create_capsule(name: "Oficina 100%", opening_date: future_date).fetch("id") }.sort
    create_capsule(name: "Oficina 1000", opening_date: future_date)
    create_capsule(name: "Oficina 100%")
    query = "q=oficina+100%25&state=draft&opening_date=#{future_date}&sort=name&direction=asc&per_page=1"
    get "#{path}?#{query}"
    expect(response.parsed_body.fetch("pagination")).to eq("page" => 1, "per_page" => 1, "has_more" => true)
    expect(response.parsed_body.fetch("capsules").pluck("id")).to eq(matching.first(1))
    get "#{path}?#{query}&page=2"
    expect(response.parsed_body.fetch("pagination").fetch("has_more")).to be false
    expect(response.parsed_body.fetch("capsules").pluck("id")).to eq(matching.last(1))
    get "#{path}/#{matching.first}"
    expect(response.parsed_body.dig("capsule", "id")).to eq(matching.first)
    get "#{path}/#{SecureRandom.uuid}"
    expect(response).to have_http_status(:not_found)
    get "#{path}/not-a-uuid"
    expect(response).to have_http_status(:not_found)

    %w[sort=price_cents per_page=101 page=0 direction=random state=opened].each do |invalid|
      get "#{path}?#{invalid}"
      expect(response).to have_http_status(:unprocessable_content)
    end
    get "#{path}?page=1&page=2"
    expect(response).to have_http_status(:bad_request)
  end

  it "exige versão atual, impede edição de campos imutáveis e preserva abertura vencida em edição cadastral" do
    travel_to(Time.utc(2026, 12, 12, 2, 59, 20))
    sign_in(*actor)
    capsule = create_capsule(opening_date: future_date, price_cents: 100, currency: "BRL")
    url = "#{path}/#{capsule.fetch('id')}"
    travel 20.seconds
    [ :id, :created_by_admin_id, :created_at, :state ].each do |field|
      send_json(:patch, url, { lock_version: 0, field => capsule[field.to_s] })
      expect(response).to have_http_status(:unprocessable_content)
    end

    send_json(:patch, url, { lock_version: "0", name: "Outro nome" })
    expect(response).to have_http_status(:unprocessable_content)
    send_json(:patch, url, { lock_version: 0, name: "Outro nome" }, csrf: "ausente")
    expect(response).to have_http_status(:forbidden)
    send_json(:patch, url, { lock_version: 0, name: "Outro nome" })
    expect(response).to have_http_status(:forbidden)
    proof = authorize("capsule_update", capsule.fetch("id"))
    send_json(:patch, url, { lock_version: 0, name: "Outro nome", authorization_token: proof })
    expect(response.parsed_body.fetch("capsule")).to include("name" => "Outro nome", "lock_version" => 1, "opening_date" => future_date)
    send_json(:patch, url, { lock_version: 0, name: "Perdida" })
    expect(response).to have_http_status(:conflict)
    expect(Capsule.sole.name).to eq("Outro nome")
    expect(AdminAuditEvent.where(action: "capsule_updated").sole.field_changes).to eq("name" => [ "Projeto sintético", "Outro nome" ], "lock_version" => [ 0, 1 ])
  end

  it "exige prova de senha e TOTP, vincula à sessão e recusa reuso em mudanças sensíveis" do
    sign_in(*actor)
    capsule = create_capsule(opening_date: future_date, price_cents: 100, currency: "BRL")
    url = "#{path}/#{capsule.fetch('id')}"
    send_json(:patch, url, { lock_version: 0, opening_date: nil })
    expect(response).to have_http_status(:forbidden)
    proof = authorize("capsule_update", capsule.fetch("id"))
    first_session = %w[capsule_admin_session_dev capsule_admin_csrf_dev].to_h { |key| [ key, cookies[key] ] }
    travel 30.seconds
    sign_in(*actor)
    send_json(:patch, url, { lock_version: 0, opening_date: nil, authorization_token: proof })
    expect(response).to have_http_status(:forbidden)
    first_session.each { |key, value| cookies[key] = value }

    send_json(:patch, url, { lock_version: 0, opening_date: nil, price_cents: 200, authorization_token: proof })
    expect(response).to have_http_status(:ok)
    expect(AdminAuditEvent.where(action: "capsule_updated").sole.field_changes)
      .to eq("opening_date" => [ future_date, nil ], "price_cents" => [ 100, 200 ], "lock_version" => [ 0, 1 ])
    send_json(:patch, url, { lock_version: 1, price_cents: 300, authorization_token: proof })
    expect(response).to have_http_status(:forbidden)
    expect(Capsule.sole.price_cents).to eq(200)
  end

  it "reverte mutações e consumo da prova quando a auditoria obrigatória falha" do
    sign_in(*actor)
    capsule = create_capsule
    proof = authorize("capsule_update", capsule.fetch("id"))
    create_proof = authorize("capsule_create")
    allow(AdminAuditEvent).to receive(:create!).and_raise(ActiveRecord::RecordInvalid)

    send_json(:post, path, { name: "Criação revertida", authorization_token: create_proof })
    expect(response).to have_http_status(:service_unavailable)
    send_json(:patch, "#{path}/#{capsule.fetch('id')}", { lock_version: 0, opening_date: future_date, authorization_token: proof })
    expect(response).to have_http_status(:service_unavailable)
    expect(Capsule.sole).to have_attributes(opening_date: nil, lock_version: 0)
    expect(AdminAuthContext.find_by!(purpose: "capsule_update").consumed_at).to be_nil
    expect(AdminAuthContext.find_by!(token_digest: Authentication::SessionToken.digest(create_proof)).consumed_at).to be_nil
  end

  it "consulta e exporta o JSON RF008 histórico mesmo após edição e remoção da configuração" do
    sign_in(*actor)
    create_proof = authorize("capsule_create")
    salt = "\x00".b + "\xff".b * 31
    allow(SecureRandom).to receive(:random_bytes).and_call_original
    allow(SecureRandom).to receive(:random_bytes).with(32).and_return(salt)
    send_json(:post, path, { name: "Projeto sintético", authorization_token: create_proof })
    expect(response).to have_http_status(:created)
    capsule = response.parsed_body.fetch("capsule")
    allow(SecureRandom).to receive(:random_bytes).with(32).and_call_original
    expect(capsule.fetch("commercially_available")).to be false
    url = "#{path}/#{capsule.fetch('id')}"
    expected = { "format_version" => 1, "environment" => "DEV", "master_id" => "cápsula-test-sintética",
      "capsule_uuid" => capsule.fetch("id"), "salt" => salt.unpack1("H*"), "crypto_version" => 1, "key_generation" => 1 }
    expect(CapsuleKeyParameter.sole).to have_attributes(salt:, created_at: Time.current)

    get "#{url}/crypto/parameters"
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to eq(expected)

    stub_capsule_crypto(master_id: nil)
    send_json(:patch, url, { name: "Nome atualizado", lock_version: 0, authorization_token: authorize("capsule_update", capsule.fetch("id")) })
    expect(response).to have_http_status(:ok)
    get "#{url}/crypto/parameters/export"
    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("application/json")
    expect(response.headers["Content-Disposition"]).to start_with("attachment; filename=\"capsule-#{capsule.fetch('id')}-g1.json\"")
    expect(response.headers["Cache-Control"]).to eq("no-store")
    expect(response.body).to eq(JSON.generate(expected))
    expect(response.body.bytesize).to be <= 4096

    events = AdminAuditEvent.where(resource_id: capsule.fetch("id"), action: %w[capsule_parameters_created capsule_parameters_exported])
    expect(events.count).to eq(2)
    expect(events).to all(have_attributes(admin_user: actor.first, outcome: "success", field_changes: nil))
  end

  it "reverte cápsulas quando a configuração está indisponível ou ocorre uma colisão de salt" do
    sign_in(*actor)
    first = create_capsule
    original = CapsuleKeyParameter.sole
    stub_capsule_crypto(master_id: nil)
    send_json(:post, path, { name: "Falha de configuração", authorization_token: authorize("capsule_create") })
    expect(response).to have_http_status(:service_unavailable)

    stub_capsule_crypto(master_id: "outro-rótulo-test")
    allow(SecureRandom).to receive(:random_bytes).and_call_original
    allow(SecureRandom).to receive(:random_bytes).with(32).and_return(original.salt)
    proof = authorize("capsule_create")
    send_json(:post, path, { name: "Colisão sintética", authorization_token: proof })
    expect(AdminAuthContext.find_by!(token_digest: Authentication::SessionToken.digest(proof)).consumed_at).to be_nil
    expect(response).to have_http_status(:service_unavailable)
    expect(response.parsed_body.dig("error", "code")).to eq("capsule_parameters_unavailable")
    expect(Capsule.sole.id).to eq(first.fetch("id"))
    expect(CapsuleKeyParameter.sole.attributes).to eq(original.attributes)
    failures = AdminAuditEvent.where(action: "capsule_parameters_failed")
    expect(failures.count).to eq(2)
    expect(failures).to all(have_attributes(admin_user: actor.first, outcome: "failure", field_changes: nil))
    expect(failures.pluck(:resource_id).uniq.size).to eq(2)
  end

  it "registra cápsulas antigas explicitamente, preserva todos os dados e devolve o mesmo resultado na repetição" do
    sign_in(*actor)
    legacy = Capsule.create!(created_by_admin: actor.first, name: "Legada", price_cents: 100, currency: "BRL")
    original = legacy.attributes
    url = "#{path}/#{legacy.id}/crypto/parameters"
    [ url, "#{url}/export" ].each do |endpoint|
      get endpoint
      expect(response).to have_http_status(:conflict)
      expect(response.parsed_body.dig("error", "code")).to eq("capsule_parameters_missing")
    end
    expect(legacy.key_parameters).to be_nil
    send_json(:post, url, {}, csrf: "ausente")
    expect(response).to have_http_status(:forbidden)
    send_json(:post, url, {})
    expect(response).to have_http_status(:forbidden)
    send_json(:post, url, { authorization_token: authorize("capsule_params_backfill", legacy.id) })
    expect(response).to have_http_status(:ok)
    inserted = response.parsed_body
    stub_capsule_crypto(master_id: "mudança-test")
    send_json(:post, url, { authorization_token: authorize("capsule_params_backfill", legacy.id) })
    expect(response.parsed_body).to eq(inserted)
    expect(legacy.reload.attributes).to eq(original)
    expect(AdminAuditEvent.where(action: "capsule_parameters_backfilled").sole).to have_attributes(resource_id: legacy.id)
    create_capsule
    expect(CapsuleKeyParameter.where(master_id: "mudança-test").sole.salt).not_to eq(legacy.key_parameters.salt)
  end

  it "recusa cadastro legado quando a auditoria indica histórico criptográfico" do
    sign_in(*actor)
    legacy = Capsule.create!(created_by_admin: actor.first, name: "Legada")
    Administration::Audit.new.record("capsule_parameters_exported", admin: actor.first, resource: legacy)
    send_json(:post, "#{path}/#{legacy.id}/crypto/parameters", { authorization_token: authorize("capsule_params_backfill", legacy.id) })
    expect(response).to have_http_status(:conflict)
    expect(legacy.key_parameters).to be_nil
  end

  it "recusa cadastro legado na presença de compromisso comercial" do
    sign_in(*actor)
    legacy = Capsule.create!(created_by_admin: actor.first, name: "Legada")
    user = User.create!(name: "Titular sintético")
    # Emula um compromisso legado no banco transitório da spec, que só admite rascunhos.
    Deposit.with_connection { |db| db.execute("ALTER TABLE public.deposits DROP CONSTRAINT deposit_draft_status") }
    Deposit.insert_all!([ { user_id: user.id, capsule_id: legacy.id, status: "paid" } ])

    send_json(:post, "#{path}/#{legacy.id}/crypto/parameters", { authorization_token: authorize("capsule_params_backfill", legacy.id) })
    expect(response).to have_http_status(:conflict)
    expect(legacy.key_parameters).to be_nil
  end

  it "exige MFA e permissão nas duas leituras, resolve 404 e não monta as rotas no perfil público" do
    endpoints = %w[parameters parameters/export].map { |suffix| "#{path}/#{SecureRandom.uuid}/crypto/#{suffix}" }
    endpoints.each do |url|
      get url
      expect(response).to have_http_status(:unauthorized)
    end
    send_json(:post, "#{auth}/login", { email: actor.first.email, password: AdministrationData::NEW_PASSWORD })
    expect(response).to have_http_status(:accepted)
    endpoints.each do |url|
      get url
      expect(response).to have_http_status(:unauthorized)
    end
    sign_in(*enabled_admin(role: "identity_reader"))
    endpoints.each do |url|
      get url
      expect(response).to have_http_status(:forbidden)
    end
    sign_in(*actor)
    endpoints.each do |url|
      get url
      expect(response).to have_http_status(:not_found)
    end
    allow(ApiProfile).to receive(:current).and_return("public")
    Rails.application.reload_routes!
    expect(Rails.application.routes.routes.map { |route| route.path.spec.to_s }.grep(%r{/crypto/parameters})).to be_empty
    endpoints.each do |url|
      get url
      expect(response).to have_http_status(:not_found)
    end
  end

  it "nega sessão ausente, papéis antigos, exclusão e todas as rotas no perfil público" do
    get path
    expect(response).to have_http_status(:unauthorized)
    sign_in(*enabled_admin(role: "security_operator"))
    get path
    expect(response).to have_http_status(:forbidden)
    send_json(:post, path, { name: "Negada" })
    expect(response).to have_http_status(:forbidden)
    send_json(:patch, "#{path}/#{SecureRandom.uuid}", { lock_version: 0, name: "Negada" })
    expect(response).to have_http_status(:forbidden)
    send_json(:delete, "#{path}/#{SecureRandom.uuid}", {})
    expect(response).to have_http_status(:not_found)

    allow(ApiProfile).to receive(:current).and_return("public")
    Rails.application.reload_routes!
    expect(Rails.application.routes.routes.none? { |route| route.path.spec.to_s.start_with?(path) }).to be true
    get path
    expect(response).to have_http_status(:not_found)
    send_json(:post, path, { name: "Negada" })
    expect(response).to have_http_status(:not_found)
  end
end
