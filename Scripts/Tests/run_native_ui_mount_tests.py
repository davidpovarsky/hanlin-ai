#!/usr/bin/env python3
"""Run the original Native UI mount observer and its original AppKit test suite.

The copied modules are an exact source slice, not a full ChatUI/package/app build.
No alternate tracker, window, permission source, or result implementation is used.
"""
import argparse
import hashlib
import json
from pathlib import Path
import platform
import re
import shutil
import subprocess
import time

parser = argparse.ArgumentParser()
parser.add_argument("--output", type=Path, required=True)
parser.add_argument("--source-sha", help="Exact Git revision of exported product source")
parser.add_argument("--filter", default="HanlinHostNativeUIMountObserverTests")
parser.add_argument("--expected-tests", type=int, default=10)
args = parser.parse_args()
root = Path(__file__).resolve().parents[2]
output = args.output.resolve()
output.mkdir(parents=True, exist_ok=False)
directories = {
    "HanlinPlatformContracts": "Packages/HanlinPlatform/Sources/HanlinPlatformContracts",
    "HanlinHostContracts": "Packages/HanlinAgentSDK/Sources/HanlinHostContracts",
}
files = {
    "HanlinChatUI/HanlinHostNativeUIMountObserver.swift":
        "Packages/HanlinPresentationSDK/Sources/HanlinChatUI/HanlinHostNativeUIMountObserver.swift",
    "HanlinChatUITests/HanlinHostNativeUIMountObserverTests.swift":
        "Packages/HanlinPresentationSDK/Tests/HanlinChatUITests/HanlinHostNativeUIMountObserverTests.swift",
}
inputs = {}
for module, relative in directories.items():
    source = root / relative
    shutil.copytree(source, output / "Sources" / module)
    for file in source.rglob("*"):
        if file.is_file():
            inputs[file.relative_to(root).as_posix()] = hashlib.sha256(file.read_bytes()).hexdigest()
for target, relative in files.items():
    source = root / relative
    target = output / "Sources" / target
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_bytes(source.read_bytes())
    inputs[relative] = hashlib.sha256(source.read_bytes()).hexdigest()
runner = Path("Scripts/Tests/run_native_ui_mount_tests.py")
inputs[str(runner)] = hashlib.sha256((root / runner).read_bytes()).hexdigest()
manifest = """// swift-tools-version: 6.2
import PackageDescription
let package = Package(name: "HanlinOriginalMountProof", platforms: [.macOS(.v26)], targets: [
    .target(name: "HanlinPlatformContracts", resources: [.process("Resources")]),
    .target(name: "HanlinHostContracts", dependencies: ["HanlinPlatformContracts"]),
    .target(name: "HanlinChatUI", dependencies: ["HanlinHostContracts", "HanlinPlatformContracts"]),
    .testTarget(name: "HanlinChatUITests", dependencies: ["HanlinChatUI", "HanlinHostContracts", "HanlinPlatformContracts"],
                path: "Sources/HanlinChatUITests"),
], swiftLanguageModes: [.v6])
"""
(output / "Package.swift").write_text(manifest)
source_status = "exported source; verify input hashes against the declared revision"
if not args.source_sha:
    args.source_sha = subprocess.check_output(["git", "-C", str(root), "rev-parse", "HEAD"], text=True).strip()
    source_status = subprocess.check_output(["git", "-C", str(root), "status", "--porcelain"], text=True)
command = ["swift", "test", "--package-path", str(output), "--jobs", "2", "--filter", args.filter]
receipt = {
    "scope": "Original mount observer + original AppKit NSWindow tests and canonical contract modules",
    "notCovered": ["full ChatUI package", "iOS UIKit", "app factory", "business result/resume", "physical device"],
    "sourceSHA": args.source_sha, "sourceStatus": source_status, "inputs": inputs,
    "manifestSHA256": hashlib.sha256(manifest.encode()).hexdigest(), "command": command,
    "platform": platform.platform(), "startedAtUTC": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
    "toolchain": subprocess.check_output(["swift", "--version"], text=True).strip(),
}
started = time.monotonic()
with (output / "native-test.log").open("w") as log:
    result = subprocess.run(command, stdout=log, stderr=subprocess.STDOUT)
receipt["durationSeconds"] = round(time.monotonic() - started, 3)
receipt["exitCode"] = result.returncode
counts = re.findall(r"Test run with (\d+) tests? ", (output / "native-test.log").read_text())
receipt["executedTestCount"] = int(counts[-1]) if counts else None
receipt["expectedTestCount"] = args.expected_tests
receipt["testCountMatched"] = receipt["executedTestCount"] == args.expected_tests
receipt["finishedAtUTC"] = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
receipt["logSHA256"] = hashlib.sha256((output / "native-test.log").read_bytes()).hexdigest()
(output / "receipt.json").write_text(json.dumps(receipt, indent=2, sort_keys=True) + "\n")
print(json.dumps({k: v for k, v in receipt.items() if k != "inputs"}, indent=2))
print((output / "native-test.log").read_text()[-20000:])
raise SystemExit(result.returncode or (0 if receipt["testCountMatched"] else 1))
