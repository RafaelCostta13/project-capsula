module CapsuleCryptography
  class ApprovedVideo
    def initialize(deposit_id:, object_id:, authorization:)
      @deposit_id = deposit_id
      @object_id = object_id
      @authorization = authorization
      @content, @approval_id = current_selection
    end

    def size = @content.size
    def sha256 = @content.identity.fetch(:content_sha256)

    def approval_binding
      { id: @approval_id, content: @content.identity.merge(storage_key: @content.key) }
    end

    def each
      storage = Storage::Registry.fetch(:video_encryption)
      stream = DepositVideos::PreviewStream.new(storage, @content, nil)
      stream.confirm_remote!
      stream.each { |chunk| yield chunk }
    end

    def verify_current!
      content, approval_id = current_selection
      unless approval_id == @approval_id && content.identity == @content.identity && content.key == @content.key
        raise EnvelopeV1::Failure, "video_revision_changed"
      end
    end

    private

    def current_selection
      DepositVideo.uncached do
        @authorization.call
        video = DepositVideo.find_by(deposit_id: @deposit_id)
        processing = video&.processing
        content = DepositVideos::FinalContent.select(video, processing) if video
        approval = video&.approval
        unless content && content.approved?(approval) && content.identity[:content_version_id] == @object_id &&
            content.key == expected_key(processing, content)
          raise EnvelopeV1::Failure, "video_revision_not_approved"
        end

        [ content, approval.id ]
      end
    end

    def expected_key(processing, content)
      if content.identity[:source] == "processed"
        "temporary/processed-videos/#{@deposit_id}/#{processing.id}/#{@object_id}"
      else
        DepositVideo.storage_key_for(@deposit_id, @object_id)
      end
    end
  end
end
