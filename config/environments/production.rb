Rails.application.configure do
  config.enable_reloading = false
  config.eager_load = true
  config.consider_all_requests_local = false
  config.assume_ssl = ENV.fetch("RAILS_ASSUME_SSL", "false") == "true"
  config.force_ssl = true
  config.ssl_options = { redirect: { exclude: ->(request) { request.path.in?([ "/api/v1/health/live", "/api/v1/health/ready" ]) } } }
  config.secret_key_base = ENV.fetch("SECRET_KEY_BASE")
end
