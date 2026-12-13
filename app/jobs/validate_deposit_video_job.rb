class ValidateDepositVideoJob < ApplicationJob
  class TransientStorageFailure < StandardError; end

  queue_as :video_validation
  self.enqueue_after_transaction_commit = false

  retry_on TransientStorageFailure, wait: DepositVideos::ValidationConfiguration::RETRY_DELAY.seconds,
    attempts: DepositVideos::ValidationConfiguration::ATTEMPTS, jitter: 0

  def perform(video_id)
    return unless Rails.env.local?

    DepositVideos::Validation.new(video_id, job_id).call do
      executions < DepositVideos::ValidationConfiguration::ATTEMPTS
    end
  end
end
