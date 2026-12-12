#!/bin/bash
set -euo pipefail
exec /opt/homebrew/opt/python@3.12/bin/python3.12 -B - "$@" <<'HANLIN_OUTER_CAPTURE_PY'
"""One exact original-UI capture; metadata inputs must already be actually prepared."""
import sys
sys.dont_write_bytecode = True
from pathlib import Path
import hashlib, json, math, os, re, stat, time

B = Path("/Users/m1/builds/hanlin-miniapps-release-8c41bf36")
P = B / "evidence/mini8403-restored-current-source01"
CI = B / "source/Scripts/CI/SimulatorAcceptance"
OUT = B / "evidence/mini8403-original-ui12-restored-current-actual-closure01"
UI = B / "evidence/mini8403-original-ui12-restored-current-runtime01"
PROGRAM = B / "run-original-mini8403-ui-restored-current.py"
PYTHON = "/opt/homebrew/opt/python@3.12/bin/python3.12"
ENV = {"DEVELOPER_DIR": "/Applications/Xcode_27.2.app/Contents/Developer",
       "GIT_OPTIONAL_LOCKS": "0", "PYTHONDONTWRITEBYTECODE": "1"}
started = time.monotonic()
assert sys.platform == "darwin" and os.getuid() == os.geteuid() == 501
assert sys.version_info >= (3, 12) and Path(sys.executable).resolve() == Path(PYTHON).resolve()
assert Path.cwd() == B and B.resolve(strict=True) == B
assert len(sys.argv) == 4 and all(re.fullmatch("[0-9a-f]{64}", v) for v in sys.argv[1:])
binding_sha, phase_sha, expanded_runtime_sha = sys.argv[1:]
for path, size, digest in [
    (CI / "scaleway_release.py", 48490, "b5f114648483c8651e25733632204f0f652176cf0ae5cc11234583174ccf708a"),
    (CI / "execution.py", 16944, "5f3f616d9a468a97f3b1dcc74f124b4d33abe8ade23ab705b82ac6eebee7d146"),
    (P / "successor_packet.py", 10010, "e49f4c3aa3e22ee4d834be565324338c83d77b6064428a9625cd3dc3cad81b52"),
]:
    assert path.resolve(strict=True) == path and stat.S_ISREG(path.lstat().st_mode)
    raw = path.read_bytes()
    assert len(raw) == size and hashlib.sha256(raw).hexdigest() == digest
sys.path.insert(0, str(P))
from successor_packet import load_packet, fresh_entry, require_phase_binding, read_pinned, original_reader
packet = load_packet(binding_sha, "consumer", "runtime-template", time.monotonic() + 30)
grant = packet["grant"]
assert grant["sourceManifest"]["sha256"] == "1e29d47a7c723a4e38e07dd6a0b3bc215cb217296fc550ff2bac038563b2f06f"
assert grant["sourcePlan"]["sha256"] == "1bbff6949041b94bfb45ba09a936897722d3a815b0564f25353ee2d08fa3558a"
reader, object_reader = original_reader()
plan = object_reader(grant["runtimePlan"], time.monotonic() + 30)
assert grant["runtimePlan"]["path"] == str(UI / "plan.json")
phase, phase_ref = read_pinned(P / "ACTUAL-PHASE-BINDING.json", phase_sha, time.monotonic() + 30)
require_phase_binding(packet, phase, plan)
authority = object_reader(grant["restoredCurrentAuthority"], time.monotonic() + 30)
assert authority["status"] == "ACTUAL_CLOSED_RESTORED_CURRENT_PRODUCTS_AUTHORITY"
assert PROGRAM.resolve(strict=True) == PROGRAM and stat.S_ISREG(PROGRAM.lstat().st_mode)
runtime_raw = PROGRAM.read_bytes()
assert 0 < len(runtime_raw) <= 65536 and hashlib.sha256(runtime_raw).hexdigest() == expanded_runtime_sha
runtime_ref = {"path": str(PROGRAM), "bytes": len(runtime_raw), "sha256": expanded_runtime_sha}
sys.path.insert(0, str(CI))
import scaleway_release, execution
assert Path(scaleway_release.__file__).resolve() == CI / "scaleway_release.py"
assert Path(execution.__file__).resolve() == CI / "execution.py"
assert not os.path.lexists(OUT)
assert not os.path.lexists(UI / "state.json") and not os.path.lexists(UI / "CONSUMER-ENTRY.json")
entry = fresh_entry(packet)
OUT.mkdir(mode=0o700)
assert all(not os.path.lexists(OUT / ("ui" + suffix))
           for suffix in (".process.json", ".stdout.log", ".stderr.log"))
argv = [PYTHON, str(PROGRAM)]
once = {"entry": entry, "grant": packet["grantRef"], "phase": phase_ref,
        "runtimePlan": grant["runtimePlan"], "expandedRuntime": runtime_ref,
        "restoredCurrentAuthority": grant["restoredCurrentAuthority"],
        "argv": argv, "cwd": str(B), "environmentOverrides": ENV, "label": "ui",
        "workSeconds": 3300, "cleanupSeconds": 240, "outerSeconds": 3600,
        "timeoutPolicy": "original helper receives remaining work interval, no more than3300 seconds"}
with (OUT / "CAPTURE-ONCE.json").open("x") as stream:
    stream.write(json.dumps(once, indent=2, sort_keys=True) + "\n")
    stream.flush()
    os.fsync(stream.fileno())
env = os.environ.copy()
env.update(ENV)
remaining = math.floor(3300 - (time.monotonic() - started))
assert 0 < remaining <= 3300
# This enclosing group is only one level. Real nested child receipts and
# original owner/controller closure are still required after the tool returns.
actual = scaleway_release.capture_process(argv, OUT, "ui", env=env, timeout=remaining)
print(json.dumps(actual, sort_keys=True))
HANLIN_OUTER_CAPTURE_PY
