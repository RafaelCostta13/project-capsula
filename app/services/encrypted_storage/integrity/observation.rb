module EncryptedStorage
  module Integrity
    class Observation
      Result = Data.define(:state, :code, :size, :sha256)

      def self.read(object, replica, storage, kind)
        capture do
          key = replica.key_for(replica.selected_transfer_id)
          if kind == "existence"
            info = begin
              storage.head_object(key:)
            rescue Storage::Errors::ObjectNotFoundError
              # A HEAD 404 can denote a missing bucket. GET supplies the explicit S3 error code.
              return integral(object, storage, key)
            end
            return integral(object, storage, key) if info.size != object.envelope_size

            Result.new("exists", nil, info.size, nil)
          else
            integral(object, storage, key)
          end
        end
      end

      def self.integral(object, storage, key)
        result = storage.verify_integrity(key:, expected_size: object.envelope_size,
          expected_sha256: object.envelope_sha256.unpack1("H*"))
        state = result.status == :ok ? "healthy" : "corrupted"
        Result.new(state, state == "corrupted" ? "integrity_mismatch" : nil, result.size, [ result.sha256 ].pack("H*"))
      end

      def self.capture
        Timeout.timeout(Policy::IO_TIMEOUT, Storage::Errors::TimeoutError) { yield }
      rescue Storage::Errors::ObjectNotFoundError
        Result.new("missing", "object_missing", nil, nil)
      rescue Storage::Errors::AuthenticationError, Storage::Errors::AccessDeniedError
        Result.new("unavailable", "storage_access_denied", nil, nil)
      rescue Storage::Errors::OperationOutcomeUnknownError
        Result.new("unavailable", "write_outcome_unknown", nil, nil)
      rescue Storage::Errors::SizeLimitError
        Result.new("unavailable", "read_limit_exceeded", nil, nil)
      rescue Storage::Errors::Error
        Result.new("unavailable", "storage_unavailable", nil, nil)
      rescue IOError, SystemCallError
        Result.new("unavailable", "temporary_io_failed", nil, nil)
      end
    end
  end
end
