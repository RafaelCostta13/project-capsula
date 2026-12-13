module Storage
  module Results
    ObjectInfo = Data.define(:key, :size, :content_type, :etag, :last_modified, :version_id)
    Integrity = Data.define(:status, :size, :sha256)
  end
end
