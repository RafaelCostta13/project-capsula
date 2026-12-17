module EncryptedStorage
  class Transfer
    class Rejected < StandardError
      attr_reader :observation

      def initialize(code, observation: nil)
        super(code)
        @observation = observation
      end
    end

    def initialize(object, replica, storage)
      @object, @replica, @storage = object, replica, storage
    end

    def reconcile(candidates = @replica.transfers.order(created_at: :desc, id: :desc), skip_rejected: false)
      candidates.each do |transfer|
        begin
          return [ transfer.id, verify!(transfer.id) ]
        rescue Storage::Errors::ObjectNotFoundError
          # A previous PUT can still finish. This location stays reserved.
        rescue Rejected
          raise unless skip_rejected
        end
      end
      nil
    end

    def upload!(transfer, file)
      begin
        return verify!(transfer.id)
      rescue Storage::Errors::ObjectNotFoundError
        # This is the first and only PUT issued by the application for this candidate.
      end

      @storage.put_object(key: @replica.key_for(transfer.id), body: file, expected_size: @object.envelope_size,
        create_only: true)
      verify!(transfer.id)
    rescue Storage::Errors::ObjectAlreadyExistsError
      verify!(transfer.id)
    end

    def with_verified_snapshot
      digest = Digest::SHA256.new
      @storage.get_object(key: @replica.key_for(@replica.selected_transfer_id), digest:, anonymous: true, max_bytes: @object.envelope_size) do |file, _|
        unless @object.matches?(file.size, digest.digest)
          observation = Storage::Results::Integrity.new(status: :digest_mismatch, size: file.size, sha256: digest.hexdigest)
          raise Rejected.new("source_integrity_mismatch", observation:)
        end

        yield file
      end
    end

    private

    def verify!(id)
      result = @storage.verify_integrity(key: @replica.key_for(id), expected_size: @object.envelope_size,
        expected_sha256: @object.envelope_sha256.unpack1("H*"), max_bytes: @object.envelope_size)
      raise Rejected.new("integrity_mismatch", observation: result) unless result.status == :ok

      result
    end
  end
end
