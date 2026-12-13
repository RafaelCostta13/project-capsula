class PasswordRecoveryRequest < ApplicationRecord
  belongs_to :user, optional: true
  belongs_to :anchor_email, class_name: "UserEmail", optional: true
  has_many :challenges, class_name: "ContactVerificationChallenge", foreign_key: :recovery_request_id, inverse_of: :recovery_request

  scope :active_at, ->(now) { where(completed_at: nil, revoked_at: nil).where(expires_at: (now...)) }

  def active_at?(now)
    completed_at.nil? && revoked_at.nil? && expires_at > now
  end
end
