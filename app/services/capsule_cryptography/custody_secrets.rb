module CapsuleCryptography
  class CustodySecrets
    ID = /\A[A-Za-z0-9][A-Za-z0-9._-]{0,63}\z/

    attr_reader :kek_id

    def initialize(env: ENV)
      @kek_id = env["CAPSULE_KEK_ID"]
      unless Rails.env.local? && env["CAPSULE_CRYPTO_ENVIRONMENT"] == "DEV" && @kek_id && ID.match?(@kek_id)
        raise KeyCustody::ConfigurationUnavailable
      end

      @kek = read_secret(env["CAPSULE_KEK_FILE"])
      @identity = read_secret(env["CAPSULE_KEY_IDENTITY_SECRET_FILE"])
      raise KeyCustody::ConfigurationUnavailable if ActiveSupport::SecurityUtils.secure_compare(@kek, @identity)
    rescue KeyCustody::ConfigurationUnavailable
      clear
      raise
    end

    def inspect
      "#<#{self.class}>"
    end

    def as_json(*)
      {}
    end

    def clear
      @kek&.clear
      @identity&.clear
    end

    def kek_check
      mac(@kek, "capsule/kek-continuity/v1\0#{Rails.env}\0#{kek_id}")
    end

    def identity_check
      mac(@identity, "capsule/identity-continuity/v1\0#{Rails.env}")
    end

    def identity(key)
      input = "capsule/key-identity/v1\0".b << key
      mac(@identity, input)
    ensure
      input&.clear
    end

    def wrap(plaintext)
      crypt(:encrypt, plaintext)
    end

    def unwrap(ciphertext)
      crypt(:decrypt, ciphertext)
    end

    private

    def read_secret(path)
      raise KeyCustody::ConfigurationUnavailable unless path.is_a?(String) && path.start_with?("/") && !path.include?("\0")

      File.open(path, File::RDONLY | File::NOFOLLOW | File::NONBLOCK, binmode: true) do |file|
        stat = file.stat
        unless stat.file? && stat.uid == Process.euid && [ 0o400, 0o600 ].include?(stat.mode & 0o7777) && stat.size == 32
          raise KeyCustody::ConfigurationUnavailable
        end

        bytes = file.read(33).to_s
        return bytes if bytes.bytesize == 32

        bytes.clear
        raise KeyCustody::ConfigurationUnavailable
      end
    rescue SystemCallError, IOError
      raise KeyCustody::ConfigurationUnavailable, cause: nil
    end

    def crypt(operation, input)
      cipher = OpenSSL::Cipher.new(KeyCustody::CIPHER)
      operation == :encrypt ? cipher.encrypt : cipher.decrypt
      cipher.key = @kek
      cipher.update(input) << cipher.final
    rescue OpenSSL::OpenSSLError, RuntimeError, ArgumentError
      raise KeyCustody::Unavailable, cause: nil
    end

    def mac(key, message)
      OpenSSL::HMAC.digest("SHA256", key, message)
    rescue OpenSSL::OpenSSLError
      raise KeyCustody::Unavailable, cause: nil
    end
  end
end
