require "digest"

module DepositVideos
  class ProcessedIdentityBackfill
    def self.call(video_id)
      raise FinalContent::Failure, "video_not_approvable" unless Rails.env.local?

      video = DepositVideo.unexpired.find(video_id)
      output = video.processing
      return false unless output&.status == "processed" && output.output_sha256.nil?

      version = output.output_storage_key.split("/").last
      storage = Storage::Registry.fetch(:video_processing)
      content = FinalContent.new(video, output)
      content.confirm_remote!(storage)
      digest = Digest::SHA256.new
      Timeout.timeout(ValidationConfiguration.new.transfer_timeout, Storage::Errors::TimeoutError) do
        storage.stream_object(key: content.key, size: content.size) { |chunk| digest.update(chunk) }
      end

      DepositVideo.transaction do
        current = DepositVideo.where("expires_at > clock_timestamp()").lock.find_by(id: video.id)
        next false unless current

        DepositVideoProcessing.where(id: output.id, status: "processed", output_storage_key: content.key,
          output_sha256: nil).update_all(output_sha256: digest.hexdigest, output_version_id: version, updated_at: Time.current) == 1
      end
    rescue Storage::Errors::Error
      raise FinalContent::Failure.new("video_storage_unavailable", 503), cause: nil
    end
  end
end
