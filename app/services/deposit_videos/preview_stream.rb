require "timeout"

module DepositVideos
  class PreviewStream
    class TransferTimedOut < StandardError; end
    class Interrupted < IOError; end

    def self.range(header, size)
      # Up to a normal HTTP header's worth of digits. Unsupported units and
      # multiple ranges use the full representation.
      match = /\Abytes=([0-9]*)-([0-9]*)\z/i.match(header.to_s)
      return unless match

      first, last = match.captures
      if first.empty?
        return if last.empty?
        return :unsatisfiable if last.to_i.zero?

        [ size - last.to_i, 0 ].max..(size - 1)
      else
        start = first.to_i
        finish = last.empty? ? size - 1 : last.to_i
        return if !last.empty? && finish < start
        return :unsatisfiable if start >= size

        start..[ finish, size - 1 ].min
      end
    end

    def initialize(storage, content, interval)
      @storage = storage
      @content = content
      @interval = interval
      @chunk_bytes = setting("VIDEO_PREVIEW_BUFFER_BYTES", 64.kilobytes, 1..1.megabyte)
      @deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + setting("VIDEO_PREVIEW_TIMEOUT", 180, 1..600)
    end

    def confirm_remote!
      within_deadline { @content.confirm_remote!(@storage) }
    rescue TransferTimedOut
      raise FinalContent::Failure.new("video_storage_unavailable", 503), cause: nil
    end

    def each
      within_deadline do
        @storage.stream_object(key: @content.key, size: @content.size, interval: @interval, chunk_bytes: @chunk_bytes) do |chunk|
          yield chunk
        end
      end
    rescue TransferTimedOut, Storage::Errors::Error
      Rails.logger.warn("deposit_video_preview video_id=#{@content.video_id} code=video_stream_interrupted")
      raise Interrupted, "video_stream_interrupted", cause: nil
    end

    private

    def within_deadline(&block)
      remaining = @deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC)
      raise TransferTimedOut unless remaining.positive?

      Timeout.timeout(remaining, TransferTimedOut, &block)
    end

    def setting(name, default, range)
      value = Integer(ENV.fetch(name, default.to_s), 10, exception: false)
      return value if range.cover?(value)

      raise FinalContent::Failure.new("video_storage_unavailable", 503)
    end
  end
end
