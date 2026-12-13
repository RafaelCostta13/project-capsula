class RegistrationSession < ApplicationRecord
  include ExpiringCustomerSession

  belongs_to :user, inverse_of: :registration_sessions
end
