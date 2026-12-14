require_relative "storage_limits"
require_relative "../lib/api_profile"

thread_count = Integer(ENV.fetch("RAILS_MAX_THREADS", "3"))
threads thread_count, thread_count
bind "tcp://0.0.0.0:#{Integer(ENV.fetch("PORT", "3000"))}"
workers Integer(ENV.fetch("WEB_CONCURRENCY", "0"))
worker_shutdown_timeout 25
force_shutdown_after 25

if ApiProfile.custody?
  require_relative "../lib/authentication_http"
  # Keep malformed requests below Puma's tempfile threshold. Rack enforces 4096 bytes.
  http_content_length_limit 2 * AuthenticationHttp::MAX_BODY
  lowlevel_error_handler do |_error, _env, status|
    [ status, { "cache-control" => "no-store" }, [] ]
  end
elsif %w[development test].include?(ENV.fetch("RAILS_ENV") { ENV.fetch("RACK_ENV", "development") })
  http_content_length_limit StorageLimits::MAX_OBJECT_BYTES + StorageLimits::VIDEO_MULTIPART_OVERHEAD
end
