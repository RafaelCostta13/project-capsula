class EncryptedObject < ApplicationRecord
  has_many :replicas, class_name: "EncryptedObjectReplica", inverse_of: :encrypted_object

  def terminal? = %w[redundant_verified superseded].include?(state)

  def storage_key_prefix
    "encrypted/v1/#{capsule_id}/#{deposit_id}/#{object_uuid}/#{attempt_uuid}"
  end

  def matches?(size, sha256)
    size == envelope_size && sha256 == envelope_sha256
  end
end
