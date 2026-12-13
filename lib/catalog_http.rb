class CatalogHttp < AuthenticationHttp
  PATH = "/api/v1/capsules"
  MEMBER_PATH = %r{\A/api/v1/capsules/[^/.]+\z}
  READ = [ "GET", [] ].freeze

  def call(env)
    path = env["PATH_INFO"]
    return @app.call(env) unless ApiProfile.current == "public" && (path == PATH || path.start_with?("#{PATH}/"))
    return rejection(404) unless path == PATH || MEMBER_PATH.match?(path)

    configuration = Authentication::Configuration.new
    origin = env["HTTP_ORIGIN"]
    cors = cors_headers(configuration, origin)
    method = env["REQUEST_METHOD"]
    return preflight(env, READ, cors) if method == "OPTIONS"
    return rejection(404, cors) unless method == "GET"
    return rejection(403, cors) if origin && cors.empty?
    return rejection(400, cors) unless env["rack.input"]&.read(1).to_s.empty?

    raw_query = env.fetch("QUERY_STRING", "")
    query = parse_flat_query(raw_query) if path == PATH || raw_query.empty?
    return rejection(400, cors) unless query

    env["capsule.catalog.query"] = query
    env["capsule.catalog.configuration"] = configuration
    env["capsule.catalog.ip"] = IPAddr.new(env.fetch("REMOTE_ADDR", "")).native.to_s
    env["QUERY_STRING"] = ""
    env["action_dispatch.remote_ip"] = "0.0.0.0"
    status, headers, body = @app.call(env)
    [ status, no_store(headers, cors), body ]
  rescue Authentication::Configuration::Invalid, IPAddr::InvalidAddressError
    body = JSON.generate(self.class.error(503, code: "catalog_unavailable", message: "Catálogo temporariamente indisponível."))
    [ 503, no_store({ "content-type" => "application/json" }, cors || {}), [ body ] ]
  end
end
