module Authentication
  module LoginEmail
    def self.normalize(value)
      return unless value.is_a?(String) && value.ascii_only? && value.bytesize.between?(1, 254) && !value.include?("\0")

      address = UserEmail.normalize_value_for(:email, value)
      address if NormalizedEmail::FORMAT.match?(address) && address.split("@", 2).first.bytesize <= 64
    end
  end
end
