require "tempfile"

module Administration
  class ThumbnailFiles
    class Unavailable < StandardError; end

    DEFAULT_ROOT = "/var/lib/capsule-thumbnails"

    def self.url(id)
      "#{ENV.fetch('THUMBNAIL_BASE_URL', '').delete_suffix('/')}/thumbnails/#{filename(id)}"
    end

    def self.filename(id)
      raise ArgumentError unless Capsule::UUID_FORMAT.match?(id)

      "#{id}.webp"
    end

    def initialize(root: ENV.fetch("THUMBNAIL_ROOT", DEFAULT_ROOT))
      @root = root
    end

    def present?(id, public: false)
      File.file?(path(id, public:))
    end

    def write(id, body, public: false)
      target = path(id, public:)
      Tempfile.create(".thumbnail-", File.dirname(target), binmode: true) do |file|
        file.write(body)
        file.flush
        file.chmod(public ? 0o644 : 0o600)
        File.rename(file.path, target)
      end
    rescue SystemCallError, IOError
      raise Unavailable, cause: nil
    end

    def read(id, public: false)
      File.binread(path(id, public:))
    rescue SystemCallError, IOError
      raise Unavailable, cause: nil
    end

    def publish(id)
      return if present?(id, public: true)

      write(id, read(id), public: true)
    end

    private

    def path(id, public:)
      File.join(@root, public ? "public" : "private", self.class.filename(id))
    end
  end
end
