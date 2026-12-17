class AddEncryptedStorageIntegrity < ActiveRecord::Migration[8.1]
  def change
    change_table :encrypted_object_replicas, bulk: true do |t|
      t.string :health_state, null: false, default: "verification_pending"
      t.string :conclusive_state
      t.datetime :last_existence_check_at
      t.datetime :last_integrity_check_at
      t.datetime :last_successful_integrity_check_at
      t.datetime :next_existence_check_at
      t.datetime :next_integrity_check_at
      t.datetime :repair_due_at
      t.datetime :dispatch_until
      t.uuid :work_token
      t.string :work_kind
      t.datetime :work_until
      t.bigint :observed_size
      t.binary :observed_sha256
      t.integer :check_failures, null: false, default: 0
      t.integer :repair_attempts, null: false, default: 0
      t.string :integrity_error_code
    end
    %i[next_existence_check_at next_integrity_check_at repair_due_at].each do |column|
      add_index :encrypted_object_replicas, [ column, :id ], where: "#{column} IS NOT NULL"
    end
    add_check_constraint :encrypted_object_replicas, <<~SQL.squish, name: "encrypted_replica_health"
      health_state IN ('verification_pending', 'healthy', 'missing', 'corrupted', 'unavailable')
      AND conclusive_state IN ('healthy', 'missing', 'corrupted')
    SQL
    add_check_constraint :encrypted_object_replicas, <<~SQL.squish, name: "encrypted_replica_work"
      ((work_token IS NULL AND work_kind IS NULL AND work_until IS NULL) OR
       (work_token IS NOT NULL AND work_until IS NOT NULL AND work_kind IS NOT NULL
        AND work_kind IN ('existence', 'integrity', 'repair')))
      AND check_failures >= 0 AND repair_attempts BETWEEN 0 AND 3
      AND observed_size >= 0 AND octet_length(observed_sha256) = 32
    SQL

    change_table :encrypted_object_transfers, bulk: true do |t|
      t.uuid :replaces_transfer_id
      t.string :replaced_health_state
      t.bigint :replaced_observed_size
      t.binary :replaced_observed_sha256
    end
    add_foreign_key :encrypted_object_transfers, :encrypted_object_transfers,
      column: %i[encrypted_object_replica_id replaces_transfer_id], primary_key: %i[encrypted_object_replica_id id],
      on_delete: :restrict, name: "encrypted_repair_previous_transfer"
    add_index :encrypted_object_transfers, %i[encrypted_object_replica_id replaces_transfer_id created_at],
      where: "replaces_transfer_id IS NOT NULL", name: "encrypted_repair_candidates"

    create_table :encrypted_storage_incidents, id: :uuid do |t|
      t.references :encrypted_object, type: :uuid, foreign_key: { on_delete: :restrict }, index: false
      t.string :storage_role
      t.string :category, null: false
      t.string :severity, null: false
      t.string :state, null: false, default: "open"
      t.datetime :first_seen_at, null: false
      t.datetime :last_seen_at, null: false
      t.integer :occurrences, null: false, default: 1
      t.string :error_code, null: false
      t.datetime :resolved_at
      t.index "category, coalesce(encrypted_object_id::text, ''), coalesce(storage_role, '')",
        unique: true, where: "state = 'open'", name: "one_active_encrypted_storage_incident"
      t.index %i[last_seen_at id], order: { last_seen_at: :desc, id: :desc }
      t.index %i[state last_seen_at id], order: { last_seen_at: :desc, id: :desc }
      t.check_constraint "state IN ('open', 'resolved') AND (state = 'resolved') = (resolved_at IS NOT NULL) AND occurrences > 0",
        name: "encrypted_incident_state"
      t.check_constraint "severity IN ('warning', 'high', 'critical') AND storage_role IN ('primary', 'secondary')",
        name: "encrypted_incident_scope"
    end
    create_table :encrypted_storage_controls, id: :string do |t|
      t.datetime :retry_at
      t.datetime :last_success_at
      t.datetime :last_failure_at
      t.datetime :last_scheduler_at
      t.datetime :collected_at
      t.jsonb :indicators
      t.check_constraint "id IN ('primary', 'secondary', 'scheduler')", name: "encrypted_storage_control_id"
    end

    reversible do |direction|
      direction.up do
        execute Rails.root.join("db/encrypted-integrity-constraints.sql").read
        execute <<~SQL
          INSERT INTO encrypted_storage_controls(id) VALUES ('primary'), ('secondary'), ('scheduler');
          UPDATE encrypted_object_replicas r
            SET next_existence_check_at = CURRENT_TIMESTAMP + make_interval(secs => mod(abs(hashtext(r.id::text)::bigint), 3600)::int),
                next_integrity_check_at = CURRENT_TIMESTAMP + make_interval(secs => mod(abs(hashtext(r.id::text)::bigint), 3600)::int)
            FROM encrypted_objects o WHERE o.id = r.encrypted_object_id AND o.state = 'redundant_verified';
        SQL
      end
      direction.down do
        if connection.select_value(<<~SQL)
          SELECT EXISTS (SELECT 1 FROM encrypted_object_transfers WHERE replaces_transfer_id IS NOT NULL)
            OR EXISTS (SELECT 1 FROM encrypted_storage_incidents)
        SQL
          raise ActiveRecord::IrreversibleMigration, "O catálogo possui evidências ou localizações corretivas do RF024"
        end

        execute Rails.root.join("db/encrypted-integrity-rollback.sql").read
      end
    end
  end
end
