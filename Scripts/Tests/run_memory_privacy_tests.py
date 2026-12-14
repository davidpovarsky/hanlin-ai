#!/usr/bin/env python3
"""Execute original retrieval for public error privacy and bounded whole records.

Store and access boundaries are synthetic; no SwiftData, live memory, provider or
production resource bundle is used. This validates error projection and output bounds.
"""
import argparse
import hashlib
import json
from pathlib import Path
import platform
import subprocess
import time

parser = argparse.ArgumentParser()
parser.add_argument("--output", type=Path, required=True)
parser.add_argument("--source-sha", help="Exact Git revision of an exported product source closure")
args = parser.parse_args()
root = Path(__file__).resolve().parents[2]
output = args.output.resolve()
output.mkdir(parents=True, exist_ok=False)
api = Path("AI_HLY/Services/ChatServices/APIManager.swift")
fixture = Path("Scripts/Tests/Fixtures/MemoryPrivacy/MemoryPrivacyTests.swift")
runner = Path("Scripts/Tests/run_memory_privacy_tests.py")
source = (root / api).read_text()
start_marker = "    func retrieveMemory(keyword: String) async -> String {"
if source.count(start_marker) != 1:
    raise SystemExit("Cannot identify the original retrieval method uniquely")
start = source.index(start_marker)
# Only the outer function closes at four-space indentation in this exact method.
end = source.index("\n    }\n", start) + len("\n    }\n")
method = source[start:end]
template = (root / fixture).read_text()
marker = "    // ORIGINAL_RETRIEVAL_METHOD"
if template.count(marker) != 1:
    raise SystemExit("Cannot identify the original method insertion point")
harness = template.replace(marker, method)
(output / "MemoryPrivacyTests.swift").write_text(harness)
inputs = {str(p): hashlib.sha256((root / p).read_bytes()).hexdigest() for p in (api, fixture, runner)}
source_status = "exported source; verify input hashes against the declared revision"
if not args.source_sha:
    args.source_sha = subprocess.check_output(["git", "-C", str(root), "rev-parse", "HEAD"], text=True).strip()
    source_status = subprocess.check_output(["git", "-C", str(root), "status", "--porcelain"], text=True)
receipt = {
    "scope": "Complete original retrieveMemory with synthetic store/access boundaries; public errors and whole-record UTF-8 output policy",
    "notCovered": ["SwiftData", "actual scope/consent authority", "production memoryConfig resource",
                   "provider calls", "retrieval quality/provider token budget", "full app/device"],
    "sourceSHA": args.source_sha, "sourceStatus": source_status, "inputs": inputs,
    "methodSHA256": hashlib.sha256(method.encode()).hexdigest(),
    "generatedHarnessSHA256": hashlib.sha256(harness.encode()).hexdigest(),
    "platform": platform.platform(),
    "startedAtUTC": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
    "toolchain": subprocess.check_output(["swiftc", "--version"], text=True).strip(),
    "compileCommand": ["swiftc", "-swift-version", "6", "-parse-as-library",
                       str(output / "MemoryPrivacyTests.swift"), "-o", str(output / "memory-privacy-tests")],
}
compiled = subprocess.run(receipt["compileCommand"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
(output / "compile.log").write_text(compiled.stdout)
receipt["compileExitCode"] = compiled.returncode
receipt["testExitCode"] = None
if compiled.returncode == 0:
    tested = subprocess.run([str(output / "memory-privacy-tests")], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    (output / "tests.log").write_text(tested.stdout)
    receipt["testExitCode"] = tested.returncode
    for line in tested.stdout.splitlines():
        if line.startswith("RESULT_JSON:"):
            receipt["cases"] = json.loads(line.removeprefix("RESULT_JSON:"))
    print(tested.stdout, end="")
else:
    print(compiled.stdout, end="")
receipt["passed"] = (
    receipt["compileExitCode"] == 0 and receipt["testExitCode"] == 0
    and len(receipt.get("cases", [])) == 13
    and all(c["status"] == "EXECUTED_PASS" for c in receipt["cases"])
)
receipt["finishedAtUTC"] = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
(output / "receipt.json").write_text(json.dumps(receipt, indent=2, sort_keys=True) + "\n")
print(json.dumps({"passed": receipt["passed"], "sourceSHA": receipt["sourceSHA"],
    "compileExitCode": receipt["compileExitCode"], "testExitCode": receipt["testExitCode"],
    "caseCount": len(receipt.get("cases", [])), "receipt": str(output / "receipt.json")}))
raise SystemExit(0 if receipt["passed"] else 1)
