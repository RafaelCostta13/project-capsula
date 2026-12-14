module CapsuleCryptography
  class Configuration
    class Unavailable < StandardError; end

    ENVIRONMENTS = %w[DEV STAGING PROD].freeze

    attr_reader :environment, :master_id

    def initialize(env: ENV)
      @environment = env["CAPSULE_CRYPTO_ENVIRONMENT"]
      @master_id = env["CAPSULE_CRYPTO_MASTER_ID"]&.dup&.force_encoding(Encoding::UTF_8)
      unless Rails.env.local? && @environment == "DEV" && self.class.valid_master_id?(@master_id)
        raise Unavailable, "Configuração criptográfica indisponível"
      end
    end

    def self.valid_master_id?(value)
      value.is_a?(String) && value.encoding == Encoding::UTF_8 && value.valid_encoding? &&
        value.bytesize.between?(1, 256) && !value.match?(/\p{Cc}/) && value.match?(/\P{Space}/)
    end
  end
end
