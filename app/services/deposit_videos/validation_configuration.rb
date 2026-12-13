module DepositVideos
  class ValidationConfiguration
    class Invalid < StandardError; end

    DURATION_LIMIT = 60
    RETRY_DELAY = 60
    ATTEMPTS = 2
    attr_reader :timeout, :output_limit, :memory_limit, :max_bytes, :transfer_timeout

    def initialize(env = ENV)
      @timeout = integer(env, "VIDEO_PROBE_TIMEOUT", "15", 1..60)
      @output_limit = integer(env, "VIDEO_PROBE_OUTPUT_BYTES", "262144", 1024..1.megabyte)
      @memory_limit = integer(env, "VIDEO_PROBE_MEMORY_BYTES", "268435456", 16.megabytes..1.gigabyte)
      @max_bytes = integer(env, "VIDEO_VALIDATION_MAX_BYTES", "67108864", 1..StorageLimits::MAX_OBJECT_BYTES)
      # Net::HTTP's read timeout is per read. This bounds the whole transfer
      # without replacing the SDK's connection, read or retry configuration.
      @transfer_timeout = integer(env, "VIDEO_VALIDATION_TRANSFER_TIMEOUT", "150", 1..600)
    end

    private

    def integer(env, key, default, range)
      value = Integer(env.fetch(key, default), 10, exception: false)
      return value if value && range.cover?(value)

      raise Invalid, "Configuração de validação inválida (#{key})"
    end
  end
end
