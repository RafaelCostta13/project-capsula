module Administration
  class Provisioning
    class Invalid < StandardError; end

    def initialize
      ApiProfile.database_role!("capsule_provision")
      @audit = Audit.new(origin: "provision")
    end

    def create(email:, name:, role:, password:)
      raise Invalid unless Policy::ACTIONS.key?(role) && Authentication::PasswordPolicy.acceptable?(password)

      AdminUser.transaction do
        admin = AdminUser.new(email:, name:, role:)
        token = issue(admin, password)
        @audit.record("provisioned", admin:, resource: admin)
        token
      end
    end

    def reissue(email:, password:)
      raise Invalid unless Authentication::PasswordPolicy.acceptable?(password)

      admin = AdminUser.find_by!(email:)
      admin.with_lock do
        raise Invalid unless admin.status == "pending"

        token = issue(admin, password)
        AdminAuthContext.revoke_all(admin, Time.current)
        @audit.record("provision_reissued", admin:, resource: admin)
        token
      end
    end

    def disable(email:)
      admin = AdminUser.find_by!(email:)
      admin.with_lock do
        next if admin.status == "disabled"

        now = Time.current
        admin.update!(status: "disabled", disabled_at: now, provisioning_digest: nil, provisioning_expires_at: nil)
        AdminAuthContext.revoke_all(admin, now)
        AdminSession.revoke_all(admin, now)
        @audit.record("disabled", admin:, resource: admin)
        @audit.record("sessions_revoked", admin:, resource: admin)
      end
    end

    def prune
      now = Time.current
      cutoff = now - 7.days
      AdminAuthContext.open.where(expires_at: ..now).where.not(secret_ciphertext: nil)
        .update_all(revoked_at: now, secret_ciphertext: nil, proposed_password_digest: nil)
      AdminAuthContext.where(expires_at: ..cutoff).delete_all
      AdminSession.where(expires_at: ..cutoff).delete_all
      AdminRateLimit.where(window_ends_at: ..cutoff).delete_all
    end

    private

    def issue(admin, password)
      value = Authentication::SessionToken.generate
      admin.update!(password:, provisioning_digest: Authentication::SessionToken.digest(value),
        provisioning_expires_at: Time.current + Configuration.provision_ttl)
      value
    end
  end
end
