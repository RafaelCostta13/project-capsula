require_relative "authentication_data"

module ContactVerificationData
  include AuthenticationData

  def verification_environment
    authentication_environment.merge(
      "REGISTRATION_ENABLED" => "true",
      "CONTACT_VERIFICATION_ENABLED" => "true",
      "CONTACT_VERIFICATION_HMAC_SECRET" => "a1" * 32,
      "CONTACT_VERIFICATION_DELIVERY_SECRET" => "b2" * 32
    )
  end

  def stub_verification_environment
    allow(ENV).to receive(:[]).and_call_original
    verification_environment.each { |key, value| allow(ENV).to receive(:[]).with(key).and_return(value) }
    config = Authentication::Configuration.new(env: verification_environment)
    allow(Authentication::Configuration).to receive(:new).and_return(config)
  end

  def create_verification_account(registration, name: "Cliente sintético")
    tag = SecureRandom.hex(8)
    registration.create(name:, password: AuthenticationData::PASSWORD,
      emails: Array.new(2) { |index| "rf007.#{index}+#{tag}@example.invalid" }, whatsapp: "+12025550101")
  end
end
