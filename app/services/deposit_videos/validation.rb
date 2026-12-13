require "timeout"
require "tmpdir"

module DepositVideos
  class Validation
    class TransferTimedOut < StandardError; end

    def initialize(video_id, job_id)
      @video_id = video_id
      @job_id = job_id
    end

    def call
      @started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      return unless acquire

      begin
        configuration = ValidationConfiguration.new
        metadata = read_metadata(configuration)
      rescue Metadata::Rejected => error
        finish("rejected", validation_error_code: error.message)
      rescue Probe::Failure => error
        finish("validation_failed", validation_error_code: error.message)
      rescue Storage::Errors::ObjectNotFoundError
        finish("validation_failed", validation_error_code: "storage_object_missing")
      rescue Storage::Errors::SizeLimitError
        finish("validation_failed", validation_error_code: "storage_size_mismatch")
      rescue TransferTimedOut, *Storage::S3Adapter::TRANSIENT_ERRORS
        retrying = yield
        if finish("validation_failed", validation_error_code: "storage_unavailable", retrying:) && retrying
          raise ValidateDepositVideoJob::TransientStorageFailure, "storage_unavailable", cause: nil
        end
      rescue Storage::Errors::Error
        finish("validation_failed", validation_error_code: "storage_unavailable")
      rescue StandardError
        finish("validation_failed", validation_error_code: "validation_internal_error")
      else
        finish("validated", **metadata)
      end
    end

    private

    def eligible
      DepositVideo.unexpired.where(id: @video_id, validation_job_id: @job_id,
        deposit_id: Deposit.where(status: "draft").select(:id)).where("expires_at > clock_timestamp()")
    end

    def acquire
      DepositVideo.transaction do
        @video = eligible.where(status: %w[uploaded validation_failed]).lock.first
        if @video
          @attempt_started_at = Time.current
          @video.update!(status: "validating", validation_started_at: @attempt_started_at, validation_error_code: nil)
        end
      end
    end

    def read_metadata(configuration)
      raise Storage::Errors::SizeLimitError if @video.byte_size > configuration.max_bytes

      storage = Storage::Registry.fetch(:video_validation)
      Dir.mktmpdir("capsule-video-validation-") do |directory|
        result = nil
        Timeout.timeout(configuration.transfer_timeout, TransferTimedOut) do
          storage.get_object(key: @video.storage_key, max_bytes: @video.byte_size, directory:) do |file, info|
            raise Storage::Errors::SizeLimitError unless file.size == @video.byte_size && info.size == @video.byte_size

            # Keep the verified anonymous file alive after the S3 timer stops.
            File.unlink(file.path)
            result = file.dup
          end
        end
        raise Metadata::Rejected, "invalid_container" unless ContainerType.detect(result) == @video.content_type

        metadata = Probe.new(configuration).call(result)
        Metadata.new(metadata, @video.content_type).attributes
      ensure
        result&.close
      end
    end

    def finish(status, retrying: false, **attributes)
      now = Time.current
      attributes[:validated_at] = now if status == "validated"
      relation = eligible.where(status: "validating", validation_started_at: @attempt_started_at)
      return false unless relation.update_all(**attributes, status:, updated_at: now, validation_job_id: retrying ? @job_id : nil) == 1

      elapsed = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - @started) * 1000).round
      Rails.logger.info("deposit_video_validation video_id=#{@video_id} status=#{status} code=#{attributes[:validation_error_code]} duration_ms=#{elapsed}")
      true
    end
  end
end
