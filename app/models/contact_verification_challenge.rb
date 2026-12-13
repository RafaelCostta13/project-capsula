class ContactVerificationChallenge < ApplicationRecord
  belongs_to :user
  belongs_to :user_email, optional: true
  belongs_to :user_phone, optional: true

  belongs_to :recovery_request, class_name: "PasswordRecoveryRequest", optional: true, inverse_of: :challenges

  scope :open, -> { where(consumed_at: nil, revoked_at: nil) }

  def self.for_contact(contact)
    contact.is_a?(UserEmail) ? where(user_email_id: contact.id) : where(user_phone_id: contact.id)
  end

  def self.revoke_for(contact, now: Time.current)
    for_contact(contact).open.update_all(revoked_at: now, delivery_payload: nil)
  end

  def usable_at?(now)
    consumed_at.nil? && revoked_at.nil? && expires_at > now && attempts_count < max_attempts
  end

  def current_contact
    contact = channel == "email" ? UserEmail.lock.find_by(id: user_email_id) : UserPhone.lock.find_by(id: user_phone_id)
    return unless contact && contact_version == version_of(contact)

    contact if (purpose == "registration") == contact.verified_at.nil?
  end

  def recipient(contact)
    channel == "email" ? contact.email : contact.phone_number
  end

  def contact_id
    user_email_id || user_phone_id
  end

  def version_of(contact)
    channel == "email" ? 0 : contact.verification_version
  end
end
