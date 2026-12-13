module ExpiringCustomerSession
  extend ActiveSupport::Concern

  included do
    attr_readonly :id, :user_id, :token_digest, :csrf_token_digest, :authenticated_at, :expires_at

    scope :active_at, ->(now, idle) {
      where(revoked_at: nil).where("expires_at > ? AND last_seen_at > ?", now, now - idle)
    }
  end

  class_methods do
    def revoke_all(user, now: Time.current)
      where(user: user, revoked_at: nil).where(authenticated_at: ..now)
        .update_all(revoked_at: now, updated_at: now)
    end
  end

  def revoke(now: Time.current)
    self.class.where(id: id, revoked_at: nil).where(authenticated_at: ..now)
      .update_all(revoked_at: now, updated_at: now)
  end

  def touch_activity(configuration, now: Time.current)
    self.class.active_at(now, configuration.idle_timeout).where(id: id)
      .where(last_seen_at: ..(now - configuration.touch_interval))
      .update_all(last_seen_at: now, updated_at: now)
  end
end
