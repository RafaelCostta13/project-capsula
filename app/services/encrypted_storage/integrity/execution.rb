module EncryptedStorage
  module Integrity
    class Execution
      DUE = { "existence" => :next_existence_check_at, "integrity" => :next_integrity_check_at,
        "repair" => :repair_due_at }.freeze

      def initialize(replica_id, kind, policy)
        @replica = EncryptedObjectReplica.find_by(id: replica_id)
        @object = @replica&.encrypted_object
        @kind, @policy = kind, policy
      end

      def call
        return unless @object && claim

        if repair?
          repair
        else
          result = Observation.read(@object, @replica, storage(@replica), @kind)
          finish { |now| Assessment.new(@replica, @policy, now).record(result, kind: @kind) }
        end
      rescue Storage::Errors::ConfigurationError
        result = Observation::Result.new("unavailable", "storage_configuration_invalid", nil, nil)
        finish do |now|
          Assessment.new(@replica, @policy, now).record(result, kind: @kind) unless repair?
          repair_failed(result, now) if repair?
        end
      end

      private

      def repair? = @kind == "repair"

      def claim
        @object.with_lock do
          @replica.reload
          now = Time.current
          next false unless eligible? && due?(now)

          other = @object.replicas.where.not(id: @replica.id).first!
          next false if active?(other, now) && (repair? || other.work_kind == "repair")
          next false if repair? && !source_possible?(other, now)

          @source = other if repair?
          @token = SecureRandom.uuid
          @selected = @replica.selected_transfer_id
          @replica.update!(work_token: @token, work_kind: @kind, work_until: now + Policy::LEASE, **repair_schedule(now))
          true
        end
      end

      def eligible?
        @object.state == "redundant_verified" && @replica.verified? &&
          @replica.storage_key_prefix == @object.storage_key_prefix &&
          @object.matches?(@replica.verified_size, @replica.verified_sha256)
      end

      def due?(now)
        due_at = @replica.public_send(DUE.fetch(@kind))
        !active?(@replica, now) && due_at && due_at <= now &&
          !EncryptedStorageControl.where(id: @replica.storage_role, retry_at: now..).exists?
      end

      def active?(replica, now)
        replica.work_until && replica.work_until > now
      end

      def source_possible?(source, now)
        Policy::LOST.include?(@replica.conclusive_state) &&
          source.verified? && source.storage_key_prefix == @object.storage_key_prefix &&
          @object.matches?(source.verified_size, source.verified_sha256) &&
          !Policy::LOST.include?(source.conclusive_state) &&
          !EncryptedStorageControl.where(id: source.storage_role, retry_at: now..).exists?
      end

      def storage(replica)
        Storage::Registry.fetch(replica.storage_role == "primary" ? :encrypted_repair_primary : :encrypted_repair_secondary)
      end

      def fenced
        @object.with_lock do
          @replica.reload
          now = Time.current
          next unless eligible? && @replica.selected_transfer_id == @selected &&
            @replica.work_token == @token && active?(@replica, now)

          yield now
        end
      end

      def finish
        fenced do |now|
          yield now
          @replica.update!(work_token: nil, work_kind: nil, work_until: nil, dispatch_until: nil)
          Health.new(@object, @policy, now).update_incidents
        end
      end

      def repair
        source_transfer = Transfer.new(@object, @source, storage(@source))
        target_transfer = Transfer.new(@object, @replica, storage(@replica))
        source_verified = false
        selected = nil

        result = Observation.capture do
          source_transfer.with_verified_snapshot do |snapshot|
            source_verified = true
            selected = recover_target(target_transfer, snapshot)
          end
          selected && Observation::Result.new("healthy", nil, selected.last.size, [ selected.last.sha256 ].pack("H*"))
        rescue Transfer::Rejected => error
          info = error.observation
          Observation::Result.new("corrupted", "integrity_mismatch", info&.size, info && [ info.sha256 ].pack("H*"))
        end

        return unless result

        finish { |now| confirm_repair(source_verified, selected&.first, result, now) }
      end

      def recover_target(transfer, snapshot)
        candidates = @replica.transfers.where(replaces_transfer_id: @selected).order(created_at: :desc, id: :desc)
          .limit(Preservation::ATTEMPTS)
        reconciled = transfer.reconcile(candidates, skip_rejected: true)
        return reconciled if reconciled

        candidate = fenced do
          @replica.transfers.create!(replaces_transfer_id: @selected, replaced_health_state: @replica.conclusive_state,
            replaced_observed_size: @replica.observed_size, replaced_observed_sha256: @replica.observed_sha256)
        end
        [ candidate.id, transfer.upload!(candidate, snapshot) ] if candidate
      end

      def confirm_repair(source_verified, candidate_id, result, now)
        # Opposite-direction repairs on different envelopes share the same storage circuit rows.
        EncryptedStorageControl.where(id: [ @source.storage_role, @replica.storage_role ]).order(:id).lock.load
        source_result = if source_verified
          Observation::Result.new("healthy", nil, @object.envelope_size, @object.envelope_sha256)
        else
          result
        end
        Assessment.new(@source, @policy, now).record(source_result, kind: "integrity")

        if candidate_id && @object.matches?(result.size, result.sha256)
          @replica.update!(selected_transfer_id: candidate_id, verified_at: now, verified_size: result.size,
            verified_sha256: result.sha256)
          Assessment.new(@replica, @policy, now).record(result, kind: "integrity")
        else
          StorageStatus.observe(@replica.storage_role, result, @policy, now) if source_verified
          repair_failed(result, now)
        end
      end

      def repair_schedule(now)
        return {} unless repair?

        attempt = (@replica.repair_attempts % Preservation::ATTEMPTS) + 1
        { repair_attempts: attempt, repair_due_at: now + repair_delay(attempt) }
      end

      def repair_delay(attempt, code = nil)
        return @policy.reassessment if attempt >= Preservation::ATTEMPTS || code == "storage_access_denied"

        @policy.delay(attempt)
      end

      def repair_failed(result, now)
        @replica.update!(repair_due_at: now + repair_delay(@replica.repair_attempts, result.code))
        Incidents.open("repair_failed", severity: "high", code: result.code || "repair_rejected",
          object_id: @object.id, role: @replica.storage_role, at: now)
      end
    end
  end
end
