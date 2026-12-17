module EncryptedStorage
  module Integrity
    class Scheduler
      def initialize(policy)
        @policy = policy
      end

      def call
        control = EncryptedStorageControl.find_or_create_by!(id: "scheduler")
        control.with_lock(requires_new: true) do
          @now = Time.current
          @blocked_roles = EncryptedStorageControl.where(id: %w[primary secondary], retry_at: @now..).pluck(:id)
          @capacity = [ @policy.batch - outstanding, 0 ].max
          dispatch
          control.update!(last_scheduler_at: @now)
        end
        flag_overdue
        Indicators.refresh(control, @policy)
        Incidents.resolve("scheduler_failed", at: @now)
      rescue ActiveRecord::ActiveRecordError, ActiveJob::EnqueueError
        record_failure
        raise ActiveJob::EnqueueError, "rf024_scheduler_failed", cause: nil
      end

      private

      def outstanding
        [ SolidQueue::ReadyExecution, SolidQueue::ClaimedExecution, SolidQueue::ScheduledExecution ].sum do |model|
          model.where(job_id: SolidQueue::Job.where(queue_name: Policy::QUEUE)).count
        end
      end

      def dispatch
        # Each cycle leaves part of its available budget for the ordinary periodic queues.
        urgent = @capacity / 2
        urgent = 1 if @capacity == 1 && (@now.to_i / @policy.schedule).odd?
        critical = due(:next_integrity_check_at).where(health_state: %w[unavailable missing corrupted])
        repairs = due(:repair_due_at).where(conclusive_state: Policy::LOST)
          .where(encrypted_object_id: potential_sources)
        check_budget = repairs.exists? ? urgent - (urgent / 2) : urgent
        check_budget = 0 if urgent == 1 && (@now.to_i / @policy.schedule % 4 == 3)
        used = enqueue(critical.where.not(encrypted_object_id: potential_sources), EncryptedObjectIntegrityJob, check_budget)
        used += enqueue(critical, EncryptedObjectIntegrityJob, check_budget - used)
        used += enqueue(repairs, EncryptedObjectRepairJob, urgent - used)
        dispatch_periodic(@capacity - used)
      end

      def dispatch_periodic(budget)
        normal_states = %w[healthy verification_pending]
        integrals = due(:next_integrity_check_at)
        head_checks = due(:next_existence_check_at)
        used = enqueue(integrals.where(health_state: normal_states), EncryptedObjectIntegrityJob, budget > 1 ? budget - 1 : budget)
        used += enqueue(head_checks.where(health_state: normal_states), EncryptedObjectExistenceCheckJob, budget - used)
        used += enqueue(integrals.where(health_state: normal_states), EncryptedObjectIntegrityJob, budget - used)
        used += enqueue(integrals, EncryptedObjectIntegrityJob, budget - used)
        enqueue(head_checks, EncryptedObjectExistenceCheckJob, budget - used)
      end

      def due(column)
        eligible.where(column => ..@now).where("dispatch_until IS NULL OR dispatch_until <= ?", @now)
          .where("work_until IS NULL OR work_until <= ?", @now).where.not(storage_role: @blocked_roles)
          .order(column, :id)
      end

      def eligible
        EncryptedObjectReplica.where(state: "verified",
          encrypted_object_id: EncryptedObject.where(state: "redundant_verified").select(:id))
      end

      def potential_sources
        EncryptedObjectReplica.where(health_state: %w[healthy verification_pending]).where.not(storage_role: @blocked_roles)
          .where("conclusive_state IS NULL OR conclusive_state NOT IN (?)", Policy::LOST).select(:encrypted_object_id)
      end

      def enqueue(scope, job_class, limit)
        return 0 unless limit.positive?

        scope.limit(limit).lock("FOR UPDATE SKIP LOCKED").to_a.count do |replica|
          job = job_class.perform_later(replica.id)
          raise ActiveJob::EnqueueError unless job

          replica.update!(dispatch_until: @now + Policy::LEASE)
          true
        end
      end

      def flag_overdue
        eligible.where(next_integrity_check_at: ..(@now - @policy.reassessment))
          .where(<<~SQL.squish)
            NOT EXISTS (SELECT 1 FROM encrypted_storage_incidents i
              WHERE i.encrypted_object_id = encrypted_object_replicas.encrypted_object_id
                AND i.storage_role = encrypted_object_replicas.storage_role
                AND i.category = 'verification_overdue' AND i.state = 'open')
          SQL
          .order(:next_integrity_check_at, :id).limit(@policy.batch).each do |replica|
            Incidents.open("verification_overdue", severity: "warning", object_id: replica.encrypted_object_id,
              role: replica.storage_role, at: @now)
          end
      end

      def record_failure
        Incidents.open("scheduler_failed", severity: "high")
      rescue ActiveRecord::ActiveRecordError
        Rails.logger.error("rf024 code=scheduler_database_unavailable")
      end
    end
  end
end
