class CustomerMfaContext < ApplicationRecord
  belongs_to :user
  belongs_to :credential, class_name: "CustomerMfaCredential", optional: true

  scope :open, -> { where(consumed_at: nil, revoked_at: nil) }

  def usable_at?(now)
    consumed_at.nil? && revoked_at.nil? && expires_at > now && attempts_count < Mfa::Configuration.max_attempts
  end

  def reject_attempt!(now)
    attempts = attempts_count + 1
    if attempts >= Mfa::Configuration.max_attempts
      update!(attempts_count: attempts, revoked_at: now, secret_ciphertext: nil)
    else
      update!(attempts_count: attempts)
    end
  end

  def self.revoke_all(user, now:)
    open.where(user:).where(created_at: ..now).update_all(revoked_at: now, secret_ciphertext: nil)
  end
end
