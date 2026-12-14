require "json"
require "ipaddr"
require "stringio"
require "uri"

class AuthenticationHttp
  MAX_BODY = 4_096
  REGISTRATION_MAX_BODY = 8_192
  ROUTES = {
    "/api/v1/auth/login" => [ "POST", %w[content-type x-capsule-client] ],
    "/api/v1/auth/me" => [ "GET", [] ],
    "/api/v1/auth/logout" => [ "DELETE", %w[x-csrf-token] ]
  }.freeze
  REGISTRATION = {
    "/api/v1/registration" => [ "POST", %w[content-type x-capsule-client] ],
    "/api/v1/registration/resume" => [ "POST", %w[content-type x-capsule-client] ],
    "/api/v1/registration/me" => [ "GET", [] ],
    "/api/v1/registration/contacts" => [ "PATCH", %w[content-type x-csrf-token] ],
    "/api/v1/registration/session" => [ "DELETE", %w[x-csrf-token] ]
  }.freeze
  VERIFICATION_ISSUE = "/api/v1/registration/verifications"
  VERIFICATION_CONFIRM = %r{\A/api/v1/registration/verifications/[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}/confirm\z}
  VERIFICATION_ROUTE = [ "POST", %w[content-type x-csrf-token] ].freeze
  RECOVERY_START = "/api/v1/auth/recovery"
  RECOVERY_PATHS = %w[
    /api/v1/auth/recovery/challenges /api/v1/auth/recovery/complete
    /api/v1/auth/recovery/code/challenges /api/v1/auth/recovery/code
  ].freeze
  RECOVERY_CONFIRM = %r{\A/api/v1/auth/recovery/challenges/[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}/confirm\z}
  MFA_PATH = "/api/v1/auth/mfa"
  MFA_ACTIONS = %w[email_challenges setup setup/confirm replacement recovery_codes disable proofs complete].freeze
  DEPOSITS_PATH = "/api/v1/deposits"
  DEPOSIT_MEMBER = %r{\A/api/v1/deposits/[^/.]+\z}
  DEPOSIT_VIDEO = %r{\A/api/v1/deposits/[^/.]+/video\z}
  DEPOSIT_VIDEO_PROCESSING = %r{\A/api/v1/deposits/[^/.]+/video/processing\z}
  DEPOSIT_VIDEO_PROCESSING_CANCEL = %r{\A/api/v1/deposits/[^/.]+/video/processing/cancel\z}
  DEPOSIT_VIDEO_PREVIEW = %r{\A/api/v1/deposits/[^/.]+/video/preview\z}
  DEPOSIT_VIDEO_APPROVAL = %r{\A/api/v1/deposits/[^/.]+/video/approval\z}
  DEPOSIT_VIDEO_VALIDATION = %r{\A/api/v1/deposits/[^/.]+/video/validation\z}
  DEPOSIT_WRITE_HEADERS = %w[content-type x-csrf-token].freeze
  ERRORS = {
    400 => [ "invalid_request", "Requisição inválida." ],
    401 => [ "authentication_required", "Autenticação necessária." ],
    403 => [ "forbidden", "Requisição não autorizada." ],
    404 => [ "not_found", "Recurso não encontrado." ],
    409 => [ "registration_conflict", "Não foi possível confirmar o cadastro ou a alteração." ],
    413 => [ "payload_too_large", "Requisição excede o limite de tamanho." ],
    415 => [ "unsupported_media_type", "Use Content-Type application/json." ],
    422 => [ "invalid_registration_data", "Dados cadastrais inválidos." ],
    429 => [ "too_many_attempts", "Limite de tentativas atingido." ],
    503 => [ "authentication_unavailable", "Autenticação temporariamente indisponível." ]
  }.freeze

  def self.error(status, code: nil, message: nil)
    default_code, default_message = ERRORS.fetch(status)
    { error: { code: code || default_code, message: message || default_message } }
  end

  def initialize(app)
    @app = app
  end

  def call(env)
    path = env["PATH_INFO"]
    deposits = (path == DEPOSITS_PATH || path.start_with?("#{DEPOSITS_PATH}/")) && ApiProfile.current == "public"
    registration = path == "/api/v1/registration" || path.start_with?("/api/v1/registration/")
    return @app.call(env) unless deposits || registration || path == "/api/v1/auth" || path.start_with?("/api/v1/auth/")
    return rejection(404) if registration && !Registration::Flow.enabled?

    verification = registration && (path == VERIFICATION_ISSUE || VERIFICATION_CONFIRM.match?(path))
    return rejection(404) if verification && !ContactVerification::Configuration.enabled?

    recovery = path == RECOVERY_START || path.start_with?("#{RECOVERY_START}/")
    return rejection(404) if recovery && !PasswordRecovery::Configuration.enabled?

    mfa = path == MFA_PATH || path.start_with?("#{MFA_PATH}/")
    return rejection(404) if mfa && !Mfa::Configuration.enabled?

    route = if deposits
      deposit_route(path, env)
    elsif mfa
      mfa_route(path)
    elsif recovery
      recovery_route(path)
    elsif verification
      VERIFICATION_ROUTE
    else
      registration ? REGISTRATION[path] : ROUTES[path]
    end
    return rejection(404) unless route

    configuration = Authentication::Configuration.new
    origin = env["HTTP_ORIGIN"]
    cors = cors_headers(configuration, origin)
    if env["REQUEST_METHOD"] == "OPTIONS"
      return preflight(env, route, cors)
    end

    method, = route
    return rejection(404, cors) unless env["REQUEST_METHOD"] == method
    return rejection(403, cors) if cors.empty? && (!%w[GET HEAD].include?(method) || !origin.nil?)
    raw_query = env.fetch("QUERY_STRING", "")
    if deposits && path == DEPOSITS_PATH && method == "GET"
      query = parse_flat_query(raw_query)
      return rejection(400, cors) unless query

      env["capsule.deposits.query"] = query
      env["QUERY_STRING"] = ""
    elsif !raw_query.empty?
      return rejection(400, cors)
    end

    env["capsule.auth.configuration"] = configuration
    env["capsule.auth.secure_cookie"] = configuration.secure_cookie?(env)
    if deposits && method == "PUT"
      env["capsule.deposits.video_upload"] = [ env["rack.input"], env["CONTENT_TYPE"], env["CONTENT_LENGTH"] ]
      env.delete("CONTENT_TYPE")
    elsif deposits && method == "POST" && (DEPOSIT_VIDEO_PROCESSING.match?(path) || DEPOSIT_VIDEO_PROCESSING_CANCEL.match?(path))
      first = env["rack.input"]&.read(1).to_s
      unless first.empty?
        return rejection(415, cors) unless Rack::Request.new(env).media_type == "application/json"

        raw = first + env["rack.input"].read(MAX_BODY).to_s
        return rejection(413, cors) if raw.bytesize > MAX_BODY
        return rejection(400, cors) unless raw.match?(/\A[ \t\r\n]*\{[ \t\r\n]*\}[ \t\r\n]*\z/n)
      end
    elsif %w[POST PATCH].include?(method) && !(deposits && DEPOSIT_VIDEO_VALIDATION.match?(path))
      error = prepare_payload(env, route, registration:, recovery:, mfa:, deposits:)
      return rejection(error, cors) if error
    else
      return rejection(400, cors) unless env["rack.input"]&.read(1).to_s.empty?
    end

    env["rack.input"] = StringIO.new
    env["CONTENT_LENGTH"] = "0"
    env["action_dispatch.request.request_parameters"] = {}
    status, headers, body = @app.call(env)
    if DEPOSIT_VIDEO_PREVIEW.match?(path)
      cors["access-control-expose-headers"] = "Content-Length, Content-Range, Accept-Ranges, ETag" if cors.present?
      headers["cache-control"] = "private, no-store"
    end
    [ status, no_store(headers, cors), body ]
  rescue Authentication::Configuration::Invalid
    rejection(503, cors || {})
  end

  private

  def prepare_payload(env, route, registration:, recovery:, mfa:, admin: false, deposits: false)
    _, allowed = route
    return 403 if allowed.include?("x-capsule-client") && env["HTTP_X_CAPSULE_CLIENT"] != "web"
    return 415 unless Rack::Request.new(env).media_type == "application/json"

    limit = registration ? REGISTRATION_MAX_BODY : MAX_BODY
    return 413 if env.fetch("CONTENT_LENGTH", "").to_i > limit
    raw = env["rack.input"]&.read(limit + 1).to_s
    return 413 if raw.bytesize > limit

    payload = JSON.parse(raw.force_encoding(Encoding::UTF_8), max_nesting: 8)
    return 400 unless payload.is_a?(Hash)

    if deposits
      env["capsule.deposits.input"] = payload
      return
    end

    ip = IPAddr.new(env.fetch("REMOTE_ADDR", "")).native.to_s
    if admin
      env["capsule.admin.input"] = [ payload, ip ]
    elsif mfa
      env["capsule.mfa.input"] = [ payload, ip ]
    elsif recovery
      env["capsule.recovery.input"] = [ payload, ip ]
    elsif registration
      env["capsule.registration.input"] = [ payload, ip ]
    else
      return prepare_login(env, payload, ip)
    end
    nil
  rescue JSON::ParserError
    400
  rescue IPAddr::InvalidAddressError
    503
  end

  def deposit_route(path, env)
    method = env["REQUEST_METHOD"]
    method = env["HTTP_ACCESS_CONTROL_REQUEST_METHOD"] if method == "OPTIONS"
    if path == DEPOSITS_PATH
      return [ "GET", [] ] if method == "GET"

      [ "POST", DEPOSIT_WRITE_HEADERS ] if method == "POST" && Rails.env.local?
    elsif DEPOSIT_MEMBER.match?(path)
      return [ "GET", [] ] if method == "GET"

      [ "PATCH", DEPOSIT_WRITE_HEADERS ] if method == "PATCH"
    elsif Rails.env.local? && DEPOSIT_VIDEO_PREVIEW.match?(path)
      [ method, %w[range if-range] ] if %w[GET HEAD].include?(method)
    elsif Rails.env.local? && DEPOSIT_VIDEO_APPROVAL.match?(path)
      case method
      when "GET" then [ method, [] ]
      when "POST" then [ method, DEPOSIT_WRITE_HEADERS ]
      when "DELETE" then [ method, %w[x-csrf-token] ]
      end
    elsif Rails.env.local? && DEPOSIT_VIDEO_PROCESSING.match?(path)
      return [ "GET", [] ] if method == "GET"

      [ "POST", DEPOSIT_WRITE_HEADERS ] if method == "POST"
    elsif Rails.env.local? && DEPOSIT_VIDEO_PROCESSING_CANCEL.match?(path)
      [ "POST", DEPOSIT_WRITE_HEADERS ] if method == "POST"
    elsif Rails.env.local? && DEPOSIT_VIDEO_VALIDATION.match?(path)
      [ "POST", %w[x-csrf-token] ] if method == "POST"
    elsif Rails.env.local? && DEPOSIT_VIDEO.match?(path)
      return [ "GET", [] ] if method == "GET"

      [ "PUT", DEPOSIT_WRITE_HEADERS ] if method == "PUT"
    end
  end

  def parse_flat_query(raw)
    return {} if raw.empty?
    return if raw.bytesize > 4096 || raw.match?(/%(?![0-9a-fA-F]{2})/)

    pairs = URI.decode_www_form(raw, Encoding::BINARY)
    return unless pairs.map(&:first).uniq.length == pairs.length

    pairs.each_with_object({}) do |(key, value), query|
      key.force_encoding(Encoding::UTF_8)
      value.force_encoding(Encoding::UTF_8)
      return unless key.valid_encoding? && value.valid_encoding? && !key.include?("\0") && !value.include?("\0")

      query[key] = value
    end
  rescue ArgumentError
    nil
  end

  def mfa_route(path)
    return [ "GET", [] ] if path == MFA_PATH

    VERIFICATION_ROUTE if MFA_ACTIONS.include?(path.delete_prefix("#{MFA_PATH}/"))
  end

  def recovery_route(path)
    return ROUTES.fetch("/api/v1/auth/login") if path == RECOVERY_START
    VERIFICATION_ROUTE if RECOVERY_PATHS.include?(path) || RECOVERY_CONFIRM.match?(path)
  end

  def prepare_login(env, payload, ip)
    return 400 unless payload.keys.sort == %w[email password]
    address = Authentication::LoginEmail.normalize(payload["email"])
    password = payload["password"]
    return 400 unless address && Authentication::PasswordPolicy.valid_input?(password)

    env["capsule.auth.login"] = [ address, password, ip ]
    nil
  end

  def cors_headers(configuration, origin)
    return {} unless configuration.origins.include?(origin)

    { "access-control-allow-origin" => origin, "access-control-allow-credentials" => "true" }
  end

  def preflight(env, route, cors)
    method, allowed = route
    requested = env.fetch("HTTP_ACCESS_CONTROL_REQUEST_HEADERS", "").split(",").map { |header| header.strip.downcase }
    required = if DEPOSIT_VIDEO_PROCESSING.match?(env["PATH_INFO"]) || DEPOSIT_VIDEO_PROCESSING_CANCEL.match?(env["PATH_INFO"])
      %w[x-csrf-token]
    else
      allowed
    end
    unless cors.present? && env["HTTP_ACCESS_CONTROL_REQUEST_METHOD"] == method &&
        (requested - allowed).empty? && (method != "POST" || (required - requested).empty?)
      return rejection(403)
    end

    headers = cors.merge("access-control-allow-methods" => method)
    headers["access-control-allow-headers"] = allowed.join(", ") if allowed.present?
    [ 204, no_store({}, headers), [] ]
  end

  def rejection(status, cors = {})
    body = JSON.generate(self.class.error(status))
    [ status, no_store({ "content-type" => "application/json" }, cors), [ body ] ]
  end

  def no_store(headers, cors)
    result = headers.merge(cors).merge("cache-control" => headers["cache-control"] == "private, no-store" ? "private, no-store" : "no-store")
    vary = result.fetch("vary", "")
    result["vary"] = ([ "Origin", "Access-Control-Request-Method", "Access-Control-Request-Headers" ] +
      vary.split(",").map(&:strip)).uniq.join(", ")
    result
  end
end
