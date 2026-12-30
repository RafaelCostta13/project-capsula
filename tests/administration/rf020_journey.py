"""Exercise DEV custody over HTTP using only synthetic material."""

import hashlib
import json
import sys
import uuid
from concurrent.futures import ThreadPoolExecutor
from http.cookiejar import CookieJar
from pathlib import Path
from threading import Barrier
from urllib.error import HTTPError
from urllib.request import HTTPCookieProcessor, Request, build_opener

from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.kdf.hkdf import HKDF

from rf019_journey import next_totp_step, proof_payload, totp


class Admin:
    def __init__(self, address, origin, actor):
        self.address = address
        self.origin = origin
        self.actor = actor
        self.cookies = CookieJar()
        self.opener = build_opener(HTTPCookieProcessor(self.cookies))
        self.request("/auth/login", {"email": actor["email"], "password": actor["password"]}, expected=202)
        self.request("/auth/mfa", {"totp": totp(actor["totp_secret"])}, csrf="capsule_admin_context_csrf_dev")

    def request(self, path, payload=None, *, address=None, expected=200, proof=None, csrf="capsule_admin_csrf_dev"):
        headers = {"Origin": self.origin}
        data = None
        if payload is not None:
            data = json.dumps(payload).encode()
            headers.update({"Content-Type": "application/json", "X-Capsule-Client": "web"})
            headers["X-CSRF-Token"] = next((cookie.value for cookie in self.cookies if cookie.name == csrf), "")
        if proof:
            headers["X-Admin-Authorization"] = proof
        url = (address or self.address) + "/api/v1/admin" + path
        try:
            response = self.opener.open(Request(url, data=data, headers=headers), timeout=12)
        except HTTPError as error:
            response = error
        with response:
            assert response.status in (expected if isinstance(expected, tuple) else (expected,)), (
                path, response.status, expected
            )
            assert response.headers["Cache-Control"] == "no-store"
            return response.status, json.load(response)

    def proof(self, purpose, capsule_uuid=None):
        payload = proof_payload(self.actor, purpose, capsule_uuid)
        return self.request("/auth/proofs", payload, expected=201)[1]["authorization_token"]


def key_path(params):
    return f"/capsules/{params['capsule_uuid']}/crypto/key"


def create_parameters(admin):
    capsule = admin.request("/capsules", {"name": "Cápsula sintética RF020", "authorization_token": admin.proof("capsule_create")}, expected=201)[1]["capsule"]
    assert capsule["commercially_available"] is False
    return admin.request(f"/capsules/{capsule['id']}/crypto/parameters/export")[1]


def synthetic_key(params):
    return HKDF(algorithm=hashes.SHA256(), length=32, salt=bytes.fromhex(params["salt"]),
                info=b"capsule/key\x01" + uuid.UUID(params["capsule_uuid"]).bytes).derive(bytes(range(32)))


def simultaneous(calls):
    start = Barrier(len(calls), timeout=10)

    def execute(call):
        start.wait()
        return call()

    with ThreadPoolExecutor(max_workers=len(calls)) as pool:
        return list(pool.map(execute, calls))


def main(address, first_custody, second_custody, origin, seed_path, verification_path):
    actors = json.loads(Path(seed_path).read_bytes())["actors"]
    first, second = [Admin(address, origin, actor) for actor in actors]
    next_totp_step()
    original, another = create_parameters(first), create_parameters(second)
    next_totp_step()
    third = create_parameters(first)
    key = synthetic_key(original)
    addresses = (first_custody, second_custody)

    assert first.request(key_path(original) + "/status")[1]["status"] == "not_provisioned"
    next_totp_step()
    proofs = (first.proof("capsule_key_provision", original["capsule_uuid"]), second.proof("capsule_key_provision", original["capsule_uuid"]))
    provisions = simultaneous([
        lambda: first.request(key_path(original), dict(original, capsule_key=key.hex()), address=addresses[0],
                              proof=proofs[0], expected=(200, 201)),
        lambda: second.request(key_path(original), dict(original, capsule_key=key.hex()), address=addresses[1],
                               proof=proofs[1], expected=(200, 201)),
    ])
    assert sorted(code for code, _ in provisions) == [200, 201]
    metadata = provisions[0][1]
    assert metadata == provisions[1][1] == first.request(key_path(original) + "/status")[1]
    assert metadata["status"] == "provisioned_unconfirmed"
    assert set(metadata) == {"capsule_uuid", "status", "crypto_version", "key_generation", "provisioned_at"}
    assert key.hex() not in json.dumps(metadata)
    first.request(key_path(original), dict(original, capsule_key=key.hex()), address=first_custody,
                  proof=proofs[0], expected=403)

    next_totp_step()
    first.request(key_path(original), dict(original, capsule_key=key.hex()), address=first_custody,
                  proof=first.proof("capsule_key_provision", original["capsule_uuid"]))
    _, duplicate = second.request(key_path(another), dict(another, capsule_key=key.hex()), address=second_custody,
                                  proof=second.proof("capsule_key_provision", another["capsule_uuid"]), expected=409)
    assert duplicate["error"]["code"] == "capsule_key_conflict"
    assert original["capsule_uuid"] not in json.dumps(duplicate)

    next_totp_step()
    candidate = synthetic_key(another)
    proofs = (first.proof("capsule_key_provision", another["capsule_uuid"]), second.proof("capsule_key_provision", third["capsule_uuid"]))
    competing = simultaneous([
        lambda: first.request(key_path(another), dict(another, capsule_key=candidate.hex()), address=addresses[0],
                              proof=proofs[0], expected=(201, 409)),
        lambda: second.request(key_path(third), dict(third, capsule_key=candidate.hex()), address=addresses[1],
                               proof=proofs[1], expected=(201, 409)),
    ])
    assert sorted(code for code, _ in competing) == [201, 409]
    capsule = first.request(f"/capsules/{original['capsule_uuid']}")[1]["capsule"]
    assert capsule["commercially_available"] is False
    Path(verification_path).write_text(json.dumps({
        "uuid": original["capsule_uuid"], "sha256": hashlib.sha256(key).hexdigest(), "parameters": original
    }))
    print("RF020 DEV: MFA, HKDF externo, estado pendente, prova única, idempotência e unicidade concorrente em duas réplicas")


if __name__ == "__main__":
    main(*sys.argv[1:])
