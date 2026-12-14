require "digest"
require "open3"
require "timeout"
require "tmpdir"

module DepositVideos
  class Processing
    class Failure < StandardError
      attr_reader :transient

      def initialize(code, transient: false)
        super(code)
        @transient = transient
      end
    end

    def initialize(id, job, configuration: ProcessingConfiguration.new)
      @id = id
      @job = job
      @configuration = configuration
      @validation = ValidationConfiguration.new
    end

    def call
      @started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      return unless acquire

      Dir.mktmpdir("capsule-video-processing-") do |directory|
        check_disk!(directory)
        process(directory)
      end
    rescue Encoder::Failure => error
      finish_failure(Failure.new(error.message))
    rescue Failure => error
      finish_failure(error)
    rescue Errno::ENOSPC, Errno::EACCES, Errno::EROFS, Errno::EDQUOT
      finish_failure(Failure.new("temporary_storage_unavailable"))
    rescue StandardError
      finish_failure(Failure.new("processing_internal_error"))
    ensure
      discard_candidate if @candidate && !@publish_uncertain
    end

    private

    def acquire
      @record = DepositVideoProcessing.find_by(id: @id, processing_job_id: @job.job_id, status: "queued")
      return unless @record

      @video = @record.deposit_video
      return unless @video
      @deposit = deposit_scope.find(@video.deposit_id)
      with_current("queued", reserve: @configuration.expiration_reserve) do |record|
        record.update!(status: "processing", started_at: Time.current, attempt_count: record.attempt_count + 1)
        @attempt = record.attempt_count
        log("processing")
      end
    end

    def with_current(status, reserve: 0)
      DepositVideoProcessing.transaction do
        capsule_eligible = capsule_eligible?
        video = DepositVideo.lock.find_by(id: @video.id)
        deposit = deposit_scope.find(@deposit.id)
        record = DepositVideoProcessing.lock.find_by(id: @id, processing_job_id: @job.job_id, status:)
        next unless video && record && (!@attempt || record.attempt_count == @attempt)

        if capsule_eligible && deposit.status == "draft" && video.status == "validated" &&
            video.video_profile == Profile::ID && video.original_storage_status == "available" &&
            video.expires_at > Time.current + reserve
          yield record
        else
          record.update!(status: "cancelled", completed_at: Time.current)
          log("cancelled")
          nil
        end
      end
    rescue ActiveRecord::RecordNotFound
      nil
    end

    def deposit_scope
      Deposit.select(:id, :status, :capsule_id)
    end

    def capsule_eligible?
      Deposit.lock_participating_capsule!(@deposit.capsule_id)
      true
    rescue ActiveRecord::RecordNotFound, Deposit::CapsuleUnavailable
      false
    end

    def check_disk!(directory)
      required = @video.byte_size + @configuration.max_file_bytes
      raise Failure, "temporary_storage_limit" if required > @configuration.temporary_bytes

      report, status = Open3.capture2({ "LANG" => "C" }, "/usr/bin/df", "-Pk", "--", directory, unsetenv_others: true, err: File::NULL)
      available = Integer(report.lines.last.to_s.split[3].to_s, 10, exception: false)
      raise Failure, "temporary_storage_unavailable" unless status.success? && available
      raise Failure, "temporary_storage_limit" if available.kilobytes < required
    end

    def process(directory)
      File.open(File.join(directory, "output.mp4"), File::RDWR | File::CREAT | File::EXCL, 0o600, binmode: true) do |output|
        source = download(directory)
        source_profile = inspect_source(source)
        return unless with_current("processing") { true }

        Encoder.new(@configuration).call(source, output, source_profile)
        metadata = validate_output(output, source_profile)
        return unless with_current("processing") { true }

        store_and_publish(output, metadata)
      ensure
        source&.close
      end
    end

    def download(directory)
      storage = Storage::Registry.fetch(:video_validation)
      source = nil
      Timeout.timeout(@validation.transfer_timeout, Storage::Errors::TimeoutError) do
        storage.get_object(key: @video.storage_key, max_bytes: @video.byte_size, directory:) do |file, info|
          raise Failure, "source_size_mismatch" unless file.size == @video.byte_size && info.size == @video.byte_size

          source = File.open(file.path, "rb")
          File.unlink(file.path)
        end
      end
      completed = true
      source
    rescue Storage::Errors::ObjectNotFoundError
      raise Failure, "source_object_missing", cause: nil
    rescue Storage::Errors::SizeLimitError
      raise Failure, "source_size_mismatch", cause: nil
    rescue *Storage::S3Adapter::TRANSIENT_ERRORS
      raise Failure.new("source_storage_unavailable", transient: true), cause: nil
    rescue Storage::Errors::Error
      raise Failure, "source_storage_unavailable", cause: nil
    ensure
      source&.close unless completed
    end

    def inspect_source(source)
      inspection = inspect_file(source, @video.content_type)
      profile = Profile.new(inspection, @video.byte_size)
      if @record.operation == "transcode" && profile.status == "remux_required" && @video.compatibility_status == "transcoding_required"
        profile = Profile.new(inspection, @video.byte_size, force_video_encode: true)
      end
      expected = @record.operation == "remux" ? "remux_required" : "transcoding_required"
      raise Failure, "unsupported_video_profile" unless profile.status == expected

      profile
    rescue Probe::Failure, Metadata::Rejected
      raise Failure, "unsupported_video_characteristics", cause: nil
    end

    def inspect_file(file, content_type)
      raise Metadata::Rejected unless ContainerType.detect(file) == content_type

      file.rewind
      Metadata.new(Probe.new(@validation).call(file), content_type)
    end

    def validate_output(output, source)
      raise Failure, "output_missing" if output.size.zero?
      raise Failure, "output_size_exceeded" if output.size > @configuration.max_file_bytes

      inspection = inspect_file(output, "video/mp4")
      metadata = inspection.attributes
      profile = Profile.new(inspection, output.size)
      raise Failure, "output_duration_mismatch" if (metadata.fetch(:duration_ms) - @video.duration_ms).abs > 100

      expected_rotation = source.video_encode? ? 0 : source.rotation
      if profile.status != "compatible" || profile.rotation != expected_rotation ||
          profile.width > source.width || profile.height > source.height ||
          (profile.display_ratio / source.display_ratio - 1).abs > Rational(1, 1000) ||
          (profile.audio_index.nil? != source.audio_index.nil?)
        raise Failure, "output_profile_mismatch"
      end

      metadata.except(:container_format)
    rescue Probe::Failure, Metadata::Rejected
      raise Failure, "output_validation_failed", cause: nil
    end

    def store_and_publish(output, metadata)
      @storage = Storage::Registry.fetch(:video_processing)
      key = DepositVideoProcessing.output_key(@deposit.id, @id)
      digest = Digest::SHA256.file(output.path).hexdigest
      output.rewind
      size = output.size
      written = Timeout.timeout(@validation.transfer_timeout, Storage::Errors::OperationOutcomeUnknownError) do
        @storage.put_object(key:, body: output, expected_size: size, content_type: "video/mp4")
      end
      @candidate = key
      info = Timeout.timeout(@validation.transfer_timeout, Storage::Errors::TimeoutError) { @storage.head_object(key:) }
      unless info.size == size && info.content_type == "video/mp4" && written.etag.present? && info.etag == written.etag
        raise Failure, "output_storage_unavailable"
      end

      fields = metadata.transform_keys { |name| :"output_#{name}" }
      @publish_uncertain = true
      published = with_current("processing") do |record|
        record.update!(**fields, output_storage_key: key, output_byte_size: size, output_content_type: "video/mp4",
          output_sha256: digest, output_version_id: key.split("/").last,
          status: "processed", completed_at: Time.current)
        true
      end
      @publish_uncertain = false
      if published
        @candidate = nil
        log("processed")
      end
    rescue Storage::Errors::OperationOutcomeUnknownError
      log("processing", "output_put_unconfirmed")
      raise Failure, "output_storage_unavailable", cause: nil
    rescue *Storage::S3Adapter::TRANSIENT_ERRORS
      raise Failure.new("output_storage_unavailable", transient: true), cause: nil
    rescue Storage::Errors::Error
      raise Failure, "output_storage_unavailable", cause: nil
    rescue ActiveRecord::ActiveRecordError
      log("processing", "output_commit_unconfirmed")
      raise Failure, "processing_internal_error", cause: nil
    end

    def finish_failure(error)
      return unless @attempt

      with_current("processing") do |record|
        record.update!(status: "processing_failed", processing_error_code: error.message, completed_at: Time.current)
        if record.operation == "remux" && error.message == "output_size_exceeded" && @configuration.max_file_bytes == Profile::MAX_BYTES
          DepositVideo.where(id: @video.id).update_all(compatibility_status: "transcoding_required", updated_at: Time.current)
        end
        log("processing_failed", error.message)
        if error.transient && @attempt < @configuration.attempts &&
            @video.expires_at > Time.current + @configuration.retry_delay + @configuration.expiration_reserve
          enqueue_retry(record)
        end
      end
    rescue SolidQueue::Job::EnqueueError, ActiveRecord::ActiveRecordError
      log("processing_failed", "processing_internal_error")
    end

    def enqueue_retry(record)
      DepositVideoProcessing.transaction(requires_new: true) do
        record.update!(status: "queued", started_at: nil, completed_at: nil, processing_error_code: nil)
        raise SolidQueue::Job::EnqueueError unless @job.enqueue(wait: @configuration.retry_delay.seconds)
      end
    rescue SolidQueue::Job::EnqueueError, ActiveRecord::ActiveRecordError
      log("processing_failed", "processing_enqueue_failed")
    end

    def discard_candidate
      @storage.delete_processed_video(key: @candidate)
    rescue Storage::Errors::Error
      log("processing_failed", "output_cleanup_unconfirmed")
    end

    def log(status, code = nil)
      elapsed = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - @started) * 1000).round
      Rails.logger.info("deposit_video_processing processing_id=#{@id} video_id=#{@video&.id} operation=#{@record&.operation} status=#{status} code=#{code} duration_ms=#{elapsed}")
      true
    end
  end
end
