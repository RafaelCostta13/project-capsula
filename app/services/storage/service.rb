require "digest"
require "stringio"
require "tempfile"

module Storage
  class Service
    MAX_BYTES = StorageLimits::MAX_OBJECT_BYTES
    KEY_SEGMENT = /\A[A-Za-z0-9_-][A-Za-z0-9_.-]*\z/
    SHA256 = /\A[0-9a-f]{64}\z/
    VIDEO_KEY = %r{\Atemporary/videos/[0-9a-f-]{36}/[0-9a-f-]{36}\z}
    PROCESSED_KEY = %r{\Atemporary/processed-videos/(?:[0-9a-f-]{36}/){2}[0-9a-f-]{36}\z}
    MEDIA_TYPE = %r{\A[a-zA-Z0-9!#$&^_.+-]+/[a-zA-Z0-9!#$&^_.+-]+\z}

    def initialize(adapter, max_object_bytes: MAX_BYTES)
      @adapter = adapter
      @max_object_bytes = max_object_bytes
    end

    def put_object(key:, body:, content_type: "application/octet-stream", expected_size: nil, create_only: false)
      validate_key!(key)
      validate_size!(expected_size) unless expected_size.nil?
      unless content_type.is_a?(String) && content_type.ascii_only? && content_type.bytesize <= 127 && MEDIA_TYPE.match?(content_type)
        raise Errors::InvalidInputError, "Content-Type inválido"
      end

      size = body_size(body)
      validate_size!(size)
      if expected_size && size != expected_size
        raise Errors::InvalidInputError, "Tamanho da fonte diverge do esperado"
      end

      if create_only
        @adapter.put(key, body, size, content_type, create_only: true)
      else
        @adapter.put(key, body, size, content_type)
      end
    end

    def get_object(key:, max_bytes: @max_object_bytes, directory: nil, digest: nil, anonymous: false)
      validate_key!(key)
      validate_size!(max_bytes)
      raise Errors::InvalidInputError, "Forneça um bloco para consumir a leitura" unless block_given?

      Tempfile.create("capsule-storage-", directory, anonymous:) do |file|
        file.binmode
        metadata = @adapter.read(key) do
          file.rewind
          file.truncate(0)
          digest&.reset
          bounded_reader(max_bytes) do |chunk|
            digest&.update(chunk)
            file.write(chunk)
          end
        end
        file.rewind
        yield file, metadata
        metadata
      end
    end

    def stream_object(key:, size:, interval: nil, chunk_bytes: 64.kilobytes)
      validate_key!(key)
      validate_size!(size)
      expected = interval ? interval.size : size
      offset = 0
      @adapter.stream(key, size, interval) do |chunk|
        offset += chunk.bytesize
        raise Errors::IncompleteReadError unless offset <= expected

        position = 0
        while position < chunk.bytesize
          yield chunk.byteslice(position, chunk_bytes)
          position += chunk_bytes
        end
      end
      raise Errors::IncompleteReadError unless offset == expected
    end

    def head_object(key:)
      validate_key!(key)
      @adapter.head(key)
    end

    def object_exists?(key:)
      head_object(key: key)
      true
    rescue Errors::ObjectNotFoundError
      false
    end

    def check_connection
      @adapter.check_bucket
    end

    def delete_temporary_video(key:)
      validate_key!(key)
      raise Errors::InvalidInputError, "Chave de vídeo temporário inválida" unless VIDEO_KEY.match?(key)

      @adapter.delete_temporary_video(key)
    end

    def delete_processed_video(key:)
      validate_key!(key)
      raise Errors::InvalidInputError, "Chave de resultado inválida" unless PROCESSED_KEY.match?(key)

      @adapter.delete_processed_video(key)
    end

    def verify_integrity(key:, expected_sha256:, expected_size: nil, max_bytes: @max_object_bytes)
      validate_key!(key)
      validate_size!(expected_size) unless expected_size.nil?
      validate_size!(max_bytes)
      unless expected_sha256.is_a?(String) && expected_sha256.ascii_only? && SHA256.match?(expected_sha256)
        raise Errors::InvalidInputError, "SHA-256 esperado inválido"
      end

      digest = Digest::SHA256.new
      size = 0
      @adapter.read(key) do
        digest.reset
        size = 0
        bounded_reader(max_bytes) do |chunk|
          size += chunk.bytesize
          digest.update(chunk)
        end
      end
      actual = digest.hexdigest
      status = if expected_size && expected_size != size
        :size_mismatch
      elsif expected_sha256 != actual
        :digest_mismatch
      else
        :ok
      end
      Results::Integrity.new(status: status, size: size, sha256: actual)
    end

    private

    def bounded_reader(limit)
      size = 0
      lambda do |chunk, total|
        size += chunk.bytesize
        if size > limit || (total && total > limit)
          raise Errors::SizeLimitError, "Objeto excede o limite da leitura"
        end
        yield chunk
        size
      end
    end

    def validate_key!(key)
      return if key.is_a?(String) && key.ascii_only? && key.bytesize.between?(1, 1024) &&
        key.split("/", -1).all? { |segment| KEY_SEGMENT.match?(segment) }

      raise Errors::InvalidInputError, "Object key inválida"
    end

    def validate_size!(size)
      return if size.is_a?(Integer) && size.between?(0, @max_object_bytes)

      raise Errors::InvalidInputError, "Tamanho fora do limite técnico"
    end

    def body_size(body)
      return body.bytesize if body.is_a?(String)
      if (body.is_a?(File) || body.is_a?(StringIO)) && !body.closed? &&
          body.pos.zero? && (body.is_a?(StringIO) || body.binmode?)
        body.read(0)
        return body.size
      end

      raise Errors::InvalidInputError, "Forneça String binária ou File/StringIO legível no início da fonte"
    rescue IOError
      raise Errors::InvalidInputError, "Fonte de leitura indisponível", cause: nil
    end
  end
end
