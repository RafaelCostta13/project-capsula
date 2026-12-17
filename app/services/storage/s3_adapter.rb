require "net/http"
require "timeout"

module Storage
  class S3Adapter
    AUTHENTICATION_CODES = %w[InvalidAccessKeyId SignatureDoesNotMatch InvalidToken ExpiredToken InvalidSecurity RequestTimeTooSkewed].freeze
    TRANSIENT_ERRORS = [ Errors::ConnectionError, Errors::TimeoutError, Errors::StorageUnavailableError, Errors::IncompleteReadError ].freeze

    def initialize(configuration, client: ClientFactory.build(configuration))
      @configuration = configuration
      @client = client
    end

    def put(key, body, size, content_type, create_only: false)
      execute(:put_object, write: true) do
        condition = create_only ? { if_none_match: "*" } : {}
        # SigV4 reopens File#path, which identifies the directory of an anonymous tempfile.
        # IO shares the descriptor and keeps signing and transfer on the same bytes.
        stream = IO.new(body.fileno, "rb", autoclose: false) if @configuration.encrypted_transfer? && body.is_a?(File)
        response = @client.put_object(bucket: bucket, key: key, body: stream || body,
          content_type: content_type, content_length: size, **condition)
        Results::ObjectInfo.new(key: key, size: size, content_type: content_type,
          etag: response.etag, last_modified: nil, version_id: response.version_id)
      end
    end

    def head(key)
      execute(:head_object) { object_info(key, @client.head_object(bucket: bucket, key: key)) }
    rescue Errors::ObjectNotFoundError
      check_bucket unless @configuration.encrypted_transfer?
      raise
    end

    def read(key)
      execute(:get_object) do
        consume = yield
        count = 0
        response = @client.get_object(bucket: bucket, key: key) do |chunk, headers|
          total = Integer(headers["content-length"].to_s, 10, exception: false)
          count = consume.call(chunk, total)
        end
        unless response.content_range.nil? && response.content_length == count
          raise Errors::IncompleteReadError, "Resposta S3 incompleta"
        end

        object_info(key, response)
      end
    rescue Errors::ObjectNotFoundError
      # A scoped encrypted identity gets an explicit NoSuchKey from GET.
      # It has no permission to probe or browse the bucket root.
      check_bucket unless @configuration.encrypted_transfer?
      raise
    end

    def stream(key, size, interval)
      options = { bucket: bucket, key: key }
      expected_range = nil
      if interval
        options[:range] = "bytes=#{interval.begin}-#{interval.end}"
        expected_range = "bytes #{interval.begin}-#{interval.end}/#{size}"
      end
      length = (interval ? interval.size : size).to_s

      execute(:get_object, retry_read: false) do
        @client.get_object(**options) do |chunk, headers|
          unless headers["content-length"] == length && headers["content-range"] == expected_range
            raise Errors::IncompleteReadError
          end

          yield chunk
        end
      end
    end

    def check_bucket
      execute(:head_bucket) do
        deadline = @configuration.connect_timeout + @configuration.read_timeout
        Timeout.timeout(deadline, Errors::TimeoutError, "Tempo de consulta ao bucket excedido") do
          @client.head_bucket(bucket: bucket)
          true
        end
      end
    end

    def delete_temporary_video(key)
      unless @configuration.id == :temporary_videos && @configuration.dev_endpoint?
        raise Errors::ConfigurationError, "Remoção restrita aos vídeos temporários DEV/TEST"
      end

      execute(:delete_object, write: true) { @client.delete_object(bucket: bucket, key: key) }
    end

    def delete_processed_video(key)
      unless %i[temporary_videos video_processing].include?(@configuration.id) && @configuration.dev_endpoint?
        raise Errors::ConfigurationError, "Remoção restrita aos resultados temporários DEV/TEST"
      end

      execute(:delete_object, write: true) { @client.delete_object(bucket: bucket, key: key) }
    end

    def prepare_dev_bucket
      unless @configuration.authorized_dev_bucket?
        raise Errors::ConfigurationError, "Preparação de bucket restrita aos destinos DEV autorizados"
      end

      check_bucket
    rescue Errors::BucketNotFoundError
      begin
        execute(:create_bucket, write: true) { @client.create_bucket(bucket: bucket) }
      rescue Errors::BucketConflictError
        # Uma preparação concorrente pode ter criado o bucket.
      end
      check_bucket
    end

    private

    def bucket
      @configuration.bucket
    end

    def object_info(key, response)
      Results::ObjectInfo.new(key: key, size: response.content_length, content_type: response.content_type,
        etag: response.etag, last_modified: response.last_modified, version_id: response.version_id)
    end

    def execute(operation, write: false, retry_read: true)
      attempts = 0
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      failure = nil
      begin
        attempts += 1
        failure = nil
        request(operation) { yield }
      rescue *TRANSIENT_ERRORS => error
        if write
          failure = Errors::OperationOutcomeUnknownError.new("O S3 pode ter recebido a gravação")
          raise failure, cause: nil
        end
        if retry_read && attempts < @configuration.max_attempts
          sleep(0.05 * 2**(attempts - 1))
          retry
        end
        failure = error
        raise
      rescue Errors::Error => error
        failure = error
        raise
      ensure
        elapsed = (1000 * (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started)).round
        Rails.logger.info("storage operation=#{operation} target=#{@configuration.id} attempts=#{attempts} duration_ms=#{elapsed} result=#{failure&.class&.name || "ok"}")
      end
    end

    def request(operation)
      yield
    rescue Seahorse::Client::NetworkingError, Aws::S3::Plugins::NonRetryableStreamingError => error
      original = error.original_error
      original = original.original_error if original.is_a?(Seahorse::Client::NetworkingError)
      if original.is_a?(Seahorse::Client::NetHttp::Handler::TruncatedBodyError)
        raise Errors::IncompleteReadError, "Resposta S3 incompleta", cause: nil
      end
      if original.is_a?(Timeout::Error)
        raise Errors::TimeoutError, "Tempo de comunicação S3 excedido", cause: nil
      end

      raise Errors::ConnectionError, "Falha de comunicação S3", cause: nil
    rescue Aws::S3::Errors::ServiceError => error
      type = classify(error, operation)
      raise type, "Falha S3 na operação #{operation}", cause: nil
    end

    def classify(error, operation)
      status = error.context.http_response.status_code
      case
      when AUTHENTICATION_CODES.include?(error.code) || status == 401
        Errors::AuthenticationError
      when status == 403 || error.code == "AccessDenied"
        Errors::AccessDeniedError
      when status == 408 || error.code == "RequestTimeout"
        Errors::TimeoutError
      when status == 429 || status >= 500
        Errors::StorageUnavailableError
      when operation == :head_bucket && status == 404
        Errors::BucketNotFoundError
      when operation == :put_object && status == 412
        Errors::ObjectAlreadyExistsError
      when operation == :create_bucket && status == 409
        Errors::BucketConflictError
      when error.code == "NoSuchBucket"
        Errors::BucketUnavailableError
      when operation == :get_object && status == 404 && @configuration.encrypted_transfer?
        error.code == "NoSuchKey" ? Errors::ObjectNotFoundError : Errors::BucketUnavailableError
      when %i[head_object get_object].include?(operation) && status == 404
        Errors::ObjectNotFoundError
      else
        Errors::UnexpectedStorageError
      end
    end
  end
end
