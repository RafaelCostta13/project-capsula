class IsolateAdministration < ActiveRecord::Migration[8.1]
  def up
    add_column :admin_users, :status, :string, limit: 16, default: "pending", null: false
    add_column :admin_users, :role, :string, limit: 24, default: "identity_reader", null: false
    add_column :admin_users, :provisioning_digest, :string, limit: 64
    add_column :admin_users, :provisioning_expires_at, :datetime
    add_column :admin_users, :disabled_at, :datetime
    add_check_constraint :admin_users, "role IN ('identity_reader','security_operator')", name: "admin_user_role"
    add_check_constraint :admin_users, <<~SQL.squish, name: "admin_user_state"
      status IN ('pending','enabled','disabled') AND
      (status = 'disabled') = (disabled_at IS NOT NULL) AND
      (provisioning_digest IS NULL) = (provisioning_expires_at IS NULL) AND
      (provisioning_digest IS NULL OR (status = 'pending' AND password_digest IS NOT NULL AND #{digest("provisioning_digest")})) AND
      (status <> 'enabled' OR password_digest IS NOT NULL)
    SQL

    create_credentials
    create_contexts
    create_codes
    create_limits_and_audit
    add_column :admin_sessions, :credential_id, :uuid
    add_index :admin_sessions, %i[admin_user_id credential_id]
    add_foreign_key :admin_sessions, :admin_mfa_credentials, column: %i[admin_user_id credential_id],
      primary_key: %i[admin_user_id id], on_delete: :restrict, name: "fk_admin_session_credential"
    execute "UPDATE admin_sessions SET revoked_at = GREATEST(CURRENT_TIMESTAMP, authenticated_at) WHERE revoked_at IS NULL"
    add_check_constraint :admin_sessions, "revoked_at IS NOT NULL OR credential_id IS NOT NULL", name: "admin_session_live_credential"
  end

  def down
    if select_value("SELECT 1 FROM admin_audit_events LIMIT 1")
      raise ActiveRecord::IrreversibleMigration, "Preserve a auditoria administrativa antes de reverter o RF010"
    end

    remove_check_constraint :admin_sessions, name: "admin_session_live_credential"
    remove_foreign_key :admin_sessions, name: "fk_admin_session_credential"
    remove_column :admin_sessions, :credential_id
    drop_table :admin_audit_events
    drop_table :admin_rate_limits
    drop_table :admin_mfa_codes
    drop_table :admin_auth_contexts
    drop_table :admin_mfa_credentials
    remove_check_constraint :admin_users, name: "admin_user_state"
    remove_check_constraint :admin_users, name: "admin_user_role"
    remove_columns :admin_users, :status, :role, :provisioning_digest, :provisioning_expires_at, :disabled_at
  end

  private

  def create_credentials
    create_table :admin_mfa_credentials, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :admin_user, type: :uuid, null: false, foreign_key: { on_delete: :restrict }
      t.text :secret_ciphertext
      t.bigint :last_totp_step, null: false
      t.datetime :created_at, null: false
      t.datetime :retired_at
      t.index %i[admin_user_id id], unique: true
      t.index :admin_user_id, unique: true, where: "retired_at IS NULL", name: "index_admin_mfa_current"
      t.check_constraint "uuid_extract_version(id) IS NOT DISTINCT FROM 4 AND last_totp_step >= 0 AND last_totp_step % 30 = 0 AND " \
        "(retired_at IS NULL) = (secret_ciphertext IS NOT NULL) AND (retired_at IS NULL OR retired_at >= created_at)",
        name: "admin_mfa_credential_state"
    end
  end

  def create_contexts
    create_table :admin_auth_contexts, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :admin_user, type: :uuid, null: false, foreign_key: { on_delete: :restrict }
      t.uuid :credential_id
      t.references :admin_session, type: :uuid, foreign_key: { on_delete: :restrict }
      t.string :stage, limit: 16, null: false
      t.string :purpose, limit: 24
      t.string :primary_digest, limit: 64, null: false
      t.string :token_digest, limit: 64, null: false
      t.string :csrf_token_digest, limit: 64
      t.text :secret_ciphertext
      t.string :proposed_password_digest, limit: 60
      t.integer :attempts_count, null: false, default: 0
      t.datetime :created_at, null: false
      t.datetime :expires_at, null: false
      t.datetime :consumed_at
      t.datetime :revoked_at
      t.index :token_digest, unique: true
      t.index :expires_at
      t.index %i[admin_user_id credential_id]
      t.check_constraint <<~SQL.squish, name: "admin_context_kind"
        uuid_extract_version(id) IS NOT DISTINCT FROM 4 AND #{digest("primary_digest")} AND #{digest("token_digest")} AND (
          (stage IN ('onboarding','signin','repair') AND admin_session_id IS NULL AND purpose IS NULL AND
            #{digest("csrf_token_digest")} AND csrf_token_digest <> token_digest AND
            (stage = 'onboarding') = (credential_id IS NULL)) OR
          (stage IN ('proof','replace') AND admin_session_id IS NOT NULL AND credential_id IS NOT NULL AND
            csrf_token_digest IS NULL AND purpose IS NOT NULL AND purpose IN ('password_change','authenticator','renew_codes') AND
            (stage <> 'replace' OR purpose = 'authenticator'))
        )
      SQL
      t.check_constraint <<~SQL.squish, name: "admin_context_lifecycle"
        expires_at > created_at AND attempts_count BETWEEN 0 AND 5 AND
        (consumed_at IS NULL OR (consumed_at >= created_at AND consumed_at < expires_at AND revoked_at IS NULL)) AND
        (revoked_at IS NULL OR revoked_at >= created_at) AND
        (secret_ciphertext IS NULL OR (stage IN ('onboarding','repair','replace') AND consumed_at IS NULL AND revoked_at IS NULL)) AND
        (proposed_password_digest IS NULL OR (stage = 'onboarding' AND secret_ciphertext IS NOT NULL)) AND
        (stage <> 'onboarding' OR (proposed_password_digest IS NULL) = (secret_ciphertext IS NULL))
      SQL
    end
    add_foreign_key :admin_auth_contexts, :admin_mfa_credentials, column: %i[admin_user_id credential_id],
      primary_key: %i[admin_user_id id], on_delete: :restrict, name: "fk_admin_context_credential"
  end

  def create_codes
    create_table :admin_mfa_codes, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.uuid :admin_user_id, null: false
      t.uuid :credential_id, null: false
      t.string :code_digest, limit: 64, null: false
      t.datetime :created_at, null: false
      t.datetime :consumed_at
      t.datetime :revoked_at
      t.index %i[admin_user_id credential_id code_digest], unique: true, name: "index_admin_mfa_code"
      t.check_constraint "uuid_extract_version(id) IS NOT DISTINCT FROM 4 AND #{digest("code_digest")}", name: "admin_mfa_code_format"
      t.check_constraint "(consumed_at IS NULL OR (consumed_at >= created_at AND revoked_at IS NULL)) AND (revoked_at IS NULL OR revoked_at >= created_at)",
        name: "admin_mfa_code_state"
    end
    add_foreign_key :admin_mfa_codes, :admin_mfa_credentials, column: %i[admin_user_id credential_id],
      primary_key: %i[admin_user_id id], on_delete: :restrict, name: "fk_admin_code_credential"
  end

  def create_limits_and_audit
    create_table :admin_rate_limits, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.string :scope, limit: 32, null: false
      t.string :subject_digest, limit: 64, null: false
      t.datetime :window_started_at, null: false
      t.datetime :window_ends_at, null: false
      t.integer :attempts_count, default: 0, null: false
      t.timestamps
      t.index %i[scope subject_digest window_started_at], unique: true, name: "index_admin_rate_window"
      t.index :window_ends_at
      t.check_constraint "#{digest("subject_digest")} AND attempts_count >= 0 AND window_started_at < window_ends_at",
        name: "admin_rate_state"
    end
    create_table :admin_audit_events, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :admin_user, type: :uuid, foreign_key: { on_delete: :restrict }
      t.string :actor_kind, limit: 16, null: false
      t.string :origin, limit: 16, null: false
      t.string :action, limit: 32, null: false
      t.string :outcome, limit: 16, null: false
      t.string :resource_kind, limit: 24
      t.uuid :resource_id
      t.uuid :correlation_id, null: false
      t.datetime :created_at, null: false
      t.index :created_at
      t.index :correlation_id
      t.check_constraint "uuid_extract_version(id) IS NOT DISTINCT FROM 4 AND actor_kind IN ('operator','administrator','anonymous') AND " \
        "origin IN ('provision','admin_http') AND outcome IN ('success','failure','denied') AND (resource_kind IS NULL) = (resource_id IS NULL)",
        name: "admin_audit_format"
    end
  end

  def digest(column)
    "#{column} IS NOT NULL AND #{column} COLLATE \"C\" ~ '^[0-9a-f]{64}$'"
  end
end
