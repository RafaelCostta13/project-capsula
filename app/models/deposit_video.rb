class DepositVideo < ApplicationRecord
  TEMPORARY_LIFETIME = 24.hours
  CONTENT_TYPES = %w[video/mp4 video/quicktime video/webm].freeze

  self.partial_inserts = true

  attr_readonly :id, :deposit_id, :storage_key, :byte_size, :content_type, :uploaded_at, :expires_at

  belongs_to :deposit, inverse_of: :video
  has_one :processing, class_name: "DepositVideoProcessing", inverse_of: :deposit_video
  has_one :approval, class_name: "DepositVideoApproval", inverse_of: :deposit_video

  scope :original_available, -> { where(original_storage_status: "available") }

  scope :unexpired, -> { where("expires_at > ?", Time.current) }

  def self.storage_key_for(deposit_id, video_id)
    "temporary/videos/#{deposit_id}/#{video_id}"
  end
end
