class QueueProbeJob < ApplicationJob
  queue_as :rf001_probe

  def perform(duration = 0)
    sleep duration
    Rails.logger.info("RF001 probe processed #{job_id}")
  end
end
