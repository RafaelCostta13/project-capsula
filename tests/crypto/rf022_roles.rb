require "pg"

def verify_query(db, statement, denied: false)
  db.exec(statement)
  abort "Privilégio inesperado no ensaio RF022" if denied
rescue PG::InsufficientPrivilege
  raise unless denied
end

roles = { "capsule_crypto" => "CRYPTO_DB_PASSWORD", "capsule_admin" => "ADMIN_DB_PASSWORD",
  "capsule_public" => "PUBLIC_DB_PASSWORD", "capsule_worker" => "WORKER_DB_PASSWORD" }
roles.each do |role, password|
  PG.connect(host: ENV.fetch("DB_HOST", "db"), port: ENV.fetch("DB_PORT", "5432"),
    dbname: "capsule_development", user: role, password: ENV.fetch(password)) do |db|
    expected = [ role, role, "f", "f", "f", "f" ]
    actual = db.exec("SELECT current_user, session_user, rolsuper, rolcreatedb, rolcreaterole, rolbypassrls " \
      "FROM pg_roles WHERE rolname = current_user").values.first
    abort "Papel PostgreSQL incompatível" unless actual == expected

    crypto = role == "capsule_crypto"
    verify_query(db, "SELECT wrapped_key, key_identity FROM capsule_operational_keys WHERE false", denied: !crypto)
    verify_query(db, "SELECT * FROM capsule_key_custody_states WHERE false", denied: !crypto)
    next unless crypto

    verify_query(db, "SELECT id, status FROM deposits WHERE false")
    verify_query(db, "SELECT title FROM deposits WHERE false", denied: true)
    verify_query(db, "SELECT * FROM admin_users WHERE false", denied: true)
    verify_query(db, "SELECT * FROM solid_queue_jobs WHERE false")
    verify_query(db, "DELETE FROM solid_queue_jobs WHERE false", denied: true)
    verify_query(db, "UPDATE deposits SET title = NULL WHERE false", denied: true)
    verify_query(db, "DELETE FROM capsule_operational_keys WHERE false", denied: true)
    verify_query(db, "UPDATE capsule_operational_keys SET kek_id = 'synthetic' WHERE false", denied: true)
    verify_query(db, "SET ROLE capsule_migrate", denied: true)
  end
end

configuration = CapsuleCryptography::NonceConnection.new("reserve")
configuration.open do |db|
  verify_query(db, "SELECT * FROM nonce_authority.control", denied: true)
  verify_query(db, "UPDATE nonce_authority.capsule_nonce_states SET consumed_blocks = 0 WHERE false", denied: true)
  verify_query(db, "SET ROLE capsule_nonce_operator", denied: true)
end
puts "RF022: quatro papéis primários e papel de reserva conferidos"
