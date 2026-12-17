#!/usr/bin/env bash
set -euo pipefail

role_passwords=(POSTGRES_ADMIN_PASSWORD PUBLIC_DB_PASSWORD ADMIN_DB_PASSWORD WORKER_DB_PASSWORD MIGRATION_DB_PASSWORD PROVISION_DB_PASSWORD)
if [[ -n ${CUSTODY_DB_PASSWORD:-} ]]; then
  role_passwords+=(CUSTODY_DB_PASSWORD)
fi
if [[ -n ${STORAGE_DB_PASSWORD:-} ]]; then
  role_passwords+=(STORAGE_DB_PASSWORD)
fi
if [[ -n ${CRYPTO_DB_PASSWORD:-} ]]; then
  role_passwords+=(CRYPTO_DB_PASSWORD)
fi
for secret in "${role_passwords[@]}"; do
  if [[ -z ${!secret:-} ]]; then
    echo "Configure $secret para preparar o PostgreSQL" >&2
    exit 1
  fi
  for compared in "${role_passwords[@]}"; do
    if [[ $secret != "$compared" && ${!secret} == "${!compared}" ]]; then
      echo "Configure senhas independentes para os papéis do PostgreSQL" >&2
      exit 1
    fi
  done
done

export INTEGRITY_DB_PASSWORD="${INTEGRITY_DB_PASSWORD:-}"
export STORAGE_DB_PASSWORD="${STORAGE_DB_PASSWORD:-}"
export CRYPTO_DB_PASSWORD="${CRYPTO_DB_PASSWORD:-}"
export CUSTODY_DB_PASSWORD="${CUSTODY_DB_PASSWORD:-}"
export PGPASSWORD="$POSTGRES_ADMIN_PASSWORD"
psql_args=(--no-psqlrc --host db --port "${DB_PORT:-5432}" --username postgres --set ON_ERROR_STOP=1)
psql "${psql_args[@]}" --dbname postgres <<'SQL'
\getenv public_password PUBLIC_DB_PASSWORD
\getenv admin_password ADMIN_DB_PASSWORD
\getenv worker_password WORKER_DB_PASSWORD
\getenv migration_password MIGRATION_DB_PASSWORD
\getenv provision_password PROVISION_DB_PASSWORD
\getenv custody_password CUSTODY_DB_PASSWORD
\getenv crypto_password CRYPTO_DB_PASSWORD
\getenv storage_password STORAGE_DB_PASSWORD
\getenv integrity_password INTEGRITY_DB_PASSWORD

SELECT format('CREATE ROLE %I', role_name)
FROM (VALUES ('capsule_public'), ('capsule_admin'), ('capsule_worker'), ('capsule_migrate'), ('capsule_provision'), ('capsule_custody'), ('capsule_crypto'), ('capsule_storage'), ('capsule_integrity')) AS roles(role_name)
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = role_name)
\gexec

SELECT format('REVOKE %I FROM %I', granted.rolname, recipient.rolname)
FROM pg_auth_members membership
JOIN pg_roles granted ON granted.oid = membership.roleid
JOIN pg_roles recipient ON recipient.oid = membership.member
WHERE recipient.rolname IN ('capsule_public', 'capsule_admin', 'capsule_worker', 'capsule_migrate', 'capsule_provision', 'capsule_custody', 'capsule_crypto', 'capsule_storage', 'capsule_integrity')
\gexec

ALTER ROLE capsule_public LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOREPLICATION NOBYPASSRLS PASSWORD :'public_password';
ALTER ROLE capsule_admin LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOREPLICATION NOBYPASSRLS PASSWORD :'admin_password';
ALTER ROLE capsule_worker LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOREPLICATION NOBYPASSRLS PASSWORD :'worker_password';
ALTER ROLE capsule_migrate LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOREPLICATION NOBYPASSRLS PASSWORD :'migration_password';
ALTER ROLE capsule_provision LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOREPLICATION NOBYPASSRLS PASSWORD :'provision_password';

SELECT length(:'custody_password') > 0 AS custody_enabled \gset
\if :custody_enabled
ALTER ROLE capsule_custody LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOREPLICATION NOBYPASSRLS PASSWORD :'custody_password';
\else
ALTER ROLE capsule_custody NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOREPLICATION NOBYPASSRLS PASSWORD NULL;
\endif

SELECT length(:'crypto_password') > 0 AS crypto_enabled \gset
\if :crypto_enabled
ALTER ROLE capsule_crypto LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOREPLICATION NOBYPASSRLS PASSWORD :'crypto_password';
\else
ALTER ROLE capsule_crypto NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOREPLICATION NOBYPASSRLS PASSWORD NULL;
\endif

SELECT length(:'storage_password') > 0 AS storage_enabled \gset
\if :storage_enabled
ALTER ROLE capsule_storage LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOREPLICATION NOBYPASSRLS PASSWORD :'storage_password';
\else
ALTER ROLE capsule_storage NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOREPLICATION NOBYPASSRLS PASSWORD NULL;
\endif

SELECT length(:'integrity_password') > 0 AS integrity_enabled \gset
\if :integrity_enabled
ALTER ROLE capsule_integrity LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOREPLICATION NOBYPASSRLS PASSWORD :'integrity_password';
\else
ALTER ROLE capsule_integrity NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOREPLICATION NOBYPASSRLS PASSWORD NULL;
\endif

SELECT format('CREATE DATABASE %I OWNER capsule_migrate', name)
FROM (VALUES ('capsule_development'), ('capsule_test')) AS databases(name)
WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = name)
\gexec

ALTER DATABASE capsule_development OWNER TO capsule_migrate;
ALTER DATABASE capsule_test OWNER TO capsule_migrate;
REVOKE ALL ON DATABASE capsule_development, capsule_test FROM PUBLIC, capsule_public, capsule_admin, capsule_worker, capsule_provision, capsule_custody, capsule_crypto, capsule_storage, capsule_integrity;
GRANT CONNECT ON DATABASE capsule_development, capsule_test TO capsule_public, capsule_admin, capsule_worker, capsule_provision, capsule_custody, capsule_crypto, capsule_storage, capsule_integrity;
REVOKE ALL ON DATABASE postgres, template1 FROM PUBLIC, capsule_public, capsule_admin, capsule_worker, capsule_provision, capsule_custody, capsule_crypto, capsule_storage, capsule_integrity, capsule_migrate;
SQL

for database in capsule_development capsule_test; do
  psql "${psql_args[@]}" --dbname "$database" <<'SQL'
DO $$
DECLARE
  item record;
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'capsule_dev') THEN
    EXECUTE format('REVOKE ALL ON DATABASE %I FROM capsule_dev', current_database());
    FOR item IN SELECT c.relname, c.relkind
      FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace JOIN pg_roles r ON r.oid = c.relowner
      WHERE n.nspname = 'public' AND r.rolname = 'capsule_dev' AND c.relkind IN ('r', 'p', 'S')
      ORDER BY c.relkind <> 'r', c.relname
    LOOP
      EXECUTE format('ALTER %s public.%I OWNER TO capsule_migrate',
        CASE WHEN item.relkind = 'S' THEN 'SEQUENCE' ELSE 'TABLE' END, item.relname);
    END LOOP;
  END IF;
END $$;
ALTER SCHEMA public OWNER TO pg_database_owner;
REVOKE ALL ON SCHEMA public FROM PUBLIC, capsule_public, capsule_admin, capsule_worker, capsule_provision, capsule_custody, capsule_crypto, capsule_storage, capsule_integrity;
GRANT USAGE ON SCHEMA public TO capsule_public, capsule_admin, capsule_worker, capsule_provision, capsule_custody, capsule_crypto, capsule_storage, capsule_integrity;
SQL
done

psql "${psql_args[@]}" --dbname postgres <<'SQL'
SELECT 'ALTER ROLE capsule_dev NOLOGIN NOCREATEDB' WHERE EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'capsule_dev')
\gexec
SQL
