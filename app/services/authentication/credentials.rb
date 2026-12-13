module Authentication
  module Credentials
    DUMMY_LOCK = Mutex.new

    def self.matches?(user, password)
      return false unless PasswordPolicy.valid_input?(password)

      fallback = dummy_digest
      digest = user&.password_digest.presence
      matches = BCrypt::Password.new(digest || fallback).is_password?(password)
      digest.present? && matches
    end

    def self.dummy_digest
      @dummy_digest || DUMMY_LOCK.synchronize do
        @dummy_digest ||= BCrypt::Password.create(SessionToken.generate, cost: PasswordPolicy.cost).to_s
      end
    end
    private_class_method :dummy_digest
  end
end
