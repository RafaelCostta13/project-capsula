class AdminMfaCredential < ApplicationRecord
  belongs_to :admin_user
  scope :active, -> { where(retired_at: nil) }
end
