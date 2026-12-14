module DepositVideos
  class OriginalDiscard
    def initialize(video_id)
      @video_id = video_id
    end

    def call
      raise FinalContent::Failure, "video_not_approvable" unless Rails.env.local?

      video = DepositVideo.find_by(id: @video_id, original_storage_status: "discard_pending")
      return false unless video

      processing = video.processing
      # Pending is committed only with a processed approval. It survives revocation.
      return false unless processing&.status == "processed" && video.validation_job_id.nil?

      result = FinalContent.new(video, processing)
      return false unless result.identified? && result.key != video.storage_key

      storage = Storage::Registry.fetch(:temporary_videos)
      result.confirm_remote!(storage)
      storage.delete_temporary_video(key: video.storage_key) if storage.object_exists?(key: video.storage_key)
      return failed if storage.object_exists?(key: video.storage_key)

      DepositVideo.where(id: video.id, original_storage_status: "discard_pending").update_all(
        original_storage_status: "discarded", original_discarded_at: Time.current, updated_at: Time.current
      ) == 1
    rescue Storage::Errors::Error, FinalContent::Failure, ActiveRecord::ActiveRecordError
      failed
    end

    private

    def failed
      Rails.logger.warn("deposit_video_cleanup video_id=#{@video_id} code=original_discard_failed")
      false
    end
  end
end
