module PasswordRecovery
  module Eligibility
    def self.allowed?(user)
      return false unless user&.password_digest.present? && user.adult_declared_at.present?
      return false unless user.registration_status.in?(%w[incomplete contacts_verified])
      return false unless UserPhone.where(user: user).where.not(verified_at: nil).exists?

      emails = user.user_emails
      verified = emails.where.not(verified_at: nil).limit(6).count
      verified.between?(2, 5) && (user.registration_status == "incomplete" || verified == emails.count)
    end
  end
end
