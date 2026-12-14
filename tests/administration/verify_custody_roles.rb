require "pg"

def verify_query(db, statement, denied: false)
  db.exec("BEGIN")
  db.exec(statement)
  raise "Privilégio inesperado: #{statement}" if denied
rescue PG::InsufficientPrivilege
  raise unless denied
ensure
  db.exec("ROLLBACK")
end

roles = {
  "capsule_admin" => "ADMIN_DB_PASSWORD", "capsule_custody" => "CUSTODY_DB_PASSWORD",
  "capsule_public" => "PUBLIC_DB_PASSWORD", "capsule_worker" => "WORKER_DB_PASSWORD",
  "capsule_provision" => "PROVISION_DB_PASSWORD"
}
roles.each do |role, password|
  PG.connect(host: ENV.fetch("DB_HOST", "db"), port: ENV.fetch("DB_PORT", "5432"),
    dbname: ENV.fetch("RF010_DATABASE", "capsule_development"), user: role, password: ENV.fetch(password)) do |db|
    roles_seen = db.exec("SELECT current_user, session_user, rolsuper, rolcreatedb, rolcreaterole, rolbypassrls " \
      "FROM pg_roles WHERE rolname = current_user").first
    unless roles_seen.values == [ role, role, "f", "f", "f", "f" ]
      abort "Papel de conexão incompatível"
    end

    custody = role == "capsule_custody"
    verify_query(db, "SELECT capsule_key_parameter_id, created_at FROM capsule_operational_keys WHERE false",
      denied: !custody && role != "capsule_admin")
    verify_query(db, "SELECT wrapped_key, key_identity FROM capsule_operational_keys WHERE false", denied: !custody)
    verify_query(db, "SELECT * FROM capsule_key_custody_states WHERE false", denied: !custody)
    verify_query(db, "INSERT INTO capsule_operational_keys " \
      "(capsule_key_parameter_id, wrapped_key, key_identity, kek_id, wrap_algorithm, wrap_format_version, created_at) " \
      "SELECT gen_random_uuid(), ''::bytea, ''::bytea, 'test', 'AES-256-KWP', 1, CURRENT_TIMESTAMP WHERE false RETURNING id",
      denied: !custody)
    verify_query(db, "UPDATE capsule_operational_keys SET kek_id = 'other' WHERE false", denied: true)
    verify_query(db, "DELETE FROM capsule_operational_keys WHERE false", denied: true)
    verify_query(db, "TRUNCATE capsule_operational_keys", denied: true)
    verify_query(db, "UPDATE capsule_key_custody_states SET kek_id = 'other' WHERE false", denied: true)
    verify_query(db, "DELETE FROM capsule_key_custody_states WHERE false", denied: true)
    verify_query(db, "TRUNCATE capsule_key_custody_states", denied: true)
    verify_query(db, "SET LOCAL ROLE capsule_migrate", denied: true)
    next unless custody

    verify_query(db, "SELECT * FROM capsule_key_parameters WHERE false")
    verify_query(db, "SELECT id FROM admin_auth_contexts WHERE false FOR UPDATE")
    verify_query(db, "SELECT secret_ciphertext FROM admin_auth_contexts WHERE false", denied: true)
    verify_query(db, "SELECT secret_ciphertext FROM admin_mfa_credentials WHERE false", denied: true)
    verify_query(db, "SELECT * FROM admin_mfa_codes WHERE false", denied: true)
    verify_query(db, "SELECT * FROM users WHERE false", denied: true)
    verify_query(db, "SELECT * FROM deposits WHERE false", denied: true)
    verify_query(db, "SELECT * FROM deposit_videos WHERE false", denied: true)
    verify_query(db, "SELECT * FROM solid_queue_jobs WHERE false", denied: true)
    verify_query(db, "SELECT field_changes FROM admin_audit_events WHERE false", denied: true)
  end
end
puts "RF020: privilégios de custódia verificados pelos cinco logins operacionais"
