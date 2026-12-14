module DepositVideos
  class ProcessingRequest
    class Failure < StandardError
      attr_reader :status, :retry_after

      def initialize(code, status, retry_after: nil)
        super(code)
        @status = status
        @retry_after = retry_after
      end
    end

    CAPACITY_LOCK = 17_016_001

    def initialize(deposit, configuration: ProcessingConfiguration.new)
      @deposit = deposit
      @configuration = configuration
    end

    def enqueue
      DepositVideoProcessing.transaction do
        DepositVideoProcessing.with_connection do |connection|
          connection.execute("SELECT pg_advisory_xact_lock(#{CAPACITY_LOCK})")
        end
        check_capsule!
        @deposit.lock!("FOR NO KEY UPDATE")
        video = find_video(lock: true)
        raise Failure.new("deposit_conflict", 409) unless video.original_storage_status == "available" || video.processing&.status == "processed"
        operation = operation_for(video)
        raise Failure.new("deposit_conflict", 409) unless @deposit.status == "draft"

        now = Time.current
        raise Failure.new("processing_expiration_too_close", 409) if video.expires_at < now + @configuration.expiration_reserve

        recover_interrupted(now)
        record = video.processing || video.build_processing(id: SecureRandom.uuid, video_profile: video.video_profile)
        check_previous!(record, now)
        check_capacity!

        job = ProcessDepositVideoJob.new(record.id)
        record.update!(operation:, status: "queued", processing_job_id: job.job_id, requested_at: now,
          attempt_count: 0, started_at: nil, completed_at: nil, processing_error_code: nil)
        raise Failure.new("processing_enqueue_failed", 503) unless job.enqueue

        record
      end
    rescue SolidQueue::Job::EnqueueError, ActiveRecord::ActiveRecordError => error
      raise if error.is_a?(ActiveRecord::RecordNotFound)

      raise Failure.new("processing_enqueue_failed", 503), cause: nil
    end

    def show
      DepositVideoProcessing.find_by!(deposit_video_id: find_video.id)
    end

    def cancel
      @deposit.with_lock("FOR NO KEY UPDATE") do
        video = find_video(lock: true)
        processing = DepositVideoProcessing.active.lock.find_by(deposit_video_id: video.id)
        unless processing
          previous = video.processing
          raise ActiveRecord::RecordNotFound unless previous

          code = previous.status == "processed" ? "processing_already_completed" : "deposit_conflict"
          raise Failure.new(code, 409)
        end

        processing.update!(status: "cancelled", completed_at: Time.current, processing_error_code: nil)
        processing
      end
    end

    private

    def find_video(lock: false)
      scope = DepositVideo.unexpired
      scope = scope.lock if lock
      scope.find_by!(deposit_id: @deposit.id)
    end

    def check_capsule!
      Deposit.lock_participating_capsule!(@deposit.capsule_id)
    rescue ActiveRecord::RecordNotFound, Deposit::CapsuleUnavailable
      raise Failure.new("deposit_conflict", 409), cause: nil
    end

    def operation_for(video)
      raise Failure.new("video_not_validated", 409) unless video.status == "validated"
      raise Failure.new("unsupported_video_profile", 422) unless video.video_profile == Profile::ID

      case video.compatibility_status
      when "compatible" then raise Failure.new("video_already_compatible", 409)
      when "remux_required" then "remux"
      when "transcoding_required" then "transcode"
      else raise Failure.new(video.compatibility_error_code || "unsupported_video_profile", 422)
      end
    end

    def check_previous!(record, now)
      return if record.new_record?
      raise Failure.new("processing_already_completed", 409) if record.status == "processed"
      if %w[queued processing].include?(record.status) ||
          (record.status == "cancelled" && record.started_at && record.pending_job?)
        raise Failure.new("processing_already_active", 409)
      end
      if record.requested_at > now - @configuration.request_interval
        raise Failure.new("processing_retry_too_soon", 429, retry_after: @configuration.request_interval)
      end
    end

    def recover_interrupted(now)
      cutoff = now - @configuration.maximum_runtime
      DepositVideoProcessing.active.where("COALESCE(started_at, requested_at) < ?", cutoff).lock.each do |record|
        next if record.pending_job?

        if record.status == "queued"
          record.update!(status: "cancelled", completed_at: now)
        else
          record.update!(status: "processing_failed", completed_at: now, processing_error_code: "processing_interrupted")
        end
      end
    end

    def check_capacity!
      active = DepositVideoProcessing.active
      raise Failure.new("processing_queue_full", 503, retry_after: 60) if active.count >= @configuration.global_limit

      videos = DepositVideo.where(deposit_id: Deposit.where(user_id: @deposit.user_id).select(:id)).select(:id)
      if active.where(deposit_video_id: videos).count >= @configuration.user_limit
        raise Failure.new("processing_user_limit", 429, retry_after: 60)
      end
    end
  end
end
