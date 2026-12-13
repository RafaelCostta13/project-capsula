module Authentication
  module PasswordPolicy
    MIN_CHARACTERS = 15
    MAX_BYTES = 72
    COST = 12

    def self.valid_input?(value)
      value.is_a?(String) && value.valid_encoding? && (value.encoding == Encoding::UTF_8 || value.ascii_only?) && value.bytesize.between?(1, MAX_BYTES) && !value.include?("\0")
    end

    def self.acceptable?(value)
      valid_input?(value) && value.length >= MIN_CHARACTERS
    end

    def self.cost
      Rails.env.test? ? BCrypt::Engine::MIN_COST : COST
    end
  end
end
