module EncryptedStorage
  class Preservation
    LEASE = 10.minutes
    ATTEMPTS = 3
    RETRY_DELAYS = [ 10.seconds, 30.seconds ].freeze
    STORAGE_ROLE = "capsule_storage"
    PROFILE = "worker-storage"

    def self.store(result)
      CapsuleCryptography::SyntheticExecution.validate!
      # A savepoint cannot make the catalog durable if the caller's transaction can roll back.
      raise ArgumentError, "A preservação requer commit independente" if EncryptedObject.connection.transaction_open?

      raise ArgumentError, "Artefato RF022 inválido" unless result.is_a?(CapsuleCryptography::EnvelopeEncryption::Result)

      identity = result.identity
      binding = result.approval_binding
      object = EncryptedObject.transaction do
        record = EncryptedObject.create_or_find_by!(attempt_uuid: result.attempt_uuid) do |new_record|
          new_record.assign_attributes(capsule_id: identity.capsule_id, deposit_id: identity.deposit_id,
            owner_id: result.owner_id, object_uuid: identity.object_uuid, purpose: identity.purpose,
            envelope_version: identity.envelope_version, crypto_version: identity.crypto_version,
            key_generation: identity.key_generation, plaintext_size: result.size - CapsuleCryptography::EnvelopeV1::OVERHEAD_BYTES,
            envelope_size: result.size, envelope_sha256: result.sha256,
            approval_id: binding&.fetch(:id), approved_content: binding&.fetch(:content), recover_at: Time.current)
        end
        %w[primary secondary].each do |role|
          record.replicas.find_or_create_by!(storage_role: role) do |replica|
            replica.storage_key_prefix = record.storage_key_prefix
          end
        end
        record
      end

      Rails.logger.info("rf023 envelope_id=#{object.id} code=catalog_registered")
      new(object.id).run(result:)
      object.reload
    end

    def self.validate_worker!
      unless Rails.env.local? && ApiProfile.current == PROFILE && ENV["RF023_SYNTHETIC_EXECUTION"] == "true"
        raise ApiProfile::Invalid, "Replicação sintética indisponível"
      end

      ApiProfile.database_role!(STORAGE_ROLE)
    end

    def self.recover_due
      validate_worker!
      EncryptedObject.where(recover_at: ..Time.current).order(:recover_at).limit(25).pluck(:id).each do |id|
        EncryptedObjectReplicationJob.perform_later(id)
      end
    end

    def self.recover(id)
      validate_worker!
      new(id).run(explicit: true)
    end

    def self.replicate(id)
      validate_worker!
      new(id).run
    end

    def initialize(id)
      @object = EncryptedObject.find_by(id:)
    end

    def run(result: nil, explicit: false)
      return unless @object && claim(result:, explicit:)

      @result = result
      if @replica.storage_role == "primary"
        primary
      else
        secondary
      end
    rescue Transfer::Rejected => error
      fail_transfer(error.message, inconsistent: true, observation: error.observation)
    rescue Storage::Errors::SizeLimitError
      fail_transfer("integrity_mismatch", inconsistent: true)
    rescue Storage::Errors::ObjectNotFoundError
      fail_transfer("object_missing", retryable: true)
    rescue *Storage::S3Adapter::TRANSIENT_ERRORS
      fail_transfer("storage_unavailable", retryable: true)
    rescue Storage::Errors::OperationOutcomeUnknownError
      fail_transfer("write_outcome_unknown", retryable: true)
    rescue Storage::Errors::AuthenticationError, Storage::Errors::AccessDeniedError
      fail_transfer("storage_access_denied")
    rescue Storage::Errors::Error
      fail_transfer("storage_rejected")
    rescue IOError, SystemCallError
      fail_transfer("temporary_io_failed", retryable: true)
    end

    private

    def claim(result:, explicit:)
      @object.with_lock do
        now = Time.current
        next false if @object.terminal? || (@object.execution_token && @object.recover_at > now)
        next false unless result || explicit || (@object.recover_at && @object.recover_at <= now)

        primary = @object.replicas.find_by!(storage_role: "primary")
        next false if result && primary.verified?

        @replica = primary.verified? ? @object.replicas.find_by!(storage_role: "secondary") : primary
        if !explicit && !result && !@replica.verified? && @replica.transfer_attempts >= ATTEMPTS
          @replica.update!(state: "failed", last_error_code: "attempts_exhausted")
          release(state: "storage_failed")
          audit("attempts_exhausted")
          next false
        end

        unless @replica.storage_key_prefix == @object.storage_key_prefix && primary.storage_key_prefix == @object.storage_key_prefix
          @replica.update!(last_error_code: "storage_association_mismatch") unless @replica.verified?
          release(state: "storage_failed")
          audit("storage_association_mismatch")
          next false
        end

        @token = SecureRandom.uuid
        @object.update!(state: "replicating", execution_token: @token, recover_at: now + LEASE)
        unless @replica.verified?
          @replica.update!(state: "transferring", last_attempt_at: now, transfer_attempts: @replica.transfer_attempts + 1)
        end
        true
      end
    end

    def primary
      target = Transfer.new(@object, @replica, Storage::Registry.fetch(@result ? :encrypted_ingest : :encrypted_primary))
      existing = target.reconcile
      return finish(*existing) if existing
      return fail_transfer("primary_missing", retryable: true) unless @result

      candidate = reserve_candidate
      return unless candidate

      @result.with_io { |file| finish(candidate.id, target.upload!(candidate, file)) }
    end

    def secondary
      return finish if @replica.verified?

      target = Transfer.new(@object, @replica, Storage::Registry.fetch(:encrypted_secondary))
      source = Transfer.new(@object, @object.replicas.find_by!(storage_role: "primary"), Storage::Registry.fetch(:encrypted_primary))
      source.with_verified_snapshot do |file|
        existing = target.reconcile
        next finish(*existing) if existing

        candidate = reserve_candidate
        finish(candidate.id, target.upload!(candidate, file)) if candidate
      end
    end

    def reserve_candidate
      fenced { @replica.transfers.create! }
    end

    def finish(transfer_id = nil, integrity = nil)
      fenced do
        if transfer_id
          @replica.update!(state: "verified", selected_transfer_id: transfer_id, verified_size: integrity.size,
            verified_sha256: [ integrity.sha256 ].pack("H*"), verified_at: Time.current, last_error_code: nil)
        end

        if @replica.storage_role == "primary"
          release(state: "replicating", recover_at: Time.current)
          enqueue!
        else
          release
          Confirmation.new(@object).call
        end
        audit("verified")
      end
    end

    def fail_transfer(code, retryable: false, inconsistent: false, observation: nil)
      fenced do
        @replica.update!(state: inconsistent ? "inconsistent" : "failed", last_error_code: code,
          verified_size: observation&.size, verified_sha256: observation && [ observation.sha256 ].pack("H*"))
        delay = RETRY_DELAYS[@replica.transfer_attempts - 1] if retryable
        release(state: "storage_failed", recover_at: delay && Time.current + delay)
        enqueue! if delay
        audit(retryable && !delay ? "attempts_exhausted" : code)
      end
    end

    def fenced
      @object.with_lock do
        yield if @token && @object.execution_token == @token && @object.recover_at > Time.current
      end
    end

    def release(**attributes)
      @object.update!(execution_token: nil, recover_at: nil, **attributes)
    end

    def enqueue!
      job = EncryptedObjectReplicationJob.set(wait_until: @object.recover_at).perform_later(@object.id)
      raise ActiveJob::EnqueueError, "rf023_enqueue_failed" unless job
    end

    def audit(code)
      Rails.logger.info("rf023 envelope_id=#{@object.id} correlation_id=#{@token} storage_role=#{@replica.storage_role} state=#{@object.state} code=#{code}")
    end
  end
end
