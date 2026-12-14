"""Execute com Compose TEST isolado, seed sintético e serviços de mídia ativos."""

import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
from http.client import HTTPConnection
from http.cookiejar import CookieJar
import json
from pathlib import Path
import subprocess
import socket
import struct
from threading import Barrier
import time
from urllib.error import HTTPError
from urllib.parse import urlsplit
from urllib.request import HTTPCookieProcessor, Request, build_opener
import uuid


ORIGIN = "http://localhost:5173"
FIXTURES = Path("spec/fixtures/deposit_videos")


class Client:
    def __init__(self, base, email, password):
        self.base = base
        self.cookies = CookieJar()
        self.opener = build_opener(HTTPCookieProcessor(self.cookies))
        self.csrf = None
        self.call("/auth/login", 200, "POST", json_body={"email": email, "password": password},
                  headers={"X-Capsule-Client": "web"})
        self.csrf = next(cookie.value for cookie in self.cookies if cookie.name == "capsule_csrf_dev")

    def call(self, path, expected, method="GET", json_body=None, data=None, headers=None):
        request_headers = {"Origin": ORIGIN, **(headers or {})}
        if self.csrf and method not in ("GET", "HEAD"):
            request_headers["X-CSRF-Token"] = self.csrf
        if json_body is not None:
            request_headers["Content-Type"] = "application/json"
            data = json.dumps(json_body).encode()
        req = Request(self.base + path, data=data, headers=request_headers, method=method)
        try:
            result = self.opener.open(req, timeout=20)
        except HTTPError as error:
            result = error
        with result:
            raw = result.read()
            payload = json.loads(raw) if raw and "json" in result.headers.get("Content-Type", "") else raw
            statuses = expected if isinstance(expected, tuple) else (expected,)
            assert result.status in statuses, (method, result.status, payload if isinstance(payload, dict) else "")
            return result.status, result.headers, payload


def sha(data):
    return hashlib.sha256(data).hexdigest()


def wait_for(callback, stage):
    deadline = time.monotonic() + 40
    while time.monotonic() < deadline:
        value = callback()
        if value:
            return value
        time.sleep(0.2)
    raise AssertionError(f"Estado não atingido: {stage}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base", required=True)
    parser.add_argument("--fixture", type=Path, required=True)
    parser.add_argument("--compose", required=True, help="Executável de teste que delega ao Docker Compose isolado")
    parser.add_argument("--stream-probe", action="store_true",
                        help="Verifica transações e desconexão em um MP4 sintético preenchido")
    args = parser.parse_args()
    fixture = json.loads(args.fixture.read_text().splitlines()[-1])
    owner = Client(args.base, fixture["owner"], fixture["password"])
    second = Client(args.base, fixture["owner"], fixture["password"])
    other = Client(args.base, fixture["other"], fixture["password"])
    private_values = {fixture["owner"], fixture["other"], fixture["password"], "rf018-private-marker"}
    private_values.update(cookie.value for client in (owner, second, other) for cookie in client.cookies)

    def audit(action, value):
        result = subprocess.run([args.compose, "exec", "-T", "app", "bin/rails", "runner",
                                 "tests/media/rf018_storage.rb", action, value], check=True,
                                stdout=subprocess.PIPE, text=True)
        data = json.loads(result.stdout.splitlines()[-1])
        if action == "snapshot":
            private_values.update(data[key] for key in ("source", "output") if data[key] is not None)
        return data

    def check_objects(keys):
        return audit("objects", json.dumps(keys))

    def upload(path, filename, expected=201, client=owner, padding=0):
        boundary = uuid.uuid4().hex
        source = (FIXTURES / filename).read_bytes()
        if padding:
            source += struct.pack(">I4s", padding + 8, b"free") + bytes(padding)
        envelope = (
            f'--{boundary}\r\nContent-Disposition: form-data; name="video"; filename="rf018-private-marker"\r\n'
            "Content-Type: application/octet-stream\r\n\r\n"
        ).encode() + source + f"\r\n--{boundary}--\r\n".encode()
        _, _, uploaded = client.call(path, expected, "PUT", data=envelope,
                                    headers={"Content-Type": f"multipart/form-data; boundary={boundary}"})
        return uploaded["video"], source

    def validated(path, accepted):
        def lookup():
            video = owner.call(path, 200)[2]["video"]
            assert video["status"] in ("uploaded", "validating", "validated"), video["validation_error_code"]
            return video if video["status"] == "validated" and video["id"] == accepted["id"] else None
        return wait_for(lookup, "validated")

    def create(filename):
        deposit = owner.call("/deposits", 201, "POST", json_body={"capsule_id": fixture["capsule_id"]})[2]["deposit"]
        path = f'/deposits/{deposit["id"]}/video'
        accepted, source = upload(path, filename)
        return path, validated(path, accepted), source

    def identity(video):
        result = {k: video["preview"][k] for k in ("content_version_id", "content_sha256")}
        private_values.add(result["content_sha256"])
        return result

    def guards(path, deadline, status):
        current = owner.call(path, 200)[2]["video"]
        assert current["expires_at"] == deadline and current["approval_status"] == status
        assert owner.call(path.removesuffix("/video"), 200)[2]["deposit"]["status"] == "draft"
        assert owner.call(f'/capsules/{fixture["capsule_id"]}', 200)[2]["capsule"]["commercial_available"] is False

    path, video, source = create("valid.mp4")
    keys = audit("snapshot", video["id"])
    body = identity(video)
    endpoint = f"{path}/approval"
    assert video["preview"]["source"] == "original"
    assert video["approval"] is None
    _, head, raw = owner.call(f"{path}/preview", 200, "HEAD", headers={"Range": "bytes=3-20"})
    assert raw == b"" and int(head["Content-Length"]) == len(source)
    assert head["Cache-Control"] == "private, no-store"
    assert head["Content-Type"] == "video/mp4"
    assert head["ETag"] == f'"{sha(source)}"'
    _, part, chunk = owner.call(f"{path}/preview", 206, headers={"Range": "bytes=3-20", "If-Range": head["ETag"]})
    assert chunk == source[3:21] and part["Content-Range"] == f"bytes 3-20/{len(source)}"
    assert owner.call(f"{path}/preview", 200)[2] == source
    assert body["content_sha256"] == sha(source)
    barrier = Barrier(2)

    def approve_same(client):
        barrier.wait(timeout=10)
        return client.call(endpoint, (200, 201), "POST", json_body=body)

    with ThreadPoolExecutor(max_workers=2) as pool:
        simultaneous = list(pool.map(approve_same, (owner, second)))
    assert sorted(x[0] for x in simultaneous) == [200, 201]
    first = simultaneous[0][2]
    assert simultaneous[1][2] == owner.call(endpoint, 200)[2] == first
    assert owner.call(endpoint, 200, "POST", json_body=body)[2] == first
    assert check_objects(keys)["source"] == sha(source)
    guards(path, video["expires_at"], "approved")
    owner.call(endpoint, 204, "DELETE")
    guards(path, video["expires_at"], "pending")
    assert owner.call(f"{path}/preview", 200)[2] == source
    print("Jornada A: original, HEAD, Range, SHA-256, aprovação concorrente idempotente e revogação", flush=True)

    path, video, source = create("valid.webm")
    assert video["compatibility_status"] == "transcoding_required" and video["preview"] is None
    owner.call(f"{path}/preview", 409)
    owner.call(f"{path}/processing", 202, "POST", json_body={})

    def processed():
        current = owner.call(path, 200)[2]["video"]
        assert current["processing"]["status"] in ("queued", "processing", "processed")
        return current if current["preview"] else None

    final = wait_for(processed, "processed")
    body = identity(final)
    assert final["preview"]["source"] == "processed" and final["approval"] is None
    keys = audit("snapshot", final["id"])
    assert keys["source"] != keys["output"]
    assert check_objects(keys) == {"source": sha(source), "output": body["content_sha256"],
                                   "original_storage_status": "available"}
    _, _, partial = owner.call(f"{path}/preview", 206, headers={"Range": "bytes=-31"})
    _, _, final_bytes = owner.call(f"{path}/preview", 200)
    assert partial == final_bytes[-31:] and sha(final_bytes) == body["content_sha256"]
    assert final["preview"]["byte_size"] == len(final_bytes)
    endpoint = f"{path}/approval"
    approval = owner.call(endpoint, 201, "POST", json_body=body)[2]
    assert check_objects(keys) == {"source": None, "output": body["content_sha256"],
                                   "original_storage_status": "discarded"}
    assert owner.call(endpoint, 200)[2] == approval
    assert owner.call(f"{path}/preview", 200)[2] == final_bytes
    guards(path, video["expires_at"], "approved")
    owner.call(endpoint, 204, "DELETE")
    guards(path, video["expires_at"], "pending")
    assert check_objects(keys)["output"] == body["content_sha256"]
    print("Jornada B: transcodificação, SHA-256 e Range do resultado, descarte físico do original e revogação", flush=True)

    owner.call(endpoint, 201, "POST", json_body=body)
    barrier = Barrier(2)

    def replace_processed():
        barrier.wait(timeout=10)
        return upload(path, "valid.mp4", 200, client=second)

    def check_while_replacing():
        barrier.wait(timeout=10)
        return owner.call(endpoint, (200, 409), "POST", json_body=body)

    with ThreadPoolExecutor(max_workers=2) as pool:
        replaced = pool.submit(replace_processed)
        racing = pool.submit(check_while_replacing)
        replacement, replacement_bytes = replaced.result()
        code, _, data = racing.result()
        if code == 409:
            assert data["error"]["code"] == "video_version_changed"
    assert owner.call(endpoint, 409, "POST", json_body=body)[2]["error"]["code"] == "video_version_changed"
    owner.call(endpoint, 404)
    current = validated(path, replacement)
    assert identity(current)["content_version_id"] != body["content_version_id"]
    guards(path, replacement["expires_at"], "pending")
    assert check_objects(keys) == {"source": None, "output": None, "original_storage_status": None}
    assert owner.call(f"{path}/preview", 200)[2] == replacement_bytes
    other.call(f"{path}/preview", 404)
    other.call(endpoint, 404)
    for suffix in ("preview", "approval"):
        result = subprocess.check_output([
            args.compose, "exec", "-T", "api-internal", "ruby", "-rnet/http", "-e",
            'puts Net::HTTP.get_response(URI("http://127.0.0.1:3000" + ARGV.fetch(0))).code',
            f"/api/v1{path}/{suffix}",
        ], text=True)
        assert result.strip() == "404", "A API administrativa respondeu a uma rota de mídia."
    print("Jornada C: substituição após descarte, identidade obsoleta, privacidade e isolamento administrativo", flush=True)

    if args.stream_probe:
        current, long_source = upload(path, "valid.mp4", 200, padding=8 * 1024 * 1024)
        padded = validated(path, current)
        assert identity(padded)["content_sha256"] == sha(long_source)
        address = urlsplit(args.base)
        connection = HTTPConnection(address.hostname, address.port, timeout=10)
        connection.connect()
        connection.sock.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 4096)
        connection.sock.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack("ii", 1, 0))
        headers = {"Cookie": "; ".join(f"{cookie.name}={cookie.value}" for cookie in owner.cookies)}
        try:
            connection.request("GET", address.path + path + "/preview", headers=headers)
            with connection.getresponse() as stream:
                assert stream.status == 200
                assert stream.read(32) == long_source[:32]
                assert audit("transactions", "")["open_transactions"] == 0
        finally:
            connection.close()
        assert owner.call(f"{path}/preview", 206, headers={"Range": "bytes=0-31"})[2] == long_source[:32]
        print("Streaming ativo sem transação PostgreSQL, conexão interrompida e novo Range disponível", flush=True)

    logs = subprocess.check_output([args.compose, "logs", "--no-color", "app", "worker", "api-internal", "db", "storage-primary"], text=True)
    assert not any(value in logs for value in private_values), "Dados privados nos logs"
    print("Logs operacionais sem chaves S3, cookies, credenciais das fixtures, hashes completos ou nome de upload", flush=True)


if __name__ == "__main__":
    main()
