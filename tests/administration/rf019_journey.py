"""Exercise RF019 over local HTTP with two synthetic DEV administrator accounts."""

import hashlib
import hmac
import json
import sys
import time
from base64 import b32decode
from concurrent.futures import ThreadPoolExecutor
from http.cookiejar import CookieJar
from pathlib import Path
from threading import Barrier
from urllib.request import HTTPCookieProcessor, Request, build_opener


def totp(secret):
    step = int(time.time()) // 30
    digest = hmac.digest(b32decode(secret + "=" * (-len(secret) % 8)), step.to_bytes(8, "big"), hashlib.sha1)
    offset = digest[-1] & 15
    code = int.from_bytes(digest[offset:offset + 4], "big") & 0x7FFFFFFF
    return f"{code % 1_000_000:06d}"


def next_totp_step():
    time.sleep(30 - time.time() % 30 + 0.6)


def proof_payload(actor, purpose, capsule_uuid=None):
    payload = {"purpose": purpose, "password": actor["password"], "totp": totp(actor["totp_secret"])}
    if capsule_uuid is not None:
        payload["capsule_uuid"] = capsule_uuid
    return payload


def client(base_url, origin, actor):
    cookies = CookieJar()
    opener = build_opener(HTTPCookieProcessor(cookies))

    def request(path, *, method="GET", payload=None, status=200, csrf="capsule_admin_csrf_dev"):
        headers = {"Origin": origin}
        data = None
        if payload is not None:
            data = json.dumps(payload).encode()
            headers.update({"Content-Type": "application/json", "X-Capsule-Client": "web"})
            headers["X-CSRF-Token"] = next((cookie.value for cookie in cookies if cookie.name == csrf), "")
        with opener.open(Request(base_url + "/api/v1/admin" + path, data=data, headers=headers, method=method), timeout=10) as response:
            assert response.status == status
            return response.read(), response.headers

    request("/auth/login", method="POST", status=202, payload={"email": actor["email"], "password": actor["password"]})
    request("/auth/mfa", method="POST", csrf="capsule_admin_context_csrf_dev", payload={"totp": totp(actor["totp_secret"])})
    return request


def main(base_url, origin, seed_path, output, second_base_url=None):
    seed = json.loads(Path(seed_path).read_bytes())
    first = client(base_url, origin, seed["actors"][0])
    second = client(second_base_url or base_url, origin, seed["actors"][1])
    def proof(request, actor, purpose, capsule_uuid=None):
        raw, _ = request("/auth/proofs", method="POST", status=201,
                         payload=proof_payload(actor, purpose, capsule_uuid))
        return json.loads(raw)["authorization_token"]

    next_totp_step()
    created, _ = first("/capsules", method="POST", status=201, payload={
        "name": "Cápsula sintética RF019",
        "authorization_token": proof(first, seed["actors"][0], "capsule_create"),
    })
    capsule = json.loads(created)["capsule"]
    assert capsule["commercially_available"] is False
    member = "/capsules/" + capsule["id"]
    parameters, _ = first(member + "/crypto/parameters")
    original, headers = first(member + "/crypto/parameters/export")
    assert parameters == original
    assert second(member + "/crypto/parameters")[0] == original
    assert headers.get_content_type() == "application/json"
    assert headers["Cache-Control"] == "no-store"
    assert headers["Content-Disposition"].startswith(f'attachment; filename="capsule-{capsule["id"]}-g1.json"')
    next_totp_step()
    updated, _ = first(member, method="PATCH", payload={
        "name": "RF019 nome alterado", "lock_version": capsule["lock_version"],
        "authorization_token": proof(first, seed["actors"][0], "capsule_update", capsule["id"]),
    })
    assert json.loads(updated)["capsule"]["name"] == "RF019 nome alterado"
    repeated, _ = first(member + "/crypto/parameters/export")
    assert repeated == original

    legacy = "/capsules/" + seed["legacy_uuid"] + "/crypto/parameters"
    ready = Barrier(2, timeout=10)

    def backfill(pair):
        request, actor = pair
        token = proof(request, actor, "capsule_params_backfill", seed["legacy_uuid"])
        ready.wait()
        return request(legacy, method="POST", payload={"authorization_token": token})[0]

    next_totp_step()
    with ThreadPoolExecutor(max_workers=2) as pool:
        backfills = list(pool.map(backfill, zip((first, second), seed["actors"])))
    assert backfills[0] == backfills[1]
    assert json.loads(backfills[0])["capsule_uuid"] == seed["legacy_uuid"]
    next_totp_step()
    token = proof(first, seed["actors"][0], "capsule_params_backfill", seed["legacy_uuid"])
    assert first(legacy, method="POST", payload={"authorization_token": token})[0] == backfills[0]

    output = Path(output)
    output.mkdir(parents=True, exist_ok=True)
    (output / "original.json").write_bytes(original)
    (output / "repeated.json").write_bytes(repeated)
    print(f"RF019 DEV: MFA, criação {capsule['id']}, consulta e exportações idênticas após edição; cadastro legado concorrente idempotente")


if __name__ == "__main__":
    main(*sys.argv[1:])
