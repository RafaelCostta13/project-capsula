require "rails_helper"
require_relative "../support/authentication_data"

RSpec.describe "Depósitos individuais", type: :request do
  include AuthenticationData
  include ActiveSupport::Testing::TimeHelpers

  let(:path) { "/api/v1/deposits" }
  let(:author) { AdminUser.create!(name: "Autor sintético", email: "deposits@example.invalid") }
  let(:owner) { eligible_user }
  let(:capsule) { create_capsule }

  before do
    host! "localhost"
    travel_to(Time.utc(2026, 12, 12, 2))
    configuration = Authentication::Configuration.new(env: authentication_environment)
    allow(Authentication::Configuration).to receive(:new).and_return(configuration)
  end

  after { travel_back }

  def create_capsule(state: "published")
    item = Capsule.create!(name: "Cápsula sintética", description: "Texto", created_by_admin: author,
      opening_date: Date.new(2026, 12, 13), price_cents: 100, currency: "BRL")
    cover = CapsuleCover.create!(capsule: item, width: 1, height: 1)
    item.update!(cover:, state:)
    item
  end

  def sign_in(user)
    post "/api/v1/auth/login", params: { email: user.user_emails.first.email, password: AuthenticationData::PASSWORD }, as: :json,
      headers: { "Origin" => AuthenticationData::ORIGIN, "X-Capsule-Client" => "web" }
    expect(response).to have_http_status(:ok)
  end

  def write(method, url, body, csrf: cookies["capsule_csrf_dev"], origin: AuthenticationData::ORIGIN)
    public_send(method, url, params: body, as: :json, headers: { "Origin" => origin, "X-CSRF-Token" => csrf })
  end

  it "cria depósitos independentes na mesma cápsula sem habilitar a comercialização" do
    sign_in(owner)
    title = "<b>Memória sintética</b>"
    write(:post, path, { capsule_id: capsule.id, title: })
    expect(response).to have_http_status(:created)
    expect(response.headers["Cache-Control"]).to eq("no-store")
    first = response.parsed_body.fetch("deposit")
    expect(first.keys).to contain_exactly(*%w[id capsule_id title status created_at updated_at])
    expect(first).to include("title" => title, "status" => "draft", "capsule_id" => capsule.id)

    write(:post, path, { capsule_id: capsule.id })
    expect(response).to have_http_status(:created)
    expect(response.parsed_body.fetch("deposit")).to include("title" => nil)

    sign_in(eligible_user)
    write(:post, path, { capsule_id: capsule.id, title: "é" * 150 })
    expect(response).to have_http_status(:created)
    expect(Deposit.where(capsule:).distinct.count(:user_id)).to eq(2)
    expect(Deposit.where(capsule:).count).to eq(3)

    get "/api/v1/capsules/#{capsule.id}"
    expect(response.parsed_body.fetch("capsule")).to include("commercial_available" => false)
  end

  it "aplica sessão elegível, CSRF, origem e preflight" do
    get path
    expect(response).to have_http_status(:unauthorized)
    write(:post, path, { capsule_id: capsule.id })
    expect(response).to have_http_status(:unauthorized)

    sign_in(owner)
    write(:post, path, { capsule_id: capsule.id }, csrf: "inválido")
    expect(response).to have_http_status(:forbidden)
    write(:post, path, { capsule_id: capsule.id }, origin: "http://localhost:5174")
    expect(response).to have_http_status(:forbidden)
    options path, headers: { "Origin" => AuthenticationData::ORIGIN, "Access-Control-Request-Method" => "POST",
      "Access-Control-Request-Headers" => "content-type, x-csrf-token" }
    expect(response).to have_http_status(:no_content)
    expect(response.headers).to include("Access-Control-Allow-Origin" => AuthenticationData::ORIGIN, "Access-Control-Allow-Credentials" => "true")

    owner.user_phone.update!(verified_at: nil)
    write(:post, path, { capsule_id: capsule.id })
    expect(response).to have_http_status(:unauthorized)
    expect(Deposit.count).to eq(0)
  end

  it "oculta cápsulas inexistentes, em rascunho ou suspensas e observa a data civil inclusiva" do
    travel_to(Time.utc(2026, 12, 12, 2, 59, 59))
    sign_in(owner)
    [ SecureRandom.uuid, create_capsule(state: "draft").id, create_capsule(state: "suspended").id ].each do |id|
      write(:post, path, { capsule_id: id })
      expect(response).to have_http_status(:not_found)
    end

    write(:post, path, { capsule_id: capsule.id })
    expect(response).to have_http_status(:created)
    travel 1.second
    write(:post, path, { capsule_id: capsule.id })
    expect(response).to have_http_status(:conflict)
    expect(Deposit.count).to eq(1)
  end

  it "rejeita campos controlados pelo servidor, mensagem e títulos inválidos sem refletir o conteúdo" do
    sign_in(owner)
    {
      id: SecureRandom.uuid, user_id: owner.id, status: "draft", created_at: Time.current.iso8601,
      updated_at: Time.current.iso8601, message: "Mensagem sintética privada", title: "é" * 151
    }.each do |key, value|
      write(:post, path, { capsule_id: capsule.id, key => value })
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig("error", "code")).to eq("invalid_deposit_data")
    end
    [ { capsule_id: [] }, { capsule_id: capsule.id, title: {} }, { capsule_id: capsule.id, title: "A\0B" } ].each do |body|
      write(:post, path, body)
      expect(response).to have_http_status(:unprocessable_content)
    end
    expect(Deposit.count).to eq(0)
  end

  it "pagina apenas depósitos do titular e desempata por UUID com filtro por cápsula" do
    sign_in(owner)
    tied = Array.new(2) { owner.deposits.create!(capsule:) }.map(&:id).sort.reverse
    eligible_user.deposits.create!(capsule:)
    travel 1.second
    latest = owner.deposits.create!(capsule: create_capsule)

    get path
    expect(response.parsed_body.fetch("deposits").pluck("id")).to eq([ latest.id, *tied ])
    get path, params: { capsule_id: capsule.id, per_page: 1 }
    expect(response.parsed_body.fetch("deposits").pluck("id")).to eq(tied.first(1))
    expect(response.parsed_body.fetch("pagination")).to eq("page" => 1, "per_page" => 1, "has_more" => true)
    get path, params: { capsule_id: capsule.id, per_page: 1, page: 2 }
    expect(response.parsed_body.fetch("deposits").pluck("id")).to eq(tied.last(1))
    expect(response.parsed_body.fetch("pagination")).to include("has_more" => false)
    get "#{path}?page=1001"
    expect(response).to have_http_status(:unprocessable_content)
    get "#{path}?page=1&page=2"
    expect(response).to have_http_status(:bad_request)
  end

  it "consulta e edita título do titular, inclusive após suspensão, com 404 idêntico para terceiros" do
    sign_in(owner)
    deposit = owner.deposits.create!(capsule:)
    foreign = eligible_user.deposits.create!(capsule:, title: "Outro titular")
    member = "#{path}/#{deposit.id}"
    capsule.update!(state: "suspended")
    get member
    expect(response.parsed_body.dig("deposit", "id")).to eq(deposit.id)

    write(:patch, member, { title: "Novo" }, csrf: "inválido")
    expect(response).to have_http_status(:forbidden)
    write(:patch, member, { title: "Novo" })
    expect(response.parsed_body.dig("deposit", "title")).to eq("Novo")
    write(:patch, member, { title: nil })
    expect(response.parsed_body.dig("deposit", "title")).to be_nil
    write(:patch, member, { title: "Inválido", capsule_id: capsule.id })
    expect(response).to have_http_status(:unprocessable_content)

    get "#{path}/#{SecureRandom.uuid}"
    expect(response).to have_http_status(:not_found)
    missing = response.parsed_body
    get "#{path}/#{foreign.id}"
    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body).to eq(missing)
    write(:patch, "#{path}/#{foreign.id}", { title: "Inválido" })
    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body).to eq(missing)
    expect(foreign.reload.title).to eq("Outro titular")
    delete member
    expect(response).to have_http_status(:not_found)
  end

  it "retira criação fora de DEV e TEST e mantém o perfil administrativo sem rotas de depósitos" do
    original_environment = Rails.env
    allow(Rails).to receive(:env).and_return(ActiveSupport::EnvironmentInquirer.new("staging"))
    write(:post, path, { capsule_id: SecureRandom.uuid })
    expect(response).to have_http_status(:not_found)

    allow(Rails).to receive(:env).and_return(original_environment)
    allow(ApiProfile).to receive(:current).and_return("admin")
    Rails.application.reload_routes!
    expect(Rails.application.routes.routes.map { |route| route.path.spec.to_s }).not_to include(path, "#{path}/:id")
  ensure
    allow(Rails).to receive(:env).and_return(original_environment)
    allow(ApiProfile).to receive(:current).and_call_original
    Rails.application.reload_routes!
  end
end
