module DepositVideos
  class Profile
    ID = "video-profile-v1-dev".freeze
    MAX_BYTES = 40_000_000
    MAX_FPS = 30
    VIDEO_BITRATE = 4_500_000
    AUDIO_BITRATE = 128_000
    VIDEO_CODECS = %w[h264 hevc vp8 vp9].freeze
    AUDIO_CODECS = %w[aac opus vorbis mp3 pcm_s16le pcm_s24le].freeze
    HDR_TRANSFERS = %w[smpte2084 arib-std-b67].freeze

    attr_reader :status, :error, :video_index, :audio_index, :width, :height, :channels, :fps, :rotation, :display_ratio

    def initialize(inspection, byte_size, force_video_encode: false)
      @metadata = inspection.attributes
      video, audio = inspection.selected_streams
      @video_index = video["index"]
      @audio_index = audio&.fetch("index", nil)
      @channels = audio&.fetch("channels", nil)
      @fps = rate(video["avg_frame_rate"])
      @max_fps = [ @fps, rate(video["r_frame_rate"]) ].compact.max
      @rotation = rotation_of(video)
      @width, @height = @metadata.values_at(:width, :height)
      sar = sample_aspect_ratio(video["sample_aspect_ratio"])
      @display_ratio = Rational(@width, @height) * sar if sar
      if [ 90, -90 ].include?(@rotation)
        @width, @height = @height, @width
        @display_ratio = 1 / @display_ratio if @display_ratio
      end

      if !VIDEO_CODECS.include?(@metadata[:video_codec]) || (audio && !AUDIO_CODECS.include?(@metadata[:audio_codec]))
        unsupported("unsupported_input_codec")
      elsif !valid_index?(@video_index) || (audio && (!valid_index?(@audio_index) || !@channels.is_a?(Integer) || @channels < 1)) ||
          !@fps || !@metadata[:frame_rate] || !@display_ratio || @rotation.nil? || video["pix_fmt"].blank? || hdr?(video)
        unsupported("unsupported_video_characteristics")
      else
        @resize = @width > max_width || @height > max_height
        @video_encode = @metadata[:video_codec] != "h264" || video["pix_fmt"] != "yuv420p" ||
          @resize || reduce_fps? || byte_size > MAX_BYTES || force_video_encode
        @audio_encode = audio && (@metadata[:audio_codec] != "aac" || audio["profile"] != "LC" || @channels > 2)
        @status = if video_encode? || audio_encode?
          "transcoding_required"
        elsif @metadata[:container_format] != "mp4" || inspection.stream_count != (audio ? 2 : 1)
          "remux_required"
        else
          "compatible"
        end
      end
    end

    def attributes
      { video_profile: ID, compatibility_status: status, compatibility_error_code: error }
    end

    def video_encode? = @video_encode
    def audio_encode? = @audio_encode
    def reduce_fps? = @max_fps && @max_fps > MAX_FPS
    def max_width = display_ratio >= 1 ? 1920 : 1080
    def max_height = display_ratio >= 1 ? 1080 : 1920
    def resize? = @resize

    private

    def valid_index?(index)
      index.is_a?(Integer) && index.between?(0, 2_147_483_647)
    end

    def rate(value)
      return unless value.is_a?(String) && /\A\d{1,20}\/\d{1,20}\z/.match?(value)

      result = Rational(value, exception: false)
      result if result&.positive?
    end

    def hdr?(video)
      HDR_TRANSFERS.include?(video["color_transfer"]) || video["color_primaries"] == "bt2020" ||
        video["color_space"].to_s.start_with?("bt2020") ||
        video.fetch("side_data_list", []).any? do |entry|
          entry["side_data_type"].to_s.match?(/DOVI|HDR|mastering display|content light level/i)
        end
    end

    def sample_aspect_ratio(value)
      return 1 if [ nil, "N/A", "0:1" ].include?(value)
      return unless value.is_a?(String)

      sar = rate(value.tr(":", "/"))
      sar if sar&.between?(Rational(1, 16), 16)
    end

    def rotation_of(video)
      entries = video.fetch("side_data_list", [])
      return unless entries.is_a?(Array) && entries.all?(Hash)

      matrices = entries.select { |entry| entry["side_data_type"] == "Display Matrix" }
      return 0 if matrices.empty?
      return unless matrices.size == 1

      rotation = matrices.first["rotation"]
      matrix = matrices.first["displaymatrix"].to_s.lines.filter_map do |line|
        line.split(":", 2).last&.split&.map { |value| Integer(value, exception: false) } if line.include?(":")
      end
      expected = {
        0 => [ [ 65536, 0, 0 ], [ 0, 65536, 0 ] ],
        90 => [ [ 0, -65536, 0 ], [ 65536, 0, 0 ] ],
        -90 => [ [ 0, 65536, 0 ], [ -65536, 0, 0 ] ],
        -180 => [ [ -65536, 0, 0 ], [ 0, -65536, 0 ] ]
      }
      rotation = -180 if rotation == 180
      rotation if expected.key?(rotation) && matrix == expected.fetch(rotation) + [ [ 0, 0, 1_073_741_824 ] ]
    end

    def unsupported(code)
      @status = "unsupported"
      @error = code
    end
  end
end
