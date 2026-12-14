require "rails_helper"

RSpec.describe "Health checks", type: :request do
  it "retorna liveness JSON com o banco indisponível" do
    allow(ActiveRecord::Base).to receive(:connection_pool).and_raise(
      ActiveRecord::ConnectionNotEstablished, "internal-db.local"
    )

    get "/api/v1/health/live"

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("application/json")
    expect(response.parsed_body).to eq("status" => "ok")
  end

  it "retorna readiness JSON consultando o PostgreSQL" do
    get "/api/v1/health/ready"

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("application/json")
    expect(response.parsed_body).to eq("status" => "ok")
    expect(response.headers["X-Request-Id"]).to be_present
  end

  it "retorna 503 JSON com informação pública quando a conexão falha" do
    allow(ActiveRecord::Base.connection_pool).to receive(:with_connection).and_raise(
      ActiveRecord::ConnectionNotEstablished, "internal-db.local:5432"
    )

    get "/api/v1/health/ready"

    expect(response).to have_http_status(:service_unavailable)
    expect(response.media_type).to eq("application/json")
    expect(response.parsed_body).to eq("status" => "unavailable")
  end

  it "retorna 503 se o prazo da consulta expirar" do
    allow(ActiveRecord::Base.connection_pool).to receive(:with_connection) { sleep 5 }

    get "/api/v1/health/ready"

    expect(response).to have_http_status(:service_unavailable)
    expect(response.parsed_body).to eq("status" => "unavailable")
  end

  it "expõe somente as rotas públicas versionadas e mantém o catálogo em leitura" do
    routes = Rails.application.routes.routes
    paths = routes.map { |route| route.path.spec.to_s }

    expect(paths).to contain_exactly("/api/v1/health/live(.:format)", "/api/v1/health/ready(.:format)",
      "/api/v1/auth/login", "/api/v1/auth/me", "/api/v1/auth/logout",
      "/api/v1/registration", "/api/v1/registration/resume", "/api/v1/registration/me",
      "/api/v1/registration/contacts", "/api/v1/registration/session",
      "/api/v1/registration/verifications", "/api/v1/registration/verifications/:id/confirm",
      "/api/v1/auth/recovery", "/api/v1/auth/recovery/challenges", "/api/v1/auth/recovery/challenges/:id/confirm",
      "/api/v1/auth/recovery/complete", "/api/v1/auth/recovery/code/challenges", "/api/v1/auth/recovery/code",
      "/api/v1/auth/mfa", "/api/v1/auth/mfa/email_challenges", "/api/v1/auth/mfa/setup", "/api/v1/auth/mfa/setup/confirm",
      "/api/v1/auth/mfa/replacement", "/api/v1/auth/mfa/recovery_codes", "/api/v1/auth/mfa/disable",
      "/api/v1/auth/mfa/proofs", "/api/v1/auth/mfa/complete",
      "/api/v1/capsules", "/api/v1/capsules/:id",
      "/api/v1/deposits", "/api/v1/deposits/:id", "/api/v1/deposits", "/api/v1/deposits/:id",
      "/api/v1/deposits/:deposit_id/video", "/api/v1/deposits/:deposit_id/video", "/api/v1/deposits/:deposit_id/video/validation",
      "/api/v1/deposits/:deposit_id/video/processing", "/api/v1/deposits/:deposit_id/video/processing",
      "/api/v1/deposits/:deposit_id/video/processing/cancel", "/api/v1/deposits/:deposit_id/video/preview",
      "/api/v1/deposits/:deposit_id/video/approval", "/api/v1/deposits/:deposit_id/video/approval",
      "/api/v1/deposits/:deposit_id/video/approval")
    catalog_verbs = routes.select { |route| route.defaults[:controller] == "api/v1/catalog" }.map(&:verb)
    expect(catalog_verbs).to eq(%w[GET GET])
    deposit_verbs = routes.select { |route| route.defaults[:controller] == "api/v1/deposits" }.map(&:verb)
    expect(deposit_verbs).to eq(%w[GET GET POST PATCH GET POST GET POST POST GET|HEAD GET POST DELETE PUT])
  end

  it "filtra campos sensíveis da configuração de logging" do
    fields = %w[password password_confirmation token authorization secret master_key capsule_key recovery_code title message storage_key]
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)

    expect(filter.filter(fields.index_with("sintético"))).to eq(fields.index_with("[FILTERED]"))
  end
end
