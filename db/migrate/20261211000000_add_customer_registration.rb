class AddCustomerRegistration < ActiveRecord::Migration[8.1]
  OLD_SCOPES = %w[user_identity user_ip].freeze
  REGISTRATION_SCOPES = %w[registration_create_ip registration_resume_ip registration_resume_identity registration_change_ip registration_change_identity].freeze

  def change
    add_column :users, :registration_status, :string, limit: 24, default: "incomplete", null: false
    add_column :users, :registration_started_at, :datetime
    add_column :users, :registration_completed_at, :datetime
    add_column :users, :registration_version, :bigint, default: 0, null: false
    add_check_constraint :users, <<~SQL.squish, name: "users_registration_state"
      registration_version >= 0 AND registration_completed_at IS NULL AND (
        (registration_status = 'incomplete' AND registration_started_at IS NULL AND registration_version = 0) OR
        (registration_status = 'pending_verification' AND registration_started_at IS NOT NULL AND
          adult_declared_at IS NOT NULL AND adult_declared_at <= registration_started_at)
      )
    SQL

    create_table :registration_sessions, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :user, type: :uuid, null: false, foreign_key: { on_delete: :restrict }
      t.string :token_digest, limit: 64, null: false
      t.string :csrf_token_digest, limit: 64, null: false
      t.datetime :authenticated_at, null: false
      t.datetime :last_seen_at, null: false
      t.datetime :expires_at, null: false
      t.datetime :revoked_at
      t.timestamps

      t.index :token_digest, unique: true
      t.index :expires_at
      t.index :revoked_at, where: "revoked_at IS NOT NULL"
      t.check_constraint "uuid_extract_version(id) IS NOT DISTINCT FROM 4", name: "registration_sessions_uuid_v4"
      t.check_constraint "token_digest COLLATE \"C\" ~ '^[0-9a-f]{64}$' AND csrf_token_digest COLLATE \"C\" ~ '^[0-9a-f]{64}$' AND token_digest <> csrf_token_digest",
        name: "registration_sessions_digests"
      t.check_constraint "last_seen_at >= authenticated_at AND expires_at > last_seen_at AND (revoked_at IS NULL OR revoked_at >= authenticated_at)",
        name: "registration_sessions_chronology"
    end

    reversible do |direction|
      direction.up { change_column :authentication_rate_limits, :scope, :string, limit: 32 }
      direction.down { change_column :authentication_rate_limits, :scope, :string, limit: 24 }
    end
    remove_check_constraint :authentication_rate_limits, scope_check(OLD_SCOPES), name: "authentication_rate_limits_scope"
    add_check_constraint :authentication_rate_limits, scope_check(OLD_SCOPES + REGISTRATION_SCOPES), name: "authentication_rate_limits_scope"
    reversible do |direction|
      direction.down do
        execute "DELETE FROM authentication_rate_limits WHERE #{scope_check(REGISTRATION_SCOPES)}"
      end
    end
  end

  private

  def scope_check(scopes)
    "scope::text IN (#{scopes.map { |scope| "'#{scope}'::text" }.join(', ')})"
  end
end
