require "digest"

module CapsuleCryptography
  module EnvelopeV1
    class Failure < StandardError; end

    BUFFER_BYTES = 64 * 1024
    HEADER_BYTES = NoncePolicy::AAD_BYTES
    NONCE_BYTES = 12
    TAG_BYTES = 16
    OVERHEAD_BYTES = HEADER_BYTES + NONCE_BYTES + TAG_BYTES
    MAX_BYTES = NoncePolicy::MAX_PLAINTEXT_BYTES + OVERHEAD_BYTES

    # Byte codec only. The synthetic workflow owns key recovery and reservation.
    def self.encrypt(input, output, identity:, key:, nonce:, plaintext_size:)
      unless nonce.bytesize == NONCE_BYTES && plaintext_size.is_a?(Integer) &&
          plaintext_size.between?(0, NoncePolicy::MAX_PLAINTEXT_BYTES)
        raise Failure, "invalid_envelope_input"
      end

      cipher = OpenSSL::Cipher.new("aes-256-gcm").encrypt
      cipher.key = key
      cipher.iv = nonce
      cipher.auth_data = identity.aad
      digest = Digest::SHA256.new
      write(output, digest, identity.aad + nonce)
      ciphertext = "".b
      each_chunk(input, plaintext_size) { |chunk| write(output, digest, cipher.update(chunk, ciphertext)) }
      raise Failure, "source_size_mismatch" if input.read(1)

      write(output, digest, cipher.final)
      write(output, digest, cipher.auth_tag(TAG_BYTES))
      digest.digest
    rescue OpenSSL::OpenSSLError
      raise Failure, "encryption_failed", cause: nil
    end

    # Discard all plaintext. Any digest used to compare recovered fixture bytes
    # is returned only after both authentication and envelope integrity checks.
    def self.authenticate(input, identity:, key:, envelope_size:, sha256:)
      unless envelope_size.is_a?(Integer) && envelope_size.between?(OVERHEAD_BYTES, MAX_BYTES) &&
          sha256.is_a?(String) && sha256.bytesize == 32
        raise Failure, "invalid_envelope_size_or_digest"
      end

      start = input.pos
      input.seek(start + envelope_size - TAG_BYTES)
      tag = read_exact(input, TAG_BYTES)
      input.seek(start)
      aad = read_exact(input, HEADER_BYTES)
      raise Failure, "envelope_identity_mismatch" unless aad == identity.aad

      nonce = read_exact(input, NONCE_BYTES)
      digest = Digest::SHA256.new.update(aad).update(nonce)
      plaintext_digest = Digest::SHA256.new
      cipher = OpenSSL::Cipher.new("aes-256-gcm").decrypt
      cipher.key = key
      cipher.iv = nonce
      cipher.auth_tag = tag
      cipher.auth_data = identity.aad
      plaintext = "".b
      each_chunk(input, envelope_size - OVERHEAD_BYTES) do |chunk|
        digest.update(chunk)
        plaintext_digest.update(cipher.update(chunk, plaintext))
      end
      actual_tag = read_exact(input, TAG_BYTES)
      raise Failure, "invalid_envelope_size_or_digest" if actual_tag != tag || input.read(1) || digest.update(actual_tag).digest != sha256

      plaintext_digest.update(cipher.final).digest
    rescue OpenSSL::OpenSSLError
      raise Failure, "authentication_failed", cause: nil
    ensure
      plaintext&.clear
    end

    def self.each_chunk(input, remaining)
      buffer = "".b
      while remaining.positive?
        chunk = read_exact(input, [ remaining, BUFFER_BYTES ].min, buffer)
        yield chunk
        remaining -= chunk.bytesize
      end
    ensure
      buffer&.clear
    end

    def self.read_exact(input, size, buffer = nil)
      chunk = input.read(size, buffer)
      raise Failure, "incomplete_read" unless chunk&.bytesize == size

      chunk
    end

    def self.write(output, digest, bytes)
      raise Failure, "incomplete_write" unless output.write(bytes) == bytes.bytesize

      digest.update(bytes)
    end

    private_class_method :each_chunk, :read_exact, :write
  end
end
