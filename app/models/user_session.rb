class UserSession < ApplicationRecord
  include ExpiringCustomerSession

  belongs_to :user, inverse_of: :user_sessions
end
