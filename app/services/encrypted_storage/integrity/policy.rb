require "zlib"

module EncryptedStorage
  module Integrity
    class Policy
      PROFILE = "worker-integrity"
      ROLE = "capsule_integrity"
      QUEUE = "encrypted_integrity"
      LEASE = Preservation::LEASE
      IO_TIMEOUT = 2.minutes
      LOST = %w[missing corrupted].freeze

      attr_reader :existence, :integral, :transient, :reassessment, :schedule, :batch

      def initialize(env = ENV)
        @schedule = integer(env, "SCHEDULE_SECONDS", 60, 1..3600)
        @existence = integer(env, "EXISTENCE_SECONDS", 86_400, @schedule..(90.days.to_i))
        @integral = integer(env, "INTEGRAL_SECONDS", 2_592_000, @existence..(365.days.to_i))
        @transient = integer(env, "TRANSIENT_SECONDS", [ @schedule, 60 ].max, @schedule..(1.day.to_i))
        @reassessment = integer(env, "REASSESSMENT_SECONDS", [ @transient, 3600 ].max, @transient..(7.days.to_i))
        @batch = integer(env, "BATCH", 25, 2..25)
      end

      def self.validate_worker!
        unless Rails.env.local? && ApiProfile.current == PROFILE && ENV["RF024_SYNTHETIC_EXECUTION"] == "true"
          raise ApiProfile::Invalid, "Integridade sintética indisponível"
        end

        ApiProfile.database_role!(ROLE)
        new
      end

      def periodic_delay(interval, id)
        interval - Zlib.crc32(id) % [ interval / 10, 1 ].max
      end

      def delay(attempt)
        [ transient * 2**[ attempt - 1, 0 ].max, reassessment ].min
      end

      private

      def integer(env, name, default, range)
        value = Integer(env.fetch("INTEGRITY_#{name}", default), exception: false)
        raise ArgumentError, "INTEGRITY_#{name} fora do intervalo permitido" unless value && range.cover?(value)

        value
      end
    end
  end
end
