require "stringio"
require "tempfile"

module CapsuleCryptography
  class EnvelopeEncryption
    FAILURE_CODES = %w[
      deposit_not_eligible encryption_failed incomplete_read incomplete_write invalid_envelope_input
      invalid_envelope_size invalid_plaintext_size invalid_plaintext_source invalid_utf8
      source_digest_mismatch source_size_mismatch video_revision_changed video_revision_not_approved
    ].freeze

    class Result
      attr_reader :identity, :sha256, :size, :attempt_uuid, :owner_id, :approval_binding

      def initialize(file, identity:, sha256:, owner_id:, approval_binding:)
        @attempt_uuid = SecureRandom.uuid.freeze
        @owner_id = owner_id
        @approval_binding = approval_binding&.deep_dup
        if @approval_binding
          @approval_binding.fetch(:content).each_value(&:freeze).freeze
          @approval_binding.fetch(:id).freeze
          @approval_binding.freeze
        end
        @file = file
        @size = file.size
        @identity = identity
        @sha256 = sha256.freeze
        freeze
      end

      def sha256_hex = sha256.unpack1("H*")

      def each_chunk
        return enum_for(__method__) unless block_given?

        @file.rewind
        while (chunk = @file.read(EnvelopeV1::BUFFER_BYTES))
          yield chunk
        end
      end

      def with_io
        @file.rewind
        yield @file
      end

      def inspect = "#<#{self.class}>"
      def as_json(*) = {}
    end

    def initialize(capsule_id:, deposit_id:, owner_id:, object_id:)
      ids = [ capsule_id, deposit_id, owner_id, object_id ]
      unless ids.all? { |id| id.is_a?(String) && KeyCustody::UUID.match?(id) }
        raise EnvelopeV1::Failure, "invalid_object_identity"
      end

      @capsule_id, @deposit_id, @owner_id, @object_id = ids.map { |id| id.dup.freeze }
    end

    def video(&consumer)
      execute("video", consumer) do
        source = ApprovedVideo.new(deposit_id: @deposit_id, object_id: @object_id, authorization: method(:authorize_deposit!))
        [ source, source.size, source.sha256, source.method(:verify_current!), source.approval_binding ]
      end
    end

    def message(plaintext:, size:, expected_sha256: nil, text: false, &consumer)
      execute("message", consumer) do
        if text && !(plaintext.is_a?(String) && plaintext.dup.force_encoding(Encoding::UTF_8).valid_encoding?)
          raise EnvelopeV1::Failure, "invalid_utf8"
        end
        input = plaintext.is_a?(String) ? StringIO.new(plaintext, "rb") : plaintext
        unless input.respond_to?(:read)
          raise EnvelopeV1::Failure, "invalid_plaintext_source"
        end

        source = Enumerator.new do |chunks|
          while (chunk = input.read(EnvelopeV1::BUFFER_BYTES))
            break if chunk.empty?

            chunks << chunk
          end
        end
        [ source, size, expected_sha256, method(:authorize_deposit!) ]
      end
    end

    private

    def execute(purpose, consumer, &prepare_source)
      raise ArgumentError, "Forneça um bloco para consumir o envelope" unless consumer

      SyntheticExecution.validate!
      authorize_deposit!
      Tempfile.create("capsule-envelope-", anonymous: true) do |output|
        output.binmode
        result = build(output, purpose, &prepare_source)
        Rails.logger.info("rf022_encryption_completed purpose=#{purpose}")
        consumer.call(result)
      end
    end

    def build(output, purpose)
      source, size, expected_sha256, verify_current, approval_binding = yield
      unless size.is_a?(Integer) && size.between?(1, NoncePolicy::MAX_PLAINTEXT_BYTES)
        raise EnvelopeV1::Failure, "invalid_plaintext_size"
      end
      Tempfile.create("capsule-source-", anonymous: true) do |snapshot|
        snapshot.binmode
        prepare!(snapshot, source, size, expected_sha256)
        verify_current.call
        identity, digest = encrypt_snapshot(snapshot, output, purpose, size)
        output.flush
        raise EnvelopeV1::Failure, "invalid_envelope_size" unless output.size == size + EnvelopeV1::OVERHEAD_BYTES

        verify_current.call
        Result.new(output, identity:, sha256: digest, owner_id: @owner_id, approval_binding:)
      end
    rescue KeyCustody::Unavailable
      fail_attempt("custody_unavailable")
    rescue NonceAuthority::Unavailable, NonceAuthority::Conflict
      fail_attempt("nonce_authority_unavailable")
    rescue NonceAuthority::BudgetExceeded
      fail_attempt("nonce_budget_exhausted")
    rescue Storage::Errors::Error, DepositVideos::FinalContent::Failure, DepositVideos::PreviewStream::Interrupted
      fail_attempt("video_source_unavailable")
    rescue IOError, SystemCallError
      fail_attempt("temporary_io_failed")
    rescue EnvelopeV1::Failure => error
      code = error.message
      fail_attempt(FAILURE_CODES.include?(code) ? code : "encryption_failed")
    end

    def encrypt_snapshot(snapshot, output, purpose, size)
      KeyCustody.recover(@capsule_id) do |material, parameters, custody|
        identity = EnvelopeIdentity.new(capsule_id: @capsule_id, deposit_id: @deposit_id, object_id: @object_id,
          purpose:, crypto_version: parameters.crypto_version, key_generation: parameters.key_generation)
        reference = NonceAuthority::Reference.from_custody(parameters, custody)
        digest = NonceAuthority.open_for_encryption do |authority|
          material.with_bytes do |key|
            # RF021 checks the active epoch, continuity and durability at reservation.
            nonce = authority.reserve(reference:, purpose:, plaintext_bytes: size)
            EnvelopeV1.encrypt(snapshot, output, identity:, key:, nonce:, plaintext_size: size)
          end
        end
        [ identity, digest ]
      end
    end

    def prepare!(snapshot, source, size, expected_sha256)
      digest = Digest::SHA256.new
      received = 0
      source.each do |chunk|
        received += chunk.bytesize
        raise EnvelopeV1::Failure, "source_size_mismatch" if received > size
        raise EnvelopeV1::Failure, "incomplete_write" unless snapshot.write(chunk) == chunk.bytesize

        digest.update(chunk)
      end
      raise EnvelopeV1::Failure, "source_size_mismatch" unless received == size
      raise EnvelopeV1::Failure, "source_digest_mismatch" if expected_sha256 && digest.hexdigest != expected_sha256

      snapshot.rewind
    end

    def authorize_deposit!
      Deposit.uncached do
        synthetic = CapsuleKeyParameter.exists?(capsule_id: @capsule_id, master_id: SyntheticExecution::MASTER_ID, environment: "DEV")
        eligible = Capsule.where(id: @capsule_id, state: "published").where(opening_date: (Capsule.today + 2)..).exists?
        return if synthetic && eligible &&
          Deposit.exists?(id: @deposit_id, capsule_id: @capsule_id, user_id: @owner_id, status: "draft")
      end

      raise EnvelopeV1::Failure, "deposit_not_eligible"
    end

    def fail_attempt(code)
      Rails.logger.warn("rf022_encryption_failed code=#{code}")
      raise EnvelopeV1::Failure, code, cause: nil
    end
  end
end
