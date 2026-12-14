require "pg"

roles = {
  "capsule_public" => "PUBLIC_DB_PASSWORD", "capsule_admin" => "ADMIN_DB_PASSWORD",
  "capsule_worker" => "WORKER_DB_PASSWORD", "capsule_provision" => "PROVISION_DB_PASSWORD",
  "capsule_migrate" => "MIGRATION_DB_PASSWORD"
}
administrative = %w[admin_users admin_sessions admin_mfa_credentials admin_mfa_codes admin_auth_contexts admin_audit_events admin_rate_limits]

connect = lambda do |role, variable|
  PG.connect(host: ENV.fetch("DB_HOST", "db"), port: ENV.fetch("DB_PORT", "5432"),
    dbname: ENV.fetch("RF010_DATABASE", "capsule_test"), user: role, password: ENV.fetch(variable))
end

def isolated_query(db, statement, denied: false, read_only_view: false)
  db.exec("BEGIN")
  begin
    db.exec(statement)
    raise "Consulta indevidamente autorizada: #{statement}" if denied
  rescue PG::InsufficientPrivilege
    raise unless denied
  rescue PG::ObjectNotInPrerequisiteState
    raise unless denied && read_only_view
  ensure
    db.exec("ROLLBACK")
  end
end

roles.each do |role, variable|
  connection = connect.call(role, variable)
  row = connection.exec("SELECT current_user, session_user, rolsuper, rolcreatedb, rolcreaterole, rolbypassrls FROM pg_roles WHERE rolname = current_user").first
  abort "Papel inesperado" unless row.values_at("current_user", "session_user") == [ role, role ]
  abort "Papel com poderes indevidos" unless row.values_at("rolsuper", "rolcreatedb", "rolcreaterole", "rolbypassrls").all? { |flag| flag == "f" }

  unless role == "capsule_migrate"
    denied = role != "capsule_admin"
    isolated_query(connection, "SELECT * FROM capsule_key_parameters LIMIT 0", denied:)
    isolated_query(connection, "INSERT INTO capsule_key_parameters " \
      "(capsule_id, environment, master_id, salt, crypto_version, key_generation, created_at) " \
      "SELECT gen_random_uuid(), 'DEV', 'rf019-test', decode(repeat('00', 32), 'hex'), 1, 1, now() WHERE false", denied:)
    isolated_query(connection, "INSERT INTO capsule_key_parameters (id) SELECT gen_random_uuid() WHERE false", denied: true)
    %w[id capsule_id environment master_id salt crypto_version key_generation created_at].each do |column|
      isolated_query(connection, "UPDATE capsule_key_parameters SET #{column} = #{column} WHERE false", denied: true)
    end
    isolated_query(connection, "DELETE FROM capsule_key_parameters WHERE false", denied: true)
    isolated_query(connection, "TRUNCATE capsule_key_parameters", denied: true)
    isolated_query(connection, "SELECT public.capsule_has_crypto_history(gen_random_uuid())", denied:)
  end

  if role == "capsule_migrate"
    view = connection.exec("SELECT viewowner FROM pg_views WHERE schemaname = 'public' AND viewname = 'public_capsules'").first
    abort "Proprietário inesperado da projeção" unless view&.fetch("viewowner") == role
    view_options = connection.exec("SELECT reloptions FROM pg_class WHERE oid = 'public.public_capsules'::regclass").first
    abort "Projeção sem barreira esperada" unless view_options.fetch("reloptions").include?("security_barrier=true")
    isolated_query(connection, "SELECT id FROM public_capsules LIMIT 0")
    isolated_query(connection, "CREATE TABLE public.rf010_acl_probe (id integer)")
    connection.exec("BEGIN")
    connection.exec("CREATE TABLE public.rf010_acl_probe (id integer)")
    connection.exec("CREATE FUNCTION public.rf010_acl_probe() RETURNS integer LANGUAGE sql AS 'SELECT 1'")
    (roles.keys - [ role ]).each do |operational|
      rows = connection.exec_params("SELECT has_table_privilege($1, 'public.rf010_acl_probe', 'SELECT') AS read, " \
        "has_function_privilege($1, 'public.rf010_acl_probe()', 'EXECUTE') AS invoke", [ operational ]).first
      abort "O objeto futuro recebeu permissões operacionais" unless rows.values_at("read", "invoke") == %w[f f]
    end
    connection.exec("ROLLBACK")
  else
    isolated_query(connection, "CREATE TABLE public.rf010_acl_probe (id integer)", denied: true)
    isolated_query(connection, "CREATE TEMP TABLE rf010_acl_probe (id integer)", denied: true)
    isolated_query(connection, "ALTER TABLE public.admin_users ADD COLUMN rf010 integer", denied: true)
    isolated_query(connection, "SET LOCAL ROLE capsule_migrate", denied: true)
    isolated_query(connection, "UPDATE admin_audit_events SET outcome = 'success' WHERE false", denied: true)
    isolated_query(connection, "DELETE FROM admin_audit_events WHERE false", denied: true)
    isolated_query(connection, "TRUNCATE admin_audit_events", denied: true)
  end

  if %w[capsule_public capsule_worker].include?(role)
    administrative.each do |table|
      isolated_query(connection, "SELECT * FROM #{table} LIMIT 0", denied: true)
      rights = connection.exec_params("SELECT has_table_privilege(current_user, $1, 'INSERT,UPDATE,DELETE,TRUNCATE') AS write", [ table ]).first
      abort "Escrita administrativa indevida" unless rights["write"] == "f"
    end
    isolated_query(connection, "SELECT id FROM user_emails WHERE false FOR UPDATE")
    isolated_query(connection, "SELECT id FROM solid_queue_jobs LIMIT 0")
  elsif %w[capsule_admin capsule_provision].include?(role)
    %w[users user_sessions customer_mfa_credentials password_recovery_requests solid_queue_jobs authentication_rate_limits].each do |table|
      isolated_query(connection, "SELECT * FROM #{table} LIMIT 0", denied: true)
    end
    isolated_query(connection, "SELECT id FROM admin_users WHERE false FOR UPDATE")
    isolated_query(connection, "INSERT INTO admin_audit_events(actor_kind,origin,action,outcome,correlation_id,created_at) " \
      "VALUES ('operator','provision','acl_probe','success',gen_random_uuid(),CURRENT_TIMESTAMP) RETURNING id")
  end
  if role == "capsule_admin"
    isolated_query(connection, "SELECT * FROM capsules LIMIT 0")
    isolated_query(connection, "INSERT INTO capsules(created_by_admin_id,name,price_cents,currency,lock_version,created_at,updated_at) " \
      "SELECT id,'Prova sintética',1,'BRL',0,CURRENT_TIMESTAMP,CURRENT_TIMESTAMP FROM admin_users LIMIT 1 RETURNING id")
    isolated_query(connection, "UPDATE capsules SET name = 'Prova sintética', opening_date = CURRENT_DATE, currency = 'BRL', " \
      "price_cents = 1, description = NULL, lock_version = lock_version + 1, updated_at = CURRENT_TIMESTAMP WHERE false")
    %w[id created_by_admin_id created_at].each do |column|
      isolated_query(connection, "UPDATE capsules SET #{column} = #{column} WHERE false", denied: true)
      isolated_query(connection, "INSERT INTO capsules(#{column}) SELECT #{column} FROM capsules WHERE false", denied: true) unless
        %w[created_by_admin_id created_at].include?(column)
    end
    isolated_query(connection, "UPDATE capsules SET state = 'suspended', cover_id = NULL WHERE false")
    isolated_query(connection, "INSERT INTO capsules(state) SELECT 'draft' WHERE false", denied: true)
    isolated_query(connection, "DELETE FROM capsules WHERE false", denied: true)
    isolated_query(connection, "SELECT * FROM capsule_publications LIMIT 0")
    isolated_query(connection, "SELECT * FROM capsule_covers LIMIT 0")
    isolated_query(connection, "UPDATE capsule_publications SET published_at = CURRENT_TIMESTAMP WHERE false", denied: true)
    isolated_query(connection, "DELETE FROM capsule_publications WHERE false", denied: true)
    isolated_query(connection, "UPDATE capsule_covers SET width = width WHERE false", denied: true)
    isolated_query(connection, "DELETE FROM capsule_covers WHERE false", denied: true)
    isolated_query(connection, "SELECT field_changes FROM admin_audit_events LIMIT 0", denied: true)
  elsif role != "capsule_migrate"
    %w[capsule_publications capsule_covers].each do |table|
      isolated_query(connection, "SELECT * FROM #{table} LIMIT 0", denied: true)
    end
    isolated_query(connection, "SELECT * FROM capsules LIMIT 0", denied: true)
    isolated_query(connection, "INSERT INTO capsules(name) SELECT 'Prova sintética' WHERE false", denied: true)
    isolated_query(connection, "UPDATE capsules SET name = 'Prova sintética' WHERE false", denied: true)
    isolated_query(connection, "DELETE FROM capsules WHERE false", denied: true)
  end
  if role == "capsule_public"
    projection = connection.exec("SELECT * FROM public_capsules LIMIT 0").fields
    abort "Colunas inesperadas na projeção" unless projection == %w[id name description price_cents currency opening_date
      state cover_id]
    unexpected = connection.exec("SELECT id FROM public_capsules WHERE state NOT IN ('published', 'suspended') LIMIT 1")
    abort "Projeção expõe estado oculto" unless unexpected.ntuples.zero?

    acl = connection.exec(<<~SQL).first
      SELECT has_table_privilege(current_user, 'public_capsules', 'INSERT,UPDATE,DELETE,TRUNCATE') AS table_write,
        has_any_column_privilege(current_user, 'public_capsules', 'INSERT,UPDATE,REFERENCES') AS column_write
    SQL
    abort "A projeção pública recebeu grant de escrita" unless acl.values_at("table_write", "column_write") == %w[f f]
    isolated_query(connection, "INSERT INTO public_capsules(name) SELECT 'Não autorizado' WHERE false", denied: true, read_only_view: true)
    isolated_query(connection, "UPDATE public_capsules SET name = 'Não autorizado' WHERE false", denied: true, read_only_view: true)
    isolated_query(connection, "DELETE FROM public_capsules WHERE false", denied: true, read_only_view: true)
  elsif role != "capsule_migrate"
    isolated_query(connection, "SELECT * FROM public_capsules LIMIT 0", denied: true)
  end
  if role == "capsule_public"
    isolated_query(connection, "SELECT * FROM deposits LIMIT 0")
    isolated_query(connection, "INSERT INTO deposits(user_id, capsule_id, title, created_at, updated_at) " \
      "SELECT id, gen_random_uuid(), 'Título sintético', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP FROM users WHERE false RETURNING id, status")
    isolated_query(connection, "UPDATE deposits SET title = NULL, updated_at = CURRENT_TIMESTAMP WHERE false")
    %w[id user_id capsule_id status created_at].each do |column|
      isolated_query(connection, "UPDATE deposits SET #{column} = #{column} WHERE false", denied: true)
    end
    %w[id status].each do |column|
      isolated_query(connection, "INSERT INTO deposits(#{column}) SELECT #{column} FROM deposits WHERE false", denied: true)
    end
    isolated_query(connection, "DELETE FROM deposits WHERE false", denied: true)
    isolated_query(connection, "SELECT id FROM capsules WHERE false FOR SHARE", denied: true)
    isolated_query(connection, "SELECT public.lock_capsule_for_deposit(gen_random_uuid())")
    isolated_query(connection, "SELECT id FROM deposits WHERE false FOR NO KEY UPDATE")
    isolated_query(connection, "SELECT * FROM deposit_videos LIMIT 0")
    isolated_query(connection, "INSERT INTO deposit_videos(id, deposit_id, storage_key, byte_size, content_type, status, " \
      "uploaded_at, expires_at, created_at, updated_at) SELECT id, deposit_id, storage_key, byte_size, content_type, status, " \
      "uploaded_at, expires_at, created_at, updated_at FROM deposit_videos WHERE false RETURNING id")
    isolated_query(connection, "INSERT INTO deposit_videos(duration_ms) SELECT 1 WHERE false", denied: true)
    isolated_query(connection, "DELETE FROM deposit_videos WHERE false")
    isolated_query(connection, "UPDATE deposit_videos SET status = 'validation_failed', validation_job_id = NULL, " \
      "validation_requested_at = CURRENT_TIMESTAMP, validation_error_code = 'validation_interrupted' WHERE false")
    isolated_query(connection, "UPDATE deposit_videos SET duration_ms = 1 WHERE false", denied: true)
    isolated_query(connection, "SELECT job_id FROM solid_queue_failed_executions LIMIT 0")
    isolated_query(connection, "SELECT error FROM solid_queue_failed_executions LIMIT 0", denied: true)
    isolated_query(connection, "UPDATE deposit_videos SET expires_at = CURRENT_TIMESTAMP WHERE false", denied: true)
    isolated_query(connection, "TRUNCATE deposit_videos", denied: true)
  elsif role != "capsule_migrate"
    isolated_query(connection, "SELECT * FROM deposits LIMIT 0", denied: true)
    isolated_query(connection, "INSERT INTO deposits(title) SELECT 'Título sintético' WHERE false", denied: true)
    isolated_query(connection, "UPDATE deposits SET title = NULL WHERE false", denied: true)
    isolated_query(connection, "DELETE FROM deposits WHERE false", denied: true)
    isolated_query(connection, "SELECT public.lock_capsule_for_deposit(gen_random_uuid())", denied: role != "capsule_worker")
    isolated_query(connection, "SELECT * FROM deposit_videos LIMIT 0", denied: role != "capsule_worker")
    isolated_query(connection, "INSERT INTO deposit_videos(id) SELECT gen_random_uuid() WHERE false", denied: true)
    isolated_query(connection, "UPDATE deposit_videos SET expires_at = CURRENT_TIMESTAMP WHERE false", denied: true)
    isolated_query(connection, "DELETE FROM deposit_videos WHERE false", denied: true)
  end
  unless role == "capsule_migrate"
    isolated_query(connection, "SELECT * FROM deposit_video_processings LIMIT 0", denied: !%w[capsule_public capsule_worker].include?(role))
    isolated_query(connection, "INSERT INTO deposit_video_processings(id, deposit_video_id, video_profile, operation, status, " \
      "processing_job_id, requested_at, created_at, updated_at) SELECT id, deposit_video_id, video_profile, operation, status, " \
      "processing_job_id, requested_at, created_at, updated_at FROM deposit_video_processings WHERE false RETURNING id",
      denied: role != "capsule_public")
    isolated_query(connection, "UPDATE deposit_video_processings SET output_duration_ms = 1000 WHERE false", denied: role != "capsule_worker")
    isolated_query(connection, "DELETE FROM deposit_video_processings WHERE false", denied: role != "capsule_public")
    %w[id deposit_video_id video_profile created_at].each do |column|
      isolated_query(connection, "UPDATE deposit_video_processings SET #{column} = #{column} WHERE false", denied: true)
    end
  end
  unless role == "capsule_migrate"
    isolated_query(connection, "SELECT * FROM deposit_video_approvals LIMIT 0", denied: role != "capsule_public")
    isolated_query(connection, "INSERT INTO deposit_video_approvals SELECT * FROM deposit_video_approvals WHERE false",
      denied: role != "capsule_public")
    isolated_query(connection, "DELETE FROM deposit_video_approvals WHERE false", denied: role != "capsule_public")
    isolated_query(connection, "UPDATE deposit_video_approvals SET content_sha256 = content_sha256 WHERE false", denied: true)
    isolated_query(connection, "UPDATE deposit_videos SET original_storage_status = 'discard_pending' WHERE false",
      denied: role != "capsule_public")
    isolated_query(connection, "UPDATE deposit_videos SET content_sha256 = NULL WHERE false", denied: role != "capsule_worker")
    isolated_query(connection, "UPDATE deposit_video_processings SET output_sha256 = NULL, output_version_id = NULL WHERE false",
      denied: role != "capsule_worker")
  end
  if role == "capsule_worker"
    isolated_query(connection, "SELECT id, status, capsule_id FROM deposits LIMIT 0")
    isolated_query(connection, "SELECT title FROM deposits LIMIT 0", denied: true)
    isolated_query(connection, "UPDATE deposit_videos SET status = 'validated', duration_ms = 1000, " \
      "validated_at = CURRENT_TIMESTAMP, validation_job_id = NULL WHERE false")
    %w[id deposit_id storage_key byte_size content_type uploaded_at expires_at validation_requested_at].each do |column|
      isolated_query(connection, "UPDATE deposit_videos SET #{column} = NULL WHERE false", denied: true)
    end
    isolated_query(connection, "TRUNCATE deposit_videos", denied: true)
  end
  unless role == "capsule_migrate"
    isolated_query(connection, "SELECT public.capsule_has_deposit_commitments(gen_random_uuid())", denied: role != "capsule_admin")
  end
  connection.close
end
puts "Cinco papéis verificados: DDL e SET ROLE bloqueados, domínio administrativo, fila e depósitos isolados, auditoria append-only, objetos futuros fechados e grants de cápsulas restritos."
