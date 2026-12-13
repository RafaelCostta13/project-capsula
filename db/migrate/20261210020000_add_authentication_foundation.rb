class AddAuthenticationFoundation < ActiveRecord::Migration[8.1]
  UUID_V4 = "uuid_extract_version(id) IS NOT DISTINCT FROM 4"
  SHA256 = "^[0-9a-f]{64}$"
  BCRYPT_FORMAT = "password_digest COLLATE \"C\" ~ $bcrypt$^[$]2[aby][$](0[4-9]|[12][0-9]|3[01])[$][./A-Za-z0-9]{53}$$bcrypt$"

  def change
    add_column :users, :password_digest, :string, limit: 60
    add_column :admin_users, :password_digest, :string, limit: 60
    add_check_constraint :users, BCRYPT_FORMAT, name: "users_password_digest_bcrypt"
    add_check_constraint :admin_users, BCRYPT_FORMAT, name: "admin_users_password_digest_bcrypt"
    create_sessions(:user_sessions, :user)
    create_sessions(:admin_sessions, :admin_user, mfa: true)

    create_table :authentication_rate_limits, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.string :scope, limit: 24, null: false
      t.string :subject_digest, limit: 64, null: false
      t.datetime :window_started_at, null: false
      t.datetime :window_ends_at, null: false
      t.integer :attempts_count, null: false, default: 0
      t.timestamps

      t.index %i[scope subject_digest window_started_at], unique: true, name: "index_auth_limits_on_bucket"
      t.index :window_ends_at
      t.check_constraint UUID_V4, name: "authentication_rate_limits_uuid_v4"
      t.check_constraint "scope::text IN ('user_identity'::text, 'user_ip'::text)", name: "authentication_rate_limits_scope"
      t.check_constraint "subject_digest COLLATE \"C\" ~ '#{SHA256}'", name: "authentication_rate_limits_digest"
      t.check_constraint "attempts_count >= 0 AND window_ends_at > window_started_at", name: "authentication_rate_limits_window"
    end
  end

  private

  def create_sessions(table, owner, mfa: false)
    create_table table, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references owner, type: :uuid, null: false, foreign_key: { on_delete: :restrict }
      t.string :token_digest, limit: 64, null: false
      t.string :csrf_token_digest, limit: 64, null: false
      t.datetime :authenticated_at, null: false
      t.datetime :last_seen_at, null: false
      t.datetime :expires_at, null: false
      t.datetime :revoked_at
      t.datetime :mfa_verified_at, null: false if mfa
      t.timestamps

      t.index :token_digest, unique: true
      t.index :expires_at
      t.index :revoked_at, where: "revoked_at IS NOT NULL"
      t.check_constraint UUID_V4, name: "#{table}_uuid_v4"
      t.check_constraint "token_digest COLLATE \"C\" ~ '#{SHA256}' AND csrf_token_digest COLLATE \"C\" ~ '#{SHA256}' AND token_digest <> csrf_token_digest",
        name: "#{table}_digests"
      t.check_constraint "last_seen_at >= authenticated_at AND expires_at > last_seen_at AND (revoked_at IS NULL OR revoked_at >= authenticated_at)",
        name: "#{table}_chronology"
      if mfa
        t.check_constraint "mfa_verified_at >= authenticated_at AND mfa_verified_at <= last_seen_at",
          name: "admin_sessions_mfa_chronology"
      end
    end
  end
end
