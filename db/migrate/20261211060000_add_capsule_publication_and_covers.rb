class AddCapsulePublicationAndCovers < ActiveRecord::Migration[8.1]
  def up
    add_index :capsules, %i[id currency], unique: true
    create_table :capsule_publications, id: false do |t|
      t.uuid :capsule_id, primary_key: true
      t.datetime :published_at, null: false
      t.string :currency, limit: 3, null: false
      t.foreign_key :capsules, column: %i[capsule_id currency], primary_key: %i[id currency], on_delete: :restrict,
        name: "fk_capsule_publication_currency"
    end

    create_table :capsule_covers, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :capsule, type: :uuid, null: false, foreign_key: { on_delete: :restrict }
      t.string :status, null: false, default: "pending"
      t.string :storage, null: false, default: "cover"
      t.string :content_type, null: false
      t.bigint :byte_size, null: false
      t.integer :width, null: false
      t.integer :height, null: false
      t.string :sha256, limit: 64, null: false
      t.datetime :stored_at
      t.timestamps
      t.index %i[capsule_id id], unique: true
      t.index %i[status created_at]
      t.check_constraint "status IN ('pending', 'attached', 'retired') AND (status = 'pending' OR stored_at IS NOT NULL)", name: "capsule_cover_status"
      t.check_constraint "storage = 'cover' AND content_type = 'image/webp' AND byte_size BETWEEN 1 AND 67108864 AND " \
        "width BETWEEN 1 AND 4096 AND height BETWEEN 1 AND 4096 AND sha256 ~ '^[0-9a-f]{64}$'", name: "capsule_cover_metadata"
    end
    add_column :capsules, :cover_id, :uuid
    add_index :capsules, :cover_id
    add_foreign_key :capsules, :capsule_covers, column: %i[id cover_id], primary_key: %i[capsule_id id], on_delete: :restrict,
      name: "fk_capsule_current_cover"
    remove_check_constraint :capsules, name: "capsules_draft"
    add_check_constraint :capsules, "state IN ('draft', 'published', 'suspended') AND " \
      "(state = 'draft' OR (description IS NOT NULL AND description ~ '[^[:space:]]' AND opening_date IS NOT NULL AND " \
      "price_cents IS NOT NULL AND currency IS NOT NULL AND cover_id IS NOT NULL))", name: "capsules_publication_state"
    update_roles(expanded: true)
    update_proofs(expanded: true)
  end

  def down
    if select_value(<<~SQL)
      SELECT 1 WHERE EXISTS (SELECT 1 FROM capsule_publications)
        OR EXISTS (SELECT 1 FROM capsule_covers)
        OR EXISTS (SELECT 1 FROM capsules WHERE state <> 'draft')
        OR EXISTS (SELECT 1 FROM admin_users WHERE role = 'capsule_publisher')
        OR EXISTS (SELECT 1 FROM admin_auth_contexts WHERE purpose IN ('capsule_publish','capsule_suspend','capsule_resume','capsule_unpublish'))
    SQL
      raise ActiveRecord::IrreversibleMigration, "O RF012 já possui dados operacionais"
    end
    execute <<~SQL
      DO $$
      BEGIN
        IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'capsule_admin') THEN
          REVOKE UPDATE (state, cover_id) ON capsules FROM capsule_admin;
        END IF;
      END $$;
    SQL
    update_proofs(expanded: false)
    update_roles(expanded: false)
    remove_check_constraint :capsules, name: "capsules_publication_state"
    add_check_constraint :capsules, "state = 'draft'", name: "capsules_draft"
    remove_foreign_key :capsules, name: "fk_capsule_current_cover"
    remove_column :capsules, :cover_id
    drop_table :capsule_covers
    drop_table :capsule_publications
    remove_index :capsules, %i[id currency]
  end

  private

  def update_roles(expanded:)
    roles = %w[identity_reader security_operator capsule_operator]
    roles << "capsule_publisher" if expanded
    remove_check_constraint :admin_users, name: "admin_user_role"
    add_check_constraint :admin_users, "role IN (#{roles.map { |role| quote(role) }.join(', ')})", name: "admin_user_role"
  end

  def update_proofs(expanded:)
    purposes = %w[password_change authenticator renew_codes capsule_terms_update]
    purposes.concat(%w[capsule_publish capsule_suspend capsule_resume capsule_unpublish]) if expanded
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
