require "rails_helper"

RSpec.describe "Catálogo público de cápsulas", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:path) { "/api/v1/capsules" }
  let(:origin) { "http://localhost:5173" }
  let(:author) { AdminUser.create!(name: "Autor sintético", email: "catalog-author@example.invalid") }

  before do
    host! "localhost"
    travel_to(Time.utc(2026, 12, 12, 2))
    config = Authentication::Configuration.new(env: {
      "AUTH_ALLOWED_ORIGINS" => origin, "AUTH_RATE_LIMIT_HMAC_SECRET" => "aa" * 32
    })
    allow(Authentication::Configuration).to receive(:new).and_return(config)
  end

  def create_capsule(name: "Oficina 100%", state: "published", opening_date: Date.new(2026, 12, 13))
    capsule = Capsule.create!(created_by_admin: author, name:, description: "Texto & informações",
      opening_date:, price_cents: Capsule::MAX_INTEGER, currency: "BRL")
    add_cover(capsule)
    capsule.update!(state:)
    capsule
  end

  def add_cover(capsule)
    cover = CapsuleCover.create!(capsule:, width: 1, height: 1)
    capsule.update!(cover:)
    cover
  end

  it "lista apenas metadados permitidos e separa estado, prazo civil e disponibilidade comercial sem abrir sessão" do
    published = create_capsule
    suspended = create_capsule(name: "Segunda", state: "suspended")
    create_capsule(name: "Escondida", state: "draft")
    expect(Storage::Registry).not_to receive(:fetch)

    get path, headers: { "Origin" => origin }
    expect(response).to have_http_status(:ok)
    expect(response.headers).to include("Cache-Control" => "no-store", "Access-Control-Allow-Origin" => origin)
    expect(response.headers["Set-Cookie"]).to be_nil
    expect(UserSession.count).to eq(0)

    items = response.parsed_body.fetch("capsules")
    expect(items.pluck("id")).to eq([ published.id, suspended.id ].sort)
    expect(items.pluck("state")).to contain_exactly("published", "suspended")
    items.each do |item|
      expect(item.keys).to contain_exactly(*%w[id name description price_cents currency opening_date state cover_url
        last_participation_date participation_window_available commercial_available])
      expect(item).to include("opening_date" => "2026-12-13", "last_participation_date" => "2026-12-11",
        "price_cents" => Capsule::MAX_INTEGER, "participation_window_available" => true, "commercial_available" => false)
    end
    ids = { published.id => published.cover_id, suspended.id => suspended.cover_id }
    expect(items).to all(satisfy { |item| item.fetch("cover_url") == "/thumbnails/#{ids.fetch(item.fetch('id'))}.webp" })
    travel 2.hours
    get "#{path}/#{published.id}"
    expect(response.parsed_body.fetch("capsule")).to include("state" => "published", "participation_window_available" => false,
      "commercial_available" => false)
  end

  it "aplica paginação estável, pesquisa literal e datas inclusivas, e recusa entradas inválidas" do
    first = create_capsule(opening_date: Date.new(2026, 12, 14))
    second = create_capsule(opening_date: Date.new(2026, 12, 15))
    create_capsule(name: "Oficina 1000", opening_date: Date.new(2026, 12, 13))
    query = "q=oficina+100%25&opening_from=2026-12-14&opening_to=2026-12-15&per_page=1"
    get "#{path}?#{query}"
    expect(response.parsed_body.fetch("capsules").pluck("id")).to eq([ first.id ])
    expect(response.parsed_body.fetch("pagination")).to eq("page" => 1, "per_page" => 1, "has_more" => true)
    get "#{path}?#{query}&page=2"
    expect(response.parsed_body.fetch("capsules").pluck("id")).to eq([ second.id ])
    expect(response.parsed_body.fetch("pagination").fetch("has_more")).to be false

    get "#{path}?opening_date=2026-12-15&sort=price_cents&direction=desc"
    expect(response.parsed_body.fetch("capsules").pluck("id")).to eq([ second.id ])

    %w[page=1001 per_page=101 sort=state direction=sideways opening_date=2026-02-30
      opening_from=2026-12-15&opening_to=2026-12-14 opening_date=2026-12-14&opening_from=2026-12-13].each do |parameters|
      get "#{path}?#{parameters}"
      expect(response).to have_http_status(:unprocessable_content)
    end
    %w[page=1&page=2 q=%ff q=%00].each do |parameters|
      get "#{path}?#{parameters}"
      expect(response).to have_http_status(:bad_request)
    end
  end

  it "usa a mesma resposta para cápsula inexistente ou oculta e oculta a capa ao voltar para rascunho" do
    capsule = create_capsule
    get "#{path}/#{capsule.id}"
    expect(response).to have_http_status(:ok)
    capsule.update!(state: "draft")
    expect(Storage::Registry).not_to receive(:fetch)

    get "#{path}/#{capsule.id}"
    missing = response.parsed_body
    expect(response).to have_http_status(:not_found)
    get "#{path}/#{SecureRandom.uuid}"
    expect(response.parsed_body).to eq(missing)
    get "#{path}/#{capsule.id}/cover"
    expect(response.parsed_body).to eq(missing)
    post path
    expect(response).to have_http_status(:not_found)
    get path
    expect(response.parsed_body.fetch("capsules")).to be_empty
  end

  it "troca a URL publicada ao substituir a referência sem solicitar imagens ao storage S3" do
    capsule = create_capsule
    expect(Storage::Registry).not_to receive(:fetch)
    get "#{path}/#{capsule.id}"
    expect(response.parsed_body.dig("capsule", "cover_url")).to eq("/thumbnails/#{capsule.cover_id}.webp")
    previous = capsule.cover_id
    add_cover(capsule)
    get "#{path}/#{capsule.id}"
    expect(response.parsed_body.dig("capsule", "cover_url")).to eq("/thumbnails/#{capsule.cover_id}.webp")
    expect(capsule.cover_id).not_to eq(previous)
  end

  it "aplica cotas por recurso e por IP sem cobrar cotas de autenticação" do
    bucket_limit = Authentication::RateLimiter::CATALOG_LIMITS.fetch(:list)
    bucket_limit.times { get path }
    expect(response).to have_http_status(:ok)

    get "#{path}?q=x", headers: { "X-Forwarded-For" => "192.0.2.9" }
    expect(response).to have_http_status(:too_many_requests)
    expect(response.headers["Retry-After"].to_i).to be_between(1, 60)
    get "#{path}/#{SecureRandom.uuid}"
    expect(response).to have_http_status(:not_found)
    expect(AuthenticationRateLimit.pluck(:scope)).to contain_exactly("catalog_list_ip", "catalog_detail_ip")
  end

  it "restringe Origin e mantém o contrato fora do processo administrativo" do
    get path, headers: { "Origin" => "http://localhost:5174" }
    expect(response).to have_http_status(:forbidden)
    options path, headers: { "Origin" => origin, "Access-Control-Request-Method" => "GET" }
    expect(response).to have_http_status(:no_content)
    expect(response.headers["Access-Control-Allow-Methods"]).to eq("GET")
    expect(AuthenticationRateLimit.count).to eq(0)

    allow(ApiProfile).to receive(:current).and_return("admin")
    Rails.application.reload_routes!
    expect(Rails.application.routes.routes.none? { |route| route.path.spec.to_s.start_with?(path) }).to be true
    get path
    expect(response).to have_http_status(:not_found)
  ensure
    allow(ApiProfile).to receive(:current).and_call_original
    Rails.application.reload_routes!
  end
end
