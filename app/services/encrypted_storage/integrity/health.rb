module EncryptedStorage
  module Integrity
    class Health
      def initialize(object, policy, now)
        @object, @policy, @now = object, policy, now
        @replicas = object.replicas.to_a
        @unavailable = EncryptedStorageControl.where(id: %w[primary secondary])
          .where("last_failure_at > last_success_at OR (last_failure_at IS NOT NULL AND last_success_at IS NULL)").pluck(:id)
      end

      def state
        healthy = @replicas.count { |replica| fresh?(replica) }
        return "healthy" if healthy == 2
        return "recovery_required" if healthy == 1 && @replicas.any? { |replica| replica.repair_due_at || replica.work_kind == "repair" }
        return "degraded" if healthy == 1
        return "critical" if @replicas.any? { |replica| Policy::LOST.include?(replica.conclusive_state) }

        "unknown"
      end

      def update_incidents
        status = state
        if status == "healthy"
          Incidents.resolve(%w[redundancy_compromised no_verified_source], object_id: @object.id, at: @now)
        elsif @replicas.any? { |replica| replica.health_state != "verification_pending" }
          Incidents.open("redundancy_compromised", severity: "high", code: status, object_id: @object.id, at: @now)
          if status == "critical" || @replicas.all? { |replica| replica.health_state == "unavailable" }
            Incidents.open("no_verified_source", severity: "critical", code: status, object_id: @object.id, at: @now)
          elsif %w[degraded recovery_required].include?(status)
            Incidents.resolve("no_verified_source", object_id: @object.id, at: @now)
          end
        end
      end

      private

      def fresh?(replica)
        !@unavailable.include?(replica.storage_role) && replica.health_state == "healthy" &&
          replica.last_successful_integrity_check_at &&
          replica.last_successful_integrity_check_at + @policy.integral >= @now
      end
    end
  end
end
