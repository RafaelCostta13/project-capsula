require "tempfile"

class DepositVideoMultipart
  class InvalidFile < StandardError; end
  class InvalidBody < StandardError; end
  class UnsupportedMedia < StandardError; end
  class TooLarge < StandardError; end
  class Unavailable < StandardError; end

  OVERHEAD = StorageLimits::VIDEO_MULTIPART_OVERHEAD
  CHUNK_SIZE = 64 * 1024

  class BoundedInput
    attr_accessor :limit
    attr_reader :bytes_read

    def initialize(input, limit)
      @input = input
      @limit = limit
      @bytes_read = 0
    end

    def read(length, buffer = nil)
      raise TooLarge if bytes_read > limit

      chunk = @input.read([ length, limit - bytes_read + 1 ].min)
      return if chunk.nil? || chunk.empty?

      @bytes_read += chunk.bytesize
      raise TooLarge if bytes_read > limit

      buffer ? buffer.replace(chunk) : chunk
    end
  end

  def self.open(input, content_type, content_length)
    limit = Storage::Service::MAX_BYTES + OVERHEAD
    raise UnsupportedMedia unless Rack::MediaType.type(content_type) == "multipart/form-data"
    raise TooLarge if content_length.to_i > limit
    raise InvalidBody unless input

    bounded = BoundedInput.new(input, limit)
    Tempfile.create("capsule-video-", binmode: true) do |file|
      parts = parse(bounded, content_type, file)
      raise InvalidFile unless parts&.size == 1 && parts.first[0] == "video" &&
        parts.first[1].is_a?(Hash) && parts.first[1][:tempfile].equal?(file)
      raise TooLarge if file.size > Storage::Service::MAX_BYTES
      raise InvalidFile if file.size.zero?

      bounded.limit = file.size + OVERHEAD
      # Rack can stop at the closing boundary. Count the entire request before storing the file.
      while bounded.read(CHUNK_SIZE)
        # Discard the multipart epilogue.
      end
      yield file
    end
  rescue SystemCallError, IOError
    raise Unavailable, cause: nil
  end

  def self.parse(input, content_type, file)
    received_file = false
    env = {
      "rack.input" => input,
      "CONTENT_TYPE" => content_type,
      "rack.multipart.buffer_size" => CHUNK_SIZE,
      "rack.multipart.tempfile_factory" => lambda do |filename, _type|
        raise InvalidFile if received_file || filename.empty?

        received_file = true
        file
      end
    }
    Rack::Multipart.parse_multipart(env, Rack::Multipart::ParamList)
  rescue Rack::BadRequest, EOFError, EncodingError, ArgumentError
    raise InvalidBody, cause: nil
  end

  private_class_method :parse
end
