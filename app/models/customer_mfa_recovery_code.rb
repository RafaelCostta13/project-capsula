class CustomerMfaRecoveryCode < ApplicationRecord
  belongs_to :user
  belongs_to :credential, class_name: "CustomerMfaCredential"

  scope :current, -> { where(consumed_at: nil, revoked_at: nil) }
end
