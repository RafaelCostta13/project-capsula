require "json"

module DepositVideos
  class Probe
    class Failure < StandardError; end

    EXECUTABLE = "/usr/local/bin/capsule-video-probe"
    ENTRIES = "format=format_name,duration:stream=index,codec_type,codec_name,width,height,duration,duration_ts,time_base,avg_frame_rate:" \
      "stream_disposition=default,attached_pic,timed_thumbnails,still_image"

    def initialize(configuration, executable: EXECUTABLE)
      @configuration = configuration
      @executable = executable
    end

    def call(file)
      start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      readers = Array.new(2) { IO.pipe }
      output, errors = readers
      pid = Process.spawn({ "LANG" => "C" }, @executable, "-v", "error", "-protocol_whitelist", "fd",
        "-format_whitelist", "mov,matroska,webm", "-probesize", "1048576", "-analyzeduration", "1000000",
        "-max_probe_packets", "128", "-show_entries", ENTRIES, "-of", "json", "fd:",
        in: file, out: output.last, err: errors.last, unsetenv_others: true, close_others: true,
        pgroup: true, rlimit_as: @configuration.memory_limit, rlimit_cpu: @configuration.timeout, rlimit_core: 0)
      readers.each { |_, writer| writer.close }
      deadline = start + @configuration.timeout
      stdout, stderr = capture(readers.map(&:first), deadline)
      status = wait_for_exit(pid, deadline)
      pid = nil
      classify_exit(status, stderr)
      JSON.parse(stdout, max_nesting: 12)
    rescue Errno::ENOENT, Errno::EACCES, Errno::ENOEXEC
      raise Failure, "probe_unavailable", cause: nil
    rescue JSON::ParserError, EncodingError
      raise Failure, "probe_output_invalid", cause: nil
    ensure
      readers&.flatten&.each { |pipe| pipe.close unless pipe.closed? }
      if pid
        begin
          Process.kill("KILL", -pid)
        rescue Errno::ESRCH
          nil
        ensure
          Process.waitpid(pid)
        end
      end
    end

    private

    def capture(pipes, deadline)
      streams = pipes.to_h { |pipe| [ pipe, +"".b ] }
      bytes = 0
      until pipes.empty?
        remaining = deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC)
        raise Failure, "probe_timeout" unless remaining.positive?

        ready = IO.select(pipes, nil, nil, remaining)
        raise Failure, "probe_timeout" unless ready

        ready.first.each do |pipe|
          chunk = pipe.read_nonblock(8192, exception: false)
          if chunk.nil?
            pipes.delete(pipe)
          elsif chunk != :wait_readable
            bytes += chunk.bytesize
            raise Failure, "probe_output_invalid" if bytes > @configuration.output_limit

            streams.fetch(pipe) << chunk
          end
        end
      end
      streams.values
    end

    def wait_for_exit(pid, deadline)
      loop do
        result = Process.wait2(pid, Process::WNOHANG)
        return result.last if result

        remaining = deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC)
        raise Failure, "probe_timeout" unless remaining.positive?

        sleep([ remaining, 0.01 ].min)
      end
    end

    def classify_exit(status, stderr)
      return if status.success?
      raise Failure, "probe_unavailable" if [ 125, 126, 127 ].include?(status.exitstatus)
      raise Failure, "probe_resource_limit" if status.signaled? || stderr.match?(/cannot allocate memory|out of memory/i)
      raise Metadata::Rejected, "invalid_container" if stderr.include?("not on whitelist")

      raise Metadata::Rejected, "invalid_media"
    end
  end
end
