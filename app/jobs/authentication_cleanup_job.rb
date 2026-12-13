class AuthenticationCleanupJob < ApplicationJob
  BATCH_SIZE = 500

  def perform
    now = Time.current
    session_retention = Authentication::Configuration.integer(ENV, "AUTH_SESSION_RETENTION_SECONDS", 604_800, 1..2_592_000)
    rate_retention = Authentication::Configuration.integer(ENV, "AUTH_RATE_LIMIT_RETENTION_SECONDS", 86_400, 1..2_592_000)
    [ UserSession, RegistrationSession ].each do |model|
      cutoff = now - session_retention
      expired = model.where(expires_at: ..cutoff).or(model.where(revoked_at: ..cutoff))
      prune(expired)
    end
    prune_verifications(now)
    prune_password_recovery(now)
    prune_customer_mfa(now)
    prune(AuthenticationRateLimit.where(window_ends_at: ..(now - rate_retention)))
  end

  private

  def prune_verifications(now)
    retention = ContactVerification::Configuration.retention
    discarded = ContactVerificationChallenge.where(expires_at: ..now).where.not(delivery_payload: nil)
    ids = discarded.order(:id).limit(BATCH_SIZE).lock("FOR UPDATE SKIP LOCKED").select(:id)
    discarded.where(id: ids).update_all(delivery_payload: nil)
    prune(ContactVerificationChallenge.where(expires_at: ..(now - retention)))
  end

  def prune_password_recovery(now)
    cutoff = now - PasswordRecovery::Configuration.retention
    prune(PasswordRecoveryRequest.where(expires_at: ..cutoff))
    prune(PersonalRecoveryCode.where(consumed_at: ..cutoff).or(PersonalRecoveryCode.where(revoked_at: ..cutoff)))
  end

  def prune_customer_mfa(now)
    cutoff = now - Mfa::Configuration.retention
    expired = CustomerMfaContext.open.where(expires_at: ..now).where.not(secret_ciphertext: nil)
    ids = expired.order(:id).limit(BATCH_SIZE).lock("FOR UPDATE SKIP LOCKED").select(:id)
    expired.where(id: ids).update_all(secret_ciphertext: nil, revoked_at: now)
    prune(CustomerMfaContext.where(expires_at: ..cutoff))
    prune(CustomerMfaRecoveryCode.where(consumed_at: ..cutoff).or(CustomerMfaRecoveryCode.where(revoked_at: ..cutoff)))
    prune(CustomerMfaNotification.where(created_at: ..cutoff))
  end

  def prune(scope)
    ids = scope.order(:id).limit(BATCH_SIZE).lock("FOR UPDATE SKIP LOCKED").select(:id)
    scope.where(id: ids).delete_all
  end
end
