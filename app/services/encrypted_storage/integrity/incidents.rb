module EncryptedStorage
  module Integrity
    module Incidents
      CATEGORIES = %w[copy_missing copy_corrupted storage_unavailable authorization_failed redundancy_compromised
        no_verified_source repair_failed verification_overdue scheduler_failed].freeze
      SEVERITIES = %w[warning high critical].freeze

      def self.open(category, severity:, code: category, object_id: nil, role: nil, at: Time.current)
        EncryptedStorageIncident.upsert({
          category:, severity:, error_code: code, encrypted_object_id: object_id, storage_role: role,
          first_seen_at: at, last_seen_at: at
        }, unique_by: :one_active_encrypted_storage_incident, on_duplicate: Arel.sql(
          "last_seen_at = EXCLUDED.last_seen_at, severity = EXCLUDED.severity, error_code = EXCLUDED.error_code, " \
          "occurrences = encrypted_storage_incidents.occurrences + 1"
        ))
      end

      def self.resolve(categories, object_id: nil, role: nil, at: Time.current)
        EncryptedStorageIncident.active.where(category: categories, encrypted_object_id: object_id, storage_role: role)
          .update_all(state: "resolved", resolved_at: at)
      end
    end
  end
end
