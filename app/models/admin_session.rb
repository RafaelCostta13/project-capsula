class AdminSession < ApplicationRecord
  scope :active_at, ->(now, idle) { where(revoked_at: nil).where("expires_at > ? AND last_seen_at > ?", now, now - idle) }

  belongs_to :credential, class_name: "AdminMfaCredential", optional: true

  def self.revoke_all(admin, now)
    where(admin_user: admin, revoked_at: nil, authenticated_at: ..now).update_all(revoked_at: now, updated_at: now)
  end

  attr_readonly :id, :admin_user_id, :token_digest, :csrf_token_digest, :credential_id, :authenticated_at, :expires_at, :mfa_verified_at

  belongs_to :admin_user, inverse_of: :admin_sessions
end
