class CreateCapsuleKeyCustody < ActiveRecord::Migration[8.1]
  PURPOSES = %w[password_change authenticator renew_codes capsule_terms_update
    capsule_publish capsule_suspend capsule_resume capsule_unpublish].freeze

  def up
    add_column :admin_auth_contexts, :capsule_uuid, :uuid
    update_proofs(expanded: true)

    create_table :capsule_key_custody_states, id: :integer, default: 1 do |t|
      t.text :kek_id, null: false
      t.binary :kek_check, null: false
      t.binary :identity_check, null: false
      t.check_constraint "id = 1 AND octet_length(kek_check) = 32 AND octet_length(identity_check) = 32",
        name: "capsule_custody_state_singleton"
      t.check_constraint valid_kek_id, name: "capsule_custody_state_kek_id"
    end

    create_table :capsule_operational_keys, id: :uuid do |t|
      t.references :capsule_key_parameter, type: :uuid, null: false, index: { unique: true },
        foreign_key: { on_delete: :restrict, on_update: :restrict }
      t.binary :wrapped_key, null: false
      t.binary :key_identity, null: false
      t.text :kek_id, null: false
      t.text :wrap_algorithm, null: false
      t.integer :wrap_format_version, null: false
      t.datetime :created_at, null: false
      t.index :key_identity, unique: true
      t.check_constraint "octet_length(key_identity) = 32", name: "capsule_operational_identity_length"
      t.check_constraint valid_kek_id, name: "capsule_operational_kek_id"
      t.check_constraint "wrap_format_version = 1 AND wrap_algorithm = 'AES-256-KWP'", name: "capsule_operational_wrap_v1"
      t.check_constraint "octet_length(wrapped_key) BETWEEN 112 AND 360 AND octet_length(wrapped_key) % 8 = 0",
        name: "capsule_operational_wrapped_length"
    end

    execute <<~SQL
      CREATE TRIGGER protect_capsule_operational_keys BEFORE UPDATE OR DELETE OR TRUNCATE ON public.capsule_operational_keys
        FOR EACH STATEMENT EXECUTE FUNCTION public.reject_capsule_identity_change();
      CREATE TRIGGER protect_capsule_custody_state BEFORE UPDATE OR DELETE OR TRUNCATE ON public.capsule_key_custody_states
        FOR EACH STATEMENT EXECUTE FUNCTION public.reject_capsule_identity_change();
    SQL
  end

  def down
    execute "LOCK TABLE public.capsule_operational_keys, public.admin_auth_contexts IN ACCESS EXCLUSIVE MODE"
    if select_value("SELECT EXISTS (SELECT 1 FROM public.capsule_operational_keys)")
      raise ActiveRecord::IrreversibleMigration, "Preserve as chaves operacionais"
    end

    execute "DELETE FROM public.admin_auth_contexts WHERE purpose = 'capsule_key_provision'"
    drop_table :capsule_operational_keys
    drop_table :capsule_key_custody_states
    update_proofs(expanded: false)
    remove_column :admin_auth_contexts, :capsule_uuid
  end

  private

  def valid_kek_id
    %q(kek_id COLLATE "C" ~ '\A[A-Za-z0-9][A-Za-z0-9._-]{0,63}\Z')
  end

  def update_proofs(expanded:)
    purposes = expanded ? [ *PURPOSES, "capsule_key_provision" ] : PURPOSES
    resource = if expanded
      <<~SQL.squish
        AND CASE WHEN purpose = 'capsule_key_provision'
          THEN uuid_extract_version(capsule_uuid) IS NOT DISTINCT FROM 4
          ELSE capsule_uuid IS NULL END
      SQL
    end
    remove_check_constraint :admin_auth_contexts, name: "admin_context_kind"
    add_check_constraint :admin_auth_contexts, <<~SQL.squish, name: "admin_context_kind"
      uuid_extract_version(id) IS NOT DISTINCT FROM 4 AND #{digest("primary_digest")} AND #{digest("token_digest")} AND (
        (stage IN ('onboarding','signin','repair') AND admin_session_id IS NULL AND purpose IS NULL AND
          #{digest("csrf_token_digest")} AND csrf_token_digest <> token_digest AND
          (stage = 'onboarding') = (credential_id IS NULL)) OR
        (stage IN ('proof','replace') AND admin_session_id IS NOT NULL AND credential_id IS NOT NULL AND
          csrf_token_digest IS NULL AND purpose IS NOT NULL AND purpose IN (#{purposes.map { |purpose| quote(purpose) }.join(', ')}) AND
          (stage <> 'replace' OR purpose = 'authenticator'))
      ) #{resource}
    SQL
  end

  def digest(column)
    "#{column} IS NOT NULL AND #{column} COLLATE \"C\" ~ '^[0-9a-f]{64}$'"
  end
end
