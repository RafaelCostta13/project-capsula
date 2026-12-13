class AddPasswordRecovery < ActiveRecord::Migration[8.1]
  OLD_SCOPES = %w[user_identity user_ip registration_create_ip registration_resume_ip registration_resume_identity
    registration_change_ip registration_change_identity verification_issue_ip verification_issue_user verification_issue_contact
    verification_confirm_ip verification_confirm_user verification_confirm_contact].freeze
  RECOVERY_SCOPES = %w[recovery_ip recovery_identity recovery_contact recovery_request].freeze
  OPEN = "consumed_at IS NULL AND revoked_at IS NULL".freeze
  EMAIL_LEGACY = "user_email_id IS NOT NULL AND #{OPEN}".freeze
  REGISTRATION_CONTACT = <<~SQL.squish.freeze
    purpose = 'registration' AND (
      (channel = 'email' AND user_email_id IS NOT NULL AND user_phone_id IS NULL AND contact_version = 0) OR
      (channel = 'whatsapp' AND user_email_id IS NULL AND user_phone_id IS NOT NULL AND contact_version >= 0)
    )
  SQL

  def up
    create_requests
    create_personal_codes
    create_notifications
    extend_challenges
    change_rate_scopes(OLD_SCOPES + RECOVERY_SCOPES)
  end

  def down
    execute "DELETE FROM contact_verification_challenges WHERE recovery_request_id IS NOT NULL"
    remove_check_constraint :contact_verification_challenges, name: "verification_contact_and_purpose"
    add_check_constraint :contact_verification_challenges, REGISTRATION_CONTACT, name: "verification_contact_and_purpose"
    remove_index :contact_verification_challenges, name: "index_recovery_open_email"
    remove_index :contact_verification_challenges, name: "index_verification_open_email"
    add_index :contact_verification_challenges, :user_email_id, unique: true, where: EMAIL_LEGACY, name: "index_verification_open_email"
    remove_foreign_key :contact_verification_challenges, name: "fk_challenge_recovery_owner"
    remove_column :contact_verification_challenges, :recipient_digest
    remove_column :contact_verification_challenges, :recovery_request_id
    drop_table :password_recovery_notifications
    drop_table :personal_recovery_codes
    drop_table :password_recovery_requests
    execute "DELETE FROM authentication_rate_limits WHERE #{scope_check(RECOVERY_SCOPES)}"
    change_rate_scopes(OLD_SCOPES)
  end

  private

  def create_requests
    create_table :password_recovery_requests, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :user, type: :uuid, foreign_key: { on_delete: :restrict }
      t.uuid :anchor_email_id
      t.string :identity_digest, limit: 64
      t.string :kind, limit: 16, null: false
      t.string :source_kind, limit: 16
      t.uuid :source_session_id
      t.string :token_digest, limit: 64
      t.string :csrf_token_digest, limit: 64
      t.datetime :created_at, null: false
      t.datetime :expires_at, null: false
      t.datetime :completed_at
      t.string :completion_method, limit: 20
      t.datetime :revoked_at

      t.index :token_digest, unique: true, where: "token_digest IS NOT NULL"
      t.index :expires_at
      t.index %i[user_id id kind], unique: true, name: "index_recovery_owner_id_kind"
      t.index %i[user_id anchor_email_id], name: "index_recovery_anchor"
      t.check_constraint "uuid_extract_version(id) IS NOT DISTINCT FROM 4", name: "recovery_request_uuid_v4"
      t.check_constraint <<~SQL.squish, name: "recovery_request_lifecycle"
        expires_at > created_at AND
        (completed_at IS NULL OR (completed_at >= created_at AND completed_at < expires_at AND revoked_at IS NULL)) AND
        (revoked_at IS NULL OR revoked_at >= created_at) AND
        (completed_at IS NULL) = (completion_method IS NULL) AND
        (completion_method IS NULL OR (kind = 'password_reset' AND completion_method IN ('two_emails','email_and_code')) OR
          (kind = 'recovery_code' AND completion_method = 'code_issued'))
      SQL
      t.check_constraint <<~SQL.squish, name: "recovery_request_context"
        (
          kind = 'password_reset' AND (user_id IS NULL) = (anchor_email_id IS NULL) AND
          source_kind IS NULL AND source_session_id IS NULL AND
          #{digest_check("identity_digest")} AND #{digest_check("token_digest")} AND #{digest_check("csrf_token_digest")} AND
          token_digest <> csrf_token_digest AND (completed_at IS NULL OR user_id IS NOT NULL)
        ) OR (
          kind = 'recovery_code' AND user_id IS NOT NULL AND anchor_email_id IS NOT NULL AND
          source_kind IS NOT NULL AND source_kind IN ('normal','registration') AND source_session_id IS NOT NULL AND
          identity_digest IS NULL AND token_digest IS NULL AND csrf_token_digest IS NULL
        )
      SQL
    end
    add_foreign_key :password_recovery_requests, :user_emails, column: %i[user_id anchor_email_id],
      primary_key: %i[user_id id], on_delete: :cascade, name: "fk_recovery_anchor_owner"
  end

  def create_personal_codes
    create_table :personal_recovery_codes, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :user, type: :uuid, null: false, foreign_key: { on_delete: :restrict }
      t.string :code_digest, limit: 64, null: false
      t.datetime :created_at, null: false
      t.datetime :consumed_at
      t.datetime :revoked_at
      t.index :user_id, unique: true, where: OPEN, name: "index_current_personal_recovery_code"
      t.check_constraint "uuid_extract_version(id) IS NOT DISTINCT FROM 4", name: "personal_code_uuid_v4"
      t.check_constraint digest_check("code_digest"), name: "personal_code_digest"
      t.check_constraint <<~SQL.squish, name: "personal_code_lifecycle"
        (consumed_at IS NULL OR (consumed_at >= created_at AND revoked_at IS NULL)) AND
        (revoked_at IS NULL OR revoked_at >= created_at)
      SQL
    end
  end

  def create_notifications
    create_table :password_recovery_notifications, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.uuid :user_id, null: false
      t.uuid :user_email_id, null: false
      t.uuid :recovery_request_id, null: false
      t.string :purpose, limit: 16, default: "password_reset", null: false
      t.datetime :created_at, null: false
      t.datetime :delivered_at
      t.index %i[recovery_request_id user_email_id], unique: true, name: "index_recovery_notice_contact"
      t.index %i[user_id user_email_id], name: "index_recovery_notice_owner"
      t.check_constraint "uuid_extract_version(id) IS NOT DISTINCT FROM 4", name: "recovery_notice_uuid_v4"
      t.check_constraint "purpose = 'password_reset' AND (delivered_at IS NULL OR delivered_at >= created_at)", name: "recovery_notice_lifecycle"
    end
    add_foreign_key :password_recovery_notifications, :user_emails, column: %i[user_id user_email_id],
      primary_key: %i[user_id id], on_delete: :cascade, name: "fk_recovery_notice_contact"
    add_foreign_key :password_recovery_notifications, :password_recovery_requests, column: %i[user_id recovery_request_id purpose],
      primary_key: %i[user_id id kind], on_delete: :cascade, name: "fk_recovery_notice_request"
  end

  def extend_challenges
    add_column :contact_verification_challenges, :recovery_request_id, :uuid
    add_column :contact_verification_challenges, :recipient_digest, :string, limit: 64
    add_foreign_key :contact_verification_challenges, :password_recovery_requests,
      column: %i[user_id recovery_request_id purpose], primary_key: %i[user_id id kind],
      on_delete: :cascade, name: "fk_challenge_recovery_owner"
    remove_check_constraint :contact_verification_challenges, name: "verification_contact_and_purpose"
    add_check_constraint :contact_verification_challenges, <<~SQL.squish, name: "verification_contact_and_purpose"
      ((#{REGISTRATION_CONTACT}) AND recovery_request_id IS NULL AND recipient_digest IS NULL) OR (
        purpose IN ('password_reset', 'recovery_code') AND channel = 'email' AND
        user_email_id IS NOT NULL AND user_phone_id IS NULL AND contact_version = 0 AND
        recovery_request_id IS NOT NULL AND #{digest_check("recipient_digest")}
      )
    SQL
    remove_index :contact_verification_challenges, name: "index_verification_open_email"
    add_index :contact_verification_challenges, :user_email_id, unique: true, where: "#{EMAIL_LEGACY} AND purpose = 'registration'",
      name: "index_verification_open_email"
    add_index :contact_verification_challenges, %i[recovery_request_id user_email_id], unique: true,
      where: "recovery_request_id IS NOT NULL AND #{OPEN}", name: "index_recovery_open_email"
    add_index :contact_verification_challenges, :recovery_request_id, where: "recovery_request_id IS NOT NULL",
      name: "index_verification_recovery_request"
  end

  def digest_check(column)
    "#{column} IS NOT NULL AND #{column} COLLATE \"C\" ~ '^[0-9a-f]{64}$'"
  end

  def change_rate_scopes(scopes)
    remove_check_constraint :authentication_rate_limits, name: "authentication_rate_limits_scope"
    add_check_constraint :authentication_rate_limits, scope_check(scopes), name: "authentication_rate_limits_scope"
  end

  def scope_check(scopes)
    "scope::text IN (#{scopes.map { |scope| "'#{scope}'::text" }.join(', ')})"
  end
end
