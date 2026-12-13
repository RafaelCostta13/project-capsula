module Storage
  class Registry
    def self.fetch(id)
      configuration = Configuration.new(id)
      Service.new(S3Adapter.new(configuration))
    end
  end
end
