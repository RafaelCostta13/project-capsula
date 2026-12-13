class AddCustomerMfa < ActiveRecord::Migration[8.1]
  def up
    create_credentials
    create_contexts
    create_codes_and_notices
    replace_email_constraints(mfa: true)
  end

  def down
    if select_value("SELECT 1 FROM customer_mfa_credentials WHERE retired_at IS NULL LIMIT 1")
      raise ActiveRecord::IrreversibleMigration, "Preserve o MFA ativo ao reverter o RF009"
    end

    execute "DELETE FROM password_recovery_requests WHERE kind IN ('mfa_setup', 'mfa_disable')"
    replace_email_constraints(mfa: false)
    drop_table :customer_mfa_notifications
    drop_table :customer_mfa_recovery_codes
    drop_table :customer_mfa_contexts
    drop_table :customer_mfa_credentials
  end

  private

  def create_credentials
    create_table :customer_mfa_credentials, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :user, type: :uuid, null: false, foreign_key: { on_delete: :restrict }
      t.text :secret_ciphertext
      t.bigint :last_totp_step, null: false
      t.datetime :created_at, null: false
      t.datetime :retired_at
      t.index :user_id, unique: true, where: "retired_at IS NULL", name: "index_current_customer_mfa"
      t.index %i[user_id id], unique: true
      t.check_constraint "uuid_extract_version(id) IS NOT DISTINCT FROM 4", name: "customer_mfa_credential_uuid"
      t.check_constraint "last_totp_step >= 0 AND (last_totp_step % 30) = 0 AND ((retired_at IS NULL) = (secret_ciphertext IS NOT NULL)) AND (retired_at IS NULL OR retired_at >= created_at)",
        name: "customer_mfa_credential_lifecycle"
    end
  end

  def create_contexts
    create_table :customer_mfa_contexts, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :user, type: :uuid, null: false, foreign_key: { on_delete: :restrict }
      t.uuid :credential_id
      t.string :purpose, limit: 24, null: false
      t.string :primary_digest, limit: 64, null: false
      t.string :token_digest, limit: 64
      t.string :csrf_token_digest, limit: 64
      t.string :source_kind, limit: 16
      t.uuid :source_session_id
      t.text :secret_ciphertext
      t.integer :attempts_count, default: 0, null: false
      t.datetime :created_at, null: false
      t.datetime :expires_at, null: false
      t.datetime :consumed_at
      t.datetime :revoked_at

      t.index :token_digest, unique: true, where: "token_digest IS NOT NULL"
      t.index :expires_at
      t.index %i[user_id credential_id]
      t.check_constraint "uuid_extract_version(id) IS NOT DISTINCT FROM 4", name: "customer_mfa_context_uuid"
      t.check_constraint <<~SQL.squish, name: "customer_mfa_context_shape"
        #{digest_check("primary_digest")} AND (
          (purpose IN ('login','registration') AND credential_id IS NOT NULL AND
            #{digest_check("token_digest")} AND #{digest_check("csrf_token_digest")} AND token_digest <> csrf_token_digest AND
            source_kind IS NULL AND source_session_id IS NULL AND secret_ciphertext IS NULL) OR
          (purpose IN ('setup','replace','password_recovery_code') AND source_kind IS NOT NULL AND
            source_kind IN ('normal','registration') AND source_session_id IS NOT NULL AND csrf_token_digest IS NULL AND (
              (purpose = 'setup' AND credential_id IS NULL AND token_digest IS NULL) OR
              (purpose = 'replace' AND credential_id IS NOT NULL AND token_digest IS NULL) OR
              (purpose = 'password_recovery_code' AND credential_id IS NOT NULL AND #{digest_check("token_digest")} AND secret_ciphertext IS NULL)
            )))
      SQL
      t.check_constraint <<~SQL.squish, name: "customer_mfa_context_lifecycle"
        expires_at > created_at AND attempts_count BETWEEN 0 AND 5 AND
        (consumed_at IS NULL OR (consumed_at >= created_at AND consumed_at < expires_at AND revoked_at IS NULL)) AND
        (revoked_at IS NULL OR revoked_at >= created_at) AND
        (purpose NOT IN ('setup','replace') OR ((secret_ciphertext IS NOT NULL) = (consumed_at IS NULL AND revoked_at IS NULL)))
      SQL
    end
    add_foreign_key :customer_mfa_contexts, :customer_mfa_credentials, column: %i[user_id credential_id],
      primary_key: %i[user_id id], on_delete: :restrict, name: "fk_customer_mfa_context_owner"
  end

  def create_codes_and_notices
    create_table :customer_mfa_recovery_codes, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.uuid :user_id, null: false
      t.uuid :credential_id, null: false
      t.string :code_digest, limit: 64, null: false
      t.datetime :created_at, null: false
      t.datetime :consumed_at
      t.datetime :revoked_at
      t.index %i[user_id credential_id code_digest], unique: true, name: "index_customer_mfa_code_digest"
      t.check_constraint "uuid_extract_version(id) IS NOT DISTINCT FROM 4 AND #{digest_check("code_digest")}", name: "customer_mfa_code_format"
      t.check_constraint "(consumed_at IS NULL OR (consumed_at >= created_at AND revoked_at IS NULL)) AND (revoked_at IS NULL OR revoked_at >= created_at)",
        name: "customer_mfa_code_lifecycle"
    end
    add_foreign_key :customer_mfa_recovery_codes, :customer_mfa_credentials, column: %i[user_id credential_id],
      primary_key: %i[user_id id], on_delete: :restrict, name: "fk_customer_mfa_code_owner"

    create_table :customer_mfa_notifications, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.uuid :user_id, null: false
      t.uuid :user_email_id, null: false
      t.string :event, limit: 24, null: false
      t.datetime :created_at, null: false
      t.datetime :delivered_at
      t.index %i[user_id user_email_id]
      t.index :created_at
      t.check_constraint "uuid_extract_version(id) IS NOT DISTINCT FROM 4 AND event IN ('mfa_activated','mfa_replaced','mfa_disabled','mfa_codes_renewed','mfa_code_used') AND (delivered_at IS NULL OR delivered_at >= created_at)",
        name: "customer_mfa_notice_lifecycle"
    end
    add_foreign_key :customer_mfa_notifications, :user_emails, column: %i[user_id user_email_id],
      primary_key: %i[user_id id], on_delete: :cascade, name: "fk_customer_mfa_notice_owner"
  end

  def digest_check(column)
    "#{column} IS NOT NULL AND #{column} COLLATE \"C\" ~ '^[0-9a-f]{64}$'"
  end

  def replace_email_constraints(mfa:)
    kinds = mfa ? "'recovery_code', 'mfa_setup', 'mfa_disable'" : "'recovery_code'"
    completion = "OR (kind IN ('mfa_setup','mfa_disable') AND completion_method = 'mfa_email_proved')" if mfa
    replace_check :password_recovery_requests, "recovery_request_context", <<~SQL.squish
      (
        kind = 'password_reset' AND (user_id IS NULL) = (anchor_email_id IS NULL) AND
        source_kind IS NULL AND source_session_id IS NULL AND
        #{digest_check("identity_digest")} AND #{digest_check("token_digest")} AND #{digest_check("csrf_token_digest")} AND
        token_digest <> csrf_token_digest AND (completed_at IS NULL OR user_id IS NOT NULL)
      ) OR (
        kind IN (#{kinds}) AND user_id IS NOT NULL AND anchor_email_id IS NOT NULL AND
        source_kind IS NOT NULL AND source_kind IN ('normal','registration') AND source_session_id IS NOT NULL AND
        identity_digest IS NULL AND token_digest IS NULL AND csrf_token_digest IS NULL
      )
    SQL
    replace_check :password_recovery_requests, "recovery_request_lifecycle", <<~SQL.squish
      expires_at > created_at AND
      (completed_at IS NULL OR (completed_at >= created_at AND completed_at < expires_at AND revoked_at IS NULL)) AND
      (revoked_at IS NULL OR revoked_at >= created_at) AND
      (completed_at IS NULL) = (completion_method IS NULL) AND
      (completion_method IS NULL OR (kind = 'password_reset' AND completion_method IN ('two_emails','email_and_code')) OR
        (kind = 'recovery_code' AND completion_method = 'code_issued') #{completion})
    SQL
    replace_check :contact_verification_challenges, "verification_contact_and_purpose", <<~SQL.squish
      (purpose = 'registration' AND recovery_request_id IS NULL AND recipient_digest IS NULL AND (
        (channel = 'email' AND user_email_id IS NOT NULL AND user_phone_id IS NULL AND contact_version = 0) OR
        (channel = 'whatsapp' AND user_email_id IS NULL AND user_phone_id IS NOT NULL AND contact_version >= 0)
      )) OR (
        purpose IN ('password_reset', #{kinds}) AND channel = 'email' AND
        user_email_id IS NOT NULL AND user_phone_id IS NULL AND contact_version = 0 AND
        recovery_request_id IS NOT NULL AND #{digest_check("recipient_digest")}
      )
    SQL
  end

  def replace_check(table, name, expression)
    remove_check_constraint table, name: name
    add_check_constraint table, expression, name: name
  end
end
