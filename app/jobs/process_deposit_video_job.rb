class ProcessDepositVideoJob < ApplicationJob
  queue_as :video_processing
  self.enqueue_after_transaction_commit = false

  def perform(processing_id)
    return unless Rails.env.local?

    DepositVideos::Processing.new(processing_id, self).call
  end
end
