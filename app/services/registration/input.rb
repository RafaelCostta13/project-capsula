module Registration
  module Input
    class Invalid < StandardError; end

    def self.create(payload)
      raise Invalid unless payload.keys.sort == %w[adult_declared emails name password whatsapp]
      name, password = payload.values_at("name", "password")
      raise Invalid unless name.is_a?(String) && name.valid_encoding? && name.present? && name.length <= 150 && !name.include?("\0")
      raise Invalid unless payload["adult_declared"].equal?(true) && Authentication::PasswordPolicy.acceptable?(password)

      { name: name, password: password, emails: emails(payload["emails"]), whatsapp: phone(payload["whatsapp"]) }
    end

    def self.resume(payload)
      raise Invalid unless payload.keys.sort == %w[email password]
      address = Authentication::LoginEmail.normalize(payload["email"])
      raise Invalid unless address && Authentication::PasswordPolicy.valid_input?(payload["password"])

      [ address, payload["password"] ]
    end

    def self.contacts(payload)
      keys = payload.keys
      raise Invalid unless (keys - %w[password version emails whatsapp]).empty? && (keys & %w[emails whatsapp]).any?
      version, password = payload.values_at("version", "password")
      raise Invalid unless version.is_a?(Integer) && version.between?(0, (2**63) - 2) && Authentication::PasswordPolicy.valid_input?(password)

      result = { version: version, password: password }
      result[:emails] = emails(payload["emails"]) if keys.include?("emails")
      result[:whatsapp] = phone(payload["whatsapp"]) if keys.include?("whatsapp")
      result
    end

    def self.emails(values)
      raise Invalid unless values.is_a?(Array) && values.size.between?(2, 5)
      normalized = values.map { |value| Authentication::LoginEmail.normalize(value) }
      raise Invalid unless normalized.all? && normalized.uniq.size == normalized.size

      normalized.sort
    end
    private_class_method :emails

    def self.phone(value)
      return value if value.is_a?(String) && value.ascii_only? && UserPhone::FORMAT.match?(value)

      raise Invalid
    end
    private_class_method :phone
  end
end
