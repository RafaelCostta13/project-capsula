# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_29_000000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "admin_audit_events", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "admin_user_id"
    t.string "actor_kind", limit: 16, null: false
    t.string "origin", limit: 16, null: false
    t.string "action", limit: 32, null: false
    t.string "outcome", limit: 16, null: false
    t.string "resource_kind", limit: 24
    t.uuid "resource_id"
    t.uuid "correlation_id", null: false
    t.datetime "created_at", null: false
    t.jsonb "field_changes"
    t.index ["admin_user_id"], name: "index_admin_audit_events_on_admin_user_id"
    t.index ["correlation_id"], name: "index_admin_audit_events_on_correlation_id"
    t.index ["created_at"], name: "index_admin_audit_events_on_created_at"
    t.check_constraint "NOT uuid_extract_version(id) IS DISTINCT FROM 4 AND (actor_kind::text = ANY (ARRAY['operator'::character varying::text, 'administrator'::character varying::text, 'anonymous'::character varying::text])) AND (origin::text = ANY (ARRAY['provision'::character varying::text, 'admin_http'::character varying::text])) AND (outcome::text = ANY (ARRAY['success'::character varying::text, 'failure'::character varying::text, 'denied'::character varying::text])) AND (resource_kind IS NULL) = (resource_id IS NULL)", name: "admin_audit_format"
  end

  create_table "admin_auth_contexts", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "admin_user_id", null: false
    t.uuid "credential_id"
    t.uuid "admin_session_id"
    t.string "stage", limit: 16, null: false
    t.string "purpose", limit: 24
    t.string "primary_digest", limit: 64, null: false
    t.string "token_digest", limit: 64, null: false
    t.string "csrf_token_digest", limit: 64
    t.text "secret_ciphertext"
    t.string "proposed_password_digest", limit: 60
    t.integer "attempts_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "expires_at", null: false
    t.datetime "consumed_at"
    t.datetime "revoked_at"
    t.uuid "capsule_uuid"
    t.index ["admin_session_id"], name: "index_admin_auth_contexts_on_admin_session_id"
    t.index ["admin_user_id", "credential_id"], name: "index_admin_auth_contexts_on_admin_user_id_and_credential_id"
    t.index ["admin_user_id"], name: "index_admin_auth_contexts_on_admin_user_id"
    t.index ["expires_at"], name: "index_admin_auth_contexts_on_expires_at"
    t.index ["token_digest"], name: "index_admin_auth_contexts_on_token_digest", unique: true
    t.check_constraint "NOT uuid_extract_version(id) IS DISTINCT FROM 4 AND primary_digest IS NOT NULL AND (primary_digest::text COLLATE \"C\") ~ '^[0-9a-f]{64}$'::text AND token_digest IS NOT NULL AND (token_digest::text COLLATE \"C\") ~ '^[0-9a-f]{64}$'::text AND ((stage::text = ANY (ARRAY['onboarding'::character varying, 'signin'::character varying, 'repair'::character varying]::text[])) AND admin_session_id IS NULL AND purpose IS NULL AND csrf_token_digest IS NOT NULL AND (csrf_token_digest::text COLLATE \"C\") ~ '^[0-9a-f]{64}$'::text AND csrf_token_digest::text <> token_digest::text AND (stage::text = 'onboarding'::text) = (credential_id IS NULL) OR (stage::text = ANY (ARRAY['proof'::character varying, 'replace'::character varying]::text[])) AND admin_session_id IS NOT NULL AND credential_id IS NOT NULL AND csrf_token_digest IS NULL AND purpose IS NOT NULL AND (purpose::text = ANY (ARRAY['password_change'::character varying, 'authenticator'::character varying, 'renew_codes'::character varying, 'capsule_publish'::character varying, 'capsule_suspend'::character varying, 'capsule_resume'::character varying, 'capsule_unpublish'::character varying, 'capsule_terms_update'::character varying, 'capsule_key_provision'::character varying, 'capsule_update'::character varying, 'capsule_cover_replace'::character varying, 'capsule_cover_remove'::character varying, 'capsule_params_backfill'::character varying, 'capsule_create'::character varying]::text[])) AND (stage::text <> 'replace'::text OR purpose::text = 'authenticator'::text)) AND\nCASE\n    WHEN purpose::text = ANY (ARRAY['capsule_key_provision'::character varying, 'capsule_update'::character varying, 'capsule_cover_replace'::character varying, 'capsule_cover_remove'::character varying, 'capsule_params_backfill'::character varying]::text[]) THEN NOT uuid_extract_version(capsule_uuid) IS DISTINCT FROM 4\n    WHEN purpose::text = ANY (ARRAY['capsule_publish'::character varying, 'capsule_suspend'::character varying, 'capsule_resume'::character varying, 'capsule_unpublish'::character varying]::text[]) THEN NOT uuid_extract_version(capsule_uuid) IS DISTINCT FROM 4 OR capsule_uuid IS NULL AND (revoked_at IS NOT NULL OR consumed_at IS NOT NULL)\n    WHEN purpose::text = 'capsule_terms_update'::text THEN capsule_uuid IS NULL AND (revoked_at IS NOT NULL OR consumed_at IS NOT NULL)\n    ELSE capsule_uuid IS NULL\nEND", name: "admin_context_kind"
    t.check_constraint "expires_at > created_at AND attempts_count >= 0 AND attempts_count <= 5 AND (consumed_at IS NULL OR consumed_at >= created_at AND consumed_at < expires_at AND revoked_at IS NULL) AND (revoked_at IS NULL OR revoked_at >= created_at) AND (secret_ciphertext IS NULL OR (stage::text = ANY (ARRAY['onboarding'::character varying::text, 'repair'::character varying::text, 'replace'::character varying::text])) AND consumed_at IS NULL AND revoked_at IS NULL) AND (proposed_password_digest IS NULL OR stage::text = 'onboarding'::text AND secret_ciphertext IS NOT NULL) AND (stage::text <> 'onboarding'::text OR (proposed_password_digest IS NULL) = (secret_ciphertext IS NULL))", name: "admin_context_lifecycle"
  end

  create_table "admin_mfa_codes", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "admin_user_id", null: false
    t.uuid "credential_id", null: false
    t.string "code_digest", limit: 64, null: false
    t.datetime "created_at", null: false
    t.datetime "consumed_at"
    t.datetime "revoked_at"
    t.index ["admin_user_id", "credential_id", "code_digest"], name: "index_admin_mfa_code", unique: true
    t.check_constraint "(consumed_at IS NULL OR consumed_at >= created_at AND revoked_at IS NULL) AND (revoked_at IS NULL OR revoked_at >= created_at)", name: "admin_mfa_code_state"
    t.check_constraint "NOT uuid_extract_version(id) IS DISTINCT FROM 4 AND code_digest IS NOT NULL AND (code_digest::text COLLATE \"C\") ~ '^[0-9a-f]{64}$'::text", name: "admin_mfa_code_format"
  end

  create_table "admin_mfa_credentials", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "admin_user_id", null: false
    t.text "secret_ciphertext"
    t.bigint "last_totp_step", null: false
    t.datetime "created_at", null: false
    t.datetime "retired_at"
    t.index ["admin_user_id", "id"], name: "index_admin_mfa_credentials_on_admin_user_id_and_id", unique: true
    t.index ["admin_user_id"], name: "index_admin_mfa_credentials_on_admin_user_id"
    t.index ["admin_user_id"], name: "index_admin_mfa_current", unique: true, where: "(retired_at IS NULL)"
    t.check_constraint "NOT uuid_extract_version(id) IS DISTINCT FROM 4 AND last_totp_step >= 0 AND (last_totp_step % 30::bigint) = 0 AND (retired_at IS NULL) = (secret_ciphertext IS NOT NULL) AND (retired_at IS NULL OR retired_at >= created_at)", name: "admin_mfa_credential_state"
  end

  create_table "admin_rate_limits", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "scope", limit: 32, null: false
    t.string "subject_digest", limit: 64, null: false
    t.datetime "window_started_at", null: false
    t.datetime "window_ends_at", null: false
    t.integer "attempts_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["scope", "subject_digest", "window_started_at"], name: "index_admin_rate_window", unique: true
    t.index ["window_ends_at"], name: "index_admin_rate_limits_on_window_ends_at"
    t.check_constraint "subject_digest IS NOT NULL AND (subject_digest::text COLLATE \"C\") ~ '^[0-9a-f]{64}$'::text AND attempts_count >= 0 AND window_started_at < window_ends_at", name: "admin_rate_state"
  end

  create_table "admin_sessions", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "admin_user_id", null: false
    t.string "token_digest", limit: 64, null: false
    t.string "csrf_token_digest", limit: 64, null: false
    t.datetime "authenticated_at", null: false
    t.datetime "last_seen_at", null: false
    t.datetime "expires_at", null: false
    t.datetime "revoked_at"
    t.datetime "mfa_verified_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "credential_id"
    t.index ["admin_user_id", "credential_id"], name: "index_admin_sessions_on_admin_user_id_and_credential_id"
    t.index ["admin_user_id"], name: "index_admin_sessions_on_admin_user_id"
    t.index ["expires_at"], name: "index_admin_sessions_on_expires_at"
    t.index ["revoked_at"], name: "index_admin_sessions_on_revoked_at", where: "(revoked_at IS NOT NULL)"
    t.index ["token_digest"], name: "index_admin_sessions_on_token_digest", unique: true
    t.check_constraint "(token_digest::text COLLATE \"C\") ~ '^[0-9a-f]{64}$'::text AND (csrf_token_digest::text COLLATE \"C\") ~ '^[0-9a-f]{64}$'::text AND token_digest::text <> csrf_token_digest::text", name: "admin_sessions_digests"
    t.check_constraint "NOT uuid_extract_version(id) IS DISTINCT FROM 4", name: "admin_sessions_uuid_v4"
    t.check_constraint "last_seen_at >= authenticated_at AND expires_at > last_seen_at AND (revoked_at IS NULL OR revoked_at >= authenticated_at)", name: "admin_sessions_chronology"
    t.check_constraint "mfa_verified_at >= authenticated_at AND mfa_verified_at <= last_seen_at", name: "admin_sessions_mfa_chronology"
    t.check_constraint "revoked_at IS NOT NULL OR credential_id IS NOT NULL", name: "admin_session_live_credential"
  end

  create_table "admin_users", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", limit: 150, null: false
    t.string "email", limit: 254, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "password_digest", limit: 60
    t.string "status", limit: 16, default: "pending", null: false
    t.string "role", limit: 24, default: "identity_reader", null: false
    t.string "provisioning_digest", limit: 64
    t.datetime "provisioning_expires_at"
    t.datetime "disabled_at"
    t.index ["email"], name: "index_admin_users_on_email", unique: true
    t.check_constraint "(email::text COLLATE \"C\") ~ '^[a-z0-9!\#$%&''*+/=?^_`{|}~-]+([.][a-z0-9!\#$%&''*+/=?^_`{|}~-]+)*@[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?([.][a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?)+$'::text AND strpos(email::text, '@'::text) <= 65", name: "admin_users_email_format"
    t.check_constraint "(password_digest::text COLLATE \"C\") ~ '^[$]2[aby][$](0[4-9]|[12][0-9]|3[01])[$][./A-Za-z0-9]{53}$'::text", name: "admin_users_password_digest_bcrypt"
    t.check_constraint "(status::text = ANY (ARRAY['pending'::character varying::text, 'enabled'::character varying::text, 'disabled'::character varying::text])) AND (status::text = 'disabled'::text) = (disabled_at IS NOT NULL) AND (provisioning_digest IS NULL) = (provisioning_expires_at IS NULL) AND (provisioning_digest IS NULL OR status::text = 'pending'::text AND password_digest IS NOT NULL AND provisioning_digest IS NOT NULL AND (provisioning_digest::text COLLATE \"C\") ~ '^[0-9a-f]{64}$'::text) AND (status::text <> 'enabled'::text OR password_digest IS NOT NULL)", name: "admin_user_state"
    t.check_constraint "NOT uuid_extract_version(id) IS DISTINCT FROM 4", name: "admin_users_id_uuid_v4"
    t.check_constraint "name::text ~ '[^[:space:]]'::text", name: "admin_users_name_nonblank"
    t.check_constraint "role::text = ANY (ARRAY['identity_reader'::character varying::text, 'security_operator'::character varying::text, 'capsule_operator'::character varying::text, 'capsule_publisher'::character varying::text])", name: "admin_user_role"
  end

  create_table "authentication_rate_limits", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "scope", limit: 32, null: false
    t.string "subject_digest", limit: 64, null: false
    t.datetime "window_started_at", null: false
    t.datetime "window_ends_at", null: false
    t.integer "attempts_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["scope", "subject_digest", "window_started_at"], name: "index_auth_limits_on_bucket", unique: true
    t.index ["window_ends_at"], name: "index_authentication_rate_limits_on_window_ends_at"
    t.check_constraint "(subject_digest::text COLLATE \"C\") ~ '^[0-9a-f]{64}$'::text", name: "authentication_rate_limits_digest"
    t.check_constraint "NOT uuid_extract_version(id) IS DISTINCT FROM 4", name: "authentication_rate_limits_uuid_v4"
    t.check_constraint "attempts_count >= 0 AND window_ends_at > window_started_at", name: "authentication_rate_limits_window"
    t.check_constraint "scope::text = ANY (ARRAY['user_identity'::character varying::text, 'user_ip'::character varying::text, 'registration_create_ip'::character varying::text, 'registration_resume_ip'::character varying::text, 'registration_resume_identity'::character varying::text, 'registration_change_ip'::character varying::text, 'registration_change_identity'::character varying::text, 'verification_issue_ip'::character varying::text, 'verification_issue_user'::character varying::text, 'verification_issue_contact'::character varying::text, 'verification_confirm_ip'::character varying::text, 'verification_confirm_user'::character varying::text, 'verification_confirm_contact'::character varying::text, 'recovery_ip'::character varying::text, 'recovery_identity'::character varying::text, 'recovery_contact'::character varying::text, 'recovery_request'::character varying::text, 'catalog_list_ip'::character varying::text, 'catalog_detail_ip'::character varying::text])", name: "authentication_rate_limits_scope"
  end

  create_table "capsule_covers", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "capsule_id", null: false
    t.integer "width", null: false
    t.integer "height", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["capsule_id", "id"], name: "index_capsule_covers_on_capsule_id_and_id", unique: true
    t.index ["capsule_id"], name: "index_capsule_covers_on_capsule_id"
    t.check_constraint "width >= 1 AND width <= 4096 AND height >= 1 AND height <= 4096", name: "capsule_thumbnail_dimensions"
  end

  create_table "capsule_key_custody_states", id: :integer, default: 1, force: :cascade do |t|
    t.text "kek_id", null: false
    t.binary "kek_check", null: false
    t.binary "identity_check", null: false
    t.check_constraint "(kek_id COLLATE \"C\") ~ '\\A[A-Za-z0-9][A-Za-z0-9._-]{0,63}\\Z'::text", name: "capsule_custody_state_kek_id"
    t.check_constraint "id = 1 AND octet_length(kek_check) = 32 AND octet_length(identity_check) = 32", name: "capsule_custody_state_singleton"
  end

  create_table "capsule_key_parameters", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "capsule_id", null: false
    t.text "environment", null: false
    t.text "master_id", null: false
    t.binary "salt", null: false
    t.integer "crypto_version", null: false
    t.integer "key_generation", null: false
    t.datetime "created_at", null: false
    t.index ["capsule_id", "key_generation"], name: "index_capsule_key_parameters_on_capsule_id_and_key_generation", unique: true
    t.index ["salt"], name: "index_capsule_key_parameters_on_salt", unique: true
    t.check_constraint "crypto_version = 1 AND key_generation = 1", name: "capsule_parameters_v1"
    t.check_constraint "environment = ANY (ARRAY['DEV'::text, 'STAGING'::text, 'PROD'::text])", name: "capsule_parameters_environment"
    t.check_constraint "octet_length(master_id) >= 1 AND octet_length(master_id) <= 256", name: "capsule_parameters_master_id_length"
    t.check_constraint "octet_length(salt) = 32", name: "capsule_parameters_salt_length"
  end

  create_table "capsule_operational_keys", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "capsule_key_parameter_id", null: false
    t.binary "wrapped_key", null: false
    t.binary "key_identity", null: false
    t.text "kek_id", null: false
    t.text "wrap_algorithm", null: false
    t.integer "wrap_format_version", null: false
    t.datetime "created_at", null: false
    t.index ["capsule_key_parameter_id"], name: "index_capsule_operational_keys_on_capsule_key_parameter_id", unique: true
    t.index ["key_identity"], name: "index_capsule_operational_keys_on_key_identity", unique: true
    t.check_constraint "(kek_id COLLATE \"C\") ~ '\\A[A-Za-z0-9][A-Za-z0-9._-]{0,63}\\Z'::text", name: "capsule_operational_kek_id"
    t.check_constraint "octet_length(key_identity) = 32", name: "capsule_operational_identity_length"
    t.check_constraint "octet_length(wrapped_key) >= 112 AND octet_length(wrapped_key) <= 360 AND (octet_length(wrapped_key) % 8) = 0", name: "capsule_operational_wrapped_length"
    t.check_constraint "wrap_format_version = 1 AND wrap_algorithm = 'AES-256-KWP'::text", name: "capsule_operational_wrap_v1"
  end

  create_table "capsule_publications", primary_key: "capsule_id", id: :uuid, default: nil, force: :cascade do |t|
    t.datetime "published_at", null: false
    t.string "currency", limit: 3, null: false
  end

  create_table "capsules", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "created_by_admin_id", null: false
    t.string "name", limit: 150, null: false
    t.text "description"
    t.date "opening_date"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "price_cents"
    t.string "currency", limit: 3
    t.string "state", default: "draft", null: false
    t.bigint "lock_version", default: 0, null: false
    t.uuid "cover_id"
    t.index ["cover_id"], name: "index_capsules_on_cover_id"
    t.index ["created_at", "id"], name: "index_capsules_on_created_at_and_id"
    t.index ["created_by_admin_id"], name: "index_capsules_on_created_by_admin_id"
    t.index ["id", "currency"], name: "index_capsules_on_id_and_currency", unique: true
    t.index ["opening_date", "id"], name: "index_capsules_on_opening_date_and_id"
    t.check_constraint "(state::text = ANY (ARRAY['draft'::character varying::text, 'published'::character varying::text, 'suspended'::character varying::text])) AND (state::text = 'draft'::text OR description IS NOT NULL AND description ~ '[^[:space:]]'::text AND opening_date IS NOT NULL AND price_cents IS NOT NULL AND currency IS NOT NULL AND cover_id IS NOT NULL)", name: "capsules_publication_state"
    t.check_constraint "NOT uuid_extract_version(id) IS DISTINCT FROM 4", name: "capsules_id_uuid_v4"
    t.check_constraint "currency::text = 'BRL'::text", name: "capsules_currency_brl"
    t.check_constraint "description !~ '</?[A-Za-z]|<[!?]'::text", name: "capsules_description_plain_text"
    t.check_constraint "lock_version >= 0", name: "capsules_lock_version_nonnegative"
    t.check_constraint "name::text ~ '[^[:space:]]'::text", name: "capsules_name_nonblank"
    t.check_constraint "price_cents IS NULL OR price_cents > 0 AND currency IS NOT NULL", name: "capsules_price_cents_valid"
  end

  create_table "contact_verification_challenges", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.uuid "user_email_id"
    t.uuid "user_phone_id"
    t.string "channel", limit: 8, null: false
    t.string "purpose", limit: 16, default: "registration", null: false
    t.bigint "contact_version", null: false
    t.string "code_digest", limit: 64, null: false
    t.text "delivery_payload"
    t.datetime "issued_at", null: false
    t.datetime "expires_at", null: false
    t.integer "attempts_count", default: 0, null: false
    t.integer "max_attempts", null: false
    t.datetime "delivered_at"
    t.datetime "consumed_at"
    t.datetime "revoked_at"
    t.uuid "recovery_request_id"
    t.string "recipient_digest", limit: 64
    t.index ["expires_at"], name: "index_contact_verification_challenges_on_expires_at"
    t.index ["recovery_request_id", "user_email_id"], name: "index_recovery_open_email", unique: true, where: "((recovery_request_id IS NOT NULL) AND (consumed_at IS NULL) AND (revoked_at IS NULL))"
    t.index ["recovery_request_id"], name: "index_verification_recovery_request", where: "(recovery_request_id IS NOT NULL)"
    t.index ["user_email_id", "issued_at"], name: "index_verification_email_issues"
    t.index ["user_email_id"], name: "index_verification_open_email", unique: true, where: "((user_email_id IS NOT NULL) AND (consumed_at IS NULL) AND (revoked_at IS NULL) AND ((purpose)::text = 'registration'::text))"
    t.index ["user_id"], name: "index_contact_verification_challenges_on_user_id"
    t.index ["user_phone_id", "issued_at"], name: "index_verification_phone_issues"
    t.index ["user_phone_id"], name: "index_verification_open_phone", unique: true, where: "((user_phone_id IS NOT NULL) AND (consumed_at IS NULL) AND (revoked_at IS NULL))"
    t.check_constraint "(code_digest::text COLLATE \"C\") ~ '^[0-9a-f]{64}$'::text", name: "verification_code_digest_format"
    t.check_constraint "NOT uuid_extract_version(id) IS DISTINCT FROM 4", name: "verification_uuid_v4"
    t.check_constraint "expires_at > issued_at AND (delivered_at IS NULL OR delivered_at >= issued_at AND delivered_at < expires_at) AND (consumed_at IS NULL OR delivered_at IS NOT NULL AND consumed_at >= delivered_at AND consumed_at < expires_at AND revoked_at IS NULL) AND (revoked_at IS NULL OR revoked_at >= issued_at) AND (delivery_payload IS NULL OR delivered_at IS NULL AND consumed_at IS NULL AND revoked_at IS NULL)", name: "verification_lifecycle"
    t.check_constraint "max_attempts >= 1 AND max_attempts <= 10 AND attempts_count >= 0 AND attempts_count <= max_attempts", name: "verification_attempt_limit"
    t.check_constraint "purpose::text = 'registration'::text AND recovery_request_id IS NULL AND recipient_digest IS NULL AND (channel::text = 'email'::text AND user_email_id IS NOT NULL AND user_phone_id IS NULL AND contact_version = 0 OR channel::text = 'whatsapp'::text AND user_email_id IS NULL AND user_phone_id IS NOT NULL AND contact_version >= 0) OR (purpose::text = ANY (ARRAY['password_reset'::character varying::text, 'recovery_code'::character varying::text, 'mfa_setup'::character varying::text, 'mfa_disable'::character varying::text])) AND channel::text = 'email'::text AND user_email_id IS NOT NULL AND user_phone_id IS NULL AND contact_version = 0 AND recovery_request_id IS NOT NULL AND recipient_digest IS NOT NULL AND (recipient_digest::text COLLATE \"C\") ~ '^[0-9a-f]{64}$'::text", name: "verification_contact_and_purpose"
  end

  create_table "customer_mfa_contexts", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.uuid "credential_id"
    t.string "purpose", limit: 24, null: false
    t.string "primary_digest", limit: 64, null: false
    t.string "token_digest", limit: 64
    t.string "csrf_token_digest", limit: 64
    t.string "source_kind", limit: 16
    t.uuid "source_session_id"
    t.text "secret_ciphertext"
    t.integer "attempts_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "expires_at", null: false
    t.datetime "consumed_at"
    t.datetime "revoked_at"
    t.index ["expires_at"], name: "index_customer_mfa_contexts_on_expires_at"
    t.index ["token_digest"], name: "index_customer_mfa_contexts_on_token_digest", unique: true, where: "(token_digest IS NOT NULL)"
    t.index ["user_id", "credential_id"], name: "index_customer_mfa_contexts_on_user_id_and_credential_id"
    t.index ["user_id"], name: "index_customer_mfa_contexts_on_user_id"
    t.check_constraint "NOT uuid_extract_version(id) IS DISTINCT FROM 4", name: "customer_mfa_context_uuid"
    t.check_constraint "expires_at > created_at AND attempts_count >= 0 AND attempts_count <= 5 AND (consumed_at IS NULL OR consumed_at >= created_at AND consumed_at < expires_at AND revoked_at IS NULL) AND (revoked_at IS NULL OR revoked_at >= created_at) AND ((purpose::text <> ALL (ARRAY['setup'::character varying::text, 'replace'::character varying::text])) OR (secret_ciphertext IS NOT NULL) = (consumed_at IS NULL AND revoked_at IS NULL))", name: "customer_mfa_context_lifecycle"
    t.check_constraint "primary_digest IS NOT NULL AND (primary_digest::text COLLATE \"C\") ~ '^[0-9a-f]{64}$'::text AND ((purpose::text = ANY (ARRAY['login'::character varying::text, 'registration'::character varying::text])) AND credential_id IS NOT NULL AND token_digest IS NOT NULL AND (token_digest::text COLLATE \"C\") ~ '^[0-9a-f]{64}$'::text AND csrf_token_digest IS NOT NULL AND (csrf_token_digest::text COLLATE \"C\") ~ '^[0-9a-f]{64}$'::text AND token_digest::text <> csrf_token_digest::text AND source_kind IS NULL AND source_session_id IS NULL AND secret_ciphertext IS NULL OR (purpose::text = ANY (ARRAY['setup'::character varying::text, 'replace'::character varying::text, 'password_recovery_code'::character varying::text])) AND source_kind IS NOT NULL AND (source_kind::text = ANY (ARRAY['normal'::character varying::text, 'registration'::character varying::text])) AND source_session_id IS NOT NULL AND csrf_token_digest IS NULL AND (purpose::text = 'setup'::text AND credential_id IS NULL AND token_digest IS NULL OR purpose::text = 'replace'::text AND credential_id IS NOT NULL AND token_digest IS NULL OR purpose::text = 'password_recovery_code'::text AND credential_id IS NOT NULL AND token_digest IS NOT NULL AND (token_digest::text COLLATE \"C\") ~ '^[0-9a-f]{64}$'::text AND secret_ciphertext IS NULL))", name: "customer_mfa_context_shape"
  end

  create_table "customer_mfa_credentials", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.text "secret_ciphertext"
    t.bigint "last_totp_step", null: false
    t.datetime "created_at", null: false
    t.datetime "retired_at"
    t.index ["user_id", "id"], name: "index_customer_mfa_credentials_on_user_id_and_id", unique: true
    t.index ["user_id"], name: "index_current_customer_mfa", unique: true, where: "(retired_at IS NULL)"
    t.index ["user_id"], name: "index_customer_mfa_credentials_on_user_id"
    t.check_constraint "NOT uuid_extract_version(id) IS DISTINCT FROM 4", name: "customer_mfa_credential_uuid"
    t.check_constraint "last_totp_step >= 0 AND (last_totp_step % 30::bigint) = 0 AND (retired_at IS NULL) = (secret_ciphertext IS NOT NULL) AND (retired_at IS NULL OR retired_at >= created_at)", name: "customer_mfa_credential_lifecycle"
  end

  create_table "customer_mfa_notifications", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.uuid "user_email_id", null: false
    t.string "event", limit: 24, null: false
    t.datetime "created_at", null: false
    t.datetime "delivered_at"
    t.index ["created_at"], name: "index_customer_mfa_notifications_on_created_at"
    t.index ["user_id", "user_email_id"], name: "index_customer_mfa_notifications_on_user_id_and_user_email_id"
    t.check_constraint "NOT uuid_extract_version(id) IS DISTINCT FROM 4 AND (event::text = ANY (ARRAY['mfa_activated'::character varying::text, 'mfa_replaced'::character varying::text, 'mfa_disabled'::character varying::text, 'mfa_codes_renewed'::character varying::text, 'mfa_code_used'::character varying::text])) AND (delivered_at IS NULL OR delivered_at >= created_at)", name: "customer_mfa_notice_lifecycle"
  end

  create_table "customer_mfa_recovery_codes", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.uuid "credential_id", null: false
    t.string "code_digest", limit: 64, null: false
    t.datetime "created_at", null: false
    t.datetime "consumed_at"
    t.datetime "revoked_at"
    t.index ["user_id", "credential_id", "code_digest"], name: "index_customer_mfa_code_digest", unique: true
    t.check_constraint "(consumed_at IS NULL OR consumed_at >= created_at AND revoked_at IS NULL) AND (revoked_at IS NULL OR revoked_at >= created_at)", name: "customer_mfa_code_lifecycle"
    t.check_constraint "NOT uuid_extract_version(id) IS DISTINCT FROM 4 AND code_digest IS NOT NULL AND (code_digest::text COLLATE \"C\") ~ '^[0-9a-f]{64}$'::text", name: "customer_mfa_code_format"
  end

  create_table "deposit_video_approvals", id: :uuid, default: nil, force: :cascade do |t|
    t.uuid "deposit_video_id", null: false
    t.uuid "deposit_video_processing_id"
    t.uuid "content_version_id", null: false
    t.string "source", limit: 9, null: false
    t.string "video_profile", limit: 64, null: false
    t.string "content_sha256", limit: 64, null: false
    t.bigint "byte_size", null: false
    t.datetime "approved_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["deposit_video_id"], name: "index_deposit_video_approvals_on_deposit_video_id", unique: true
    t.check_constraint "NOT uuid_extract_version(id) IS DISTINCT FROM 4 AND content_sha256::text ~ '^[0-9a-f]{64}$'::text AND byte_size >= 1 AND byte_size <= 40000000 AND video_profile::text = 'video-profile-v1-dev'::text AND\nCASE source\n    WHEN 'original'::text THEN deposit_video_processing_id IS NULL AND content_version_id = deposit_video_id\n    WHEN 'processed'::text THEN deposit_video_processing_id IS NOT NULL\n    ELSE false\nEND", name: "video_approval_identity"
  end

  create_table "deposit_video_processings", id: :uuid, default: nil, force: :cascade do |t|
    t.uuid "deposit_video_id", null: false
    t.string "video_profile", limit: 64, null: false
    t.string "operation", limit: 16, null: false
    t.string "status", limit: 32, null: false
    t.string "output_storage_key", limit: 180
    t.bigint "output_byte_size"
    t.string "output_content_type", limit: 32
    t.bigint "output_duration_ms"
    t.integer "output_width"
    t.integer "output_height"
    t.string "output_video_codec", limit: 64
    t.string "output_audio_codec", limit: 64
    t.decimal "output_frame_rate", precision: 12, scale: 6
    t.string "processing_error_code", limit: 64
    t.string "processing_job_id", limit: 36, null: false
    t.integer "attempt_count", default: 0, null: false
    t.datetime "requested_at", null: false
    t.datetime "started_at"
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "output_sha256", limit: 64
    t.uuid "output_version_id"
    t.index ["deposit_video_id", "id", "output_version_id"], name: "index_video_processing_identity", unique: true
    t.index ["deposit_video_id"], name: "index_deposit_video_processings_on_deposit_video_id", unique: true
    t.index ["output_storage_key"], name: "index_deposit_video_processings_on_output_storage_key", unique: true, where: "(output_storage_key IS NOT NULL)"
    t.index ["status"], name: "index_deposit_video_processings_on_status", where: "((status)::text = ANY (ARRAY[('queued'::character varying)::text, ('processing'::character varying)::text]))"
    t.check_constraint "NOT uuid_extract_version(id) IS DISTINCT FROM 4", name: "video_processing_uuid_v4"
    t.check_constraint "\nCASE\n    WHEN num_nonnulls(output_sha256, output_version_id) = 0 THEN true\n    ELSE COALESCE(status::text = 'processed'::text AND output_sha256::text ~ '^[0-9a-f]{64}$'::text AND uuid_extract_version(output_version_id) = 4 AND \"right\"(output_storage_key::text, 36) = output_version_id::text, false)\nEND", name: "video_processing_identity"
    t.check_constraint "\nCASE\n    WHEN status::text = 'processed'::text THEN COALESCE(output_storage_key::text ~ (('^temporary/processed-videos/[0-9a-f-]{36}/'::text || id::text) || '/[0-9a-f-]{36}$'::text) AND output_byte_size >= 1 AND output_byte_size <= 40000000 AND output_content_type::text = 'video/mp4'::text AND output_duration_ms >= 1 AND output_duration_ms <= 60000 AND output_width >= 1 AND output_width <= 1920 AND output_height >= 1 AND output_height <= 1920 AND LEAST(output_width, output_height) <= 1080 AND output_video_codec::text = 'h264'::text AND (output_audio_codec IS NULL OR output_audio_codec::text = 'aac'::text) AND output_frame_rate > 0::numeric AND output_frame_rate <= 30::numeric, false)\n    ELSE num_nonnulls(output_storage_key, output_byte_size, output_content_type, output_duration_ms, output_width, output_height, output_video_codec, output_audio_codec, output_frame_rate) = 0\nEND", name: "video_processing_output"
    t.check_constraint "attempt_count >= 0 AND\nCASE status\n    WHEN 'queued'::text THEN num_nonnulls(started_at, completed_at, processing_error_code) = 0\n    WHEN 'processing'::text THEN attempt_count > 0 AND started_at >= requested_at AND started_at IS NOT NULL AND num_nonnulls(completed_at, processing_error_code) = 0\n    WHEN 'processed'::text THEN attempt_count > 0 AND started_at >= requested_at AND completed_at >= started_at AND num_nonnulls(started_at, completed_at) = 2 AND processing_error_code IS NULL\n    WHEN 'processing_failed'::text THEN processing_error_code IS NOT NULL AND completed_at IS NOT NULL\n    WHEN 'cancelled'::text THEN completed_at IS NOT NULL AND processing_error_code IS NULL\n    ELSE false\nEND", name: "video_processing_state"
    t.check_constraint "operation::text = ANY (ARRAY['remux'::character varying::text, 'transcode'::character varying::text])", name: "video_processing_operation"
  end

  create_table "deposit_videos", id: :uuid, default: nil, force: :cascade do |t|
    t.uuid "deposit_id", null: false
    t.string "storage_key", null: false
    t.bigint "byte_size", null: false
    t.string "content_type", null: false
    t.string "status", null: false
    t.datetime "uploaded_at", null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "duration_ms"
    t.integer "width"
    t.integer "height"
    t.string "video_codec"
    t.string "audio_codec"
    t.string "container_format"
    t.string "validation_error_code"
    t.decimal "frame_rate", precision: 12, scale: 6
    t.datetime "validated_at"
    t.datetime "validation_started_at"
    t.datetime "validation_requested_at"
    t.uuid "validation_job_id"
    t.string "video_profile", limit: 64
    t.string "compatibility_status", limit: 32
    t.string "compatibility_error_code", limit: 64
    t.string "content_sha256", limit: 64
    t.string "original_storage_status", limit: 16, default: "available", null: false
    t.datetime "original_discarded_at"
    t.index ["deposit_id"], name: "index_deposit_videos_on_deposit_id", unique: true
    t.index ["storage_key"], name: "index_deposit_videos_on_storage_key", unique: true
    t.check_constraint "NOT uuid_extract_version(id) IS DISTINCT FROM 4", name: "deposit_video_uuid_v4"
    t.check_constraint "\nCASE original_storage_status\n    WHEN 'available'::text THEN original_discarded_at IS NULL\n    WHEN 'discard_pending'::text THEN status::text = 'validated'::text AND (compatibility_status::text = ANY (ARRAY['remux_required'::character varying::text, 'transcoding_required'::character varying::text])) AND compatibility_status IS NOT NULL AND validation_job_id IS NULL AND original_discarded_at IS NULL\n    WHEN 'discarded'::text THEN status::text = 'validated'::text AND (compatibility_status::text = ANY (ARRAY['remux_required'::character varying::text, 'transcoding_required'::character varying::text])) AND compatibility_status IS NOT NULL AND validation_job_id IS NULL AND original_discarded_at IS NOT NULL\n    ELSE false\nEND", name: "video_original_storage"
    t.check_constraint "\nCASE status\n    WHEN 'uploaded'::text THEN validation_started_at IS NULL AND (validation_error_code IS NULL OR validation_error_code::text = 'validation_enqueue_failed'::text AND validation_job_id IS NULL)\n    WHEN 'validating'::text THEN validation_started_at IS NOT NULL AND validation_job_id IS NOT NULL AND validation_error_code IS NULL\n    WHEN 'validated'::text THEN validation_started_at IS NOT NULL AND (validation_job_id IS NULL OR video_profile IS NULL OR NOT compatibility_status::text IS DISTINCT FROM 'compatible'::text AND content_sha256 IS NULL) AND validation_error_code IS NULL\n    WHEN 'rejected'::text THEN validation_started_at IS NOT NULL AND validation_job_id IS NULL AND COALESCE(validation_error_code::text = ANY (ARRAY['invalid_container'::character varying::text, 'invalid_media'::character varying::text, 'duration_unavailable'::character varying::text, 'duration_exceeded'::character varying::text, 'invalid_duration'::character varying::text, 'video_stream_missing'::character varying::text, 'invalid_video_dimensions'::character varying::text, 'video_codec_unavailable'::character varying::text]), false)\n    WHEN 'validation_failed'::text THEN COALESCE(validation_error_code::text = ANY (ARRAY['storage_unavailable'::character varying::text, 'storage_object_missing'::character varying::text, 'storage_size_mismatch'::character varying::text, 'probe_unavailable'::character varying::text, 'probe_timeout'::character varying::text, 'probe_resource_limit'::character varying::text, 'probe_output_invalid'::character varying::text, 'validation_interrupted'::character varying::text, 'validation_enqueue_failed'::character varying::text, 'validation_internal_error'::character varying::text]), false)\n    ELSE false\nEND", name: "deposit_video_status"
    t.check_constraint "\nCASE\n    WHEN status::text = 'validated'::text THEN COALESCE(duration_ms >= 1 AND duration_ms <= 60000 AND width > 0 AND height > 0 AND video_codec::text ~ '^[a-z0-9_]{1,64}$'::text AND (audio_codec IS NULL OR audio_codec::text ~ '^[a-z0-9_]{1,64}$'::text) AND (frame_rate IS NULL OR frame_rate >= 0.000001 AND frame_rate <= 999999.999999) AND container_format::text =\n    CASE content_type\n        WHEN 'video/mp4'::text THEN 'mp4'::text\n        WHEN 'video/quicktime'::text THEN 'mov'::text\n        WHEN 'video/webm'::text THEN 'webm'::text\n        ELSE NULL::text\n    END AND validated_at >= validation_started_at AND validated_at < expires_at, false)\n    ELSE num_nonnulls(duration_ms, width, height, video_codec, audio_codec, frame_rate, container_format, validated_at) = 0\nEND", name: "deposit_video_validation_metadata"
    t.check_constraint "\nCASE\n    WHEN video_profile IS NULL THEN num_nonnulls(compatibility_status, compatibility_error_code) = 0\n    ELSE status::text = 'validated'::text AND COALESCE((compatibility_status::text = ANY (ARRAY['compatible'::character varying::text, 'remux_required'::character varying::text, 'transcoding_required'::character varying::text])) AND compatibility_error_code IS NULL OR compatibility_status::text = 'unsupported'::text AND (compatibility_error_code::text = ANY (ARRAY['unsupported_input_codec'::character varying::text, 'unsupported_video_characteristics'::character varying::text])), false)\nEND", name: "deposit_video_compatibility"
    t.check_constraint "byte_size >= 1 AND byte_size <= 67108864", name: "deposit_video_byte_size"
    t.check_constraint "content_sha256 IS NULL OR content_sha256::text ~ '^[0-9a-f]{64}$'::text AND status::text = 'validated'::text AND NOT compatibility_status::text IS DISTINCT FROM 'compatible'::text", name: "video_original_sha256"
    t.check_constraint "content_type::text = ANY (ARRAY['video/mp4'::character varying::text, 'video/quicktime'::character varying::text, 'video/webm'::character varying::text])", name: "deposit_video_content_type"
    t.check_constraint "expires_at = (uploaded_at + 'PT24H'::interval)", name: "deposit_video_expiry"
    t.check_constraint "storage_key::text = ((('temporary/videos/'::text || deposit_id::text) || '/'::text) || id::text)", name: "deposit_video_storage_key"
  end

  create_table "deposits", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.uuid "capsule_id", null: false
    t.string "title", limit: 150
    t.string "status", default: "draft", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["capsule_id"], name: "index_deposits_on_capsule_id"
    t.index ["id", "capsule_id"], name: "index_deposits_on_id_and_capsule_id", unique: true
    t.index ["user_id", "capsule_id", "created_at", "id"], name: "index_deposits_on_user_id_and_capsule_id_and_created_at_and_id"
    t.index ["user_id", "created_at", "id"], name: "index_deposits_on_user_id_and_created_at_and_id"
    t.check_constraint "NOT uuid_extract_version(id) IS DISTINCT FROM 4", name: "deposit_uuid_v4"
    t.check_constraint "status::text = 'draft'::text", name: "deposit_draft_status"
  end

  create_table "encrypted_object_replicas", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "encrypted_object_id", null: false
    t.string "storage_role", null: false
    t.string "storage_key_prefix", null: false
    t.uuid "selected_transfer_id"
    t.string "state", default: "pending", null: false
    t.integer "transfer_attempts", default: 0, null: false
    t.bigint "verified_size"
    t.binary "verified_sha256"
    t.datetime "verified_at"
    t.datetime "last_attempt_at"
    t.string "last_error_code"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "health_state", default: "verification_pending", null: false
    t.string "conclusive_state"
    t.datetime "last_existence_check_at"
    t.datetime "last_integrity_check_at"
    t.datetime "last_successful_integrity_check_at"
    t.datetime "next_existence_check_at"
    t.datetime "next_integrity_check_at"
    t.datetime "repair_due_at"
    t.datetime "dispatch_until"
    t.uuid "work_token"
    t.string "work_kind"
    t.datetime "work_until"
    t.bigint "observed_size"
    t.binary "observed_sha256"
    t.integer "check_failures", default: 0, null: false
    t.integer "repair_attempts", default: 0, null: false
    t.string "integrity_error_code"
    t.index ["encrypted_object_id", "storage_role"], name: "idx_on_encrypted_object_id_storage_role_15db5485d7", unique: true
    t.index ["next_existence_check_at", "id"], name: "idx_on_next_existence_check_at_id_51db33e44f", where: "(next_existence_check_at IS NOT NULL)"
    t.index ["next_integrity_check_at", "id"], name: "idx_on_next_integrity_check_at_id_0f1ff2c546", where: "(next_integrity_check_at IS NOT NULL)"
    t.index ["repair_due_at", "id"], name: "index_encrypted_object_replicas_on_repair_due_at_and_id", where: "(repair_due_at IS NOT NULL)"
    t.index ["storage_role", "storage_key_prefix"], name: "idx_on_storage_role_storage_key_prefix_e798ecc27c", unique: true
    t.check_constraint "(health_state::text = ANY (ARRAY['verification_pending'::character varying, 'healthy'::character varying, 'missing'::character varying, 'corrupted'::character varying, 'unavailable'::character varying]::text[])) AND (conclusive_state::text = ANY (ARRAY['healthy'::character varying, 'missing'::character varying, 'corrupted'::character varying]::text[]))", name: "encrypted_replica_health"
    t.check_constraint "(state::text = 'verified'::text) = (selected_transfer_id IS NOT NULL AND verified_at IS NOT NULL AND verified_size IS NOT NULL AND verified_sha256 IS NOT NULL)", name: "encrypted_replica_verification"
    t.check_constraint "(work_token IS NULL AND work_kind IS NULL AND work_until IS NULL OR work_token IS NOT NULL AND work_until IS NOT NULL AND work_kind IS NOT NULL AND (work_kind::text = ANY (ARRAY['existence'::character varying, 'integrity'::character varying, 'repair'::character varying]::text[]))) AND check_failures >= 0 AND repair_attempts >= 0 AND repair_attempts <= 3 AND observed_size >= 0 AND octet_length(observed_sha256) = 32", name: "encrypted_replica_work"
    t.check_constraint "state::text = ANY (ARRAY['pending'::character varying, 'transferring'::character varying, 'verified'::character varying, 'failed'::character varying, 'inconsistent'::character varying]::text[])", name: "encrypted_replica_state"
    t.check_constraint "storage_role::text = ANY (ARRAY['primary'::character varying, 'secondary'::character varying]::text[])", name: "encrypted_replica_role"
    t.check_constraint "transfer_attempts >= 0 AND verified_size >= 0 AND octet_length(verified_sha256) = 32", name: "encrypted_replica_measurements"
  end

  create_table "encrypted_object_transfers", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "encrypted_object_replica_id", null: false
    t.datetime "created_at", null: false
    t.uuid "replaces_transfer_id"
    t.string "replaced_health_state"
    t.bigint "replaced_observed_size"
    t.binary "replaced_observed_sha256"
    t.index ["encrypted_object_replica_id", "id"], name: "encrypted_transfers_by_replica", unique: true
    t.index ["encrypted_object_replica_id", "replaces_transfer_id", "created_at"], name: "encrypted_repair_candidates", where: "(replaces_transfer_id IS NOT NULL)"
  end

  create_table "encrypted_objects", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "capsule_id", null: false
    t.uuid "deposit_id", null: false
    t.uuid "owner_id", null: false
    t.uuid "object_uuid", null: false
    t.uuid "attempt_uuid", null: false
    t.string "purpose", null: false
    t.integer "envelope_version", null: false
    t.integer "crypto_version", null: false
    t.integer "key_generation", null: false
    t.bigint "plaintext_size", null: false
    t.bigint "envelope_size", null: false
    t.binary "envelope_sha256", null: false
    t.uuid "approval_id"
    t.jsonb "approved_content"
    t.string "state", default: "pending_storage", null: false
    t.datetime "redundancy_verified_at"
    t.datetime "invalidated_at"
    t.uuid "execution_token"
    t.datetime "recover_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["attempt_uuid"], name: "index_encrypted_objects_on_attempt_uuid", unique: true
    t.index ["deposit_id", "object_uuid"], name: "one_preserved_message_per_revision", unique: true, where: "(((state)::text = 'redundant_verified'::text) AND ((purpose)::text = 'message'::text))"
    t.index ["deposit_id", "purpose"], name: "one_preserved_video_per_deposit", unique: true, where: "(((state)::text = 'redundant_verified'::text) AND ((purpose)::text = 'video'::text))"
    t.index ["recover_at"], name: "index_encrypted_objects_on_recover_at", where: "(recover_at IS NOT NULL)"
    t.check_constraint "(state::text <> 'redundant_verified'::text OR redundancy_verified_at IS NOT NULL) AND (state::text = 'superseded'::text) = (invalidated_at IS NOT NULL) AND (execution_token IS NULL OR recover_at IS NOT NULL)", name: "encrypted_object_state_metadata"
    t.check_constraint "envelope_version = 1 AND crypto_version = 1 AND key_generation = 1", name: "encrypted_object_versions"
    t.check_constraint "octet_length(envelope_sha256) = 32", name: "encrypted_object_digest"
    t.check_constraint "plaintext_size >= 1 AND plaintext_size <= 1073741824 AND envelope_size = (plaintext_size + 83)", name: "encrypted_object_sizes"
    t.check_constraint "purpose::text = 'video'::text AND approval_id IS NOT NULL AND approved_content IS NOT NULL OR purpose::text = 'message'::text AND approval_id IS NULL AND approved_content IS NULL", name: "encrypted_object_purpose"
    t.check_constraint "state::text = ANY (ARRAY['pending_storage'::character varying, 'replicating'::character varying, 'redundant_verified'::character varying, 'storage_failed'::character varying, 'superseded'::character varying]::text[])", name: "encrypted_object_state"
  end

  create_table "encrypted_storage_controls", id: :string, force: :cascade do |t|
    t.datetime "retry_at"
    t.datetime "last_success_at"
    t.datetime "last_failure_at"
    t.datetime "last_scheduler_at"
    t.datetime "collected_at"
    t.jsonb "indicators"
    t.check_constraint "id::text = ANY (ARRAY['primary'::character varying, 'secondary'::character varying, 'scheduler'::character varying]::text[])", name: "encrypted_storage_control_id"
  end

  create_table "encrypted_storage_incidents", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "encrypted_object_id"
    t.string "storage_role"
    t.string "category", null: false
    t.string "severity", null: false
    t.string "state", default: "open", null: false
    t.datetime "first_seen_at", null: false
    t.datetime "last_seen_at", null: false
    t.integer "occurrences", default: 1, null: false
    t.string "error_code", null: false
    t.datetime "resolved_at"
    t.index "category, COALESCE((encrypted_object_id)::text, ''::text), COALESCE(storage_role, ''::character varying)", name: "one_active_encrypted_storage_incident", unique: true, where: "((state)::text = 'open'::text)"
    t.index ["last_seen_at", "id"], name: "index_encrypted_storage_incidents_on_last_seen_at_and_id", order: :desc
    t.index ["state", "last_seen_at", "id"], name: "idx_on_state_last_seen_at_id_ce5d787fd4", order: { last_seen_at: :desc, id: :desc }
    t.check_constraint "(severity::text = ANY (ARRAY['warning'::character varying, 'high'::character varying, 'critical'::character varying]::text[])) AND (storage_role::text = ANY (ARRAY['primary'::character varying, 'secondary'::character varying]::text[]))", name: "encrypted_incident_scope"
    t.check_constraint "(state::text = ANY (ARRAY['open'::character varying, 'resolved'::character varying]::text[])) AND (state::text = 'resolved'::text) = (resolved_at IS NOT NULL) AND occurrences > 0", name: "encrypted_incident_state"
  end

  create_table "password_recovery_notifications", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.uuid "user_email_id", null: false
    t.uuid "recovery_request_id", null: false
    t.string "purpose", limit: 16, default: "password_reset", null: false
    t.datetime "created_at", null: false
    t.datetime "delivered_at"
    t.index ["recovery_request_id", "user_email_id"], name: "index_recovery_notice_contact", unique: true
    t.index ["user_id", "user_email_id"], name: "index_recovery_notice_owner"
    t.check_constraint "NOT uuid_extract_version(id) IS DISTINCT FROM 4", name: "recovery_notice_uuid_v4"
    t.check_constraint "purpose::text = 'password_reset'::text AND (delivered_at IS NULL OR delivered_at >= created_at)", name: "recovery_notice_lifecycle"
  end

  create_table "password_recovery_requests", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id"
    t.uuid "anchor_email_id"
    t.string "identity_digest", limit: 64
    t.string "kind", limit: 16, null: false
    t.string "source_kind", limit: 16
    t.uuid "source_session_id"
    t.string "token_digest", limit: 64
    t.string "csrf_token_digest", limit: 64
    t.datetime "created_at", null: false
    t.datetime "expires_at", null: false
    t.datetime "completed_at"
    t.string "completion_method", limit: 20
    t.datetime "revoked_at"
    t.index ["expires_at"], name: "index_password_recovery_requests_on_expires_at"
    t.index ["token_digest"], name: "index_password_recovery_requests_on_token_digest", unique: true, where: "(token_digest IS NOT NULL)"
    t.index ["user_id", "anchor_email_id"], name: "index_recovery_anchor"
    t.index ["user_id", "id", "kind"], name: "index_recovery_owner_id_kind", unique: true
    t.index ["user_id"], name: "index_password_recovery_requests_on_user_id"
    t.check_constraint "NOT uuid_extract_version(id) IS DISTINCT FROM 4", name: "recovery_request_uuid_v4"
    t.check_constraint "expires_at > created_at AND (completed_at IS NULL OR completed_at >= created_at AND completed_at < expires_at AND revoked_at IS NULL) AND (revoked_at IS NULL OR revoked_at >= created_at) AND (completed_at IS NULL) = (completion_method IS NULL) AND (completion_method IS NULL OR kind::text = 'password_reset'::text AND (completion_method::text = ANY (ARRAY['two_emails'::character varying::text, 'email_and_code'::character varying::text])) OR kind::text = 'recovery_code'::text AND completion_method::text = 'code_issued'::text OR (kind::text = ANY (ARRAY['mfa_setup'::character varying::text, 'mfa_disable'::character varying::text])) AND completion_method::text = 'mfa_email_proved'::text)", name: "recovery_request_lifecycle"
    t.check_constraint "kind::text = 'password_reset'::text AND (user_id IS NULL) = (anchor_email_id IS NULL) AND source_kind IS NULL AND source_session_id IS NULL AND identity_digest IS NOT NULL AND (identity_digest::text COLLATE \"C\") ~ '^[0-9a-f]{64}$'::text AND token_digest IS NOT NULL AND (token_digest::text COLLATE \"C\") ~ '^[0-9a-f]{64}$'::text AND csrf_token_digest IS NOT NULL AND (csrf_token_digest::text COLLATE \"C\") ~ '^[0-9a-f]{64}$'::text AND token_digest::text <> csrf_token_digest::text AND (completed_at IS NULL OR user_id IS NOT NULL) OR (kind::text = ANY (ARRAY['recovery_code'::character varying::text, 'mfa_setup'::character varying::text, 'mfa_disable'::character varying::text])) AND user_id IS NOT NULL AND anchor_email_id IS NOT NULL AND source_kind IS NOT NULL AND (source_kind::text = ANY (ARRAY['normal'::character varying::text, 'registration'::character varying::text])) AND source_session_id IS NOT NULL AND identity_digest IS NULL AND token_digest IS NULL AND csrf_token_digest IS NULL", name: "recovery_request_context"
  end

  create_table "personal_recovery_codes", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "code_digest", limit: 64, null: false
    t.datetime "created_at", null: false
    t.datetime "consumed_at"
    t.datetime "revoked_at"
    t.index ["user_id"], name: "index_current_personal_recovery_code", unique: true, where: "((consumed_at IS NULL) AND (revoked_at IS NULL))"
    t.index ["user_id"], name: "index_personal_recovery_codes_on_user_id"
    t.check_constraint "(consumed_at IS NULL OR consumed_at >= created_at AND revoked_at IS NULL) AND (revoked_at IS NULL OR revoked_at >= created_at)", name: "personal_code_lifecycle"
    t.check_constraint "NOT uuid_extract_version(id) IS DISTINCT FROM 4", name: "personal_code_uuid_v4"
    t.check_constraint "code_digest IS NOT NULL AND (code_digest::text COLLATE \"C\") ~ '^[0-9a-f]{64}$'::text", name: "personal_code_digest"
  end

  create_table "registration_sessions", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "token_digest", limit: 64, null: false
    t.string "csrf_token_digest", limit: 64, null: false
    t.datetime "authenticated_at", null: false
    t.datetime "last_seen_at", null: false
    t.datetime "expires_at", null: false
    t.datetime "revoked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["expires_at"], name: "index_registration_sessions_on_expires_at"
    t.index ["revoked_at"], name: "index_registration_sessions_on_revoked_at", where: "(revoked_at IS NOT NULL)"
    t.index ["token_digest"], name: "index_registration_sessions_on_token_digest", unique: true
    t.index ["user_id"], name: "index_registration_sessions_on_user_id"
    t.check_constraint "(token_digest::text COLLATE \"C\") ~ '^[0-9a-f]{64}$'::text AND (csrf_token_digest::text COLLATE \"C\") ~ '^[0-9a-f]{64}$'::text AND token_digest::text <> csrf_token_digest::text", name: "registration_sessions_digests"
    t.check_constraint "NOT uuid_extract_version(id) IS DISTINCT FROM 4", name: "registration_sessions_uuid_v4"
    t.check_constraint "last_seen_at >= authenticated_at AND expires_at > last_seen_at AND (revoked_at IS NULL OR revoked_at >= authenticated_at)", name: "registration_sessions_chronology"
  end

  create_table "solid_queue_batch_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.bigint "batch_id", null: false
    t.datetime "created_at", null: false
    t.index ["batch_id"], name: "index_solid_queue_batch_executions_on_batch_id"
    t.index ["job_id"], name: "index_solid_queue_batch_executions_on_job_id", unique: true
  end

  create_table "solid_queue_batches", force: :cascade do |t|
    t.string "active_job_batch_id"
    t.string "description"
    t.text "on_finish"
    t.text "on_success"
    t.text "on_failure"
    t.text "metadata"
    t.integer "total_jobs", default: 0, null: false
    t.integer "completed_jobs", default: 0, null: false
    t.integer "failed_jobs", default: 0, null: false
    t.datetime "enqueued_at"
    t.datetime "finished_at"
    t.datetime "failed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["active_job_batch_id"], name: "index_solid_queue_batches_on_active_job_batch_id", unique: true
    t.index ["finished_at"], name: "index_solid_queue_batches_on_finished_at"
  end

  create_table "solid_queue_blocked_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.string "concurrency_key", null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.index ["concurrency_key", "priority", "job_id"], name: "index_solid_queue_blocked_executions_for_release"
    t.index ["expires_at", "concurrency_key"], name: "index_solid_queue_blocked_executions_for_maintenance"
    t.index ["job_id"], name: "index_solid_queue_blocked_executions_on_job_id", unique: true
  end

  create_table "solid_queue_claimed_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.bigint "process_id"
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_claimed_executions_on_job_id", unique: true
    t.index ["process_id", "job_id"], name: "index_solid_queue_claimed_executions_on_process_id_and_job_id"
  end

  create_table "solid_queue_failed_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.text "error"
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_failed_executions_on_job_id", unique: true
  end

  create_table "solid_queue_jobs", force: :cascade do |t|
    t.string "queue_name", null: false
    t.string "class_name", null: false
    t.text "arguments"
    t.integer "priority", default: 0, null: false
    t.string "active_job_id"
    t.datetime "scheduled_at"
    t.datetime "finished_at"
    t.string "concurrency_key"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "batch_id"
    t.index ["active_job_id"], name: "index_solid_queue_jobs_on_active_job_id"
    t.index ["batch_id"], name: "index_solid_queue_jobs_on_batch_id"
    t.index ["class_name"], name: "index_solid_queue_jobs_on_class_name"
    t.index ["finished_at"], name: "index_solid_queue_jobs_on_finished_at"
    t.index ["queue_name", "finished_at"], name: "index_solid_queue_jobs_for_filtering"
    t.index ["scheduled_at", "finished_at"], name: "index_solid_queue_jobs_for_alerting"
  end

  create_table "solid_queue_pauses", force: :cascade do |t|
    t.string "queue_name", null: false
    t.datetime "created_at", null: false
    t.index ["queue_name"], name: "index_solid_queue_pauses_on_queue_name", unique: true
  end

  create_table "solid_queue_processes", force: :cascade do |t|
    t.string "kind", null: false
    t.datetime "last_heartbeat_at", null: false
    t.bigint "supervisor_id"
    t.integer "pid", null: false
    t.string "hostname"
    t.text "metadata"
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.index ["last_heartbeat_at"], name: "index_solid_queue_processes_on_last_heartbeat_at"
    t.index ["name", "supervisor_id"], name: "index_solid_queue_processes_on_name_and_supervisor_id", unique: true
    t.index ["supervisor_id"], name: "index_solid_queue_processes_on_supervisor_id"
  end

  create_table "solid_queue_ready_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_ready_executions_on_job_id", unique: true
    t.index ["priority", "job_id"], name: "index_solid_queue_poll_all"
    t.index ["queue_name", "priority", "job_id"], name: "index_solid_queue_poll_by_queue"
  end

  create_table "solid_queue_recurring_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "task_key", null: false
    t.datetime "run_at", null: false
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_recurring_executions_on_job_id", unique: true
    t.index ["task_key", "run_at"], name: "index_solid_queue_recurring_executions_on_task_key_and_run_at", unique: true
  end

  create_table "solid_queue_recurring_tasks", force: :cascade do |t|
    t.string "key", null: false
    t.string "schedule", null: false
    t.string "command", limit: 2048
    t.string "class_name"
    t.text "arguments"
    t.string "queue_name"
    t.integer "priority", default: 0
    t.boolean "static", default: true, null: false
    t.text "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_solid_queue_recurring_tasks_on_key", unique: true
    t.index ["static"], name: "index_solid_queue_recurring_tasks_on_static"
  end

  create_table "solid_queue_scheduled_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.datetime "scheduled_at", null: false
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_scheduled_executions_on_job_id", unique: true
    t.index ["scheduled_at", "priority", "job_id"], name: "index_solid_queue_dispatch_all"
  end

  create_table "solid_queue_semaphores", force: :cascade do |t|
    t.string "key", null: false
    t.integer "value", default: 1, null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["expires_at"], name: "index_solid_queue_semaphores_on_expires_at"
    t.index ["key", "value"], name: "index_solid_queue_semaphores_on_key_and_value"
    t.index ["key"], name: "index_solid_queue_semaphores_on_key", unique: true
  end

  create_table "user_emails", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "email", limit: 254, null: false
    t.datetime "verified_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["email"], name: "index_user_emails_on_email", unique: true
    t.index ["user_id", "id"], name: "index_user_emails_on_user_id_and_id", unique: true
    t.index ["user_id"], name: "index_user_emails_on_user_id"
    t.check_constraint "(email::text COLLATE \"C\") ~ '^[a-z0-9!\#$%&''*+/=?^_`{|}~-]+([.][a-z0-9!\#$%&''*+/=?^_`{|}~-]+)*@[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?([.][a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?)+$'::text AND strpos(email::text, '@'::text) <= 65", name: "user_emails_email_format"
    t.check_constraint "NOT uuid_extract_version(id) IS DISTINCT FROM 4", name: "user_emails_id_uuid_v4"
  end

  create_table "user_phones", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "phone_number", limit: 16, null: false
    t.datetime "verified_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "verification_version", default: 0, null: false
    t.index ["user_id", "id"], name: "index_user_phones_on_user_id_and_id", unique: true
    t.index ["user_id"], name: "index_user_phones_on_user_id", unique: true
    t.check_constraint "(phone_number::text COLLATE \"C\") ~ '^[+][1-9][0-9]{1,14}$'::text", name: "user_phones_e164_format"
    t.check_constraint "NOT uuid_extract_version(id) IS DISTINCT FROM 4", name: "user_phones_id_uuid_v4"
    t.check_constraint "verification_version >= 0", name: "user_phones_verification_version"
  end

  create_table "user_sessions", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "token_digest", limit: 64, null: false
    t.string "csrf_token_digest", limit: 64, null: false
    t.datetime "authenticated_at", null: false
    t.datetime "last_seen_at", null: false
    t.datetime "expires_at", null: false
    t.datetime "revoked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["expires_at"], name: "index_user_sessions_on_expires_at"
    t.index ["revoked_at"], name: "index_user_sessions_on_revoked_at", where: "(revoked_at IS NOT NULL)"
    t.index ["token_digest"], name: "index_user_sessions_on_token_digest", unique: true
    t.index ["user_id"], name: "index_user_sessions_on_user_id"
    t.check_constraint "(token_digest::text COLLATE \"C\") ~ '^[0-9a-f]{64}$'::text AND (csrf_token_digest::text COLLATE \"C\") ~ '^[0-9a-f]{64}$'::text AND token_digest::text <> csrf_token_digest::text", name: "user_sessions_digests"
    t.check_constraint "NOT uuid_extract_version(id) IS DISTINCT FROM 4", name: "user_sessions_uuid_v4"
    t.check_constraint "last_seen_at >= authenticated_at AND expires_at > last_seen_at AND (revoked_at IS NULL OR revoked_at >= authenticated_at)", name: "user_sessions_chronology"
  end

  create_table "users", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", limit: 150, null: false
    t.datetime "adult_declared_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "password_digest", limit: 60
    t.string "registration_status", limit: 24, default: "incomplete", null: false
    t.datetime "registration_started_at"
    t.datetime "registration_completed_at"
    t.bigint "registration_version", default: 0, null: false
    t.check_constraint "(password_digest::text COLLATE \"C\") ~ '^[$]2[aby][$](0[4-9]|[12][0-9]|3[01])[$][./A-Za-z0-9]{53}$'::text", name: "users_password_digest_bcrypt"
    t.check_constraint "NOT uuid_extract_version(id) IS DISTINCT FROM 4", name: "users_id_uuid_v4"
    t.check_constraint "name::text ~ '[^[:space:]]'::text", name: "users_name_nonblank"
    t.check_constraint "registration_version >= 0 AND (registration_completed_at IS NULL AND (registration_status::text = 'incomplete'::text AND registration_started_at IS NULL AND registration_version = 0 OR registration_status::text = 'pending_verification'::text AND registration_started_at IS NOT NULL AND adult_declared_at IS NOT NULL AND adult_declared_at <= registration_started_at) OR registration_status::text = 'contacts_verified'::text AND registration_started_at IS NOT NULL AND adult_declared_at IS NOT NULL AND adult_declared_at <= registration_started_at AND registration_completed_at IS NOT NULL AND registration_completed_at >= registration_started_at AND password_digest IS NOT NULL)", name: "users_registration_state"
  end

  add_foreign_key "admin_audit_events", "admin_users", on_delete: :restrict
  add_foreign_key "admin_auth_contexts", "admin_mfa_credentials", column: ["admin_user_id", "credential_id"], primary_key: ["admin_user_id", "id"], name: "fk_admin_context_credential", on_delete: :restrict
  add_foreign_key "admin_auth_contexts", "admin_sessions", on_delete: :restrict
  add_foreign_key "admin_auth_contexts", "admin_users", on_delete: :restrict
  add_foreign_key "admin_mfa_codes", "admin_mfa_credentials", column: ["admin_user_id", "credential_id"], primary_key: ["admin_user_id", "id"], name: "fk_admin_code_credential", on_delete: :restrict
  add_foreign_key "admin_mfa_credentials", "admin_users", on_delete: :restrict
  add_foreign_key "admin_sessions", "admin_mfa_credentials", column: ["admin_user_id", "credential_id"], primary_key: ["admin_user_id", "id"], name: "fk_admin_session_credential", on_delete: :restrict
  add_foreign_key "admin_sessions", "admin_users", on_delete: :restrict
  add_foreign_key "capsule_covers", "capsules", on_delete: :restrict
  add_foreign_key "capsule_key_parameters", "capsules", on_update: :restrict, on_delete: :restrict
  add_foreign_key "capsule_operational_keys", "capsule_key_parameters", on_update: :restrict, on_delete: :restrict
  add_foreign_key "capsule_publications", "capsules", column: ["capsule_id", "currency"], primary_key: ["id", "currency"], name: "fk_capsule_publication_currency", on_delete: :restrict
  add_foreign_key "capsules", "admin_users", column: "created_by_admin_id", on_delete: :restrict
  add_foreign_key "capsules", "capsule_covers", column: ["id", "cover_id"], primary_key: ["capsule_id", "id"], name: "fk_capsule_current_cover", on_delete: :restrict
  add_foreign_key "contact_verification_challenges", "password_recovery_requests", column: ["user_id", "recovery_request_id", "purpose"], primary_key: ["user_id", "id", "kind"], name: "fk_challenge_recovery_owner", on_delete: :cascade
  add_foreign_key "contact_verification_challenges", "user_emails", column: ["user_id", "user_email_id"], primary_key: ["user_id", "id"], name: "fk_verification_owner_email", on_delete: :cascade
  add_foreign_key "contact_verification_challenges", "user_phones", column: ["user_id", "user_phone_id"], primary_key: ["user_id", "id"], name: "fk_verification_owner_phone", on_delete: :cascade
  add_foreign_key "contact_verification_challenges", "users", on_delete: :restrict
  add_foreign_key "customer_mfa_contexts", "customer_mfa_credentials", column: ["user_id", "credential_id"], primary_key: ["user_id", "id"], name: "fk_customer_mfa_context_owner", on_delete: :restrict
  add_foreign_key "customer_mfa_contexts", "users", on_delete: :restrict
  add_foreign_key "customer_mfa_credentials", "users", on_delete: :restrict
  add_foreign_key "customer_mfa_notifications", "user_emails", column: ["user_id", "user_email_id"], primary_key: ["user_id", "id"], name: "fk_customer_mfa_notice_owner", on_delete: :cascade
  add_foreign_key "customer_mfa_recovery_codes", "customer_mfa_credentials", column: ["user_id", "credential_id"], primary_key: ["user_id", "id"], name: "fk_customer_mfa_code_owner", on_delete: :restrict
  add_foreign_key "deposit_video_approvals", "deposit_video_processings", column: ["deposit_video_id", "deposit_video_processing_id", "content_version_id"], primary_key: ["deposit_video_id", "id", "output_version_id"], name: "fk_video_approval_processing", on_delete: :restrict
  add_foreign_key "deposit_video_approvals", "deposit_videos", on_delete: :restrict
  add_foreign_key "deposit_video_processings", "deposit_videos", on_delete: :restrict
  add_foreign_key "deposit_videos", "deposits", on_delete: :restrict
  add_foreign_key "deposits", "capsules", on_delete: :restrict
  add_foreign_key "deposits", "users", on_delete: :restrict
  add_foreign_key "encrypted_object_replicas", "encrypted_object_transfers", column: ["id", "selected_transfer_id"], primary_key: ["encrypted_object_replica_id", "id"], name: "encrypted_replica_selected_transfer", on_delete: :restrict
  add_foreign_key "encrypted_object_replicas", "encrypted_objects", on_delete: :restrict
  add_foreign_key "encrypted_object_transfers", "encrypted_object_replicas", on_delete: :restrict
  add_foreign_key "encrypted_objects", "capsules", on_delete: :restrict
  add_foreign_key "encrypted_objects", "deposits", column: ["deposit_id", "capsule_id"], primary_key: ["id", "capsule_id"], on_delete: :restrict
  add_foreign_key "encrypted_object_transfers", "encrypted_object_transfers", column: ["encrypted_object_replica_id", "replaces_transfer_id"], primary_key: ["encrypted_object_replica_id", "id"], name: "encrypted_repair_previous_transfer", on_delete: :restrict
  add_foreign_key "encrypted_storage_incidents", "encrypted_objects", on_delete: :restrict
  add_foreign_key "password_recovery_notifications", "password_recovery_requests", column: ["user_id", "recovery_request_id", "purpose"], primary_key: ["user_id", "id", "kind"], name: "fk_recovery_notice_request", on_delete: :cascade
  add_foreign_key "password_recovery_notifications", "user_emails", column: ["user_id", "user_email_id"], primary_key: ["user_id", "id"], name: "fk_recovery_notice_contact", on_delete: :cascade
  add_foreign_key "password_recovery_requests", "user_emails", column: ["user_id", "anchor_email_id"], primary_key: ["user_id", "id"], name: "fk_recovery_anchor_owner", on_delete: :cascade
  add_foreign_key "password_recovery_requests", "users", on_delete: :restrict
  add_foreign_key "personal_recovery_codes", "users", on_delete: :restrict
  add_foreign_key "registration_sessions", "users", on_delete: :restrict
  add_foreign_key "solid_queue_batch_executions", "solid_queue_batches", column: "batch_id", on_delete: :cascade
  add_foreign_key "solid_queue_batch_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_blocked_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_claimed_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_failed_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_ready_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_recurring_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_scheduled_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "user_emails", "users", on_delete: :restrict
  add_foreign_key "user_phones", "users", on_delete: :restrict
  add_foreign_key "user_sessions", "users", on_delete: :restrict
  execute <<~SQL
    CREATE VIEW public.public_capsules WITH (security_barrier = true, security_invoker = false) AS
     SELECT capsule.id,
        capsule.name,
        "left"(capsule.description, 4096) AS description,
        capsule.price_cents,
        capsule.currency,
        capsule.opening_date,
        capsule.state,
        cover.id AS cover_id
       FROM capsules capsule
         JOIN capsule_covers cover ON cover.id = capsule.cover_id AND cover.capsule_id = capsule.id
      WHERE capsule.state::text = ANY (ARRAY['published'::character varying::text, 'suspended'::character varying::text]);
  SQL

  execute <<~'SQL'
    CREATE OR REPLACE FUNCTION public.lock_capsule_for_deposit(uuid)
     RETURNS date
     LANGUAGE sql
     SECURITY DEFINER
     SET search_path TO 'pg_catalog', 'pg_temp'
    AS $function$
      SELECT opening_date FROM public.capsules
      WHERE id = $1 AND state = 'published'
      FOR SHARE
    $function$;
    REVOKE ALL ON FUNCTION public.lock_capsule_for_deposit(uuid) FROM PUBLIC;
  SQL

  execute <<~'SQL'
    CREATE OR REPLACE FUNCTION public.capsule_has_deposit_commitments(uuid)
     RETURNS boolean
     LANGUAGE sql
     STABLE SECURITY DEFINER
     SET search_path TO 'pg_catalog', 'pg_temp'
    AS $function$
      SELECT EXISTS (
        SELECT 1 FROM public.deposits WHERE capsule_id = $1 AND status <> 'draft'
      )
    $function$;
    REVOKE ALL ON FUNCTION public.capsule_has_deposit_commitments(uuid) FROM PUBLIC;
  SQL

  execute <<~'SQL'
    CREATE OR REPLACE FUNCTION public.capsule_has_crypto_history(uuid)
     RETURNS boolean
     LANGUAGE sql
     STABLE SECURITY DEFINER
     SET search_path TO 'pg_catalog', 'pg_temp'
    AS $function$
      SELECT EXISTS (
        SELECT 1 FROM public.admin_audit_events
        WHERE resource_kind = 'capsule' AND resource_id = $1 AND outcome = 'success'
          AND action IN ('capsule_parameters_created', 'capsule_parameters_backfilled', 'capsule_parameters_exported')
      )
    $function$;
    REVOKE ALL ON FUNCTION public.capsule_has_crypto_history(uuid) FROM PUBLIC;
  SQL

  execute <<~'SQL'
    CREATE OR REPLACE FUNCTION public.reject_capsule_identity_change()
     RETURNS trigger
     LANGUAGE plpgsql
     SET search_path TO 'pg_catalog', 'pg_temp'
    AS $function$
    BEGIN
      RAISE EXCEPTION 'Capsule cryptographic identity is immutable' USING ERRCODE = '23000';
    END;
    $function$;
    REVOKE ALL ON FUNCTION public.reject_capsule_identity_change() FROM PUBLIC;
  SQL

  execute "CREATE TRIGGER protect_capsule_custody_state BEFORE DELETE OR UPDATE OR TRUNCATE ON public.capsule_key_custody_states FOR EACH STATEMENT EXECUTE FUNCTION reject_capsule_identity_change()"
  execute "CREATE TRIGGER protect_capsule_operational_keys BEFORE DELETE OR UPDATE OR TRUNCATE ON public.capsule_operational_keys FOR EACH STATEMENT EXECUTE FUNCTION reject_capsule_identity_change()"
  execute "CREATE TRIGGER protect_capsule_parameters BEFORE DELETE OR UPDATE OR TRUNCATE ON public.capsule_key_parameters FOR EACH STATEMENT EXECUTE FUNCTION reject_capsule_identity_change()"
  execute "CREATE TRIGGER protect_capsule_uuid AFTER UPDATE ON public.capsules FOR EACH ROW WHEN ((old.id IS DISTINCT FROM new.id)) EXECUTE FUNCTION reject_capsule_identity_change()"


  execute Rails.root.join("db/encrypted-object-constraints.sql").read
  execute Rails.root.join("db/encrypted-integrity-constraints.sql").read
  execute "INSERT INTO encrypted_storage_controls(id) VALUES ('primary'), ('secondary'), ('scheduler')"

end
