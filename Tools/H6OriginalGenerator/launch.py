#!/usr/bin/env python3
"""Same-process launch. No command, source checkout or generator runs here."""
import ctypes
import hashlib
import json
import os
from pathlib import Path
import re
import runpy
import shutil
import sys
import time
sys.dont_write_bytecode = True
base = Path(__file__).resolve().parent
raw = (base / "run-plan.prepared.json").read_bytes()
prepared = json.loads(raw)
active_raw = (base / "activation.json").read_bytes()
active = json.loads(active_raw)
assert active["ready"] is True and active["rootWindow"] == prepared["expectedRootWindow"]
assert prepared["ready"] is False and prepared["rootWindow"] is None and prepared["admissionEpoch"] is None
assert {k:v for k,v in active.items() if k not in ("ready","rootWindow")} == {
    k:v for k,v in prepared.items() if k not in ("ready","rootWindow")}
assert re.fullmatch(r"[1-9][0-9]*", os.environ["GITHUB_RUN_ID"])
assert re.fullmatch(r"[1-9][0-9]*", os.environ["GITHUB_RUN_ATTEMPT"])
assert os.environ["GITHUB_JOB"] == "h6-original-generator"
assert os.environ["GITHUB_REPOSITORY"] == "davidpovarsky/hanlin-ai"
assert os.environ["GITHUB_ACTIONS"] == "true" and os.environ["GITHUB_EVENT_NAME"] == "workflow_dispatch"
runner = Path(os.environ["RUNNER_TEMP"]).resolve(strict=True)
free = shutil.disk_usage(runner).free
print(json.dumps({"phase":"same-process-before-bound-plan", "freeBytes":free,
                  "requiredFreeBytes":5041553408, "at":time.time()}), flush=True)
assert free >= 5041553408
assert sys.version_info[:3] == (3,12,10)
body = (base / "run_h6_original_generator.py").read_bytes()
assert len(body) == prepared["controller"]["bytes"]
assert hashlib.sha256(body).hexdigest() == prepared["controller"]["sha256"]
active["admissionEpoch"] = time.time()
bound = (json.dumps(active, indent=2, ensure_ascii=False, allow_nan=False) + "\n").encode()
path = runner / ("pinkha-h6-generator-" + os.environ["GITHUB_RUN_ID"] + "-" +
                 os.environ["GITHUB_RUN_ATTEMPT"] + ".bound.json")
fd = os.open(path, os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW, 0o600)
with os.fdopen(fd, "wb") as stream:
    stream.write(bound); stream.flush(); os.fsync(stream.fileno())
sys.argv = [str(base / "run_h6_original_generator.py"), "--plan", str(path),
            "--plan-sha256", hashlib.sha256(bound).hexdigest(),
            "--prepared-plan-sha256", hashlib.sha256(raw).hexdigest()]
runpy.run_path(str(base / "run_h6_original_generator.py"), run_name="__main__")
