require_relative "boot"
require_relative "storage_limits"
require_relative "../lib/api_profile"
require_relative "../lib/authentication_http"
require_relative "../lib/administrative_http"
require_relative "../lib/catalog_http"
require_relative "../lib/deposit_video_multipart"

require "rails"
require "active_record/railtie"
require "active_job/railtie"
require "action_controller/railtie"

Bundler.require(*Rails.groups)

module CapsuleApi
  class Application < Rails::Application
    config.load_defaults 8.1
    config.api_only = true
    config.middleware.insert_before Rails::Rack::Logger, AuthenticationHttp
    config.middleware.insert_before AuthenticationHttp, AdministrativeHttp
    config.middleware.insert_after AdministrativeHttp, CatalogHttp
    config.time_zone = "UTC"
    config.active_record.default_timezone = :utc
    config.active_job.queue_adapter = :solid_queue
    config.active_job.log_arguments = false
    config.generators.orm :active_record, primary_key_type: :uuid
    config.generators.test_framework :rspec

    logger = ActiveSupport::Logger.new($stdout)
    logger.formatter = config.log_formatter
    config.logger = ActiveSupport::TaggedLogging.new(logger)
    config.log_tags = [ :request_id ]
    config.log_level = ENV.fetch("RAILS_LOG_LEVEL", "info")
    config.solid_queue.shutdown_timeout = Integer(ENV.fetch("SOLID_QUEUE_SHUTDOWN_TIMEOUT", "20"))
    config.solid_queue.process_heartbeat_interval = 5
  end
end
