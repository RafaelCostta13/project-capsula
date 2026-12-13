class UserPhone < ApplicationRecord
  FORMAT = /\A\+[1-9][0-9]{1,14}\z/

  attr_readonly :id

  belongs_to :user, inverse_of: :user_phone

  validates :phone_number, presence: true, format: { with: FORMAT }
  validates :user_id, uniqueness: true
end
