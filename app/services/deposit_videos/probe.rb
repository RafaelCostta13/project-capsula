require "json"

module DepositVideos
  class Probe
    class Failure < StandardError; end

    EXECUTABLE = "/usr/local/bin/capsule-video-probe"
    ENTRIES = "format=format_name,duration:stream=index,codec_type,codec_name,width,height,duration,duration_ts,time_base,avg_frame_rate,r_frame_rate," \
      "pix_fmt,profile,channels,bit_rate,sample_aspect_ratio,color_space,color_transfer,color_primaries:" \
      "stream_side_data=side_data_type,displaymatrix,rotation:" \
      "stream_disposition=default,attached_pic,timed_thumbnails,still_image"

    def initialize(configuration, executable: EXECUTABLE)
      @configuration = configuration
      @executable = executable
    end

    def call(file)
      arguments = [ "-v", "error", "-threads", "1", "-protocol_whitelist", "fd", "-format_whitelist", "mov,matroska,webm",
        "-probesize", "1048576", "-analyzeduration", "1000000", "-max_probe_packets", "128",
        "-show_entries", ENTRIES, "-of", "json", "fd:" ]
      status, stdout, stderr = MediaCommand.new(@configuration).call(@executable, arguments, input: file)
      classify_exit(status, stderr)
      JSON.parse(stdout, max_nesting: 12)
    rescue MediaCommand::Timeout
      raise Failure, "probe_timeout", cause: nil
    rescue Errno::ENOENT, Errno::EACCES, Errno::ENOEXEC
      raise Failure, "probe_unavailable", cause: nil
    rescue MediaCommand::OutputLimit, JSON::ParserError, EncodingError
      raise Failure, "probe_output_invalid", cause: nil
    end

    private

    def classify_exit(status, stderr)
      return if status.success?
      raise Failure, "probe_unavailable" if [ 125, 126, 127 ].include?(status.exitstatus)
      raise Failure, "probe_resource_limit" if status.signaled? || stderr.match?(/cannot allocate memory|out of memory/i)
      raise Metadata::Rejected, "invalid_container" if stderr.include?("not on whitelist")

      raise Metadata::Rejected, "invalid_media"
    end
  end
end
