class DepositVideoProcessing < ApplicationRecord
  self.partial_inserts = true

  attr_readonly :id, :deposit_video_id, :video_profile, :created_at
  belongs_to :deposit_video, inverse_of: :processing

  scope :active, -> { where(status: %w[queued processing]) }

  def pending_job?
    SolidQueue::Job.where(active_job_id: processing_job_id, class_name: "ProcessDepositVideoJob", finished_at: nil)
      .where.not(id: SolidQueue::FailedExecution.select(:job_id)).exists?
  end

  def self.output_key(deposit_id, id)
    "temporary/processed-videos/#{deposit_id}/#{id}/#{SecureRandom.uuid}"
  end
end
