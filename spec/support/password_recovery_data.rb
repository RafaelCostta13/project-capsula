require_relative "contact_verification_data"

module PasswordRecoveryData
  include ContactVerificationData

  NEW_PASSWORD = "Senha sintética nova 2026"

  def stub_recovery_environment
    stub_verification_environment
    allow(ENV).to receive(:[]).with("PASSWORD_RECOVERY_ENABLED").and_return("true")
    @deliveries = []
    allow(ContactVerification::SimulatedDelivery).to receive(:deliver).and_wrap_original do |original, **message|
      @deliveries << message
      original.call(**message)
    end
  end

  def complete_registration_fixture
    _, session, token, csrf = create_verification_account(Registration::Flow.new(Authentication::Configuration.new))
    user = session.user
    now = Time.current
    user.user_emails.update_all(verified_at: now)
    user.user_phone.update!(verified_at: now)
    user.update!(registration_status: "contacts_verified", registration_completed_at: now)
    [ user, session, token, csrf ]
  end

  def delivered_code(id)
    ContactVerificationDeliveryJob.perform_now(id)
    @deliveries.last.fetch(:code)
  end
end
