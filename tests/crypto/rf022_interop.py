"""Verify RF022 bytes with the independent Python/OpenSSL AESGCM interface."""

import hashlib
import json
import struct
import sys
import uuid
from pathlib import Path

import cryptography
from cryptography.hazmat.primitives.ciphers.aead import AESGCM

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "administration"))
from rf020_journey import synthetic_key

manifest, artifacts = map(Path, sys.argv[1:3])
baseline = int(sys.argv[3]) if len(sys.argv) > 3 else 0
official = len(sys.argv) > 4 and sys.argv[4] == "--key-manager"
if official:
    from capsule_key_manager.core.crypto_envelope import ObjectIdentity
    from capsule_key_manager.core.crypto_validation import (
        validate_capsule_key_against_envelope,
    )

data = json.loads(manifest.read_bytes())
root = Path(__file__).resolve().parents[2]
key = synthetic_key(data["parameters"])

video = (root / "spec/fixtures/deposit_videos/processing-landscape.mp4").read_bytes()
free_size = data["source_size"] - len(video)
video += struct.pack(">I4s", free_size, b"free") + bytes(free_size - 8)
message = "  e\u0301 e é\r\nMensagem sintética.\n".encode("utf-8")
for label, plaintext, identifier, purpose, counter in (
    ("video", video, data["object_id"], 1, 2),
    ("message", message, data["message_id"], 2, 3),
):
    expected_aad = (
        struct.pack(">BBI", 1, 1, 1)
        + uuid.UUID(data["capsule_id"]).bytes
        + uuid.UUID(data["deposit_id"]).bytes
        + uuid.UUID(identifier).bytes
        + bytes([purpose])
    )
    actual = (artifacts / f"{label}.envelope").read_bytes()
    nonce = (baseline + counter).to_bytes(12, "big")
    assert actual[:55] == expected_aad and actual[55:67] == nonce
    assert AESGCM(key).decrypt(nonce, actual[67:], expected_aad) == plaintext
    independently_encoded = expected_aad + nonce + AESGCM(key).encrypt(nonce, plaintext, expected_aad)
    assert independently_encoded == actual
    expected_digest = hashlib.sha256(independently_encoded).digest()
    assert expected_digest == hashlib.sha256(actual).digest()
    if official:
        expected_identity = ObjectIdentity(
            1, 1, 1, data["capsule_id"], data["deposit_id"], identifier, purpose
        )
        validate_capsule_key_against_envelope(
            key, actual, expected_identity, expected_digest,
            max_envelope_size=len(plaintext) + 83,
        )
print(f"RF022: dois envelopes interoperáveis, Cryptography {cryptography.__version__}")
if official:
    print("RF022: dois envelopes autenticados pelo núcleo oficial do Capsule Key Manager")
