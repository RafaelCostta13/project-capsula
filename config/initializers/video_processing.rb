Rails.application.config.after_initialize do
  DepositVideos::ProcessingConfiguration.new if Rails.env.local?
end
