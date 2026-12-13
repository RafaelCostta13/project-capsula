class AddContactVerification < ActiveRecord::Migration[8.1]
  OLD_SCOPES = %w[user_identity user_ip registration_create_ip registration_resume_ip registration_resume_identity
    registration_change_ip registration_change_identity].freeze
  NEW_SCOPES = %w[verification_issue_ip verification_issue_user verification_issue_contact
    verification_confirm_ip verification_confirm_user verification_confirm_contact].freeze

  def up
    add_column :user_phones, :verification_version, :bigint, null: false, default: 0
    add_check_constraint :user_phones, "verification_version >= 0", name: "user_phones_verification_version"
    add_index :user_emails, %i[user_id id], unique: true
    add_index :user_phones, %i[user_id id], unique: true

    create_table :contact_verification_challenges, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :user, type: :uuid, null: false, foreign_key: { on_delete: :restrict }
      t.uuid :user_email_id
      t.uuid :user_phone_id
      t.string :channel, limit: 8, null: false
      t.string :purpose, limit: 16, null: false, default: "registration"
      t.bigint :contact_version, null: false
      t.string :code_digest, limit: 64, null: false
      t.text :delivery_payload
      t.datetime :issued_at, null: false
      t.datetime :expires_at, null: false
      t.integer :attempts_count, null: false, default: 0
      t.integer :max_attempts, null: false
      t.datetime :delivered_at
      t.datetime :consumed_at
      t.datetime :revoked_at

      t.index %i[user_email_id issued_at], name: "index_verification_email_issues"
      t.index %i[user_phone_id issued_at], name: "index_verification_phone_issues"
      t.index :expires_at
      t.index :user_email_id, unique: true, where: "user_email_id IS NOT NULL AND consumed_at IS NULL AND revoked_at IS NULL",
        name: "index_verification_open_email"
      t.index :user_phone_id, unique: true, where: "user_phone_id IS NOT NULL AND consumed_at IS NULL AND revoked_at IS NULL",
        name: "index_verification_open_phone"
      t.check_constraint "uuid_extract_version(id) IS NOT DISTINCT FROM 4", name: "verification_uuid_v4"
      t.check_constraint <<~SQL.squish, name: "verification_contact_and_purpose"
        purpose = 'registration' AND (
          (channel = 'email' AND user_email_id IS NOT NULL AND user_phone_id IS NULL AND contact_version = 0) OR
          (channel = 'whatsapp' AND user_email_id IS NULL AND user_phone_id IS NOT NULL AND contact_version >= 0)
        )
      SQL
      t.check_constraint "code_digest COLLATE \"C\" ~ '^[0-9a-f]{64}$'", name: "verification_code_digest_format"
      t.check_constraint "max_attempts BETWEEN 1 AND 10 AND attempts_count BETWEEN 0 AND max_attempts",
        name: "verification_attempt_limit"
      t.check_constraint <<~SQL.squish, name: "verification_lifecycle"
        expires_at > issued_at AND
        (delivered_at IS NULL OR (delivered_at >= issued_at AND delivered_at < expires_at)) AND
        (consumed_at IS NULL OR (delivered_at IS NOT NULL AND consumed_at >= delivered_at AND consumed_at < expires_at AND revoked_at IS NULL)) AND
        (revoked_at IS NULL OR revoked_at >= issued_at) AND
        (delivery_payload IS NULL OR (delivered_at IS NULL AND consumed_at IS NULL AND revoked_at IS NULL))
      SQL
    end

    add_foreign_key :contact_verification_challenges, :user_emails, column: %i[user_id user_email_id],
      primary_key: %i[user_id id], on_delete: :cascade, name: "fk_verification_owner_email"
    add_foreign_key :contact_verification_challenges, :user_phones, column: %i[user_id user_phone_id],
      primary_key: %i[user_id id], on_delete: :cascade, name: "fk_verification_owner_phone"
    replace_scope_check(OLD_SCOPES + NEW_SCOPES)
    replace_status_check(completed: true)
  end

  def down
    if select_value("SELECT 1 FROM users WHERE registration_status = 'contacts_verified' LIMIT 1")
      raise ActiveRecord::IrreversibleMigration, "Preserve a conclusão cadastral antes de reverter o RF007"
    end

    replace_status_check(completed: false)
    execute "DELETE FROM authentication_rate_limits WHERE #{scope_check(NEW_SCOPES)}"
    replace_scope_check(OLD_SCOPES)
    drop_table :contact_verification_challenges
    remove_index :user_phones, %i[user_id id]
    remove_index :user_emails, %i[user_id id]
    remove_check_constraint :user_phones, name: "user_phones_verification_version"
    remove_column :user_phones, :verification_version
  end

  private

  def replace_scope_check(scopes)
    remove_check_constraint :authentication_rate_limits, name: "authentication_rate_limits_scope"
    add_check_constraint :authentication_rate_limits, scope_check(scopes), name: "authentication_rate_limits_scope"
  end

  def scope_check(scopes)
    "scope::text IN (#{scopes.map { |scope| "'#{scope}'::text" }.join(', ')})"
  end

  def replace_status_check(completed:)
    pending = <<~SQL.squish
      registration_completed_at IS NULL AND (
        (registration_status = 'incomplete' AND registration_started_at IS NULL AND registration_version = 0) OR
        (registration_status = 'pending_verification' AND registration_started_at IS NOT NULL AND
          adult_declared_at IS NOT NULL AND adult_declared_at <= registration_started_at))
    SQL
    states = if completed
      "(#{pending}) OR (registration_status = 'contacts_verified' AND registration_started_at IS NOT NULL AND " \
        "adult_declared_at IS NOT NULL AND adult_declared_at <= registration_started_at AND " \
        "registration_completed_at IS NOT NULL AND registration_completed_at >= registration_started_at AND password_digest IS NOT NULL)"
    else
      pending
    end
    remove_check_constraint :users, name: "users_registration_state"
    add_check_constraint :users, "registration_version >= 0 AND (#{states})", name: "users_registration_state"
  end
end
