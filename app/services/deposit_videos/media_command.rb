module DepositVideos
  class MediaCommand
    class Timeout < StandardError; end
    class OutputLimit < StandardError; end

    def initialize(configuration)
      @configuration = configuration
    end

    def call(executable, arguments, input:, **limits)
      start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      readers = Array.new(2) { IO.pipe }
      output, errors = readers
      pid = Process.spawn({ "LANG" => "C" }, executable, *arguments,
        in: input, out: output.last, err: errors.last, unsetenv_others: true, close_others: true,
        pgroup: true, rlimit_as: @configuration.memory_limit, rlimit_cpu: @configuration.timeout, rlimit_core: 0, **limits)
      readers.each { |_, writer| writer.close }
      deadline = start + @configuration.timeout
      stdout, stderr = capture(readers.map(&:first), deadline)
      status = wait_for_exit(pid, deadline)
      pid = nil
      [ status, stdout, stderr ]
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
        raise Timeout unless remaining.positive?

        ready = IO.select(pipes, nil, nil, remaining)
        raise Timeout unless ready

        ready.first.each do |pipe|
          chunk = pipe.read_nonblock(8192, exception: false)
          if chunk.nil?
            pipes.delete(pipe)
          elsif chunk != :wait_readable
            bytes += chunk.bytesize
            raise OutputLimit if bytes > @configuration.output_limit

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
        raise Timeout unless remaining.positive?

        sleep([ remaining, 0.01 ].min)
      end
    end
  end
end
