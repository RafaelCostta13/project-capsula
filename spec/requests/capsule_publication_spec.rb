require "rails_helper"
require "open3"
require_relative "../support/administration_data"

RSpec.describe "Publicação e capa de cápsulas", type: :request do
  include AdministrationData
  include ActiveSupport::Testing::TimeHelpers

  let(:auth) { "/api/v1/admin/auth" }
  let(:path) { "/api/v1/admin/capsules" }
  let(:actor) { enabled_admin(role: "capsule_publisher") }
  around do |example|
    Dir.mktmpdir("capsule-thumbnails-") do |root|
      FileUtils.mkdir_p([ File.join(root, "private"), File.join(root, "public") ])
      @files = Administration::ThumbnailFiles.new(root:)
      example.run
    end
  end
  let(:fields) { { name: "Cápsula sintética", description: "Descrição sintética", opening_date: "2026-12-13", price_cents: 125, currency: "BRL" } }

  before do
    host! "localhost"
    stub_administration
    stub_capsule_crypto
    Rails.application.reload_routes!
    travel_to(Time.utc(2026, 12, 11, 10, 12, 30))
    allow(Administration::ThumbnailFiles).to receive(:new).and_return(@files)
    sign_in
  end

  after do
    allow(ApiProfile).to receive(:current).and_call_original
    Rails.application.reload_routes!
  end

  def write(method, url, body, csrf: "capsule_admin_csrf_dev")
    public_send(method, url, params: JSON.generate(body), headers: {
      "Origin" => AdministrationData::ORIGIN, "Content-Type" => "application/json", "X-Capsule-Client" => "web",
      "X-CSRF-Token" => cookies[csrf]
    })
  end

  def sign_in
    write(:post, "#{auth}/login", { email: actor.first.email, password: AdministrationData::NEW_PASSWORD })
    expect(response).to have_http_status(:accepted)
    write(:post, "#{auth}/mfa", { totp: totp_for(actor.last) }, csrf: "capsule_admin_context_csrf_dev")
    expect(response).to have_http_status(:ok)
  end

  def draft(body = fields)
    write(:post, path, body.merge(authorization_token: proof("capsule_create")))
    expect(response).to have_http_status(:created)
    "#{path}/#{response.parsed_body.dig("capsule", "id")}"
  end

  def proof(purpose, member = nil)
    travel 30.seconds
    body = { purpose:, password: AdministrationData::NEW_PASSWORD, totp: totp_for(actor.last) }
    body[:capsule_uuid] = member.split("/").last if member
    write(:post, "#{auth}/proofs", body)
    expect(response).to have_http_status(:created)
    response.parsed_body.fetch("authorization_token")
  end

  def transition(member, action, version, authorization_token: proof("capsule_#{action}", member), **extra)
    write(:post, "#{member}/#{action}", { lock_version: version, authorization_token:, **extra })
  end

  def upload(member, version, bytes: "synthetic-image", authorization: proof("capsule_cover_replace", member))
    put "#{member}/cover", params: bytes, headers: {
      "Content-Type" => "application/octet-stream", "Origin" => AdministrationData::ORIGIN,
      "X-CSRF-Token" => cookies["capsule_admin_csrf_dev"], "X-Capsule-Version" => version.to_s, "X-Admin-Authorization" => authorization
    }
  end

  def stub_image
    allow_any_instance_of(Administration::CoverImage).to receive(:normalize) do |_, bytes|
      Administration::CoverImage::Image.new(body: bytes, width: 1, height: 1)
    end
  end

  it "controla checklist, data civil, primeira publicação e moeda ao suspender, retomar e voltar a rascunho" do
    stub_image
    member = draft
    publish = proof("capsule_publish", member)
    transition(member, "publish", 0, authorization_token: publish)
    expect(response.parsed_body.dig("error", "fields")).to include("cover" => "missing")
    upload(member, 0)
    expect(response).to have_http_status(:ok)
    transition(member, "publish", 1, authorization_token: publish)
    published = response.parsed_body.fetch("capsule")
    expect(published).to include("state" => "published", "lock_version" => 2, "last_participation_date" => "2026-12-11",
      "commercially_available" => false)
    expect(published["first_published_at"]).to be_present
    expect(@files).to be_present(Capsule.sole.cover_id, public: true)
    holder = User.create!(name: "Titular sintético")
    deposit = Deposit.start!(user: holder, capsule_id: Capsule.sole.id, title: "Memória sintética")
    transition(member, "suspend", 2, reason: "Manutenção sintética")
    expect(response.parsed_body.dig("capsule", "state")).to eq("suspended")
    transition(member, "resume", 3)
    expect(response.parsed_body.dig("capsule", "state")).to eq("published")
    write(:delete, "#{member}/cover", { lock_version: 4, authorization_token: proof("capsule_cover_remove", member) })
    expect(response).to have_http_status(:conflict)
    transition(member, "unpublish", 4, reason: "Revisão sintética")
    expect(response.parsed_body.fetch("capsule")).to include("state" => "draft", "first_published_at" => published["first_published_at"])
    expect(deposit.reload).to have_attributes(status: "draft", user_id: holder.id, title: "Memória sintética")

    expect(Capsule.sole.update(currency: nil, price_cents: nil)).to be false
    transition(member, "publish", 5)
    expect(response.parsed_body.fetch("capsule")).to include("state" => "published", "first_published_at" => published["first_published_at"])
    expect(CapsulePublication.count).to eq(1)
    expect(AdminAuditEvent.find_by!(action: "capsule_suspend").field_changes.fetch("reason")).to eq([ nil, "Manutenção sintética" ])
  end

  it "recusa publicação fora da janela, e alterações de data publicada exigem a janela e a prova correta" do
    stub_image
    member = draft(fields.merge(opening_date: "2026-12-12"))
    upload(member, 0)
    transition(member, "publish", 1)
    expect(response.parsed_body.dig("error", "fields", "opening_date")).to eq("participation_closed")
    write(:patch, member, { lock_version: 1, opening_date: "2026-12-15", authorization_token: proof("capsule_update", member) })
    expect(response).to have_http_status(:ok)
    transition(member, "publish", 2)
    expect(response).to have_http_status(:ok)
    write(:patch, member, { lock_version: 3, opening_date: "2026-12-12", authorization_token: proof("capsule_update", member) })
    expect(response).to have_http_status(:unprocessable_content)
    write(:patch, member, { lock_version: 3, opening_date: "2026-12-16" })
    expect(response).to have_http_status(:forbidden)
    write(:patch, member, { lock_version: 3, opening_date: "2026-12-16", authorization_token: proof("capsule_update", member) })
    expect(response).to have_http_status(:ok)
  end

  it "recusa retomar uma cápsula suspensa depois do último dia de participação" do
    stub_image
    member = draft
    upload(member, 0)
    transition(member, "publish", 1)
    transition(member, "suspend", 2, reason: "Manutenção sintética")
    travel 1.day
    sign_in

    transition(member, "resume", 3)
    expect(response.parsed_body.dig("error", "fields", "opening_date")).to eq("participation_closed")
    expect(Capsule.sole).to have_attributes(state: "suspended", lock_version: 3)
  end

  it "substitui com UUID novo depois de gravar e preserva a capa vigente se a escrita falhar" do
    stub_image
    member = draft
    upload(member, 0, bytes: "original")
    expect(response).to have_http_status(:ok)
    original = Capsule.sole.cover_id
    expect(@files).not_to be_present(original, public: true)
    allow(@files).to receive(:write).and_raise(Administration::ThumbnailFiles::Unavailable)
    authorization = proof("capsule_cover_replace", member)
    upload(member, 1, bytes: "falha", authorization:)
    expect(response).to have_http_status(:service_unavailable)
    expect(Capsule.sole.cover_id).to eq(original)
    expect(CapsuleCover.count).to eq(1)
    get "#{member}/cover"
    expect(response.body).to eq("original")

    allow(@files).to receive(:write).and_call_original
    upload(member, 1, bytes: "nova", authorization:)
    expect(response).to have_http_status(:ok)
    replacement = Capsule.sole.cover_id
    expect(replacement).not_to eq(original)
    expect(@files.read(original)).to eq("original")
    expect(@files.read(replacement)).to eq("nova")
    expect(@files).not_to be_present(replacement, public: true)
    upload(member, 1, bytes: "obsoleta")
    expect(response).to have_http_status(:conflict)
    expect(Capsule.sole.cover_id).to eq(replacement)
  end

  it "exige provas distintas para alterar e remover capa e para publicar outra cápsula" do
    stub_image
    member = draft
    other = draft
    upload(member, 0, authorization: nil)
    expect(response).to have_http_status(:forbidden)
    replace = proof("capsule_cover_replace", member)
    upload(member, 0, authorization: replace)
    expect(response).to have_http_status(:ok)
    write(:delete, "#{member}/cover", { lock_version: 1, authorization_token: replace })
    expect(response).to have_http_status(:forbidden)
    publish = proof("capsule_publish", other)
    transition(member, "publish", 1, authorization_token: publish)
    expect(response).to have_http_status(:forbidden)
    remove = proof("capsule_cover_remove", member)
    write(:delete, "#{member}/cover", { lock_version: 1, authorization_token: remove })
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig("capsule", "cover")).to be_nil
  end

  it "normaliza um upload administrativo real e mantém a prévia WebP privada" do
    member = draft
    jpeg, status = Open3.capture2("/usr/local/bin/magick", "-size", "1000x500", "xc:red", "JPEG:-", binmode: true)
    expect(status).to be_success
    upload(member, 0, bytes: jpeg)
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig("capsule", "cover")).to eq("content_type" => "image/webp", "width" => 800, "height" => 400)
    expect(@files).not_to be_present(Capsule.sole.cover_id, public: true)
    get "#{member}/cover"
    expect(response.media_type).to eq("image/webp")
    expect(response.body.b.byteslice(8, 4)).to eq("WEBP")
    upload(member, 1, bytes: "imagem inválida".b)
    expect(response).to have_http_status(:unprocessable_content)
    expect(Capsule.sole.lock_version).to eq(1)
  end

  it "reverte publicação, criação do primeiro instante e consumo da prova se a auditoria falhar" do
    stub_image
    member = draft
    upload(member, 0)
    authorization = proof("capsule_publish", member)
    allow(AdminAuditEvent).to receive(:create!).and_raise(ActiveRecord::RecordInvalid)
    transition(member, "publish", 1, authorization_token: authorization)
    expect(response).to have_http_status(:service_unavailable)
    expect(Capsule.sole).to have_attributes(state: "draft", lock_version: 1)
    expect(CapsulePublication.count).to be_zero
    expect(@files).not_to be_present(Capsule.sole.cover_id, public: true)
    expect(AdminAuthContext.find_by!(purpose: "capsule_publish").consumed_at).to be_nil
  end

  context "com papel cadastral existente" do
    let(:actor) { enabled_admin(role: "capsule_operator") }

    it "nega novas permissões e mantém a superfície pública fechada" do
      member = draft
      upload(member, 0, authorization: nil)
      expect(response).to have_http_status(:forbidden)
      transition(member, "publish", 0, authorization_token: Authentication::SessionToken.generate)
      expect(response).to have_http_status(:forbidden)
      allow(ApiProfile).to receive(:current).and_return("public")
      Rails.application.reload_routes!
      get "#{member}/cover"
      expect(response).to have_http_status(:not_found)
    end
  end
end
