module ContactVerification
  module SimulatedDelivery
    def self.deliver(channel:, recipient:, code:, purpose: "registration")
      enabled = case purpose
      when "registration" then Configuration.enabled?
      when "mfa_setup", "mfa_disable" then Mfa::Configuration.enabled?
      else PasswordRecovery::Configuration.enabled?
      end
      return false unless enabled && Code::FORMAT.match?(code)

      case channel
      when "email" then Authentication::LoginEmail.normalize(recipient) == recipient
      when "whatsapp" then UserPhone::FORMAT.match?(recipient)
      else false
      end
    end

    def self.security_notice(recipient:, mfa_event: nil)
      enabled = mfa_event ? Mfa::Configuration.enabled? : PasswordRecovery::Configuration.enabled?
      enabled && Authentication::LoginEmail.normalize(recipient) == recipient
    end
  end
end
