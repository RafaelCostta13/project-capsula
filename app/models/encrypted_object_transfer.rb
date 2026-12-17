class EncryptedObjectTransfer < ApplicationRecord
  belongs_to :encrypted_object_replica, inverse_of: :transfers
end
