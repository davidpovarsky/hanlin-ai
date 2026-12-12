#!/bin/bash
set -euo pipefail
exec /opt/homebrew/opt/python@3.12/bin/python3.12 -B - "$@" <<'HANLIN_OUTER_CAPTURE_PY'
"""One exact caller of the original capture helper; no closure or authority writer."""
import sys
sys.dont_write_bytecode = True
from pathlib import Path
import hashlib, json, math, os, re, stat, time

B = Path("/Users/m1/builds/hanlin-miniapps-release-8c41bf36")
P = B / "evidence/mini8403-restored-current-source01"
CI = B / "source/Scripts/CI/SimulatorAcceptance"
OUT = B / "evidence/mini8403-products13-restored-current-actual-closure01"
RUNTIME = B / "evidence/mini8403-products13-restored-current-runtime01"
PYTHON = "/opt/homebrew/opt/python@3.12/bin/python3.12"
ENV = {"DEVELOPER_DIR": "/Applications/Xcode_27.2.app/Contents/Developer",
       "GIT_OPTIONAL_LOCKS": "0", "PYTHONDONTWRITEBYTECODE": "1"}
started = time.monotonic()
assert sys.platform == "darwin" and os.getuid() == os.geteuid() == 501
assert sys.version_info >= (3, 12) and Path(sys.executable).resolve() == Path(PYTHON).resolve()
assert Path.cwd() == B and B.resolve(strict=True) == B
assert len(sys.argv) == 3 and all(re.fullmatch("[0-9a-f]{64}", v) for v in sys.argv[1:])
binding_sha, coordination_sha = sys.argv[1:]
for path, size, digest in [
    (CI / "scaleway_release.py", 48490, "b5f114648483c8651e25733632204f0f652176cf0ae5cc11234583174ccf708a"),
    (CI / "execution.py", 16944, "5f3f616d9a468a97f3b1dcc74f124b4d33abe8ade23ab705b82ac6eebee7d146"),
    (P / "successor_packet.py", 10010, "e49f4c3aa3e22ee4d834be565324338c83d77b6064428a9625cd3dc3cad81b52"),
]:
    assert path.resolve(strict=True) == path and stat.S_ISREG(path.lstat().st_mode)
    raw = path.read_bytes()
    assert len(raw) == size and hashlib.sha256(raw).hexdigest() == digest
sys.path.insert(0, str(P))
from successor_packet import load_packet, fresh_entry
packet = load_packet(binding_sha, "restore", "restore", time.monotonic() + 30)
grant = packet["grant"]
assert grant["sourceManifest"]["sha256"] == "1e29d47a7c723a4e38e07dd6a0b3bc215cb217296fc550ff2bac038563b2f06f"
assert grant["sourcePlan"]["sha256"] == "1bbff6949041b94bfb45ba09a936897722d3a815b0564f25353ee2d08fa3558a"
assert sum(row["path"] == str(P / "RESTORE-COORDINATION.json") and row["sha256"] == coordination_sha
           for row in grant["admission"]["coordinationInputs"]) == 1
values = {"$ACTUAL_RESTORE_BINDING_SHA256": binding_sha,
          "$ACTUAL_RESTORE_COORDINATION_SHA256": coordination_sha}
argv = [values.get(x, x) for x in packet["plan"]["commandTemplates"]["restore"]]
assert argv[:2] == [PYTHON, str(P / "restore-products-current.py")] and all("$" not in x for x in argv)
sys.path.insert(0, str(CI))
import scaleway_release, execution
assert Path(scaleway_release.__file__).resolve() == CI / "scaleway_release.py"
assert Path(execution.__file__).resolve() == CI / "execution.py"
assert not os.path.lexists(OUT) and not os.path.lexists(RUNTIME)
entry = fresh_entry(packet)
OUT.mkdir(mode=0o700)
assert all(not os.path.lexists(OUT / ("restore" + suffix))
           for suffix in (".process.json", ".stdout.log", ".stderr.log"))
once = {"entry": entry, "grant": packet["grantRef"], "argv": argv, "cwd": str(B),
        "environmentOverrides": ENV, "label": "restore",
        "workSeconds": 600, "cleanupSeconds": 60, "outerSeconds": 660,
        "timeoutPolicy": "original helper receives remaining work interval, no more than600 seconds"}
with (OUT / "CAPTURE-ONCE.json").open("x") as stream:
    stream.write(json.dumps(once, indent=2, sort_keys=True) + "\n")
    stream.flush()
    os.fsync(stream.fileno())
env = os.environ.copy()
env.update(ENV)
remaining = math.floor(600 - (time.monotonic() - started))
assert 0 < remaining <= 600
# The original helper preserves a real process receipt even on many failure paths.
# Propagate exceptions. A missing receipt or state remains UNKNOWN, never success.
actual = scaleway_release.capture_process(argv, OUT, "restore", env=env, timeout=remaining)
print(json.dumps(actual, sort_keys=True))
HANLIN_OUTER_CAPTURE_PY
