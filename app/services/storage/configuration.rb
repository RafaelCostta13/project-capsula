require "uri"

module Storage
  class Configuration
    DEV_ENDPOINTS = {
      primary: "http://storage-primary:8333", secondary: "http://storage-secondary:8333",
      temporary_videos: "http://storage-primary:8333", video_validation: "http://storage-primary:8333",
      video_processing: "http://storage-primary:8333", video_encryption: "http://storage-primary:8333",
      encrypted_ingest: "http://storage-primary:8333", encrypted_primary: "http://storage-primary:8333",
      encrypted_secondary: "http://storage-secondary:8333", encrypted_setup_primary: "http://storage-primary:8333",
      encrypted_setup_secondary: "http://storage-secondary:8333",
      encrypted_repair_primary: "http://storage-primary:8333", encrypted_repair_secondary: "http://storage-secondary:8333"
    }.freeze
    ENCRYPTED_BUCKET = "capsule-dev-encrypted"
    ENCRYPTED_TARGETS = %i[encrypted_ingest encrypted_primary encrypted_secondary encrypted_setup_primary encrypted_setup_secondary
      encrypted_repair_primary encrypted_repair_secondary].freeze
    DEV_BUCKET = "capsule-dev-objects"
    TEMPORARY_VIDEO_BUCKET = "capsule-dev-temporary-videos"
    TEST_BUCKET = /\Acapsule-rf003-[a-f0-9]{32}\z/

    attr_reader :id, :endpoint, :region, :bucket, :access_key_id, :secret_access_key,
      :force_path_style, :connect_timeout, :read_timeout, :max_attempts

    def initialize(id, env: ENV, environment: Rails.env)
      unless DEV_ENDPOINTS.key?(id)
        raise Errors::ConfigurationError, "Identificador de storage desconhecido", cause: nil
      end

      @id = id
      @environment = environment
      prefix = "STORAGE_#{id.to_s.upcase}_"
      @endpoint = required(env, prefix + "ENDPOINT")
      @region = required(env, prefix + "REGION")
      @bucket = if temporary_video_bucket?
        TEMPORARY_VIDEO_BUCKET
      elsif ENCRYPTED_TARGETS.include?(id)
        ENCRYPTED_BUCKET
      else
        required(env, prefix + "BUCKET")
      end
      @access_key_id = required(env, prefix + "ACCESS_KEY_ID")
      @secret_access_key = required(env, prefix + "SECRET_ACCESS_KEY")
      @force_path_style = { "true" => true, "false" => false }.fetch(env.fetch(prefix + "FORCE_PATH_STYLE", dev_endpoint? ? "true" : "false")) do
        invalid("FORCE_PATH_STYLE")
      end
      @connect_timeout = integer(env, "STORAGE_CONNECT_TIMEOUT", "3", 1..30)
      @read_timeout = integer(env, "STORAGE_READ_TIMEOUT", "30", 1..120)
      @max_attempts = integer(env, "STORAGE_MAX_ATTEMPTS", "3", 1..5)
      validate!
      freeze
    end

    def dev_endpoint?
      @endpoint == DEV_ENDPOINTS.fetch(id) && %w[development test].include?(@environment)
    end

    def encrypted_transfer?
      %i[encrypted_ingest encrypted_primary encrypted_secondary encrypted_repair_primary encrypted_repair_secondary].include?(id)
    end

    def authorized_dev_bucket?
      return false unless dev_endpoint? && !temporary_video_bucket?

      bucket == DEV_BUCKET || TEST_BUCKET.match?(bucket) || %i[encrypted_setup_primary encrypted_setup_secondary].include?(id)
    end

    def inspect
      "#<#{self.class} id=#{id}>"
    end

    private

    def temporary_video_bucket?
      %i[temporary_videos video_validation video_processing video_encryption].include?(id)
    end

    def required(env, name)
      value = env[name]
      return value.dup.freeze if value.is_a?(String) && !value.strip.empty? && !value.match?(/[[:cntrl:]]/)

      invalid(name)
    end

    def integer(env, name, default, range)
      value = Integer(env.fetch(name, default), 10, exception: false)
      return value if range.cover?(value)

      invalid(name)
    end

    def validate!
      uri = URI.parse(endpoint)
      secure_endpoint = uri.is_a?(URI::HTTPS) && uri.host.present? && uri.userinfo.nil? &&
        uri.query.nil? && uri.fragment.nil? && [ "", "/" ].include?(uri.path)
      invalid("ENDPOINT") unless secure_endpoint || dev_endpoint?
      invalid("ENDPOINT") if (temporary_video_bucket? || ENCRYPTED_TARGETS.include?(id)) && !dev_endpoint?
      invalid("FORCE_PATH_STYLE") if dev_endpoint? && !force_path_style
      invalid("REGION") unless /\A[a-z0-9-]{1,63}\z/.match?(region)
      invalid("BUCKET") unless /\A[a-z0-9][a-z0-9-]{1,61}[a-z0-9]\z/.match?(bucket)
    rescue URI::InvalidURIError
      invalid("ENDPOINT")
    end

    def invalid(field)
      raise Errors::ConfigurationError, "Configuração inválida para storage #{id} (#{field})", cause: nil
    end
  end
end
