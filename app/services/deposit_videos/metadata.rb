require "bigdecimal/util"

module DepositVideos
  class Metadata
    class Rejected < StandardError; end

    CONTAINERS = {
      "video/mp4" => [ "mov", "mp4" ],
      "video/quicktime" => [ "mov", "mov" ],
      "video/webm" => [ "matroska", "webm" ]
    }.freeze

    def initialize(document, content_type)
      unless document.is_a?(Hash) && document["format"].is_a?(Hash) &&
          document["streams"].is_a?(Array) && document["streams"].all?(Hash)
        raise Probe::Failure, "probe_output_invalid"
      end

      @format = document.fetch("format")
      @stream_count = document.fetch("streams").size
      @audio, @video = document.fetch("streams").partition { |stream| stream["codec_type"] == "audio" }
      @video.select! do |stream|
        stream["codec_type"] == "video" && %w[attached_pic timed_thumbnails still_image].none? { |flag| flagged?(stream, flag) }
      end
      expected, @container = CONTAINERS.fetch(content_type)
      raise Rejected, "invalid_container" unless @format["format_name"].to_s.split(",").include?(expected)
    end

    attr_reader :stream_count

    def selected_streams
      [ main_stream(@video), main_stream(@audio) ]
    end

    def attributes
      video, audio = selected_streams
      raise Rejected, "video_stream_missing" unless video

      width, height = video.values_at("width", "height")
      unless [ width, height ].all? { |dimension| dimension.is_a?(Integer) && dimension.between?(1, 2_147_483_647) }
        raise Rejected, "invalid_video_dimensions"
      end
      video_codec = codec(video)
      raise Rejected, "video_codec_unavailable" unless video_codec

      { duration_ms: duration_ms, width:, height:, video_codec:, audio_codec: codec(audio),
        frame_rate: fps(video["avg_frame_rate"]), container_format: @container }
    end

    private

    def main_stream(streams)
      streams.each_with_index.min_by do |stream, order|
        index = stream["index"]
        [ flagged?(stream, "default") ? 0 : 1, index.is_a?(Integer) ? index : order, order ]
      end&.first
    end

    def flagged?(stream, flag)
      disposition = stream["disposition"]
      disposition.is_a?(Hash) && disposition[flag] == 1
    end

    def codec(stream)
      name = stream&.fetch("codec_name", nil)
      name if name.is_a?(String) && /\A[a-z0-9_]{1,64}\z/.match?(name) && name != "unknown"
    end

    def duration_ms
      durations = [ decimal_duration(@format["duration"]) ]
      (@video + @audio).each do |stream|
        durations << decimal_duration(stream["duration"])
        ticks = stream["duration_ts"]
        base = ratio(stream["time_base"])
        durations << ticks * base if ticks.is_a?(Integer) && base&.positive?
      end
      durations.compact!
      raise Rejected, "duration_unavailable" if durations.empty?
      raise Rejected, "invalid_duration" unless durations.all?(&:positive?)
      raise Rejected, "duration_exceeded" if durations.max > ValidationConfiguration::DURATION_LIMIT

      (durations.max * 1000).ceil
    end

    def decimal_duration(value)
      return if value.nil? || value == "N/A"
      raise Rejected, "invalid_duration" unless value.is_a?(String) && /\A-?\d{1,20}(?:\.\d{1,24})?\z/.match?(value)

      Rational(value)
    end

    def ratio(value)
      Rational(value, exception: false) if value.is_a?(String) && /\A\d{1,20}\/\d{1,20}\z/.match?(value)
    end

    def fps(value)
      rate = ratio(value)
      return unless rate&.between?(Rational(1, 1_000_000), Rational(999_999_999_999, 1_000_000))

      rate.to_d(24).round(6)
    end
  end
end
