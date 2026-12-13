class PasswordRecoveryNotification < ApplicationRecord
  belongs_to :recovery_request, class_name: "PasswordRecoveryRequest"
  belongs_to :user
  belongs_to :user_email
end
