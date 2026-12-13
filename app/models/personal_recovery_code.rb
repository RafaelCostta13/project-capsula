class PersonalRecoveryCode < ApplicationRecord
  belongs_to :user

  scope :current, -> { where(consumed_at: nil, revoked_at: nil) }
end
