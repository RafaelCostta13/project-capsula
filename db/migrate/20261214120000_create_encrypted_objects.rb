class CreateEncryptedObjects < ActiveRecord::Migration[8.1]
  def change
    add_index :deposits, %i[id capsule_id], unique: true

    create_table :encrypted_objects, id: :uuid do |t|
      t.uuid :capsule_id, null: false
      t.uuid :deposit_id, null: false
      t.uuid :owner_id, null: false
      t.uuid :object_uuid, null: false
      t.uuid :attempt_uuid, null: false
      t.string :purpose, null: false
      t.integer :envelope_version, null: false
      t.integer :crypto_version, null: false
      t.integer :key_generation, null: false
      t.bigint :plaintext_size, null: false
      t.bigint :envelope_size, null: false
      t.binary :envelope_sha256, null: false
      # RF018 removes approvals and replaces video rows. Keep the historical binding.
      t.uuid :approval_id
      t.jsonb :approved_content
      t.string :state, null: false, default: "pending_storage"
      t.datetime :redundancy_verified_at
      t.datetime :invalidated_at
      t.uuid :execution_token
      t.datetime :recover_at
      t.timestamps

      t.index :attempt_uuid, unique: true
      t.index :recover_at, where: "recover_at IS NOT NULL"
      t.index %i[deposit_id purpose], unique: true, where: "state = 'redundant_verified' AND purpose = 'video'",
        name: "one_preserved_video_per_deposit"
      t.index %i[deposit_id object_uuid], unique: true, where: "state = 'redundant_verified' AND purpose = 'message'",
        name: "one_preserved_message_per_revision"
      t.check_constraint "envelope_version = 1 AND crypto_version = 1 AND key_generation = 1", name: "encrypted_object_versions"
      t.check_constraint "plaintext_size BETWEEN 1 AND 1073741824 AND envelope_size = plaintext_size + 83", name: "encrypted_object_sizes"
      t.check_constraint "octet_length(envelope_sha256) = 32", name: "encrypted_object_digest"
      t.check_constraint "(purpose = 'video' AND approval_id IS NOT NULL AND approved_content IS NOT NULL) OR " \
        "(purpose = 'message' AND approval_id IS NULL AND approved_content IS NULL)", name: "encrypted_object_purpose"
      t.check_constraint "state IN ('pending_storage', 'replicating', 'redundant_verified', 'storage_failed', 'superseded')",
        name: "encrypted_object_state"
      t.check_constraint "(state <> 'redundant_verified' OR redundancy_verified_at IS NOT NULL) AND " \
        "((state = 'superseded') = (invalidated_at IS NOT NULL)) AND (execution_token IS NULL OR recover_at IS NOT NULL)",
        name: "encrypted_object_state_metadata"
    end
    add_foreign_key :encrypted_objects, :capsules, on_delete: :restrict
    add_foreign_key :encrypted_objects, :deposits, column: %i[deposit_id capsule_id], primary_key: %i[id capsule_id], on_delete: :restrict

    create_table :encrypted_object_replicas, id: :uuid do |t|
      t.uuid :encrypted_object_id, null: false
      t.string :storage_role, null: false
      t.string :storage_key_prefix, null: false
      t.uuid :selected_transfer_id
      t.string :state, null: false, default: "pending"
      t.integer :transfer_attempts, null: false, default: 0
      t.bigint :verified_size
      t.binary :verified_sha256
      t.datetime :verified_at
      t.datetime :last_attempt_at
      t.string :last_error_code
      t.timestamps

      t.index %i[encrypted_object_id storage_role], unique: true
      t.index %i[storage_role storage_key_prefix], unique: true
      t.check_constraint "storage_role IN ('primary', 'secondary')", name: "encrypted_replica_role"
      t.check_constraint "state IN ('pending', 'transferring', 'verified', 'failed', 'inconsistent')", name: "encrypted_replica_state"
      t.check_constraint "transfer_attempts >= 0 AND verified_size >= 0 AND octet_length(verified_sha256) = 32", name: "encrypted_replica_measurements"
      t.check_constraint "(state = 'verified') = (selected_transfer_id IS NOT NULL AND verified_at IS NOT NULL " \
        "AND verified_size IS NOT NULL AND verified_sha256 IS NOT NULL)", name: "encrypted_replica_verification"
    end
    add_foreign_key :encrypted_object_replicas, :encrypted_objects, on_delete: :restrict

    create_table :encrypted_object_transfers, id: :uuid do |t|
      t.uuid :encrypted_object_replica_id, null: false
      t.datetime :created_at, null: false
      t.index %i[encrypted_object_replica_id id], unique: true, name: "encrypted_transfers_by_replica"
    end
    add_foreign_key :encrypted_object_transfers, :encrypted_object_replicas, on_delete: :restrict
    add_foreign_key :encrypted_object_replicas, :encrypted_object_transfers,
      column: %i[id selected_transfer_id], primary_key: %i[encrypted_object_replica_id id],
      on_delete: :restrict, name: "encrypted_replica_selected_transfer"

    reversible do |direction|
      direction.up { execute Rails.root.join("db/encrypted-object-constraints.sql").read }
      direction.down do
        execute "DROP FUNCTION public.lock_encrypted_revision(uuid)"
        execute "DROP FUNCTION public.protect_encrypted_identity() CASCADE"
      end
    end
  end
end
