class AdminUser < ApplicationRecord
  include PasswordCredential

  include NormalizedEmail

  attr_readonly :id

  has_many :admin_sessions, inverse_of: :admin_user, dependent: :restrict_with_error
  has_many :created_capsules, class_name: "Capsule", foreign_key: :created_by_admin_id,
    inverse_of: :created_by_admin, dependent: :restrict_with_error

  validates :name, presence: true, length: { maximum: 150 }
end
