module Storage
  class Registry
    def self.fetch(id)
      configuration = Configuration.new(id)
      adapter = S3Adapter.new(configuration)
      if Configuration::ENCRYPTED_TARGETS.include?(id)
        Service.new(adapter, max_object_bytes: StorageLimits::MAX_ENCRYPTED_OBJECT_BYTES)
      else
        Service.new(adapter)
      end
    end
  end
end
