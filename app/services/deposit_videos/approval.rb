module DepositVideos
  class Approval
    Failure = FinalContent::Failure

    def initialize(deposit)
      @deposit = deposit
    end

    def self.serialize(record, video)
      record.as_json(only: %i[id deposit_video_id content_version_id source video_profile content_sha256 byte_size approved_at])
        .merge(expires_at: video.expires_at, approval_status: "approved")
    end

    def approve(version_id, sha256)
      video = current_video
      original = check_selection!(video, version_id, sha256)
      storage = Storage::Registry.fetch(:temporary_videos)
      confirm_candidate!(original, storage, version_id, sha256)

      Deposit.transaction do |transaction|
        check_capsule!
        @deposit.lock!("FOR NO KEY UPDATE")
        video = current_video(lock: true)
        current = check_selection!(video, version_id, sha256)
        raise Failure, "video_version_changed" unless original.identity == current.identity && original.key == current.key

        approval = video.approval
        next [ approval, video, false ] if current.approved?(approval)

        remove_approval(video) if approval
        now = Time.current
        raise ActiveRecord::RecordNotFound if video.expires_at <= now

        approval = DepositVideoApproval.create!(**current.identity, id: SecureRandom.uuid, approved_at: now)
        if current.identity[:source] == "processed" && video.original_storage_status == "available"
          video.update!(original_storage_status: "discard_pending")
          transaction.after_commit { OriginalDiscard.new(video.id).call }
        end
        [ approval, video, true ]
      end
    end

    def revoke
      @deposit.with_lock("FOR NO KEY UPDATE") do
        video = current_video(lock: true)
        raise Failure, "video_approval_conflict" unless @deposit.status == "draft"

        remove_approval(video)
      end
    end

    private

    def confirm_candidate!(content, storage, version_id, sha256)
      content.confirm_remote!(storage)
    rescue Failure
      # A replacement can remove the old object before its HEAD finishes.
      check_selection!(current_video, version_id, sha256)
      raise
    end

    def check_capsule!
      Deposit.lock_participating_capsule!(@deposit.capsule_id)
    rescue ActiveRecord::RecordNotFound, Deposit::CapsuleUnavailable
      raise Failure, "video_not_approvable", cause: nil
    end

    def current_video(lock: false)
      scope = DepositVideo.where("expires_at > clock_timestamp()")
      scope = scope.lock if lock
      DepositVideo.uncached { scope.find_by!(deposit_id: @deposit.id) }
    end

    def check_selection!(video, version_id, sha256)
      raise Failure, "video_not_approvable" unless @deposit.status == "draft"

      processing = video.processing
      content = FinalContent.select(video, processing)
      if content
        unless content.identity.values_at(:content_version_id, :content_sha256) == [ version_id, sha256 ]
          raise Failure, "video_version_changed"
        end
        return content
      end

      unless [ video.id, processing&.output_version_id ].include?(version_id)
        raise Failure, "video_version_changed"
      end
      if (video.compatibility_status == "compatible" && video.content_sha256.nil?) ||
          (processing&.status == "processed" && processing.output_sha256.nil?)
        raise Failure, "video_content_identity_unavailable"
      end

      raise Failure, "video_not_approvable"
    end

    def remove_approval(video)
      DepositVideoApproval.where(deposit_video_id: video.id).delete_all
    end
  end
end
