#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source bin/dev-db-env

run="rf002-$(python3 -c 'import uuid; print(uuid.uuid4().hex)')"
export RAILS_ENV=development PORT=3000 STORAGE_TEST_IMAGE_TAG="$run"
test_image="capsule-storage-test:$run"
export STORAGE_PRIMARY_ACCESS_KEY_ID="primary-$run"
export STORAGE_SECONDARY_ACCESS_KEY_ID="secondary-$run"
export STORAGE_PRIMARY_SECRET_ACCESS_KEY="$(python3 -c 'import secrets; print(secrets.token_hex(24))')"
export STORAGE_SECONDARY_SECRET_ACCESS_KEY="$(python3 -c 'import secrets; print(secrets.token_hex(24))')"
export STORAGE_PRIMARY_ENDPOINT=http://storage-primary:8333 STORAGE_SECONDARY_ENDPOINT=http://storage-secondary:8333
export STORAGE_PRIMARY_REGION=us-east-1 STORAGE_SECONDARY_REGION=us-east-1

ruby_integration=false
if [[ ${1:-} == --ruby ]]; then
  ruby_integration=true
  export STORAGE_PRIMARY_BUCKET="capsule-rf003-${run#rf002-}" STORAGE_SECONDARY_BUCKET="capsule-rf003-${run#rf002-}"
  export STORAGE_CONNECT_TIMEOUT=2 STORAGE_READ_TIMEOUT=8 STORAGE_MAX_ATTEMPTS=2
elif [[ $# -ne 0 ]]; then
  echo "Uso: $0 [--ruby]" >&2
  exit 2
fi

ruby_phase() {
  local phase=$1 service=$2 index=$3 writer=$4 unavailable=${5:-}
  scaled exec -T --index "$index" -e RAILS_ENV=test -e STORAGE_S3_INTEGRATION=1 \
    -e "STORAGE_PHASE=$phase" -e "STORAGE_RUN_ID=$run" -e "STORAGE_WRITER=$writer" \
    -e "STORAGE_UNAVAILABLE=$unavailable" "$service" \
    bundle exec rspec spec/integration/storage/s3_spec.rb
}


compose=(docker compose --env-file .env.example -p "$run" -f compose.yaml)
base() { timeout 240 "${compose[@]}" "$@"; }
dev() { timeout 240 "${compose[@]}" -f compose.dev.yaml "$@"; }
scaled() {
  timeout 240 "${compose[@]}" -f compose.dev.yaml -f compose.replicas.yaml -f tests/storage/compose.yaml "$@"
}
s3() { scaled run --rm --no-deps storage-test "$@"; }

cleanup() {
  local status=$?
  if ! scaled down --volumes; then
    echo "Falha ao limpar o projeto descartável $run" >&2
    status=1
  fi
  if docker image inspect "$test_image" >/dev/null 2>&1; then
    timeout 20 docker image rm "$test_image" || status=1
  fi
  exit "$status"
}
trap cleanup EXIT

test "$(base config --services | sort | xargs)" = "app db worker"
test "$(dev config --services | sort | xargs)" = "app db storage-primary storage-secondary worker"
dev config --format json | python3 -c '
import json, sys
config = json.load(sys.stdin)
assert config["networks"]["storage"]["internal"]
for service in ("app", "worker"):
    spec = config["services"][service]
    assert set(spec["depends_on"]) == {"db"}
    assert "container_name" not in spec
for service in ("storage-primary", "storage-secondary"):
    spec = config["services"][service]
    assert not spec.get("ports") and not spec.get("privileged")
    assert set(spec["networks"]) == {"storage"}
    assert [(v["source"], v["target"]) for v in spec["volumes"]] == [(service + "-data", "/data")]
'
echo "Composições base e DEV isoladas"

base build app
base run --rm bootstrap
base run --rm migrate
base run --rm -e RAILS_ENV=test migrate
base up -d --wait --wait-timeout 90 app worker
base exec -T app ruby bin/check-http
scaled build storage-primary storage-test
scaled up -d --wait --wait-timeout 90 --scale app=2 --scale worker=2
for service in app worker; do
  test "$(scaled ps -q "$service" | wc -l)" -eq 2
done
for service in db storage-primary storage-secondary; do
  test "$(scaled ps -q "$service" | wc -l)" -eq 1
done

check_rails() {
  for index in 1 2; do
    address=$(scaled port --index "$index" app "$PORT")
    test "$(curl --max-time 5 -fsS "http://$address/api/v1/health/live")" = '{"status":"ok"}'
    test "$(curl --max-time 5 -fsS "http://$address/api/v1/health/ready")" = '{"status":"ok"}'
    scaled exec -T --index "$index" app bin/rails runner       'ActiveRecord::Base.connection_pool.with_connection { |db| abort unless db.select_value("SELECT current_database()") == "capsule_development" }'
    scaled exec -T --index "$index" worker bin/rails runner bin/check-worker.rb
  done
}

check_rails
for service in app worker; do
  for index in 1 2; do
    scaled exec -T --index "$index" "$service" ruby -rnet/http -rsocket -e '
      %w[storage-primary storage-secondary].each do |host|
        http = Net::HTTP.new(host, 8333, nil)
        http.open_timeout = http.read_timeout = 2
        abort "S3 indisponível para #{host}" unless http.get("/readyz").is_a?(Net::HTTPOK)
        [8080, 8888, 9333, 18888].each do |port|
          begin
            Socket.tcp(host, port, connect_timeout: 2) { abort "Porta interna acessível: #{port}" }
          rescue Errno::ECONNREFUSED
          end
        end
      end
    '
  done
done
echo "Duas APIs e dois workers saudáveis com PostgreSQL compartilhado e acesso apenas ao S3"
s3 exercise "$run"

if $ruby_integration; then
  scaled exec -T --index 1 app bin/rails storage:prepare_dev
  scaled exec -T --index 1 app bin/rails storage:prepare_dev
  ruby_phase write app 1 api &
  api_writer=$!
  ruby_phase write worker 2 worker &
  worker_writer=$!
  write_failed=0
  wait "$api_writer" || write_failed=1
  wait "$worker_writer" || write_failed=1
  test "$write_failed" -eq 0
  ruby_phase read app 2 worker
  ruby_phase read worker 1 api
fi

for store in primary secondary; do
  scaled stop "storage-$store"
  s3 outage "$run" "$store"
  if $ruby_integration; then ruby_phase outage app 2 api "$store"; fi
  scaled up -d --wait --wait-timeout 90 "storage-$store"
  s3 verify "$run"
  if $ruby_integration; then ruby_phase connectivity worker 1 api; fi
  echo "Indisponibilidade isolada de $store e recuperação aprovadas"
done

scaled stop storage-primary storage-secondary
s3 outage "$run" primary secondary
if $ruby_integration; then ruby_phase outage worker 1 api "primary secondary"; fi
check_rails
scaled up -d --wait --wait-timeout 90 storage-primary storage-secondary
s3 verify "$run"
if $ruby_integration; then ruby_phase read app 2 api; fi
echo "Indisponibilidade simultânea e recuperação aprovadas"

scaled restart storage-primary storage-secondary
scaled up -d --wait --wait-timeout 90 storage-primary storage-secondary
s3 verify "$run"
before=$(scaled ps -q storage-primary storage-secondary)
scaled up -d --force-recreate --wait --wait-timeout 90 storage-primary storage-secondary
after=$(scaled ps -q storage-primary storage-secondary)
test "$before" != "$after"
s3 verify "$run"
echo "Os objetos sobreviveram ao restart e à recriação dos dois containers"
if $ruby_integration; then ruby_phase divergence worker 1 api; fi
s3 repair "$run"
s3 delete "$run"
echo "DeleteObject e ausência dos objetos sintéticos confirmados"
