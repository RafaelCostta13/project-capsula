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
    send_json(:post, path, { name: "Projeto sintético" }.merge(fields))
    expect(response).to have_http_status(:created)
    response.parsed_body.fetch("capsule")
  end

  def authorize_terms
    travel 30.seconds
    send_json(:post, "#{auth}/proofs", { password: AdministrationData::NEW_PASSWORD,
      purpose: "capsule_terms_update", totp: totp_for(actor.last) })
    expect(response).to have_http_status(:created)
    response.parsed_body.fetch("authorization_token")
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
    event = AdminAuditEvent.find_by!(correlation_id: response.headers.fetch("X-Admin-Correlation-ID"))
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
    values.each do |fields|
      send_json(:post, path, { name: "Rascunho sintético" }.merge(fields))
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
    travel_to(Time.utc(2026, 12, 12, 2, 59, 50))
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
    proof = authorize_terms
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
    proof = authorize_terms
    allow(AdminAuditEvent).to receive(:create!).and_raise(ActiveRecord::RecordInvalid)

    send_json(:post, path, { name: "Criação revertida" })
    expect(response).to have_http_status(:service_unavailable)
    send_json(:patch, "#{path}/#{capsule.fetch('id')}", { lock_version: 0, opening_date: future_date, authorization_token: proof })
    expect(response).to have_http_status(:service_unavailable)
    expect(Capsule.sole).to have_attributes(opening_date: nil, lock_version: 0)
    expect(AdminAuthContext.find_by!(purpose: "capsule_terms_update").consumed_at).to be_nil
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
