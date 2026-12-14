module DepositVideos
  class ValidationRequest
    class Conflict < StandardError; end
    class Unavailable < StandardError; end

    def self.after_upload(video_id)
      video = DepositVideo.find_by(id: video_id)
      return unless video

      video.with_lock do
        if video.status == "uploaded" && video.validation_job_id.nil? && video.expires_at.future?
          new(video).enqueue
        end
      end
    rescue ActiveRecord::ActiveRecordError, Unavailable
      Rails.logger.warn("deposit_video_validation video_id=#{video_id} code=validation_enqueue_failed")
    end

    def self.manual(deposit)
      raise Conflict unless Rails.env.local?

      accepted = deposit.with_lock("FOR NO KEY UPDATE") do
        video = DepositVideo.unexpired.lock.find_by!(deposit_id: deposit.id)
        raise Conflict unless deposit.status == "draft"

        new(video).request
      end
      raise Unavailable unless accepted
    end

    def initialize(video)
      @video = video
    end

    def request
      raise Conflict unless @video.original_storage_status == "available"
      raise Conflict if @video.status == "rejected" || pending?
      if @video.status == "validated" && @video.video_profile.present?
        raise Conflict unless @video.compatibility_status == "compatible" && @video.content_sha256.nil?
      end
      raise Conflict if @video.validation_requested_at && @video.validation_requested_at > 60.seconds.ago

      if @video.status == "validating"
        configuration = ValidationConfiguration.new
        raise Conflict if @video.validation_started_at > (configuration.timeout + configuration.transfer_timeout).seconds.ago

        @video.update!(status: "validation_failed", validation_error_code: "validation_interrupted", validation_job_id: nil)
      end

      enqueue(manual: true)
    end

    def enqueue(manual: false)
      job = ValidateDepositVideoJob.new(@video.id)
      DepositVideo.transaction(requires_new: true) do
        raise Unavailable unless job.enqueue

        attributes = { validation_job_id: job.job_id }
        attributes[:validation_requested_at] = Time.current if manual
        # A new cycle replaces any pending retry and preserves the previous
        # public result until the worker acquires the new attempt.
        @video.update!(attributes)
      end
      true
    rescue Unavailable, SolidQueue::Job::EnqueueError, ActiveRecord::ActiveRecordError
      changes = { validation_job_id: nil }
      changes[:validation_error_code] = "validation_enqueue_failed" unless @video.status == "validated"
      @video.update!(changes)
      Rails.logger.warn("deposit_video_validation video_id=#{@video.id} code=validation_enqueue_failed")
      false
    end

    private

    def pending?
      return false unless @video.validation_job_id

      SolidQueue::Job.where(active_job_id: @video.validation_job_id, class_name: "ValidateDepositVideoJob", finished_at: nil)
        .where.not(id: SolidQueue::FailedExecution.select(:job_id)).exists?
    end
  end
end
