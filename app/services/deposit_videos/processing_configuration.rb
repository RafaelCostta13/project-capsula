module DepositVideos
  class ProcessingConfiguration
    class Invalid < StandardError; end

    SETTINGS = {
      processes: [ 1, 1..8 ], job_threads: [ 1, 1..8 ], ffmpeg_threads: [ 2, 1..16 ],
      timeout: [ 300, 1..1800 ], memory_limit: [ 2.gigabytes, 64.megabytes..16.gigabytes ],
      output_limit: [ 256.kilobytes, 1024..1.megabyte ], max_file_bytes: [ Profile::MAX_BYTES, 1..Profile::MAX_BYTES ],
      temporary_bytes: [ 256.megabytes, 1..2.gigabytes ], global_limit: [ 100, 1..1000 ],
      user_limit: [ 3, 1..1000 ], attempts: [ 2, 1..10 ], retry_delay: [ 60, 1..3600 ],
      request_interval: [ 60, 1..3600 ], expiration_reserve: [ 600, 1..DepositVideo::TEMPORARY_LIFETIME.to_i ]
    }.freeze

    attr_reader(*SETTINGS.keys)

    def initialize(env = ENV)
      SETTINGS.each do |name, (default, range)|
        key = "VIDEO_PROCESSING_#{name.upcase}"
        value = Integer(env.fetch(key, default.to_s), 10, exception: false)
        raise Invalid, "#{key} inválido" unless range.cover?(value)

        instance_variable_set("@#{name}", value)
      end
      freeze
    end

    def maximum_runtime
      timeout + ValidationConfiguration.new.transfer_timeout * 2 + ValidationConfiguration.new.timeout * 2
    end
  end
end
