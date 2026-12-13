module AuthenticationData
  PASSWORD = "  Sénha sintética!  "
  ORIGIN = "http://localhost:5173"

  def authentication_environment
    {
      "AUTH_ALLOWED_ORIGINS" => ORIGIN,
      "AUTH_COOKIE_SECURE" => "false",
      "AUTH_RATE_LIMIT_HMAC_SECRET" => "f3" * 32
    }
  end

  def eligible_user(verified: 2, adult: true, password: PASSWORD, phone: :verified)
    user = User.create!(name: "Cliente Sintético", password: password, adult_declared_at: adult ? Time.current : nil)
    verified.times do |index|
      user.user_emails.create!(email: "cliente.#{index}+#{user.id}@example.invalid", verified_at: Time.current)
    end
    if phone
      user.create_user_phone!(phone_number: "+12025550101", verified_at: phone == :verified ? Time.current : nil)
    end
    user
  end
end
