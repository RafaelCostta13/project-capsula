module EncryptedStorage
  module Integrity
    class Assessment
      def initialize(replica, policy, now)
        @replica, @policy, @now = replica, policy, now
      end

      def record(result, kind:)
        attributes = {}
        attributes[:last_existence_check_at] = @now if kind == "existence"

        case result.state
        when "unavailable"
          failures = [ @replica.check_failures + 1, 3 ].min
          delay = if failures == 3 || result.code == "storage_access_denied"
            @policy.reassessment
          else
            @policy.delay(failures)
          end
          attributes.merge!(health_state: "unavailable", check_failures: failures, integrity_error_code: result.code)
          attributes[kind == "existence" ? :next_existence_check_at : :next_integrity_check_at] = @now + delay
        when "exists"
          attributes[:next_existence_check_at] = next_existence
          attributes[:observed_size] = result.size if @replica.observed_sha256.nil?
          attributes[:next_integrity_check_at] = @now if %w[missing unavailable].include?(@replica.health_state)
        else
          attributes.merge!(conclusive_attributes(result))
          if result.state == "healthy"
            attributes.merge!(healthy_attributes)
          else
            attributes.merge!(next_integrity_check_at: @now + @policy.reassessment,
              repair_due_at: @replica.repair_due_at || @now, next_existence_check_at: next_existence)
          end
        end

        attributes[:last_integrity_check_at] = @now if kind == "integrity" || %w[healthy corrupted].include?(result.state)
        @replica.update!(attributes)
        StorageStatus.observe(@replica.storage_role, result, @policy, @now)
        update_incidents(result)
      end

      def conclusive_attributes(result)
        { health_state: result.state, conclusive_state: result.state, integrity_error_code: result.code,
          check_failures: 0, observed_size: result.size, observed_sha256: result.sha256 }
      end

      def healthy_attributes
        { last_successful_integrity_check_at: @now, next_existence_check_at: next_existence,
          next_integrity_check_at: @now + @policy.periodic_delay(@policy.integral, @replica.id),
          repair_due_at: nil, repair_attempts: 0 }
      end

      private

      def next_existence
        @now + @policy.periodic_delay(@policy.existence, @replica.id)
      end

      def update_incidents(result)
        scope = { object_id: @replica.encrypted_object_id, role: @replica.storage_role, at: @now }
        if result.state == "healthy"
          Incidents.resolve(%w[copy_missing copy_corrupted repair_failed verification_overdue], **scope)
        elsif Policy::LOST.include?(result.state)
          Incidents.open("copy_#{result.state}", severity: "high", code: result.code, **scope)
        end
      end
    end
  end
end
