require "digest"
require "securerandom"

module Authentication
  module SessionToken
    FORMAT = /\A[A-Za-z0-9_-]{43}\z/

    def self.generate
      SecureRandom.urlsafe_base64(32)
    end

    def self.digest(token)
      Digest::SHA256.hexdigest(token) if token.is_a?(String) && token.ascii_only? && FORMAT.match?(token)
    end

    def self.csrf_valid?(session, candidate)
      hash = digest(candidate)
      hash.present? && ActiveSupport::SecurityUtils.secure_compare(session.csrf_token_digest, hash)
    end
  end
end
