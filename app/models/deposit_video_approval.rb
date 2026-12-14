class DepositVideoApproval < ApplicationRecord
  self.partial_inserts = true

  belongs_to :deposit_video, inverse_of: :approval
  belongs_to :deposit_video_processing, optional: true

  def readonly? = persisted?
end
