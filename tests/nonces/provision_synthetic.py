"""Create two RF021 synthetic associations through the RF019/RF020 HTTP APIs."""

import json
import sys
from pathlib import Path

from rf020_journey import Admin, create_parameters, key_path, next_totp_step, synthetic_key

admin_url, custody_url, origin, seed, output = sys.argv[1:]
actors = json.loads(Path(seed).read_bytes())["actors"]
clients = [Admin(admin_url, origin, actor) for actor in actors]
parameters = [create_parameters(client) for client in clients]
assert clients[0].request(key_path(parameters[0]).removesuffix("/key") + "/nonce-status")[1]["status"] == "not_provisioned"
next_totp_step()
for client, params in zip(clients, parameters):
    _, state = client.request(key_path(params), dict(params, capsule_key=synthetic_key(params).hex()),
                              address=custody_url, proof=client.proof(params), expected=201)
    assert state["status"] == "provisioned_unconfirmed"

Path(output).write_text(json.dumps(parameters))
print("RF021: duas chaves sintéticas provisionadas por RF020")
