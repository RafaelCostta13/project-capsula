class AddAdministrativeCapsuleManagement < ActiveRecord::Migration[8.1]
  def up
    add_column :capsules, :price_cents, :bigint
    add_column :capsules, :currency, :string, limit: 3
    add_column :capsules, :state, :string, default: "draft", null: false
    add_column :capsules, :lock_version, :bigint, default: 0, null: false
    add_check_constraint :capsules, "price_cents IS NULL OR (price_cents > 0 AND currency IS NOT NULL)",
      name: "capsules_price_cents_valid"
    add_check_constraint :capsules, "currency = 'BRL'", name: "capsules_currency_brl"
    add_check_constraint :capsules, "state = 'draft'", name: "capsules_draft"
    add_check_constraint :capsules, "lock_version >= 0", name: "capsules_lock_version_nonnegative"
    add_index :capsules, %i[created_at id]
    add_index :capsules, %i[opening_date id]
    add_column :admin_audit_events, :field_changes, :jsonb
    replace_role_constraint(include_capsules: true)
    replace_context_constraint(include_capsules: true)
  end

  def down
    if select_value(<<~SQL)
      SELECT 1 WHERE EXISTS (SELECT 1 FROM admin_users WHERE role = 'capsule_operator')
      OR EXISTS (SELECT 1 FROM admin_auth_contexts WHERE purpose = 'capsule_terms_update')
      OR EXISTS (SELECT 1 FROM admin_audit_events WHERE field_changes IS NOT NULL)
      OR EXISTS (SELECT 1 FROM capsules WHERE price_cents IS NOT NULL OR currency IS NOT NULL OR lock_version <> 0)
    SQL
      raise ActiveRecord::IrreversibleMigration, "O RF011 já possui dados operacionais"
    end

    execute <<~SQL
      DO $$
      BEGIN
        IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'capsule_admin') THEN
          REVOKE ALL ON capsules FROM capsule_admin;
          REVOKE INSERT (created_by_admin_id, name, description, opening_date, price_cents, currency, lock_version, created_at, updated_at),
            UPDATE (name, description, opening_date, price_cents, currency, lock_version, updated_at)
          ON capsules FROM capsule_admin;
        END IF;
      END $$;
    SQL
    replace_context_constraint(include_capsules: false)
    replace_role_constraint(include_capsules: false)
    remove_column :admin_audit_events, :field_changes
    remove_index :capsules, %i[opening_date id]
    remove_index :capsules, %i[created_at id]
    remove_columns :capsules, :price_cents, :currency, :state, :lock_version
  end

  private

  def replace_role_constraint(include_capsules:)
    roles = %w[identity_reader security_operator]
    roles << "capsule_operator" if include_capsules
    remove_check_constraint :admin_users, name: "admin_user_role"
    add_check_constraint :admin_users, "role IN (#{roles.map { |role| quote(role) }.join(', ')})", name: "admin_user_role"
  end

  def replace_context_constraint(include_capsules:)
    purposes = %w[password_change authenticator renew_codes]
    purposes << "capsule_terms_update" if include_capsules
    remove_check_constraint :admin_auth_contexts, name: "admin_context_kind"
    add_check_constraint :admin_auth_contexts, <<~SQL.squish, name: "admin_context_kind"
      uuid_extract_version(id) IS NOT DISTINCT FROM 4 AND #{digest("primary_digest")} AND #{digest("token_digest")} AND (
        (stage IN ('onboarding','signin','repair') AND admin_session_id IS NULL AND purpose IS NULL AND
          #{digest("csrf_token_digest")} AND csrf_token_digest <> token_digest AND
          (stage = 'onboarding') = (credential_id IS NULL)) OR
        (stage IN ('proof','replace') AND admin_session_id IS NOT NULL AND credential_id IS NOT NULL AND
          csrf_token_digest IS NULL AND purpose IS NOT NULL AND purpose IN (#{purposes.map { |purpose| quote(purpose) }.join(', ')}) AND
          (stage <> 'replace' OR purpose = 'authenticator'))
      )
    SQL
  end

  def digest(column)
    "#{column} IS NOT NULL AND #{column} COLLATE \"C\" ~ '^[0-9a-f]{64}$'"
  end
end
