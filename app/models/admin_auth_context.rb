class AdminAuthContext < ApplicationRecord
  belongs_to :admin_user
  belongs_to :credential, class_name: "AdminMfaCredential", optional: true
  belongs_to :admin_session, optional: true

  scope :open, -> { where(consumed_at: nil, revoked_at: nil) }

  def active_at?(now)
    consumed_at.nil? && revoked_at.nil? && expires_at > now && attempts_count < 5
  end

  def consume!(now)
    update!(consumed_at: now, secret_ciphertext: nil, proposed_password_digest: nil)
  end

  def reject_attempt!(now)
    attempts = attempts_count + 1
    if attempts >= 5
      update!(attempts_count: attempts, revoked_at: now, secret_ciphertext: nil, proposed_password_digest: nil)
    else
      update!(attempts_count: attempts)
    end
  end

  def self.revoke_all(admin, now)
    open.where(admin_user: admin, created_at: ..now).update_all(revoked_at: now, secret_ciphertext: nil, proposed_password_digest: nil)
  end
end
