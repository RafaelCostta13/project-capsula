module DepositVideos
  class Upload
    class Ineligible < StandardError; end
    class Conflict < StandardError; end
    class InvalidVideo < StandardError; end

    def initialize(deposit)
      @deposit = deposit
    end

    def call(file)
      content_type = ContainerType.detect(file)
      raise InvalidVideo unless content_type

      previous_id = Deposit.transaction do
        check_eligibility!
        current_video&.id
      end

      id = SecureRandom.uuid
      key = DepositVideo.storage_key_for(@deposit.id, id)
      size = file.size
      storage = Storage::Registry.fetch(:temporary_videos)

      write_attempted = true
      written = storage.put_object(key:, body: file, expected_size: size, content_type:)
      info = storage.head_object(key:)
      unless info.size == size && info.content_type == content_type && written.etag.present? && info.etag == written.etag
        raise Storage::Errors::UnexpectedStorageError, "Confirmação do vídeo temporário divergente"
      end
      uploaded_at = Time.current

      commit_attempted = false
      video = Deposit.transaction do |transaction|
        check_eligibility!
        previous = current_video(lock: true)
        raise Conflict unless previous&.id == previous_id

        processing = previous&.processing
        DepositVideoApproval.where(deposit_video_id: previous.id).delete_all if previous
        processing&.destroy!
        previous&.destroy!
        created = DepositVideo.create!(id:, deposit: @deposit, storage_key: key, byte_size: size,
          content_type:, status: "uploaded", uploaded_at:, expires_at: uploaded_at + DepositVideo::TEMPORARY_LIFETIME)
        transaction.after_commit { ValidationRequest.after_upload(id) }
        if previous
          transaction.after_commit do
            remove(storage, previous.storage_key, previous.id, "replaced") unless previous.original_storage_status == "discarded"
            remove_result(storage, processing, previous.id) if processing&.output_storage_key
          end
        end
        commit_attempted = true
        created
      end
      [ video, previous_id.present? ]
    rescue StandardError => error
      if commit_attempted
        log_cleanup("commit_unconfirmed", id)
      elsif write_attempted
        # An indeterminate PUT may still complete after a compensating DELETE.
        log_cleanup("put_unconfirmed", id) if error.is_a?(Storage::Errors::OperationOutcomeUnknownError)
        remove(storage, key, id, "uncommitted")
      end
      raise
    end

    private

    def check_eligibility!
      raise Ineligible unless Rails.env.local?

      Deposit.lock_participating_capsule!(@deposit.capsule_id)
      @deposit.lock!("FOR NO KEY UPDATE")
      raise Ineligible unless @deposit.status == "draft"
    rescue ActiveRecord::RecordNotFound, Deposit::CapsuleUnavailable
      raise Ineligible, cause: nil
    end

    def current_video(lock: false)
      relation = lock ? DepositVideo.lock : DepositVideo.all
      DepositVideo.uncached { relation.find_by(deposit_id: @deposit.id) }
    end

    def remove(storage, key, id, reason)
      storage.delete_temporary_video(key:)
    rescue Storage::Errors::Error
      log_cleanup(reason, id)
    end

    def remove_result(storage, processing, video_id)
      storage.delete_processed_video(key: processing.output_storage_key)
    rescue Storage::Errors::Error
      log_cleanup("processed_result_replaced", video_id)
    end

    def log_cleanup(reason, id)
      Rails.logger.warn("deposit_video_cleanup reason=#{reason} video_id=#{id}")
    end
  end
end
