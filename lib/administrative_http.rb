require "uri"

class AdministrativeHttp < AuthenticationHttp
  ROUTES = {
    "/api/v1/admin/auth/login" => [ "POST", %w[content-type x-capsule-client] ],
    "/api/v1/admin/auth/mfa" => VERIFICATION_ROUTE,
    "/api/v1/admin/auth/provision/setup" => VERIFICATION_ROUTE,
    "/api/v1/admin/auth/context/setup" => VERIFICATION_ROUTE,
    "/api/v1/admin/auth/context/confirm" => VERIFICATION_ROUTE,
    "/api/v1/admin/auth/context" => [ "DELETE", %w[x-csrf-token] ],
    "/api/v1/admin/auth/me" => [ "GET", [] ],
    "/api/v1/admin/auth/session" => [ "DELETE", %w[x-csrf-token] ],
    "/api/v1/admin/auth/proofs" => VERIFICATION_ROUTE,
    "/api/v1/admin/auth/password" => VERIFICATION_ROUTE,
    "/api/v1/admin/auth/authenticator" => VERIFICATION_ROUTE,
    "/api/v1/admin/auth/authenticator/confirm" => VERIFICATION_ROUTE,
    "/api/v1/admin/auth/recovery_codes" => VERIFICATION_ROUTE
  }.freeze
  CAPSULES = "/api/v1/admin/capsules"
  CAPSULE_MEMBER = %r{\A/api/v1/admin/capsules/[^/.]+\z}
  CAPSULE_TRANSITION = %r{\A/api/v1/admin/capsules/[^/.]+/(publish|suspend|resume|unpublish)\z}
  CAPSULE_COVER = %r{\A/api/v1/admin/capsules/[^/.]+/cover\z}
  CAPSULE_WRITE_HEADERS = %w[content-type x-csrf-token].freeze
  HEALTH = %w[/api/v1/health/live /api/v1/health/ready].freeze

  def call(env)
    path = env["PATH_INFO"]
    return @app.call(env) if HEALTH.include?(path)
    return public_dispatch(env, path) unless ApiProfile.admin?

    request_method = env["REQUEST_METHOD"]
    method = request_method == "OPTIONS" ? env["HTTP_ACCESS_CONTROL_REQUEST_METHOD"] : request_method
    route = ROUTES[path] || capsule_route(path, method)
    return rejection(404) unless route

    configuration = Administration::Configuration.authentication
    origin = env["HTTP_ORIGIN"]
    cors = cors_headers(configuration, origin)
    return preflight(env, route, cors) if request_method == "OPTIONS"

    return rejection(404, cors) unless method == route.first
    return rejection(403, cors) if cors.empty? && (method != "GET" || origin)
    return rejection(400, cors) unless prepare_query(env, path, method)

    env["capsule.auth.configuration"] = configuration
    env["capsule.auth.secure_cookie"] = configuration.secure_cookie?(env)
    env["capsule.admin.correlation"] = SecureRandom.uuid
    error = prepare_admin(env, route, method, path)
    if error == 415 && method == "PUT"
      body = JSON.generate(self.class.error(415, message: "Envie bytes JPEG, PNG ou WebP."))
      return [ 415, no_store({ "content-type" => "application/json" }, cors), [ body ] ]
    end
    return rejection(error, cors) if error

    env["rack.input"] = StringIO.new
    env["CONTENT_LENGTH"] = "0"
    env["action_dispatch.request.request_parameters"] = {}
    status, headers, body = @app.call(env)
    [ status, no_store(headers, cors).merge("x-admin-correlation-id" => env["capsule.admin.correlation"]), body ]
  rescue Authentication::Configuration::Invalid, Administration::CoverImage::Unavailable
    rejection(503, cors || {})
  end

  private

  def capsule_route(path, method)
    if CAPSULE_COVER.match?(path)
      return [ "GET", [] ] if method == "GET"
      return [ "PUT", [ *CAPSULE_WRITE_HEADERS, "x-capsule-version" ] ] if method == "PUT"
      [ "DELETE", CAPSULE_WRITE_HEADERS ] if method == "DELETE"
    elsif CAPSULE_TRANSITION.match?(path)
      [ "POST", CAPSULE_WRITE_HEADERS ] if method == "POST"
    elsif path == CAPSULES || CAPSULE_MEMBER.match?(path)
      return [ "GET", [] ] if method == "GET"
      [ method, CAPSULE_WRITE_HEADERS ] if method == (path == CAPSULES ? "POST" : "PATCH")
    end
  end

  def prepare_query(env, path, method)
    raw = env.fetch("QUERY_STRING", "")
    return raw.empty? unless path == CAPSULES && method == "GET"
    return false if raw.bytesize > 4096 || raw.match?(/%(?![0-9a-fA-F]{2})/)

    pairs = URI.decode_www_form(raw)
    query = pairs.to_h
    return false unless query.size == pairs.size

    env["capsule.admin.query"] = query
    env["QUERY_STRING"] = ""
    true
  rescue ArgumentError
    false
  end

  def public_dispatch(env, path)
    if path == "/api/v1/admin" || path.start_with?("/api/v1/admin/")
      rejection(404)
    else
      @app.call(env)
    end
  end

  def prepare_admin(env, route, method, path)
    if method == "PUT"
      prepare_cover(env)
    elsif %w[POST PATCH].include?(method) || (method == "DELETE" && CAPSULE_COVER.match?(path))
      prepare_payload(env, route, registration: false, recovery: false, mfa: false, admin: true)
    else
      return 400 unless env["rack.input"]&.read(1).to_s.empty?

      env["capsule.admin.input"] = [ {}, IPAddr.new(env.fetch("REMOTE_ADDR", "")).native.to_s ]
      nil
    end
  rescue IPAddr::InvalidAddressError
    503
  end

  def prepare_cover(env)
    return 415 unless %w[application/octet-stream image/jpeg image/png image/webp].include?(Rack::Request.new(env).media_type)

    limit = Administration::CoverImage.upload_limit
    return 413 if env.fetch("CONTENT_LENGTH", "").to_i > limit

    raw = env["rack.input"]&.read(limit + 1).to_s
    return 413 if raw.bytesize > limit

    env["capsule.admin.cover"] = raw.b
    nil
  end
end
