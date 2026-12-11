#!/usr/bin/env python3
"""Interpret one frozen source scan and verify its actual source-cache inputs; never invoke Go."""

import base64
from collections import Counter, defaultdict
from datetime import datetime, timezone
import gzip
import hashlib
import json
from pathlib import Path, PurePosixPath
import zipfile

WORK = Path("/Users/m1/builds/hanlin-linux-source-reachability-0804-ff770f81")
INSPECTOR = Path("/Users/m1/builds/hanlin-linux-inspector-0804-ff770f81/run-r2")
RECEIPTS = WORK / "receipts"
ROOT_PACKAGE = "github.com/swipt-automation/SwiptermKit/libswipterm"


def sha(path):
    path = Path(path)
    assert path.is_file() and not path.is_symlink(), str(path)
    h = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def escape(value):
    return "".join("!" + c.lower() if c.isupper() else c for c in value)


def decode_stream(raw):
    decoder, offset, rows = json.JSONDecoder(), 0, []
    while offset < len(raw):
        while offset < len(raw) and raw[offset].isspace():
            offset += 1
        if offset == len(raw):
            break
        row, offset = decoder.raw_decode(raw, offset)
        assert isinstance(row, dict) and len(row) == 1
        rows.append(row)
    return rows


def verify_modules(expected_modules):
    inventory_path = INSPECTOR / "receipts/module-inputs.json"
    inventory = json.loads(inventory_path.read_text())["modules"]
    assert len(inventory) == 24
    inputs, total_bytes, observed = [], 0, set()
    for item in inventory:
        for entry in item["files"].values():
            assert sha(entry["target"]) == entry["sha256"]
        if item["module"] not in expected_modules:
            continue
        assert item["version"] == expected_modules[item["module"]]
        archive = Path(item["files"]["zip"]["target"])
        directory = INSPECTOR / "modules" / (escape(item["module"]) + "@" + escape(item["version"]))
        assert archive.with_suffix(".ziphash").read_text().strip() == item["goSum"]
        prefix = item["module"] + "@" + item["version"] + "/"
        hashes, names = {}, set()
        with zipfile.ZipFile(archive) as bundle:
            assert len(bundle.infolist()) <= 20000
            for member in bundle.infolist():
                if member.is_dir():
                    continue
                assert member.filename.startswith(prefix)
                relative = PurePosixPath(member.filename[len(prefix):])
                assert relative.parts and not relative.is_absolute() and ".." not in relative.parts
                assert str(relative) not in names and member.file_size <= 32 * 1024**2
                names.add(str(relative))
                total_bytes += member.file_size
                assert total_bytes <= 256 * 1024**2
                h = hashlib.sha256()
                with bundle.open(member) as stream:
                    for data in iter(lambda: stream.read(1024 * 1024), b""):
                        h.update(data)
                hashes[member.filename] = h.hexdigest()
                assert sha(directory / str(relative)) == h.hexdigest()
        actual_files = set()
        for path in directory.rglob("*"):
            assert not path.is_symlink()
            if path.is_file():
                actual_files.add(str(path.relative_to(directory)))
        assert names == actual_files
        listing = "".join(hashes[name] + "  " + name + "\n" for name in sorted(hashes))
        h1 = "h1:" + base64.b64encode(hashlib.sha256(listing.encode()).digest()).decode()
        assert h1 == item["goSum"]
        inputs.append({"path": item["module"], "version": item["version"], "archive": str(archive),
                       "zipSHA256": item["files"]["zip"]["sha256"], "goModSHA256": item["files"]["mod"]["sha256"],
                       "goSumH1": h1, "goModH1": item["goModSum"], "sourceFilesCompared": len(names),
                       "sourceFileHashListingSHA256": hashlib.sha256(listing.encode()).hexdigest()})
        observed.add(item["module"])
    assert observed == set(expected_modules)
    return {"status": "EXACT_SOURCE_BYTES_VERIFIED", "inputInventorySHA256": sha(inventory_path),
            "allStagedArchivesRehashed": 24, "consumedModules": inputs,
            "sourceBytesCompared": total_bytes,
            "licenseScope": "Actual source-byte binding to previously reviewed pinned module archives, not a new legal approval"}


def main():
    output = RECEIPTS / "source-assessment.json"
    assert not output.exists()
    raw_path = RECEIPTS / "govulncheck-source.stdout.jsonl"
    summary = json.loads((RECEIPTS / "summary.json").read_text())
    assert summary["sourceScanInvocations"] == 1 and summary["automaticRetries"] == 0
    assert summary["status"] == "SOURCE_COMMAND_COMPLETED_NOT_SECURITY_CLEARANCE"
    assert summary["originalSourceUnchanged"] and summary["command"]["exitCode"] == 0
    assert sha(raw_path) == summary["command"]["stdout"]["sha256"]
    assert (RECEIPTS / "govulncheck-source.stderr.txt").read_bytes() == b""
    raw = raw_path.read_bytes()
    rows = decode_stream(raw.decode())
    configs = [row["config"] for row in rows if "config" in row]
    sboms = [row["SBOM"] for row in rows if "SBOM" in row]
    assert len(configs) == len(sboms) == 1
    config, sbom = configs[0], sboms[0]
    assert config["scanner_version"] == "v1.10.0" and config["go_version"] == "go1.26.8"
    assert config["scan_mode"] == "source" and config["scan_level"] == "symbol"
    assert sbom["go_version"] == "go1.26.8" and sbom["roots"] == [ROOT_PACKAGE]
    source_inputs = json.loads((RECEIPTS / "source-inputs.json").read_text())
    assert source_inputs["sourceRevision"] == "3e36254af48c34214e739f5b5a0c09ae220a49ca"
    assert not source_inputs["standaloneMacOSVMMArchiveExists"]
    for name, value in source_inputs["files"].items():
        assert sha(WORK / "source" / name) == value
    module_versions = {row["path"]: row["version"] for row in sbom["modules"]
                       if row["path"] not in {"stdlib", "github.com/swipt-automation/SwiptermKit"}}
    assert len(module_versions) == 7
    binding = verify_modules(module_versions)
    entries = {row["osv"]["id"]: row["osv"] for row in rows if "osv" in row}
    findings = defaultdict(list)
    for row in rows:
        if "finding" in row:
            finding = row["finding"]
            assert finding["osv"] in entries and finding["trace"]
            findings[finding["osv"]].append(finding)
    matrix = []
    for identifier, items in sorted(findings.items()):
        calls = [item for item in items if item["trace"][0].get("function")]
        packages = [item for item in items if not item["trace"][0].get("function") and item["trace"][0].get("package")]
        modules = [item for item in items if not item["trace"][0].get("package")]
        for item in calls:
            root = item["trace"][-1]
            assert root.get("package") == ROOT_PACKAGE and root.get("function")
            filename = root.get("position", {}).get("filename")
            if filename:
                assert filename in source_inputs["files"]
        sample = min(calls or packages or modules, key=lambda item: len(item["trace"]))
        matrix.append({"id": identifier, "summary": entries[identifier].get("summary", ""),
                       "highestObservedLevel": "SOURCE_CALL_TRACE" if calls else "IMPORTED_PACKAGE" if packages else "MODULE_VERSION",
                       "functionTraceEvents": len(calls), "packageOnlyEvents": len(packages), "moduleOnlyEvents": len(modules),
                       "fixedVersionsReported": sorted({item.get("fixed_version", "") for item in items}),
                       "rootFunctions": sorted({item["trace"][-1]["function"] for item in calls}),
                       "shortestObservedTrace": sample["trace"],
                       "advisoryURL": "https://pkg.go.dev/vuln/" + identifier,
                       "advisoryJSONSHA256": hashlib.sha256(json.dumps(entries[identifier], sort_keys=True, separators=(",", ":")).encode()).hexdigest()})
    levels = Counter(item["highestObservedLevel"] for item in matrix)
    assert len(matrix) == 17 and levels == {"SOURCE_CALL_TRACE": 11, "IMPORTED_PACKAGE": 2, "MODULE_VERSION": 4}
    assert sum(item["functionTraceEvents"] for item in matrix) == 383
    assessment = {"schema": 1, "status": "SOURCE_CALL_PATH_EVIDENCE_RECORDED", "recordedAt": datetime.now(timezone.utc).isoformat(),
                  "summarizerSHA256": sha(__file__),
                  "sourceRevision": summary["sourceRevision"], "packageRevision": summary["packageRevision"],
                  "controllerRevision": summary["controllerRevision"], "rawSummarySHA256": sha(RECEIPTS / "summary.json"),
                  "rawJSONSHA256": sha(raw_path), "rawJSONBytes": len(raw), "messageCount": len(rows),
                  "messageTypes": dict(Counter(key for row in rows for key in row)),
                  "config": config, "sbom": sbom, "matchedAdvisories": matrix, "highestLevelCounts": dict(levels),
                  "inputBinding": binding, "sourceFilesUnchanged": len(source_inputs["files"]),
                  "sourceLoadSucceededWithoutStandaloneVMMArchive": True, "CGOEnabled": True,
                  "buildTags": ["macos"], "GOOS": "darwin", "GOARCH": "arm64",
                  "securityClearance": False, "exploitabilityVerified": False, "distributionAllowed": False,
                  "scopeLimitations": ["Conservative library entry roots are selected by govulncheck; a trace does not establish a reachable user action in either Hanlin app.",
                                       "Interface/function-value approximation can create extra possible paths; reflection/unsafe/dynamic behavior limits coverage.",
                                       "No Swift, C, VMM, Linux kernel, rootfs, physical-device or exploit execution coverage.",
                                       "The two imported-package-only and four module-only advisories have no source function trace in this scan; that absence is not a safety proof.",
                                       "JSON exit zero indicates tool completion, not absence of vulnerabilities."]}
    output.write_text(json.dumps(assessment, indent=2, sort_keys=True) + "\n")
    (RECEIPTS / "matched-advisory-records.json").write_text(json.dumps({key: entries[key] for key in sorted(findings)}, indent=2, sort_keys=True) + "\n")
    compressed = gzip.compress(raw, compresslevel=9, mtime=0)
    (RECEIPTS / "govulncheck-source.stdout.json.gz").write_bytes(compressed)
    assert gzip.decompress(compressed) == raw
    print(json.dumps({"status": assessment["status"], "matchedAdvisories": len(matrix),
                      "highestLevelCounts": dict(levels), "sourceModulesBound": len(binding["consumedModules"]),
                      "sourceBytesCompared": binding["sourceBytesCompared"], "assessmentSHA256": sha(output),
                      "rawGzipSHA256": sha(RECEIPTS / "govulncheck-source.stdout.json.gz")}))


if __name__ == "__main__":
    main()
