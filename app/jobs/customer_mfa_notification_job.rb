class CustomerMfaNotificationJob < PasswordRecoveryNotificationJob
  private

  def enabled?
    Mfa::Configuration.enabled?
  end

  def notification_model
    CustomerMfaNotification
  end

  def deliver_notice(notification, recipient)
    ContactVerification::SimulatedDelivery.security_notice(recipient:, mfa_event: notification.event)
  end
end
