class EncryptedStorageIncident < ApplicationRecord
  belongs_to :encrypted_object, optional: true

  scope :active, -> { where(state: "open") }
end
