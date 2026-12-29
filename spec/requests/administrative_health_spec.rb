require "rails_helper"

RSpec.describe "CORS dos healthchecks administrativos", type: :request do
  let(:origin) { "http://127.0.0.1:5173" }
  let(:existing_origin) { "http://localhost:5174" }

  before do
    allow(ApiProfile).to receive(:current).and_return("admin")
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with("ADMIN_AUTH_ALLOWED_ORIGINS", "").and_return("#{existing_origin},#{origin}")
  end

  shared_examples "healthcheck sem credenciais" do
    it "permite cada origem configurada e preserva o healthcheck interno" do
      [ origin, existing_origin, nil ].each do |request_origin|
        get path, headers: request_origin ? { "Origin" => request_origin } : {}

        expect(response).to have_http_status(:ok)
        expect(response.parsed_body).to eq("status" => "ok")
        expect(response.headers["Vary"]).to eq("Origin")
        expect(response.headers["Access-Control-Allow-Origin"]).to eq(request_origin)
        expect(response.headers["Access-Control-Allow-Credentials"]).to be_nil
        expect(response.headers["Set-Cookie"]).to be_nil
        expect(response.headers["X-Request-Id"]).to be_present
      end
    end

    it "rejeita origens distintas, opacas e malformadas" do
      [ "http://localhost:5173", "http://127.0.0.1:5174", "https://untrusted.invalid",
        "null", "#{origin}/", "#{origin}, #{existing_origin}", "" ].each do |request_origin|
        get path, headers: { "Origin" => request_origin }

        expect(response).to have_http_status(:forbidden)
        expect(response.headers["Access-Control-Allow-Origin"]).to be_nil
        expect(response.headers["Access-Control-Allow-Credentials"]).to be_nil
        expect(response.headers["Vary"].split(/, */)).to include("Origin")
      end
    end
  end

  context "liveness" do
    let(:path) { "/api/v1/health/live" }

    include_examples "healthcheck sem credenciais"
  end

  context "readiness" do
    let(:path) { "/api/v1/health/ready" }

    include_examples "healthcheck sem credenciais"

    it "mantém a resposta 503 e seu CORS durante falha de conexão isolada" do
      allow(ActiveRecord::Base.connection_pool).to receive(:with_connection).and_raise(
        ActiveRecord::ConnectionNotEstablished, "internal-db.invalid:5432"
      )

      get path, headers: { "Origin" => origin }

      expect(response).to have_http_status(:service_unavailable)
      expect(response.parsed_body).to eq("status" => "unavailable")
      expect(response.headers).to include("Access-Control-Allow-Origin" => origin, "Vary" => "Origin")
      expect(response.headers["Access-Control-Allow-Credentials"]).to be_nil
    end
  end

  it "mantém a saúde pública e de custódia sem permissão CORS administrativa" do
    %w[public custody].each do |profile|
      allow(ApiProfile).to receive(:current).and_return(profile)

      get "/api/v1/health/live", headers: { "Origin" => origin }

      expect(response).to have_http_status(:ok)
      expect(response.headers["Access-Control-Allow-Origin"]).to be_nil
    end
  end

  it "não anuncia preflight para o GET simples de saúde" do
    options "/api/v1/health/live", headers: { "Origin" => origin, "Access-Control-Request-Method" => "GET" }

    expect(response).to have_http_status(:not_found)
    expect(response.headers["Access-Control-Allow-Origin"]).to be_nil
  end

  it "preserva o preflight de login credenciado e recusa cabeçalhos extras" do
    path = "/api/v1/admin/auth/login"
    headers = {
      "Origin" => origin, "Access-Control-Request-Method" => "POST",
      "Access-Control-Request-Headers" => "content-type, x-capsule-client"
    }
    options path, headers: headers

    expect(response).to have_http_status(:no_content)
    expect(response.headers).to include(
      "Access-Control-Allow-Origin" => origin, "Access-Control-Allow-Credentials" => "true",
      "Access-Control-Allow-Methods" => "POST", "Access-Control-Allow-Headers" => "content-type, x-capsule-client",
      "Cache-Control" => "no-store"
    )

    headers["Access-Control-Request-Headers"] += ", x-extra"
    options path, headers: headers

    expect(response).to have_http_status(:forbidden)
    expect(response.headers["Access-Control-Allow-Origin"]).to be_nil
  end

  it "mescla Vary sem duplicar Origin e preserva os demais cabeçalhos" do
    headers = { "vary" => "Accept-Encoding, origin", "cache-control" => "private, no-store", "x-test" => "preservado" }
    app = ->(_env) { [ 503, headers, [ "unavailable" ] ] }
    middleware = AdministrativeHttp.new(app)

    status, result, body = middleware.call(
      "PATH_INFO" => "/api/v1/health/ready", "REQUEST_METHOD" => "GET", "HTTP_ORIGIN" => origin
    )

    expect(status).to eq(503)
    expect(body).to eq([ "unavailable" ])
    expect(result).to eq(headers.merge("access-control-allow-origin" => origin))
    expect(headers).not_to have_key("access-control-allow-origin")
  end
end
