#!/usr/bin/env python3
"""Close a frozen inspector run by comparing consumed source bytes, without executing Go."""

import argparse
import ast
import base64
from collections import Counter
from datetime import datetime, timezone
import hashlib
import json
import math
from pathlib import Path, PurePosixPath
import zipfile


def sha(path):
    path = Path(path)
    assert path.is_file() and not path.is_symlink(), str(path)
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def escape(value):
    return "".join("!" + char.lower() if char.isupper() else char for char in value)


def verify(work, runner):
    receipts = work / "receipts"
    original = json.loads((receipts / "summary.json").read_text())
    assert original["status"] == "FAILED"
    assert original["error"] == "RuntimeError: RuntimeError: module-verify exited 1"
    assert original["runnerSHA256"] == sha(runner)
    assert original["producerRevision"] == "3e36254af48c34214e739f5b5a0c09ae220a49ca"
    assert original["packageRevision"] == "12384d711b95fce50da5ec43acba78e3be45c0b6"
    expected_names = next(ast.literal_eval(node.value) for node in ast.parse(runner.read_text()).body
                          if isinstance(node, ast.Assign) and
                          any(isinstance(target, ast.Name) and target.id == "TOP_LEVEL" for target in node.targets))
    rows = [json.loads(line) for line in (receipts / "test.stdout.jsonl").read_text().splitlines()]
    runs = Counter(row["Test"] for row in rows if row.get("Action") == "run")
    passes = Counter(row["Test"] for row in rows if row.get("Action") == "pass" and "Test" in row)
    assert runs == passes and all(count == 1 for count in runs.values())
    assert {name for name in runs if "/" not in name} == expected_names
    assert len(runs) == 94 and len(expected_names) == 12
    assert not any(row.get("Action") in {"fail", "skip"} for row in rows)
    assert rows[-1]["Action"] == "pass" and "Test" not in rows[-1]
    assert sum(row.get("Action") == "pass" and "Test" not in row for row in rows) == 1
    for key in ("compile", "execution"):
        assert original[key]["status"] == "PASS" and original[key]["exitCode"] == 0
        for stream in ("stdout", "stderr"):
            assert sha(original[key][stream]["path"]) == original[key][stream]["sha256"]
        for sample in original[key]["observations"]:
            assert not sample.get("abortReason")
            for name in ("aggregateRSSBytes", "aggregatePCPU", "freeDiskBytes", "ownAllocatedStorageBytes"):
                assert math.isfinite(sample[name]) and sample[name] >= 0
            assert sample["aggregateRSSBytes"] <= 2 * 1024**3
            assert sample["freeDiskBytes"] >= 12 * 1024**3
            assert sample["ownAllocatedStorageBytes"] <= 1536 * 1024**2
    for name, item in json.loads((receipts / "source-inputs.json").read_text()).items():
        assert sha(work / "fixture" / name) == item["sha256"]
    binary = work / "inspector.test"
    assert sha(binary) == original["testBinary"]["sha256"]
    assert binary.stat().st_size == original["testBinary"]["bytes"]

    inventory = json.loads((receipts / "module-inputs.json").read_text())["modules"]
    assert len(inventory) == 24
    consumed = []
    cached_ziphash_paths = set((work / "modules/cache/download").rglob("*.ziphash"))
    observed_ziphash_paths = set()
    expanded_total = 0
    for item in inventory:
        for entry in item["files"].values():
            assert sha(entry["target"]) == entry["sha256"]
            assert Path(entry["target"]).stat().st_size == entry["bytes"]
        archive = Path(item["files"]["zip"]["target"])
        ziphash = archive.with_suffix(".ziphash")
        extracted = work / "modules" / (escape(item["module"]) + "@" + escape(item["version"]))
        if not extracted.exists():
            assert not ziphash.exists(), str(ziphash)
            continue
        assert extracted.is_dir() and not extracted.is_symlink()
        observed_ziphash_paths.add(ziphash)
        assert ziphash.read_text().strip() == item["goSum"]
        prefix = item["module"] + "@" + item["version"] + "/"
        expected_files = set()
        content_hashes = {}
        with zipfile.ZipFile(archive) as bundle:
            assert len(bundle.infolist()) <= 20000
            for member in bundle.infolist():
                if member.is_dir():
                    continue
                assert member.filename.startswith(prefix)
                relative = PurePosixPath(member.filename[len(prefix):])
                assert relative.parts and not relative.is_absolute() and ".." not in relative.parts
                assert str(relative) not in expected_files
                assert member.file_size <= 32 * 1024**2
                expanded_total += member.file_size
                assert expanded_total <= 256 * 1024**2
                expected_files.add(str(relative))
                digest = hashlib.sha256()
                with bundle.open(member) as stream:
                    for chunk in iter(lambda: stream.read(1024 * 1024), b""):
                        digest.update(chunk)
                value = digest.hexdigest()
                assert sha(extracted / str(relative)) == value
                content_hashes[member.filename] = value
        actual_files = set()
        for path in extracted.rglob("*"):
            assert not path.is_symlink()
            if path.is_file():
                actual_files.add(str(path.relative_to(extracted)))
        assert actual_files == expected_files
        # Official Go dirhash.Hash1: sorted filenames, SHA256(content), two spaces,
        # filename and newline, then SHA256 and standard base64 of that listing.
        listing = "".join(content_hashes[name] + "  " + name + "\n" for name in sorted(content_hashes))
        h1 = "h1:" + base64.b64encode(hashlib.sha256(listing.encode()).digest()).decode()
        assert h1 == item["goSum"]
        consumed.append({"module": item["module"], "version": item["version"],
                         "zipSHA256": item["files"]["zip"]["sha256"], "h1": h1,
                         "filesCompared": len(expected_files), "extractedPath": str(extracted),
                         "memberHashListingSHA256": hashlib.sha256(listing.encode()).hexdigest()})
    assert len(consumed) == 6 and observed_ziphash_paths == cached_ziphash_paths
    samples = original["compile"]["observations"] + original["execution"]["observations"]
    return {"schema": 1, "status": "BEHAVIOR_AND_CONSUMED_SOURCE_VERIFIED",
            "recordedAt": datetime.now(timezone.utc).isoformat(),
            "producerRevision": original["producerRevision"], "packageRevision": original["packageRevision"],
            "controllerRevision": original["controllerRevision"], "runnerSHA256": sha(runner),
            "verifierSHA256": sha(__file__), "originalSummaryStatus": original["status"],
            "originalSummarySHA256": sha(receipts / "summary.json"),
            "rawTestSHA256": sha(receipts / "test.stdout.jsonl"), "testBinary": original["testBinary"],
            "topLevelGroups": 12, "subtests": 82, "testRunEvents": 94,
            "behavioralExecutions": 1, "compilerExecutions": 1, "testReplaysDuringCloseout": 0,
            "moduleZIPsRehashed": 24, "consumedModules": consumed,
            "expandedSourceBytesCompared": expanded_total,
            "sampledOwnedRSSMaxBytes": max(row["aggregateRSSBytes"] for row in samples),
            "sampledOwnedStorageMaxBytes": max(row["ownAllocatedStorageBytes"] for row in samples),
            "sampledFreeDiskMinBytes": min(row["freeDiskBytes"] for row in samples),
            "moduleVerifyStatus": "FAILED_RETAINED",
            "moduleVerifyLimitation": "First attempt lacked authenticated old transitive metadata; the metadata-only retry reached 18 unused seeded ZIPs without Go-generated ziphash cache markers. This closeout directly verified all six extracted module trees and their current original go.sum h1 values; it does not relabel either go mod verify command as passed.",
            "networkFetchesEnabled": False, "handlerPortWiringVerified": False,
            "swiftOptionPropagationVerified": False, "networkDeviceOperationsRequested": 0,
            "networkSyscallsInstrumented": False, "vmmBuilds": 0,
            "productAcceptance": False, "physicalDeviceAcceptance": False, "distributionAllowed": False}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--work", type=Path, required=True)
    parser.add_argument("--runner", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    assert not args.output.exists()
    result = verify(args.work, args.runner)
    args.output.write_text(json.dumps(result, indent=2, sort_keys=True) + "\n")
    print(json.dumps({key: result[key] for key in ("status", "topLevelGroups", "subtests", "testRunEvents", "expandedSourceBytesCompared")}))
