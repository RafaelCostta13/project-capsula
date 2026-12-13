class UserEmail < ApplicationRecord
  include NormalizedEmail

  attr_readonly :id

  belongs_to :user, inverse_of: :user_emails
end
