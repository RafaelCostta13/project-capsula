class ContactVerificationDeliveryJob < ApplicationJob
  class DeliveryFailed < StandardError; end

  self.enqueue_after_transaction_commit = false

  retry_on DeliveryFailed, wait: 5.seconds, attempts: 3

  def perform(challenge_id)
    candidate = ContactVerificationChallenge.find_by(id: challenge_id)
    return unless candidate && enabled?(candidate)

    user = candidate.user
    user.with_lock do
      recovery = PasswordRecoveryRequest.lock.find_by(id: candidate.recovery_request_id) if candidate.recovery_request_id
      challenge = ContactVerificationChallenge.lock.find_by(id: challenge_id)
      now = Time.current
      next unless challenge&.delivery_payload

      contact = challenge.current_contact if challenge.usable_at?(now) && permitted?(challenge, user, recovery, now)
      if contact
        deliver(challenge, contact, now)
      else
        challenge.update!(delivery_payload: nil, revoked_at: now)
      end
    end
  end

  private

  def enabled?(challenge)
    case challenge.purpose
    when "registration" then ContactVerification::Configuration.enabled?
    when "mfa_setup", "mfa_disable" then Mfa::Configuration.enabled?
    else PasswordRecovery::Configuration.enabled?
    end
  end

  def permitted?(challenge, user, recovery, now)
    return user.pending_registration? if challenge.purpose == "registration"
    return false unless recovery&.active_at?(now) && PasswordRecovery::Eligibility.allowed?(user)
    return true if recovery.kind == "password_reset"

    session_model = recovery.source_kind == "normal" ? UserSession : RegistrationSession
    configuration = Authentication::Configuration.new
    session = session_model.active_at(now, configuration.idle_timeout).lock.find_by(id: recovery.source_session_id, user: user)
    PasswordRecovery::PersonalCodes.authorized_source(session, user).present?
  rescue Authentication::Configuration::Invalid
    raise DeliveryFailed, "Falha na entrega simulada de verificação", cause: nil
  end

  def deliver(challenge, contact, now)
    recipient = challenge.recipient(contact)
    codes = ContactVerification::Code.new(ContactVerification::Configuration.new, challenge, recipient)
    code = codes.open
    unless code && codes.matches?(code) && transmit(challenge, recipient, code)
      raise DeliveryFailed, "Falha na entrega simulada de verificação"
    end

    challenge.update!(delivered_at: now, delivery_payload: nil)
  rescue ActiveSupport::MessageEncryptor::InvalidMessage, Authentication::Configuration::Invalid
    raise DeliveryFailed, "Falha na entrega simulada de verificação", cause: nil
  end

  def transmit(challenge, recipient, code)
    message = { channel: challenge.channel, recipient: recipient, code: code }
    message[:purpose] = challenge.purpose if challenge.purpose != "registration"
    ContactVerification::SimulatedDelivery.deliver(**message)
  rescue StandardError
    raise DeliveryFailed, "Falha na entrega simulada de verificação", cause: nil
  end
end
