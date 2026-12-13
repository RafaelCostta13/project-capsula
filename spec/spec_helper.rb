RSpec.configure do |config|
  config.disable_monkey_patching!
  config.filter_run_excluding storage_s3: true unless ENV["STORAGE_S3_INTEGRATION"] == "1"
  config.filter_run_excluding temporary_video_s3: true unless ENV["STORAGE_TEMPORARY_VIDEO_INTEGRATION"] == "1"
  config.order = :random
end
