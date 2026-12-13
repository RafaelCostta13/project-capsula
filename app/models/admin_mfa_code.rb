class AdminMfaCode < ApplicationRecord
  belongs_to :admin_user
  belongs_to :credential, class_name: "AdminMfaCredential"
  scope :current, -> { where(consumed_at: nil, revoked_at: nil) }
end
