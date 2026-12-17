module EncryptedStorageData
  def rf023_deposit
    admin = AdminUser.create!(name: "Sintético", email: "#{SecureRandom.uuid}@example.invalid", role: "capsule_operator")
    capsule = Capsule.create!(name: "Preservação", created_by_admin: admin)
    CapsuleKeyParameter.create!(capsule:, environment: "DEV", master_id: CapsuleCryptography::SyntheticExecution::MASTER_ID,
      salt: SecureRandom.random_bytes(32), crypto_version: 1, key_generation: 1)
    cover = CapsuleCover.create!(capsule:, width: 1, height: 1)
    capsule.update!(cover:, state: "published", description: "Dados sintéticos",
      opening_date: Capsule.today + 5, price_cents: 100, currency: "BRL")
    Deposit.create!(capsule_id: capsule.id, user: eligible_user(phone: nil))
  end

  def rf023_object(deposit, **attributes)
    object = EncryptedObject.create!(capsule_id: deposit.capsule_id, deposit_id: deposit.id, owner_id: deposit.user_id,
      object_uuid: SecureRandom.uuid, attempt_uuid: SecureRandom.uuid, purpose: "message",
      envelope_version: 1, crypto_version: 1, key_generation: 1, plaintext_size: 3,
      envelope_size: 86, envelope_sha256: Digest::SHA256.digest("a" * 86), recover_at: Time.current, **attributes)
    %w[primary secondary].each { |role| object.replicas.create!(storage_role: role, storage_key_prefix: object.storage_key_prefix) }
    object
  end

  def rf023_verify(replica, object)
    replica.update!(selected_transfer_id: replica.transfers.create!.id, state: "verified", verified_at: Time.current,
      verified_size: object.envelope_size, verified_sha256: object.envelope_sha256)
  end
end
