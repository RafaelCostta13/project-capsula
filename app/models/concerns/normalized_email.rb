module NormalizedEmail
  extend ActiveSupport::Concern

  ATOM = /[a-z0-9!#$%&'*+\/=?^_`{|}~-]+/
  LABEL = /[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?/
  FORMAT = /\A#{ATOM}(?:\.#{ATOM})*@#{LABEL}(?:\.#{LABEL})+\z/

  included do
    normalizes :email, with: ->(email) { email.strip.downcase(:ascii) }

    validates :email, presence: true, length: { maximum: 254 }, format: { with: FORMAT }, uniqueness: true
    validate :email_local_part_length
  end

  private

  def email_local_part_length
    local_part = email&.split("@", 2)&.first
    errors.add(:email, :invalid) if local_part && local_part.bytesize > 64
  end
end
