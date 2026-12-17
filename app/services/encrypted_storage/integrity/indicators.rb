module EncryptedStorage
  module Integrity
    class Indicators
      REFRESH_INTERVAL = 5.minutes

      def self.refresh(control, policy)
        now = Time.current
        return if control.collected_at && control.collected_at + REFRESH_INTERVAL > now

        indicators = EncryptedObjectReplica.with_connection do |connection|
          parameters = { now:, freshness: now - policy.integral, overdue: now - policy.reassessment }
          sql = EncryptedObjectReplica.sanitize_sql_array([ <<~SQL, parameters ])
            WITH health AS (
              SELECT r.encrypted_object_id,
                count(*) FILTER (WHERE health_state = 'healthy' AND last_successful_integrity_check_at >= :freshness
                  AND (c.last_failure_at IS NULL OR c.last_success_at >= c.last_failure_at)) AS healthy_copies,
                bool_or(last_successful_integrity_check_at >= :freshness) AS recently_verified,
                bool_or(conclusive_state IN ('missing', 'corrupted')) AS known_damage,
                bool_or(repair_due_at IS NOT NULL) AS needs_repair,
                count(*) FILTER (WHERE work_kind = 'repair' AND work_until > :now) AS repairs_running,
                count(*) FILTER (WHERE repair_due_at IS NOT NULL AND
                  (work_kind IS DISTINCT FROM 'repair' OR work_until <= :now)) AS repairs_pending,
                count(*) FILTER (WHERE t.replaces_transfer_id IS NOT NULL) AS recovered_replicas,
                count(*) FILTER (WHERE next_integrity_check_at <= :overdue) AS overdue_checks
              FROM encrypted_object_replicas r
              JOIN encrypted_objects o ON o.id = r.encrypted_object_id AND o.state = 'redundant_verified'
              JOIN encrypted_object_transfers t ON t.id = r.selected_transfer_id
              JOIN encrypted_storage_controls c ON c.id = r.storage_role
              GROUP BY r.encrypted_object_id
            )
            SELECT count(*) AS monitored_envelopes,
              count(*) FILTER (WHERE recently_verified) AS recently_verified_envelopes,
              count(*) FILTER (WHERE healthy_copies = 2) AS healthy,
              count(*) FILTER (WHERE healthy_copies = 1 AND needs_repair) AS recovery_required,
              count(*) FILTER (WHERE healthy_copies = 1 AND NOT needs_repair) AS degraded,
              count(*) FILTER (WHERE healthy_copies = 0 AND known_damage) AS critical,
              count(*) FILTER (WHERE healthy_copies = 0 AND NOT coalesce(known_damage, false)) AS unknown,
              coalesce(sum(repairs_running), 0)::bigint AS repairs_running,
              coalesce(sum(repairs_pending), 0)::bigint AS repairs_pending,
              coalesce(sum(recovered_replicas), 0)::bigint AS recovered_replicas,
              coalesce(sum(overdue_checks), 0)::bigint AS overdue_checks
            FROM health
          SQL
          connection.select_one(sql)
        end
        incidents = EncryptedStorageIncident.active.group(:severity).count
        control.update!(collected_at: now, indicators: indicators.merge(
          "active_incidents" => incidents.values.sum, "critical_incidents" => incidents.fetch("critical", 0)))
      end

      def self.read(policy)
        controls = EncryptedStorageControl.all.index_by(&:id)
        scheduler = controls["scheduler"]
        now = Time.current
        {
          updated_at: scheduler&.collected_at,
          last_scheduler_at: scheduler&.last_scheduler_at,
          stale: !scheduler&.collected_at || scheduler.collected_at < now - 2 * REFRESH_INTERVAL ||
            !scheduler.last_scheduler_at || scheduler.last_scheduler_at < now - 3 * policy.schedule,
          indicators: scheduler&.indicators,
          storages: %w[primary secondary].map { |role| storage(role, controls[role], now, policy) }
        }
      end

      def self.storage(role, control, now, policy)
        seen = [ control&.last_success_at, control&.last_failure_at ].compact.max
        status = if !seen || seen < now - policy.existence
          "unknown"
        elsif seen == control.last_failure_at
          "unavailable"
        else
          "available"
        end
        { role:, status:, observed_at: seen, retry_at: control&.retry_at }
      end
      private_class_method :storage
    end
  end
end
