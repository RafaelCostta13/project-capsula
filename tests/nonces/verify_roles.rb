require "pg"

roles = %w[migrate operator reserve read]
functions = {
  read: "status(uuid,text,uuid)", reserve: "reserve(uuid,uuid,text,bytea,uuid,bytea,integer,integer,text,bigint)",
  operator: "transition(uuid,uuid,text,bytea,text,uuid,text)"
}
roles.each do |role|
  login = "capsule_nonce_#{role}"
  PG.connect(host: ENV.fetch("NONCE_DB_HOST"), port: ENV.fetch("NONCE_DB_PORT"),
    dbname: ENV.fetch("NONCE_DB_NAME"), user: login, password: ENV.fetch("NONCE_#{role.upcase}_PASSWORD")) do |db|
    account = db.exec("SELECT current_user, session_user, rolsuper, rolcreatedb, rolcreaterole, rolbypassrls " \
      "FROM pg_roles WHERE rolname = current_user").first
    abort "Papel PostgreSQL inválido" unless account.values == [ login, login, "f", "f", "f", "f" ]

    functions.each do |owner, function|
      result = db.exec_params("SELECT has_function_privilege(current_user, $1, 'EXECUTE')",
        [ "nonce_authority.#{function}" ]).getvalue(0, 0)
      abort "Execução indevida na autoridade" unless (result == "t") == (role == "migrate" || role == owner.to_s)
    end
    next if role == "migrate"

    [ "UPDATE nonce_authority.capsule_nonce_states SET consumed_blocks = 0 WHERE false",
      "UPDATE nonce_authority.capsule_nonce_states SET policy_version = 2 WHERE false",
      "UPDATE nonce_authority.capsule_nonce_states SET key_identity = '' WHERE false",
      "UPDATE nonce_authority.control SET write_state = 'active' WHERE false",
      "DELETE FROM nonce_authority.capsule_nonce_states WHERE false", "TRUNCATE nonce_authority.capsule_nonce_states",
      "SET ROLE capsule_nonce_migrate" ].each do |sql|
      db.exec("BEGIN")
      begin
        db.exec(sql)
        abort "Permissão excessiva no papel #{login}"
      rescue PG::InsufficientPrivilege
        nil
      ensure
        db.exec("ROLLBACK")
      end
    end
    next if role == "operator"

    begin
      db.exec("SELECT key_identity FROM nonce_authority.capsule_nonce_states WHERE false")
      abort "Papel #{login} pode ler identidade HMAC"
    rescue PG::InsufficientPrivilege
      nil
    end
  end
end
puts "RF021: autoridade estrutural, operador, reserva e leitura verificados com logins reais"
