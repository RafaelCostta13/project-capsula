"""Compare exports and official fixtures with the offline Key Manager and Ruby."""

import json
import subprocess
import sys
from pathlib import Path

from capsule_key_manager.adapters.capsule_parameters_json import parse_capsule_parameters_json
from capsule_key_manager.services.key_recovery import recover_capsule_key

TESTS = Path(__file__).resolve().parents[1]


def fixture(name):
    return (TESTS / "fixtures" / name).read_bytes()


def compare(document, master, expected=None, expected_info=None):
    parameters = parse_capsule_parameters_json(document)
    fields = json.loads(document)
    result = recover_capsule_key(
        bytes.fromhex(master),
        parameters,
        selected_master_id=fields["master_id"],
        selected_environment=fields["environment"],
    )
    vector = dict(fields, master=master)
    ruby = json.loads(subprocess.check_output(
        ["ruby", "-r", str(TESTS / "interop" / "verify_rf010.rb"), "-e",
         "puts JSON.generate(RF010.derive(JSON.parse(STDIN.read)))"],
        input=json.dumps(vector).encode("utf-8"),
    ))
    assert len(bytes.fromhex(ruby["info"])) == 28
    assert len(result.get_key()) == 32
    assert result.get_key() == bytes.fromhex(ruby["okm"])
    if expected is not None:
        assert ruby["okm"] == expected
        assert ruby["info"] == expected_info
    return result.get_key()


def main():
    project = json.loads(fixture("rf002-v1.json"))["project"]
    rf008 = fixture("rf008-parameters-v1.json")
    rf010 = json.loads(fixture("rf010-interop-v1.json"))
    assert json.loads(rf008) == rf010["parameters"]
    assert project["okm"] == rf010["capsule_key"]
    compare(rf008, project["master"], project["okm"], project["info"])
    for vector in rf010["derivations"]:
        fields = rf010["parameters"] | {name: vector[name] for name in ("salt", "capsule_uuid")}
        compare(json.dumps(fields).encode("utf-8"), vector["master"], vector["okm"], vector["info"])

    exports = [Path(name).read_bytes() for name in sys.argv[1:]]
    if exports:
        historical_key = compare(exports[0], project["master"])
        for document in exports[1:]:
            assert document == exports[0]
            assert compare(document, project["master"]) == historical_key
    print(f"RF019: 4 vetores e {len(exports)} exportações verificados com o importador oficial e Ruby")


if __name__ == "__main__":
    main()
