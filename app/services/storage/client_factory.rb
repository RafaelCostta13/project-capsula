require "aws-sdk-s3"

module Storage
  class ClientFactory
    def self.build(configuration, stub_responses: false)
      options = {
        endpoint: configuration.endpoint,
        region: configuration.region,
        credentials: Aws::Credentials.new(configuration.access_key_id, configuration.secret_access_key),
        force_path_style: configuration.force_path_style,
        http_open_timeout: configuration.connect_timeout,
        http_read_timeout: configuration.read_timeout,
        retry_mode: "standard",
        max_attempts: 1,
        http_wire_trace: false,
        ssl_verify_peer: true,
        logger: nil,
        stub_responses: stub_responses
      }
      if configuration.dev_endpoint?
        options[:request_checksum_calculation] = "when_required"
        options[:response_checksum_validation] = "when_required"
      end

      Aws::S3::Client.new(**options)
    rescue ArgumentError
      raise Errors::ConfigurationError, "Não foi possível configurar o cliente S3", cause: nil
    end
  end
end
