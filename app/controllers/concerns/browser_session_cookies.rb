module BrowserSessionCookies
  private

  def session_cookie
    cookie_name("session")
  end

  def csrf_cookie
    cookie_name("csrf")
  end

  def cookie_name(kind, namespace: cookie_namespace)
    base = "capsule_#{namespace}#{kind}"
    secure_cookie? ? "__Host-#{base}" : "#{base}_dev"
  end

  def cookie_namespace
    ""
  end

  def secure_cookie?
    request.env.fetch("capsule.auth.secure_cookie")
  end

  def issue_cookies(session, token, csrf, namespace: cookie_namespace)
    write_cookie(cookie_name("session", namespace:), token, session.expires_at, http_only: true)
    write_cookie(cookie_name("csrf", namespace:), csrf, session.expires_at, http_only: false)
  end

  def clear_cookies(namespace: cookie_namespace)
    write_cookie(cookie_name("session", namespace:), "", Time.at(0).utc, http_only: true, max_age: 0)
    write_cookie(cookie_name("csrf", namespace:), "", Time.at(0).utc, http_only: false, max_age: 0)
  end

  def render_mfa_pending(issuance)
    issue_cookies(issuance.context, issuance.token, issuance.csrf, namespace: "mfa_")
    render json: { status: "mfa_required" }, status: :accepted
  end

  def write_cookie(name, value, expires, http_only:, **options)
    response.set_cookie(name, { value: value, path: "/", expires: expires,
      httponly: http_only, secure: secure_cookie?, same_site: :lax, **options })
  end
end
