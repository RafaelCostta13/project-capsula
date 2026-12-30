module AdministrationData
  PASSWORD = "Senha inicial sintética RF010"
  NEW_PASSWORD = "Senha nova sintética do RF010"
  CHANGED_PASSWORD = "Senha alterada sintética RF010"
  ORIGIN = "http://localhost:5174"

  def administrative_config
    Authentication::Configuration.new(env: {
      "AUTH_ALLOWED_ORIGINS" => ORIGIN, "AUTH_COOKIE_SECURE" => "false",
      "AUTH_RATE_LIMIT_HMAC_SECRET" => "d4" * 32,
      "AUTH_USER_SESSION_TTL_SECONDS" => "28800", "AUTH_USER_IDLE_TIMEOUT_SECONDS" => "1800"
    })
  end

  def stub_administration
    configuration = administrative_config
    allow(Administration::Configuration).to receive(:authentication).and_return(configuration)
    allow(Administration::Configuration).to receive(:key).and_return([ "b4" * 32 ].pack("H*"))
    allow(ApiProfile).to receive(:current).and_return("admin")
  end

  def stub_capsule_crypto(environment: "DEV", master_id: "cápsula-test-sintética")
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("CAPSULE_CRYPTO_ENVIRONMENT").and_return(environment)
    allow(ENV).to receive(:[]).with("CAPSULE_CRYPTO_MASTER_ID").and_return(master_id)
  end

  def enabled_admin(role: "security_operator")
    admin = AdminUser.create!(name: "Operador sintético", email: "#{SecureRandom.hex(8)}@example.invalid",
      password: NEW_PASSWORD, role:, status: "enabled")
    secret = Mfa::Totp.generate
    id = SecureRandom.uuid
    step = Time.current.to_i / 30 * 30 - 60
    credential = AdminMfaCredential.create!(id:, admin_user: admin,
      secret_ciphertext: Administration::Factors.encrypt(secret, admin_id: admin.id, id:, purpose: "active"),
      last_totp_step: step)
    [ admin, credential, secret ]
  end

  def totp_for(secret, time = Time.current)
    ROTP::TOTP.new(secret).at(time.to_i)
  end

  def admin_flow
    Administration::Flow.new(administrative_config, Administration::Audit.new)
  end
end
