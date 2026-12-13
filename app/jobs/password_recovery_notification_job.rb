class PasswordRecoveryNotificationJob < ApplicationJob
  class DeliveryFailed < StandardError; end

  self.enqueue_after_transaction_commit = false

  retry_on DeliveryFailed, wait: 5.seconds, attempts: 3

  def perform(notification_id)
    return unless enabled?

    notification = notification_model.find_by(id: notification_id)
    return unless notification

    notification.with_lock do
      next if notification.delivered_at

      contact = notification.user_email
      next unless contact&.verified_at

      transmit(notification, contact.email)
      notification.update!(delivered_at: Time.current)
    end
  end

  private

  def enabled?
    PasswordRecovery::Configuration.enabled?
  end

  def notification_model
    PasswordRecoveryNotification
  end

  def deliver_notice(_notification, recipient)
    ContactVerification::SimulatedDelivery.security_notice(recipient:)
  end

  def transmit(notification, recipient)
    return if deliver_notice(notification, recipient)

    raise DeliveryFailed, "Falha no aviso simulado de segurança"
  rescue StandardError
    raise DeliveryFailed, "Falha no aviso simulado de segurança", cause: nil
  end
end
