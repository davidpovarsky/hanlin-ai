#!/usr/bin/env python3
"""Execute the complete original updateMemory method with synthetic boundaries.

This validates public error projection and unchanged success/denial behavior.
The fixture does not qualify SwiftData persistence or real consent authority.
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
parser.add_argument("--source-sha", help="Exact Git revision of the exported source closure")
args = parser.parse_args()
root = Path(__file__).resolve().parents[2]
output = args.output.resolve()
output.mkdir(parents=True, exist_ok=False)
api = Path("AI_HLY/Services/ChatServices/APIManager.swift")
fixture = Path("Scripts/Tests/Fixtures/MemoryUpdatePrivacy/MemoryUpdatePrivacyTests.swift")
runner = Path("Scripts/Tests/run_memory_update_privacy_tests.py")
source = (root / api).read_text()
start_marker = "    func updateMemory(originalContent: String, updatedContent: String) -> String {"
if source.count(start_marker) != 1:
    raise SystemExit("Cannot identify the original update method uniquely")
start = source.index(start_marker)
end = source.index("\n    }\n", start) + len("\n    }\n")
method = source[start:end]
template = (root / fixture).read_text()
marker = "    // ORIGINAL_UPDATE_METHOD"
if template.count(marker) != 1:
    raise SystemExit("Cannot identify the original method insertion point")
harness = template.replace(marker, method)
generated = output / "MemoryUpdatePrivacyTests.swift"
generated.write_text(harness)
inputs = {str(p): hashlib.sha256((root / p).read_bytes()).hexdigest() for p in (api, fixture, runner)}
source_status = "exported exact source closure; compare input hashes with the declared revision"
if not args.source_sha:
    args.source_sha = subprocess.check_output(["git", "-C", str(root), "rev-parse", "HEAD"], text=True).strip()
    source_status = subprocess.check_output(["git", "-C", str(root), "status", "--porcelain"], text=True)
receipt = {
    "scope": "Complete original updateMemory method; synthetic fetch/access/visibility boundaries",
    "notCovered": ["SwiftData query execution or durable persistence", "actual scope/consent authority",
                   "NativeToolResult outcome classification", "provider calls", "full app/device"],
    "sourceSHA": args.source_sha,
    "sourceStatus": source_status,
    "inputs": inputs,
    "methodSHA256": hashlib.sha256(method.encode()).hexdigest(),
    "generatedHarnessSHA256": hashlib.sha256(harness.encode()).hexdigest(),
    "platform": platform.platform(),
    "startedAtUTC": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
    "toolchain": subprocess.check_output(["swiftc", "--version"], text=True).strip(),
    "sdkVersion": subprocess.check_output(["xcrun", "--sdk", "macosx", "--show-sdk-version"], text=True).strip(),
    "compileCommand": ["swiftc", "-swift-version", "6", "-parse-as-library",
                       str(generated), "-o", str(output / "memory-update-privacy-tests")],
    "compileTimeoutSeconds": 90,
    "testTimeoutSeconds": 15,
}
compiled = subprocess.run(receipt["compileCommand"], stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT, text=True, timeout=90)
(output / "compile.log").write_text(compiled.stdout)
receipt["compileExitCode"] = compiled.returncode
receipt["testExitCode"] = None
if compiled.returncode == 0:
    tested = subprocess.run([str(output / "memory-update-privacy-tests")],
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                            text=True, timeout=15)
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
    and len(receipt.get("cases", [])) == 6
    and all(c["status"] == "EXECUTED_PASS" for c in receipt["cases"])
)
receipt["finishedAtUTC"] = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
(output / "receipt.json").write_text(json.dumps(receipt, indent=2, sort_keys=True) + "\n")
print(json.dumps({"passed": receipt["passed"], "sourceSHA": receipt["sourceSHA"],
                 "compileExitCode": receipt["compileExitCode"],
                 "testExitCode": receipt["testExitCode"],
                 "caseCount": len(receipt.get("cases", [])), "receipt": str(output / "receipt.json")}))
raise SystemExit(0 if receipt["passed"] else 1)
