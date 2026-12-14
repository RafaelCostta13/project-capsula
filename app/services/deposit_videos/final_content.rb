module DepositVideos
  class FinalContent
    class Failure < StandardError
      attr_reader :status

      def initialize(code, status = 409)
        super(code)
        @status = status
      end
    end

    FIELDS = %i[content_type byte_size duration_ms width height frame_rate].freeze
    attr_reader :identity, :key, :video_id

    def self.select(video, processing)
      return unless video.status == "validated" && video.video_profile == Profile::ID && video.expires_at.future?

      content = case video.compatibility_status
      when "compatible"
        new(video) if video.original_storage_status == "available"
      when "remux_required", "transcoding_required"
        new(video, processing) if processing&.status == "processed" && processing.video_profile == video.video_profile
      end
      return unless content&.identified?

      limit = Integer(ENV.fetch("VIDEO_PREVIEW_MAX_BYTES", Profile::MAX_BYTES.to_s), 10, exception: false)
      raise Failure.new("video_storage_unavailable", 503) unless limit&.between?(1, Profile::MAX_BYTES)

      content if content.size <= limit
    end

    def initialize(video, processing = nil)
      @video_id = video.id
      @key = processing ? processing.output_storage_key : video.storage_key
      @metadata = FIELDS.index_with do |field|
        processing ? processing.public_send("output_#{field}") : video.public_send(field)
      end
      @metadata[:frame_rate] = @metadata[:frame_rate]&.to_f
      @identity = {
        deposit_video_id: video.id, deposit_video_processing_id: processing&.id,
        content_version_id: processing ? processing.output_version_id : video.id,
        source: processing ? "processed" : "original", video_profile: video.video_profile,
        content_sha256: processing ? processing.output_sha256 : video.content_sha256, byte_size: size
      }
    end

    def identified?
      identity[:content_version_id].present? && Storage::Service::SHA256.match?(identity[:content_sha256].to_s) &&
        key.present? && @metadata[:content_type] == "video/mp4" && size&.between?(1, Profile::MAX_BYTES) &&
        @metadata[:duration_ms]&.between?(1, 60_000) && @metadata[:width]&.positive? && @metadata[:height]&.positive? &&
        @metadata[:frame_rate]&.positive?
    end

    def size = @metadata[:byte_size]
    def etag = %("#{identity.fetch(:content_sha256)}")

    def preview(url)
      @metadata.merge(identity.slice(:content_version_id, :source, :content_sha256), url:)
    end

    def approved?(approval)
      approval && identity.all? { |field, value| approval.public_send(field) == value }
    end

    def confirm_remote!(storage)
      info = storage.head_object(key:)
      raise Failure.new("video_storage_size_mismatch", 503) unless info.size == size
      raise Failure.new("video_storage_unavailable", 503) unless info.content_type == "video/mp4"
    rescue Storage::Errors::ObjectNotFoundError
      raise Failure.new("video_storage_object_missing", 503), cause: nil
    rescue Storage::Errors::Error
      raise Failure.new("video_storage_unavailable", 503), cause: nil
    end
  end
end
