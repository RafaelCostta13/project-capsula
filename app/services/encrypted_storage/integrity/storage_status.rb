module EncryptedStorage
  module Integrity
    module StorageStatus
      def self.observe(role, result, policy, now)
        return if %w[temporary_io_failed read_limit_exceeded].include?(result.code)

        control = EncryptedStorageControl.lock.find(role)
        if result.state == "unavailable"
          authorization = result.code == "storage_access_denied"
          category = authorization ? "authorization_failed" : "storage_unavailable"
          control.update!(last_failure_at: now, retry_at: now + (authorization ? policy.reassessment : policy.transient))
          Incidents.open(category, severity: "high", role:, code: result.code, at: now)
        else
          control.update!(last_success_at: now, retry_at: nil)
          Incidents.resolve(%w[authorization_failed storage_unavailable], role:, at: now)
        end
      end
    end
  end
end
