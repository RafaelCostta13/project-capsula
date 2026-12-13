import hashlib
import os
import random
import re
import sys

import boto3
from botocore import UNSIGNED
from botocore.config import Config
from botocore.exceptions import ClientError, EndpointConnectionError

BUCKET = "capsule-dev-infrastructure-test"
STORES = ("primary", "secondary")
SIZES = {"small": 1024, "large": 40 * 1024 * 1024}


def client(store, identity=None):
    endpoint = os.environ[f"STORAGE_{store.upper()}_ENDPOINT"]
    if endpoint != f"http://storage-{store}:8333":
        raise ValueError("Use exclusivamente os endpoints internos do Compose DEV")
    identity = (identity or store).upper()
    return boto3.client(
        "s3",
        endpoint_url=endpoint,
        region_name=os.environ[f"STORAGE_{store.upper()}_REGION"],
        aws_access_key_id=os.environ.get(f"STORAGE_{identity}_ACCESS_KEY_ID", "invalid-dev-id"),
        aws_secret_access_key=os.environ.get(f"STORAGE_{identity}_SECRET_ACCESS_KEY", "invalid-dev-secret"),
        config=Config(
            signature_version=UNSIGNED if identity == "ANONYMOUS" else "s3v4",
            s3={"addressing_style": "path"},
            connect_timeout=2,
            read_timeout=20,
            retries={"total_max_attempts": 1},
            request_checksum_calculation="when_required",
            response_checksum_validation="when_required",
        ),
    )


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def expect_http(operation, status, description):
    try:
        operation()
    except ClientError as error:
        require(error.response["ResponseMetadata"]["HTTPStatusCode"] == status, description)
    else:
        raise RuntimeError(f"{description}: operação aceita")


def buckets():
    for store in STORES:
        s3 = client(store)
        try:
            s3.head_bucket(Bucket=BUCKET)
        except ClientError as error:
            if error.response["ResponseMetadata"]["HTTPStatusCode"] != 404:
                raise
            s3.create_bucket(Bucket=BUCKET)
        s3.head_bucket(Bucket=BUCKET)


def object_key(run, kind):
    return f"{run}/{kind}.bin"


def payload(run, kind):
    return random.Random(object_key(run, kind)).randbytes(SIZES[kind])


def read(s3, key):
    with s3.get_object(Bucket=BUCKET, Key=key)["Body"] as stream:
        return stream.read()


def digest(data):
    return hashlib.sha256(data).digest()


def verify(store, run, kind):
    expected = digest(payload(run, kind))
    require(digest(read(client(store), object_key(run, kind))) == expected,
            f"{store}: SHA-256 divergente para {kind}")


def exercise(run):
    buckets()
    buckets()
    for kind in SIZES:
        key = object_key(run, kind)
        body = payload(run, kind)
        digest_before_upload = digest(body)
        client("primary").put_object(Bucket=BUCKET, Key=key, Body=body)
        if kind == "small":
            secondary = client("secondary")
            expect_http(lambda: secondary.head_object(Bucket=BUCKET, Key=key), 404,
                        "Gravação primária apareceu no secundário")
        client("secondary").put_object(Bucket=BUCKET, Key=key, Body=body)
        for store in STORES:
            s3 = client(store)
            head = s3.head_object(Bucket=BUCKET, Key=key)
            require(head["ContentLength"] == SIZES[kind], f"{store}: tamanho incorreto")
            require(digest(read(s3, key)) == digest_before_upload, f"{store}: SHA-256 após gravação")
            listing = s3.list_objects_v2(Bucket=BUCKET, Prefix=key)
            require([item["Key"] for item in listing.get("Contents", [])] == [key],
                    f"{store}: resultado incorreto em ListObjectsV2")
        print(f"SHA-256 confirmado nos dois storages para {kind} ({SIZES[kind]} bytes)")

    key = object_key(run, "small")
    for store, other in (STORES, STORES[::-1]):
        for identity in ("anonymous", "invalid", other):
            s3 = client(store, identity)
            expect_http(lambda: read(s3, key), 403, f"{store}: leitura indevida com {identity}")
            expect_http(lambda: s3.list_objects_v2(Bucket=BUCKET), 403,
                        f"{store}: listagem indevida com {identity}")
            expect_http(lambda: s3.put_object(Bucket=BUCKET, Key=key, Body=b"invalid"), 403,
                        f"{store}: gravação indevida com {identity}")
    print("Acesso anônimo, credencial inválida e credenciais cruzadas rejeitados")


def outage(run, down):
    for store in down:
        try:
            client(store).head_bucket(Bucket=BUCKET)
        except EndpointConnectionError:
            continue
        raise RuntimeError(f"{store}: endpoint permaneceu acessível")
    for store in set(STORES) - set(down):
        verify(store, run, "small")


def repair(run):
    key = object_key(run, "small")
    primary, secondary = map(client, STORES)
    original = digest(payload(run, "small"))
    primary.put_object(Bucket=BUCKET, Key=key, Body=b"copia sintetica divergente")
    require(digest(read(primary, key)) != original, "A cópia divergente não foi detectada")
    recovered = read(secondary, key)
    require(digest(recovered) == original, "A cópia secundária está divergente")
    primary.put_object(Bucket=BUCKET, Key=key, Body=recovered)
    for store in STORES:
        verify(store, run, "small")
    print("Cópia divergente detectada e restaurada por SHA-256")


def delete(run):
    for store in STORES:
        s3 = client(store)
        for kind in SIZES:
            key = object_key(run, kind)
            s3.head_object(Bucket=BUCKET, Key=key)
            s3.delete_object(Bucket=BUCKET, Key=key)
            expect_http(lambda: s3.head_object(Bucket=BUCKET, Key=key), 404,
                        f"{store}: objeto sintético ainda encontrado após DeleteObject")


def main():
    phase = sys.argv[1]
    if phase == "buckets":
        buckets()
        print("Buckets DEV disponíveis")
        return
    run = sys.argv[2]
    require(re.fullmatch(r"rf002-[a-f0-9]{32}", run), "Identificador de teste inválido")
    if phase == "exercise":
        exercise(run)
    elif phase == "verify":
        for store in STORES:
            for kind in SIZES:
                verify(store, run, kind)
    elif phase == "outage":
        outage(run, sys.argv[3:])
    elif phase == "repair":
        repair(run)
    elif phase == "delete":
        delete(run)
    else:
        raise ValueError(f"Fase inválida: {phase}")


if __name__ == "__main__":
    try:
        main()
    except ClientError as error:
        code = error.response["Error"]["Code"]
        sys.exit(f"Falha em {sys.argv[1]}: {error.operation_name}, código S3 {code}")
    except (RuntimeError, ValueError, EndpointConnectionError) as error:
        sys.exit(f"Falha em {sys.argv[1]}: {error}")
