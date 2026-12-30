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
  STORAGE_INCIDENTS = "/api/v1/admin/storage/incidents"
  STORAGE_READ = %r{\A/api/v1/admin/storage/(?:health|incidents(?:/[^/.]+)?)\z}
  CAPSULES = "/api/v1/admin/capsules"
  CAPSULE_MEMBER = %r{\A/api/v1/admin/capsules/[^/.]+\z}
  CAPSULE_TRANSITION = %r{\A/api/v1/admin/capsules/[^/.]+/(publish|suspend|resume|unpublish)\z}
  CAPSULE_COVER = %r{\A/api/v1/admin/capsules/[^/.]+/cover\z}
  CAPSULE_PARAMETERS = %r{\A/api/v1/admin/capsules/[^/.]+/crypto/parameters(/export)?\z}
  CAPSULE_KEY = %r{\A/api/v1/admin/capsules/(?<uuid>[^/.]+)/crypto/key\z}
  CAPSULE_NONCE_STATUS = %r{\A/api/v1/admin/capsules/[^/.]+/crypto/nonce-status\z}
  CAPSULE_KEY_STATUS = %r{\A/api/v1/admin/capsules/[^/.]+/crypto/key/status\z}
  KEY_PROVISION_ROUTE = [ "POST", %w[content-type x-csrf-token x-admin-authorization] ].freeze
  CAPSULE_WRITE_HEADERS = %w[content-type x-csrf-token].freeze
  HEALTH = %w[/api/v1/health/live /api/v1/health/ready].freeze

  def call(env)
    path = env["PATH_INFO"]
    if HEALTH.include?(path)
      return administrative_health(env) if ApiProfile.admin? && env["REQUEST_METHOD"] == "GET"

      return @app.call(env)
    end
    return public_dispatch(env, path) unless ApiProfile.private_http?

    request_method = env["REQUEST_METHOD"]
    method = request_method == "OPTIONS" ? env["HTTP_ACCESS_CONTROL_REQUEST_METHOD"] : request_method
    route = if ApiProfile.custody?
      KEY_PROVISION_ROUTE if Rails.env.local? && CAPSULE_KEY.match?(path)
    else
      ROUTES[path] || capsule_route(path, method)
    end
    return rejection(404) unless route

    configuration = Administration::Configuration.authentication
    origin = env["HTTP_ORIGIN"]
    cors = cors_headers(configuration, origin)
    return preflight(env, route, cors) if request_method == "OPTIONS"

    return rejection(404, cors) unless method == route.first
    return administrative_rejection(403, env, cors) if cors.empty? && (method != "GET" || origin)
    return administrative_rejection(400, env, cors) unless prepare_query(env, path, method)

    env["capsule.auth.configuration"] = configuration
    env["capsule.auth.secure_cookie"] = configuration.secure_cookie?(env)
    env["capsule.admin.correlation"] = SecureRandom.uuid
    error = prepare_admin(env, route, method, path)
    if error == 415 && method == "PUT"
      body = JSON.generate(self.class.error(415, message: "Envie bytes JPEG, PNG ou WebP."))
      return [ 415, no_store({ "content-type" => "application/json" }, cors), [ body ] ]
    end
    return administrative_rejection(error, env, cors) if error

    env["rack.input"] = StringIO.new
    env["CONTENT_LENGTH"] = "0"
    env["action_dispatch.request.request_parameters"] = {}
    status, headers, body = @app.call(env)
    cors["access-control-expose-headers"] = "Retry-After" if cors.present? && status == 429 && headers["retry-after"]
    [ status, no_store(headers, cors).merge("x-admin-correlation-id" => env["capsule.admin.correlation"]), body ]
  rescue Authentication::Configuration::Invalid, Administration::CoverImage::Unavailable
    administrative_rejection(503, env, cors || {})
  ensure
    if ApiProfile.custody?
      input = env.delete("capsule.admin.input")&.first
      input["capsule_key"].clear if input && input["capsule_key"].is_a?(String)
    end
  end

  private

  def administrative_health(env)
    origin = env["HTTP_ORIGIN"]
    cors = origin ? cors_headers(Administration::Configuration.authentication, origin) : {}
    return administrative_rejection(403, env, cors) if origin && cors.empty?

    status, headers, body = @app.call(env)
    vary = Array(headers["vary"]).flat_map { |value| value.split(",").map(&:strip) }
    headers = headers.merge("vary" => [ *vary, "Origin" ].uniq(&:downcase).join(", "))
    [ status, headers.merge(cors.except("access-control-allow-credentials")), body ]
  end

  def capsule_route(path, method)
    if Rails.env.local? && [ CAPSULE_KEY_STATUS, CAPSULE_NONCE_STATUS, STORAGE_READ ].any? { |pattern| pattern.match?(path) }
      [ "GET", [] ]
    elsif CAPSULE_COVER.match?(path)
      return [ "GET", [] ] if method == "GET"
      return [ "PUT", [ *CAPSULE_WRITE_HEADERS, "x-capsule-version", "x-admin-authorization" ] ] if method == "PUT"
      [ "DELETE", CAPSULE_WRITE_HEADERS ] if method == "DELETE"
    elsif CAPSULE_TRANSITION.match?(path)
      [ "POST", CAPSULE_WRITE_HEADERS ] if method == "POST"
    elsif (parameters_path = CAPSULE_PARAMETERS.match(path))
      return [ "GET", [] ] if method == "GET"
      [ "POST", CAPSULE_WRITE_HEADERS ] if method == "POST" && !parameters_path[1] && Rails.env.local?
    elsif path == CAPSULES || CAPSULE_MEMBER.match?(path)
      return [ "GET", [] ] if method == "GET"
      [ method, CAPSULE_WRITE_HEADERS ] if method == (path == CAPSULES ? "POST" : "PATCH")
    end
  end

  def prepare_query(env, path, method)
    raw = env.fetch("QUERY_STRING", "")
    return raw.empty? unless [ CAPSULES, STORAGE_INCIDENTS ].include?(path) && method == "GET"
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
    if route.equal?(KEY_PROVISION_ROUTE)
      prepare_key_payload(env)
    elsif method == "PUT"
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

  def administrative_rejection(status, env, cors)
    response = rejection(status, cors)
    if ApiProfile.custody? && env["REQUEST_METHOD"] == "POST" && (route = CAPSULE_KEY.match(env["PATH_INFO"]))
      correlation = env["capsule.admin.correlation"] || SecureRandom.uuid
      uuid = route[:uuid]
      uuid = nil unless CapsuleCryptography::KeyCustody::UUID.match?(uuid)
      Rails.logger.info(JSON.generate(action: "capsule_key_request_rejected", capsule_uuid: uuid, status:,
        correlation_id: correlation, occurred_at: Time.current.iso8601))
      response[1]["x-admin-correlation-id"] = correlation
    end
    response
  end

  def prepare_key_payload(env)
    return 415 unless Rack::Request.new(env).media_type == "application/json"
    return 413 if env.fetch("CONTENT_LENGTH", "").to_i > MAX_BODY

    raw = env["rack.input"]&.read(MAX_BODY + 1).to_s
    return 413 if raw.bytesize > MAX_BODY
    return 400 unless raw.force_encoding(Encoding::UTF_8).valid_encoding? && !raw.start_with?("\uFEFF")

    payload = JSON.parse(raw, allow_duplicate_key: false, max_nesting: 8)
    return 400 unless payload.is_a?(Hash)

    env["capsule.admin.input"] = [ payload, IPAddr.new(env.fetch("REMOTE_ADDR", "")).native.to_s ]
    nil
  rescue JSON::ParserError
    400
  ensure
    raw&.clear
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
