class EncryptedObjectReplica < ApplicationRecord
  belongs_to :encrypted_object, inverse_of: :replicas
  has_many :transfers, class_name: "EncryptedObjectTransfer", inverse_of: :encrypted_object_replica

  def verified? = state == "verified"

  def key_for(transfer_id)
    transfer = transfers.find(transfer_id)
    directory = transfer.replaces_transfer_id ? "#{storage_key_prefix}/repair" : storage_key_prefix
    "#{directory}/#{transfer.id}.bin"
  end
end
