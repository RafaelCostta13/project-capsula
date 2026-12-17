#!/bin/sh
set -eu

: "${AWS_ACCESS_KEY_ID:?Configure a identidade S3 DEV}"
: "${AWS_SECRET_ACCESS_KEY:?Configure a senha S3 DEV}"

# Preserve o escopo da identidade do bucket de objetos DEV quando configurado.
if [ -n "${CAPSULE_OBJECT_BUCKET:-}" ]; then
  : "${CAPSULE_TEMPORARY_VIDEO_ACCESS_KEY_ID:=}"
  : "${CAPSULE_TEMPORARY_VIDEO_SECRET_ACCESS_KEY:=}"
  if [ "$CAPSULE_OBJECT_BUCKET" = capsule-dev-temporary-videos ]; then
    echo "Bucket reservado aos vídeos temporários" >&2
    exit 1
  fi
  if [ -n "$CAPSULE_TEMPORARY_VIDEO_ACCESS_KEY_ID$CAPSULE_TEMPORARY_VIDEO_SECRET_ACCESS_KEY" ]; then
    if [ -z "$CAPSULE_TEMPORARY_VIDEO_ACCESS_KEY_ID" ] || [ -z "$CAPSULE_TEMPORARY_VIDEO_SECRET_ACCESS_KEY" ] ||
      [ "$CAPSULE_TEMPORARY_VIDEO_ACCESS_KEY_ID" = "$AWS_ACCESS_KEY_ID" ] ||
      [ "$CAPSULE_TEMPORARY_VIDEO_SECRET_ACCESS_KEY" = "$AWS_SECRET_ACCESS_KEY" ]; then
      echo "Configure credenciais independentes para vídeos temporários" >&2
      exit 1
    fi
  fi
  : "${CAPSULE_VIDEO_VALIDATION_ACCESS_KEY_ID:=}"
  : "${CAPSULE_VIDEO_VALIDATION_SECRET_ACCESS_KEY:=}"
  if [ -n "$CAPSULE_VIDEO_VALIDATION_ACCESS_KEY_ID$CAPSULE_VIDEO_VALIDATION_SECRET_ACCESS_KEY" ]; then
    if [ -z "$CAPSULE_VIDEO_VALIDATION_ACCESS_KEY_ID" ] || [ -z "$CAPSULE_VIDEO_VALIDATION_SECRET_ACCESS_KEY" ] ||
      [ "$CAPSULE_VIDEO_VALIDATION_ACCESS_KEY_ID" = "$AWS_ACCESS_KEY_ID" ] ||
      [ "$CAPSULE_VIDEO_VALIDATION_SECRET_ACCESS_KEY" = "$AWS_SECRET_ACCESS_KEY" ] ||
      [ "$CAPSULE_VIDEO_VALIDATION_ACCESS_KEY_ID" = "$CAPSULE_TEMPORARY_VIDEO_ACCESS_KEY_ID" ] ||
      [ "$CAPSULE_VIDEO_VALIDATION_SECRET_ACCESS_KEY" = "$CAPSULE_TEMPORARY_VIDEO_SECRET_ACCESS_KEY" ]; then
      echo "Configure credenciais independentes para validação de vídeos" >&2
      exit 1
    fi
  fi
  : "${CAPSULE_VIDEO_PROCESSING_ACCESS_KEY_ID:=}"
  : "${CAPSULE_VIDEO_PROCESSING_SECRET_ACCESS_KEY:=}"
  if [ -n "$CAPSULE_VIDEO_PROCESSING_ACCESS_KEY_ID$CAPSULE_VIDEO_PROCESSING_SECRET_ACCESS_KEY" ]; then
    if [ -z "$CAPSULE_VIDEO_PROCESSING_ACCESS_KEY_ID" ] || [ -z "$CAPSULE_VIDEO_PROCESSING_SECRET_ACCESS_KEY" ] ||
      [ "$CAPSULE_VIDEO_PROCESSING_ACCESS_KEY_ID" = "$AWS_ACCESS_KEY_ID" ] ||
      [ "$CAPSULE_VIDEO_PROCESSING_SECRET_ACCESS_KEY" = "$AWS_SECRET_ACCESS_KEY" ] ||
      [ "$CAPSULE_VIDEO_PROCESSING_ACCESS_KEY_ID" = "$CAPSULE_TEMPORARY_VIDEO_ACCESS_KEY_ID" ] ||
      [ "$CAPSULE_VIDEO_PROCESSING_SECRET_ACCESS_KEY" = "$CAPSULE_TEMPORARY_VIDEO_SECRET_ACCESS_KEY" ] ||
      [ "$CAPSULE_VIDEO_PROCESSING_ACCESS_KEY_ID" = "$CAPSULE_VIDEO_VALIDATION_ACCESS_KEY_ID" ] ||
      [ "$CAPSULE_VIDEO_PROCESSING_SECRET_ACCESS_KEY" = "$CAPSULE_VIDEO_VALIDATION_SECRET_ACCESS_KEY" ]; then
      echo "Configure credenciais independentes para processamento de vídeos" >&2
      exit 1
    fi
  fi
  export CAPSULE_VIDEO_PROCESSING_ACCESS_KEY_ID CAPSULE_VIDEO_PROCESSING_SECRET_ACCESS_KEY
  : "${CAPSULE_VIDEO_ENCRYPTION_ACCESS_KEY_ID:=}"
  : "${CAPSULE_VIDEO_ENCRYPTION_SECRET_ACCESS_KEY:=}"
  if [ -n "$CAPSULE_VIDEO_ENCRYPTION_ACCESS_KEY_ID$CAPSULE_VIDEO_ENCRYPTION_SECRET_ACCESS_KEY" ]; then
    if [ -z "$CAPSULE_VIDEO_ENCRYPTION_ACCESS_KEY_ID" ] || [ -z "$CAPSULE_VIDEO_ENCRYPTION_SECRET_ACCESS_KEY" ]; then
      echo "Configure as duas credenciais de leitura RF022" >&2
      exit 1
    fi
    for access_key in "$AWS_ACCESS_KEY_ID" "$CAPSULE_TEMPORARY_VIDEO_ACCESS_KEY_ID" \
      "$CAPSULE_VIDEO_VALIDATION_ACCESS_KEY_ID" "$CAPSULE_VIDEO_PROCESSING_ACCESS_KEY_ID"; do
      if [ "$CAPSULE_VIDEO_ENCRYPTION_ACCESS_KEY_ID" = "$access_key" ]; then
        echo "Configure uma identidade S3 independente para RF022" >&2
        exit 1
      fi
    done
    for secret_key in "$AWS_SECRET_ACCESS_KEY" "$CAPSULE_TEMPORARY_VIDEO_SECRET_ACCESS_KEY" \
      "$CAPSULE_VIDEO_VALIDATION_SECRET_ACCESS_KEY" "$CAPSULE_VIDEO_PROCESSING_SECRET_ACCESS_KEY"; do
      if [ "$CAPSULE_VIDEO_ENCRYPTION_SECRET_ACCESS_KEY" = "$secret_key" ]; then
        echo "Configure uma senha S3 independente para RF022" >&2
        exit 1
      fi
    done
    unset access_key secret_key
  fi
  export CAPSULE_VIDEO_ENCRYPTION_ACCESS_KEY_ID CAPSULE_VIDEO_ENCRYPTION_SECRET_ACCESS_KEY
  : "${CAPSULE_RF023_SETUP_KEY:=}" "${CAPSULE_RF023_SETUP_SECRET:=}"
  : "${CAPSULE_RF023_READ_KEY:=}" "${CAPSULE_RF023_READ_SECRET:=}"
  : "${CAPSULE_RF023_WRITE_KEY:=}" "${CAPSULE_RF023_WRITE_SECRET:=}"
  export CAPSULE_RF023_SETUP_KEY CAPSULE_RF023_SETUP_SECRET
  export CAPSULE_RF023_READ_KEY CAPSULE_RF023_READ_SECRET CAPSULE_RF023_WRITE_KEY CAPSULE_RF023_WRITE_SECRET
  : "${CAPSULE_RF024_REPAIR_KEY:=}" "${CAPSULE_RF024_REPAIR_SECRET:=}"
  export CAPSULE_RF024_REPAIR_KEY CAPSULE_RF024_REPAIR_SECRET
  umask 077
  config_dir=$(mktemp -d)
  export CAPSULE_TEMPORARY_VIDEO_ACCESS_KEY_ID CAPSULE_TEMPORARY_VIDEO_SECRET_ACCESS_KEY
  export CAPSULE_VIDEO_VALIDATION_ACCESS_KEY_ID CAPSULE_VIDEO_VALIDATION_SECRET_ACCESS_KEY
  jq -ne '
    def rf023($name; $key; $secret; $actions):
      if $key == "" and $secret == "" then []
      elif $key == "" or $secret == "" then error("Credencial RF023 incompleta")
      else [{name: $name, credentials: [{accessKey: $key, secretKey: $secret}], actions: $actions}] end;
    { identities: [{name: "dev-objects",
    credentials: [{accessKey: env.AWS_ACCESS_KEY_ID, secretKey: env.AWS_SECRET_ACCESS_KEY}],
    actions: (["Admin", "Read", "Write", "List", "Tagging", "ReadAcp", "WriteAcp"] | map(. + ":" + env.CAPSULE_OBJECT_BUCKET))}] }
    | if env.CAPSULE_TEMPORARY_VIDEO_ACCESS_KEY_ID == "" then . else .identities += [{
      name: "dev-temporary-videos",
      credentials: [{accessKey: env.CAPSULE_TEMPORARY_VIDEO_ACCESS_KEY_ID, secretKey: env.CAPSULE_TEMPORARY_VIDEO_SECRET_ACCESS_KEY}],
      actions: ["Read:capsule-dev-temporary-videos", "Write:capsule-dev-temporary-videos"]
    }] end
    | if env.CAPSULE_VIDEO_VALIDATION_ACCESS_KEY_ID == "" then . else .identities += [{
      name: "dev-video-validation",
      credentials: [{accessKey: env.CAPSULE_VIDEO_VALIDATION_ACCESS_KEY_ID, secretKey: env.CAPSULE_VIDEO_VALIDATION_SECRET_ACCESS_KEY}],
      actions: ["Read:capsule-dev-temporary-videos"]
    }] end
    | if env.CAPSULE_VIDEO_PROCESSING_ACCESS_KEY_ID == "" then . else .identities += [{
      name: "dev-video-processing",
      credentials: [{accessKey: env.CAPSULE_VIDEO_PROCESSING_ACCESS_KEY_ID, secretKey: env.CAPSULE_VIDEO_PROCESSING_SECRET_ACCESS_KEY}],
      actions: ["Read:capsule-dev-temporary-videos/temporary/processed-videos/*", "Write:capsule-dev-temporary-videos/temporary/processed-videos/*"]
    }] end
    | if env.CAPSULE_VIDEO_ENCRYPTION_ACCESS_KEY_ID == "" then . else .identities += [{
      name: "dev-video-encryption",
      credentials: [{accessKey: env.CAPSULE_VIDEO_ENCRYPTION_ACCESS_KEY_ID, secretKey: env.CAPSULE_VIDEO_ENCRYPTION_SECRET_ACCESS_KEY}],
      actions: ["Read:capsule-dev-temporary-videos/temporary/videos/*", "Read:capsule-dev-temporary-videos/temporary/processed-videos/*"]
    }] end
    | .identities += (
      rf023("encrypted-setup"; env.CAPSULE_RF023_SETUP_KEY; env.CAPSULE_RF023_SETUP_SECRET;
        ["Admin:capsule-dev-encrypted", "Read:capsule-dev-encrypted", "Write:capsule-dev-encrypted", "List:capsule-dev-encrypted",
         "PutBucketPolicy:capsule-dev-encrypted"])
      + rf023("encrypted-reader"; env.CAPSULE_RF023_READ_KEY; env.CAPSULE_RF023_READ_SECRET;
        ["Read:capsule-dev-encrypted/encrypted/v1/*"])
      + (rf023("encrypted-writer"; env.CAPSULE_RF023_WRITE_KEY; env.CAPSULE_RF023_WRITE_SECRET;
        ["Read:capsule-dev-encrypted/encrypted/v1/*"]
        ) | .[] |= (. + {principalArn: "arn:aws:iam::000000000000:user/encrypted-writer"}))
      + (rf023("encrypted-repair"; env.CAPSULE_RF024_REPAIR_KEY; env.CAPSULE_RF024_REPAIR_SECRET;
        ["Read:capsule-dev-encrypted/encrypted/v1/*"]
        ) | .[] |= (. + {principalArn: "arn:aws:iam::000000000000:user/encrypted-repair"}))
    )
    | if env.CAPSULE_OBJECT_BUCKET == "capsule-dev-encrypted" then error("Bucket reservado ao RF023") else . end
    | [.identities[].credentials[]] as $credentials
    | if ($credentials | map(.accessKey) | unique | length) != ($credentials | length)
      or ($credentials | map(.secretKey) | unique | length) != ($credentials | length)
      then error("Configure credenciais S3 independentes") else . end
  ' > "$config_dir/s3.json"
  set -- "-s3.config=$config_dir/s3.json"
  unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY CAPSULE_TEMPORARY_VIDEO_ACCESS_KEY_ID CAPSULE_TEMPORARY_VIDEO_SECRET_ACCESS_KEY
  unset CAPSULE_VIDEO_VALIDATION_ACCESS_KEY_ID CAPSULE_VIDEO_VALIDATION_SECRET_ACCESS_KEY
  unset CAPSULE_VIDEO_PROCESSING_ACCESS_KEY_ID CAPSULE_VIDEO_PROCESSING_SECRET_ACCESS_KEY
  unset CAPSULE_VIDEO_ENCRYPTION_ACCESS_KEY_ID CAPSULE_VIDEO_ENCRYPTION_SECRET_ACCESS_KEY
  unset CAPSULE_RF023_SETUP_KEY CAPSULE_RF023_SETUP_SECRET CAPSULE_RF023_READ_KEY CAPSULE_RF023_READ_SECRET
  unset CAPSULE_RF023_WRITE_KEY CAPSULE_RF023_WRITE_SECRET CAPSULE_RF024_REPAIR_KEY CAPSULE_RF024_REPAIR_SECRET
fi

# Somente o S3 é acessível por outros containers. Master, filer e volume
# operam em loopback no mesmo namespace do SeaweedFS.
weed mini -dir=/data -ip=127.0.0.1 -ip.bind=127.0.0.1 -s3.port=8334 \
  -master.telemetry=false -webdav=false -admin.ui=false -admin.port.legacy=0 \
  -admin.allowInsecureBind=false -mq.broker=false -s3.iam=false \
  -s3.port.iceberg=0 -s3.port.lance=0 -s3.autoCreateBucket=false "$@" &
weed_pid=$!
socat TCP4-LISTEN:8333,reuseaddr,fork TCP4:127.0.0.1:8334 &
proxy_pid=$!

stop_children() {
  kill -TERM "$proxy_pid" "$weed_pid" 2>/dev/null || true
  wait "$proxy_pid" 2>/dev/null || true
  wait "$weed_pid" 2>/dev/null || true
}
trap 'stop_children; exit 0' TERM INT
status=0
wait -n "$weed_pid" "$proxy_pid" || status=$?
stop_children
exit "$status"
