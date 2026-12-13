require_relative "password_recovery_data"

module CustomerMfaData
  include PasswordRecoveryData

  def stub_mfa_environment
    stub_recovery_environment
    allow(ENV).to receive(:[]).with("CUSTOMER_MFA_ENABLED").and_return("true")
    allow(ENV).to receive(:[]).with("CUSTOMER_MFA_ENCRYPTION_KEY").and_return("c9" * 32)
  end

  def totp_at(secret, time = Time.current)
    ROTP::TOTP.new(secret).at(time.to_i)
  end

  def active_credential(user)
    secret = Mfa::Totp.generate
    id = SecureRandom.uuid
    now = Time.current
    credential = CustomerMfaCredential.create!(user:, id:, last_totp_step: (now.to_i / 30 - 2) * 30,
      secret_ciphertext: Mfa::Totp.encrypt(secret, user_id: user.id, id:, purpose: "active"))
    [ credential, secret ]
  end
end
