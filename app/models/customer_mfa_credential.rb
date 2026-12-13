class CustomerMfaCredential < ApplicationRecord
  belongs_to :user

  scope :active, -> { where(retired_at: nil) }
end
