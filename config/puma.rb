require_relative "storage_limits"

thread_count = Integer(ENV.fetch("RAILS_MAX_THREADS", "3"))
threads thread_count, thread_count
bind "tcp://0.0.0.0:#{Integer(ENV.fetch("PORT", "3000"))}"
workers Integer(ENV.fetch("WEB_CONCURRENCY", "0"))
worker_shutdown_timeout 25
force_shutdown_after 25

if %w[development test].include?(ENV.fetch("RAILS_ENV") { ENV.fetch("RACK_ENV", "development") })
  http_content_length_limit StorageLimits::MAX_OBJECT_BYTES + StorageLimits::VIDEO_MULTIPART_OVERHEAD
end
