module DepositVideos
  class Encoder
    class Failure < StandardError; end

    EXECUTABLE = "/usr/local/bin/capsule-video-process"

    def initialize(configuration, executable: EXECUTABLE)
      @configuration = configuration
      @executable = executable
    end

    def call(input, output, profile)
      input.rewind
      threads = @configuration.ffmpeg_threads.to_s
      arguments = [ "-hide_banner", "-loglevel", "error", "-nostdin", "-y", "-xerror",
        "-filter_threads", threads, "-filter_complex_threads", threads, "-threads", threads,
        "-protocol_whitelist", "fd", "-format_whitelist", "mov,matroska,webm",
        (profile.video_encode? ? "-autorotate" : "-noautorotate"), "-i", "fd:",
        "-map", "0:#{profile.video_index}" ]
      arguments += [ "-map", "0:#{profile.audio_index}" ] if profile.audio_index
      arguments += video_options(profile, threads)
      arguments += audio_options(profile, threads) if profile.audio_index
      arguments += [ "-map_metadata", "-1", "-map_metadata:s", "-1", "-map_chapters", "-1",
        "-fflags", "+bitexact", "-movflags", "+faststart", "-f", "mp4", output.path ]
      status, _, stderr = MediaCommand.new(@configuration).call(@executable, arguments, input: input,
        rlimit_fsize: @configuration.max_file_bytes)
      return if status.success?

      raise Failure, "output_size_exceeded" if status.termsig == Signal.list["XFSZ"] || output.size >= @configuration.max_file_bytes
      raise Failure, "ffmpeg_unavailable" if [ 125, 126, 127 ].include?(status.exitstatus)
      raise Failure, "ffmpeg_timeout" if status.termsig == Signal.list["XCPU"]
      if status.signaled? || stderr.match?(/cannot allocate memory|out of memory|resource temporarily unavailable/i)
        raise Failure, "ffmpeg_resource_limit"
      end

      raise Failure, "ffmpeg_execution_failed"
    rescue MediaCommand::Timeout
      raise Failure, "ffmpeg_timeout", cause: nil
    rescue MediaCommand::OutputLimit
      raise Failure, "ffmpeg_resource_limit", cause: nil
    rescue Errno::ENOENT, Errno::EACCES, Errno::ENOEXEC
      raise Failure, "ffmpeg_unavailable", cause: nil
    end

    private

    def video_options(profile, threads)
      return [ "-c:v", "copy" ] unless profile.video_encode?

      options = [ "-c:v", "libx264", "-preset", "fast", "-crf", "23", "-pix_fmt", "yuv420p",
        "-maxrate", Profile::VIDEO_BITRATE.to_s, "-bufsize", (Profile::VIDEO_BITRATE * 2).to_s,
        "-threads:v", threads, "-fps_mode", "vfr", "-enc_time_base:v", (profile.reduce_fps? ? "1:#{Profile::MAX_FPS}" : "demux") ]
      filters = []
      if profile.resize?
        filters << "scale=#{profile.max_width}:#{profile.max_height}:force_original_aspect_ratio=decrease:force_divisible_by=2"
      elsif profile.width.odd? || profile.height.odd?
        filters << "scale=trunc(iw/2)*2:trunc(ih/2)*2"
      end
      if profile.reduce_fps?
        filters << "select='isnan(prev_selected_t)+gte(t-prev_selected_t+0.000001,1/#{Profile::MAX_FPS})'"
        # MP4 uses the last packet duration to close the timeline. Keep that
        # sample on the same FPS limit without adding or duplicating frames.
        options += [ "-bsf:v", "setts=pts=PTS:dts=DTS:duration='max(DURATION,ceil(1/(#{Profile::MAX_FPS}*TB)))'" ]
      end
      options += [ "-vf", filters.join(",") ] if filters.any?
      options
    end

    def audio_options(profile, threads)
      return [ "-c:a", "copy" ] unless profile.audio_encode?

      [ "-c:a", "aac", "-profile:a", "aac_low", "-b:a", Profile::AUDIO_BITRATE.to_s,
        "-ac", [ profile.channels, 2 ].min.to_s, "-threads:a", threads ]
    end
  end
end
