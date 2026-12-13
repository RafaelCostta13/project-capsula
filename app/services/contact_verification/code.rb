module ContactVerification
  class Code
    FORMAT = /\A[0-9]{6}\z/

    def self.generate
      format("%06d", SecureRandom.random_number(1_000_000))
    end

    def initialize(configuration, challenge, recipient)
      @configuration = configuration
      @challenge = challenge
      @context = [ challenge.purpose, challenge.id, challenge.user_id, challenge.channel,
        challenge.contact_id, challenge.contact_version, recipient ]
      @context << challenge.recovery_request_id if challenge.recovery_request_id
    end

    def digest(code)
      OpenSSL::HMAC.hexdigest("SHA256", @configuration.hmac_key, JSON.generate(@context + [ code ]))
    end

    def recipient_digest
      OpenSSL::HMAC.hexdigest("SHA256", @configuration.hmac_key, JSON.generate([ "recipient" ] + @context))
    end

    def matches?(code)
      ActiveSupport::SecurityUtils.secure_compare(@challenge.code_digest, digest(code))
    end

    def seal(code)
      encryptor.encrypt_and_sign(code, expires_at: @challenge.expires_at, purpose: @challenge.id)
    end

    def open
      encryptor.decrypt_and_verify(@challenge.delivery_payload, purpose: @challenge.id)
    end

    private

    def encryptor
      ActiveSupport::MessageEncryptor.new(@configuration.delivery_key, cipher: "aes-256-gcm", serializer: :json)
    end
  end
end
