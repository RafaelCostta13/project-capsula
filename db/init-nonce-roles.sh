#!/usr/bin/env bash
set -euo pipefail

role_passwords=(NONCE_POSTGRES_PASSWORD NONCE_MIGRATE_PASSWORD NONCE_OPERATOR_PASSWORD NONCE_RESERVE_PASSWORD NONCE_READ_PASSWORD)
for secret in "${role_passwords[@]}"; do
  [[ -n ${!secret:-} ]] || { echo "Configure $secret" >&2; exit 1; }
  for compared in "${role_passwords[@]}"; do
    [[ $secret == "$compared" || ${!secret} != "${!compared}" ]] || { echo "Use senhas independentes" >&2; exit 1; }
  done
done
case "${NONCE_DB_NAME:-}" in
  capsule_nonces_development|capsule_nonces_test) ;;
  *) echo "Banco da autoridade inválido" >&2; exit 1 ;;
esac

export PGPASSWORD="$NONCE_POSTGRES_PASSWORD"
psql_args=(--no-psqlrc --host "$NONCE_DB_HOST" --port "${NONCE_DB_PORT:-5432}" --username postgres --set ON_ERROR_STOP=1)
psql "${psql_args[@]}" --dbname postgres <<'SQL'
\getenv nonce_database NONCE_DB_NAME
\getenv migrate_password NONCE_MIGRATE_PASSWORD
\getenv operator_password NONCE_OPERATOR_PASSWORD
\getenv reserve_password NONCE_RESERVE_PASSWORD
\getenv read_password NONCE_READ_PASSWORD

SELECT format('CREATE ROLE %I', role_name)
FROM unnest(ARRAY['capsule_nonce_migrate','capsule_nonce_operator','capsule_nonce_reserve','capsule_nonce_read']) AS role_name
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = role_name)
\gexec

ALTER ROLE capsule_nonce_migrate LOGIN NOSUPERUSER NOINHERIT NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS PASSWORD :'migrate_password';
ALTER ROLE capsule_nonce_operator LOGIN NOSUPERUSER NOINHERIT NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS PASSWORD :'operator_password';
ALTER ROLE capsule_nonce_reserve LOGIN NOSUPERUSER NOINHERIT NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS PASSWORD :'reserve_password';
ALTER ROLE capsule_nonce_read LOGIN NOSUPERUSER NOINHERIT NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS PASSWORD :'read_password';

SELECT format('CREATE DATABASE %I OWNER capsule_nonce_migrate', :'nonce_database')
WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = :'nonce_database')
\gexec

REVOKE ALL ON DATABASE postgres, template1 FROM PUBLIC;
REVOKE ALL ON DATABASE :"nonce_database" FROM PUBLIC;
GRANT CONNECT ON DATABASE :"nonce_database" TO capsule_nonce_operator, capsule_nonce_reserve, capsule_nonce_read;
SQL

psql "${psql_args[@]}" --dbname "$NONCE_DB_NAME" <<'SQL'
REVOKE ALL ON SCHEMA public FROM PUBLIC;
SQL
