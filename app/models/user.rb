class User < ApplicationRecord
  include PasswordCredential

  attr_readonly :id

  has_many :user_emails, inverse_of: :user, dependent: :restrict_with_error
  has_many :user_sessions, inverse_of: :user, dependent: :restrict_with_error
  has_many :registration_sessions, inverse_of: :user, dependent: :restrict_with_error
  has_one :user_phone, inverse_of: :user, dependent: :restrict_with_error
  has_many :deposits, dependent: :restrict_with_error

  RESTRICTED_REGISTRATION_STATES = %w[pending_verification contacts_verified].freeze

  def restricted_registration?
    registration_status.in?(RESTRICTED_REGISTRATION_STATES)
  end

  def pending_registration?
    registration_status == "pending_verification"
  end

  validates :name, presence: true, length: { maximum: 150 }
end
