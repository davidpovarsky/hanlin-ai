#!/usr/bin/env python3
"""One-off final inventory/Git parity reader; never runs the inventory or loader."""

import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import re
import selectors
import shutil
import stat
import subprocess
import sys
import time
from datetime import datetime, timezone


LIMITS = {"filenameBytes": 8 * 1024 ** 2, "manifestBytes": 16 * 1024 ** 2,
          "aggregateBytes": 128 * 1024 ** 2, "reportBytes": 128 * 1024 ** 2,
          "manifests": 20000}
NAMES = ("Package.swift", "Package.resolved", "package.json", "package-lock.json", "dependency-lock.json")
NATIVE = "RuntimeDependencies.lock.json"
REGISTRY = "Scripts/Runtime/upstream-sources.json"
SOURCES = ("Scripts/Runtime/inventory-upstream-dependencies.mjs", "Scripts/Runtime/upstream-source-monitor.mjs")
PATHSPECS = [":(glob)**/" + name for name in NAMES] + [":(top)" + NATIVE]
PASSED = {"EXECUTED_PASS", "REUSED_VERIFIED_PASS"}
DIGEST = re.compile(r"[a-f0-9]{64}\Z")
OID = re.compile(r"(?:[a-f0-9]{40}|[a-f0-9]{64})\Z")
EXCLUDED = re.compile(r"(?:^|/)(?:node_modules|Vendor|Reference|Prepared|Artifacts)(?:/|$)|/Resources/NativeScriptSharedRuntime/|/Tests/(?:DownstreamFixtures|Fixtures)/")


class VerificationError(Exception):
    pass


def require(condition, message):
    if not condition:
        raise VerificationError(message)


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def strict_json(data):
    def pairs(values):
        result = {}
        for key, value in values:
            require(key not in result, "Duplicate JSON key: " + key)
            result[key] = value
        return result

    def constant(value):
        raise VerificationError("Non-finite JSON constant: " + value)

    def number(value):
        result = float(value)
        require(math.isfinite(result), "Non-finite JSON number")
        return result

    return json.loads(data, object_pairs_hook=pairs, parse_constant=constant, parse_float=number)


def json_equal(left, right):
    if isinstance(left, bool) or isinstance(right, bool):
        return type(left) is type(right) and left == right
    if isinstance(left, dict) and isinstance(right, dict):
        return set(left) == set(right) and all(json_equal(left[key], right[key]) for key in left)
    if isinstance(left, list) and isinstance(right, list):
        return len(left) == len(right) and all(json_equal(a, b) for a, b in zip(left, right))
    if isinstance(left, (int, float)) and isinstance(right, (int, float)):
        return left == right
    return type(left) is type(right) and left == right


def safe_relative(value, ascii_only=False):
    require(isinstance(value, str) and value and not value.startswith("/") and "\0" not in value,
            "Invalid relative path")
    require(all(part not in ("", ".", "..") for part in value.split("/")), "Unsafe relative path: " + value)
    if ascii_only:
        require(re.fullmatch(r"[A-Za-z0-9_./-]+", value) is not None, "Unsafe evidence path: " + value)
    return value


def file_state(info):
    return [info.st_dev, info.st_ino, info.st_size, info.st_mtime_ns, info.st_ctime_ns]


def read_regular(path, limit, retain=False):
    path = Path(os.path.abspath(path))
    require(os.path.realpath(path) == str(path), "Symlink traversal is not allowed: " + str(path))
    before = path.lstat()
    require(stat.S_ISREG(before.st_mode) and before.st_size <= limit, "Nonregular or oversized input: " + str(path))
    fd = os.open(path, os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_NONBLOCK", 0))
    digest, count, chunks = hashlib.sha256(), 0, []
    try:
        opened = os.fstat(fd)
        require(file_state(opened) == file_state(before), "Input changed before read: " + str(path))
        while True:
            chunk = os.read(fd, min(65536, limit - count + 1))
            if not chunk:
                break
            count += len(chunk)
            require(count <= limit and count <= before.st_size, "Input grew while reading: " + str(path))
            digest.update(chunk)
            if retain:
                chunks.append(chunk)
        require(count == before.st_size and file_state(os.fstat(fd)) == file_state(before),
                "Input changed while reading: " + str(path))
    finally:
        os.close(fd)
    return {"path": str(path), "bytes": count, "sha256": digest.hexdigest(), "state": file_state(before)}, b"".join(chunks)


class GitPipe:
    """Bounded local Git stdout/stderr; no shell, credentials, hooks or updater."""

    def __init__(self, root, args):
        self.process = subprocess.Popen([shutil.which("git") or "git", "--no-optional-locks", "-c", "core.fsmonitor=false", *args],
                                        cwd=root, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        self.selector = selectors.DefaultSelector()
        self.selector.register(self.process.stdout, selectors.EVENT_READ, "stdout")
        self.selector.register(self.process.stderr, selectors.EVENT_READ, "stderr")
        self.buffer, self.errors = bytearray(), bytearray()
        self.stdout_open = True
        self.deadline = time.monotonic() + 45

    def __enter__(self):
        return self

    def __exit__(self, *_):
        try:
            if not self.process.stdin.closed:
                self.process.stdin.close()
        except (BrokenPipeError, OSError):
            pass
        if self.process.poll() is None:
            self.process.kill()
        self.process.wait(timeout=5)
        self.process.stdout.close()
        self.process.stderr.close()
        self.selector.close()

    def pump(self):
        remaining = self.deadline - time.monotonic()
        require(remaining > 0, "Local Git read exceeded its 45-second budget")
        require(self.selector.get_map(), "Unexpected Git EOF")
        events = self.selector.select(remaining)
        require(events, "Local Git read timed out")
        for key, _ in events:
            data = os.read(key.fd, 65536)
            if not data:
                self.selector.unregister(key.fileobj)
                if key.data == "stdout":
                    self.stdout_open = False
            elif key.data == "stdout":
                self.buffer.extend(data)
            else:
                self.errors.extend(data)
                require(len(self.errors) <= 65536, "Git stderr exceeded its bound")

    def send(self, value):
        self.process.stdin.write(value)
        self.process.stdin.flush()

    def read(self, count):
        while len(self.buffer) < count:
            require(self.stdout_open, "Truncated Git object payload")
            self.pump()
        result = bytes(self.buffer[:count])
        del self.buffer[:count]
        return result

    def line(self, limit=256):
        while True:
            end = self.buffer.find(b"\n")
            if end >= 0:
                require(end < limit, "Oversized Git object header")
                return self.read(end + 1)[:-1]
            require(len(self.buffer) < limit and self.stdout_open, "Malformed/truncated Git object header")
            self.pump()

    def collect(self, limit):
        chunks, count = [], 0
        while self.selector.get_map() or self.buffer:
            if self.buffer:
                count += len(self.buffer)
                require(count <= limit, "Git output exceeded its bound")
                chunks.append(bytes(self.buffer))
                self.buffer.clear()
            if self.selector.get_map():
                self.pump()
        return b"".join(chunks)

    def finish(self):
        if not self.process.stdin.closed:
            self.process.stdin.close()
        self.collect(0)
        remaining = max(0.001, self.deadline - time.monotonic())
        code = self.process.wait(timeout=remaining)
        require(code == 0, "Git exited %s: %s" % (code, self.errors.decode("utf-8", "replace")[:2000]))


def git(root, args, limit=LIMITS["filenameBytes"]):
    with GitPipe(root, args) as process:
        process.process.stdin.close()
        result = process.collect(limit)
        process.finish()
        return result


def index_rows(raw, exclude=False):
    rows = {}
    for record in raw.decode("utf-8", "strict").split("\0"):
        if not record:
            continue
        match = re.fullmatch(r"([A-Z?]) ([0-7]{6}) ([a-f0-9]{40}(?:[a-f0-9]{24})?) ([0-3])\t([\s\S]+)", record)
        require(match is not None, "Malformed Git index entry")
        tag, mode, oid, stage, path = match.groups()
        safe_relative(path)
        if exclude and EXCLUDED.search(path):
            continue
        require(stage == "0" and path not in rows, "Unmerged/duplicate index path: " + path)
        require(mode in ("100644", "100755"), "Nonregular tracked input: " + path)
        rows[path] = {"path": path, "gitBlobID": oid, "skipWorktree": tag == "S"}
    require(len(rows) <= LIMITS["manifests"], "Selected file count exceeds the inventory bound")
    return rows


def hash_git_blobs(root, entries, caps):
    oids = list(dict.fromkeys(entry["gitBlobID"] for entry in entries.values()))
    sizes = {}
    with GitPipe(root, ["cat-file", "--batch-check"]) as process:
        for oid in oids:
            process.send((oid + "\n").encode("ascii"))
            fields = process.line().decode("ascii").split(" ")
            require(len(fields) == 3 and fields[:2] == [oid, "blob"] and fields[2].isdigit(), "Git object type/identity mismatch")
            sizes[oid] = int(fields[2])
            require(sizes[oid] <= LIMITS["manifestBytes"], "Git blob exceeds the original per-file budget")
        process.finish()
    logical_bytes = sum(sizes[entry["gitBlobID"]] for entry in entries.values())
    require(logical_bytes <= LIMITS["aggregateBytes"], "Git inputs exceed the original logical aggregate budget")
    for path, entry in entries.items():
        require(sizes[entry["gitBlobID"]] <= caps[path], "Input exceeds its specific cap: " + path)
    hashes, native_bytes = {}, bytearray()
    native_oid = entries[NATIVE]["gitBlobID"]
    with GitPipe(root, ["cat-file", "--batch"]) as process:
        for oid in oids:
            process.send((oid + "\n").encode("ascii"))
            size = sizes[oid]
            require(process.line() == (oid + " blob " + str(size)).encode("ascii"), "Git blob header changed")
            content_hash = hashlib.sha256()
            object_hash = hashlib.new("sha1" if len(oid) == 40 else "sha256")
            object_hash.update(("blob " + str(size) + "\0").encode("ascii"))
            remaining = size
            while remaining:
                chunk = process.read(min(remaining, 65536))
                remaining -= len(chunk)
                content_hash.update(chunk)
                object_hash.update(chunk)
                if oid == native_oid:
                    native_bytes.extend(chunk)
            require(process.read(1) == b"\n" and object_hash.hexdigest() == oid, "Git blob framing/content identity mismatch")
            hashes[oid] = {"bytes": size, "sha256": content_hash.hexdigest()}
        process.finish()
    return hashes, bytes(native_bytes), logical_bytes


def verify(args, receipt):
    root = Path(args.root).resolve(strict=True)
    require(root.is_dir(), "Root is not a directory")
    require(OID.fullmatch(args.expected_head) is not None, "Expected HEAD must be an immutable Git object ID")
    require(DIGEST.fullmatch(args.report_sha256) is not None, "Expected report SHA256 is required")
    receipt.update({"root": str(root), "expectedHead": args.expected_head, "expectedReportSHA256": args.report_sha256})
    head = git(root, ["rev-parse", "HEAD"], 256).decode().strip()
    require(head == args.expected_head, "Source HEAD is not the authorized final commit")
    git(root, ["diff-index", "--cached", "--quiet", head, "--"], 1024)
    report_info, report_data = read_regular(Path(args.report), LIMITS["reportBytes"], retain=True)
    require(report_info["sha256"] == args.report_sha256, "Report digest differs from the parent execution receipt")
    report = strict_json(report_data)
    require(isinstance(report, dict) and type(report.get("schemaVersion")) is int and report["schemaVersion"] == 1, "Unknown inventory report schema")
    require(report.get("sourceSHA") == head and report.get("nodeTool") == "v24.22.1", "Report source/Node identity mismatch")
    receipt["report"] = {key: report_info[key] for key in ("path", "bytes", "sha256")}
    snapshot = git(root, ["ls-files", "-t", "--stage", "-z", "--", *PATHSPECS])
    manifests = index_rows(snapshot, exclude=True)
    require(NATIVE in manifests, "Native lock is not committed")
    rows = report.get("manifests")
    require(isinstance(rows, list) and all(isinstance(row, dict) for row in rows), "Manifest report rows missing")
    by_path = {}
    for row in rows:
        path = safe_relative(row.get("path"))
        require(path not in by_path, "Duplicate report manifest: " + path)
        by_path[path] = row
    require(set(by_path) == set(manifests) - {NATIVE}, "Report manifest path set differs from the committed inventory inputs")
    extras, local, payloads = {}, {}, {}

    def extra(path, cap, role, parse=False):
        safe_relative(path, ascii_only=True)
        if path in extras:
            require(extras[path]["cap"] == cap, "Conflicting explicit payload cap")
            extras[path]["roles"].append(role)
            return payloads.get(path)
        info, data = read_regular(root / path, cap, retain=parse)
        extras[path] = {"cap": cap, "roles": [role]}
        local[path] = info
        if parse:
            payloads[path] = strict_json(data)
        return payloads.get(path)

    registry = extra(REGISTRY, LIMITS["manifestBytes"], "source-registry", parse=True)
    require(isinstance(registry, dict) and registry.get("schemaVersion") == 1 and isinstance(registry.get("sources"), list), "Source registry shape differs")
    for path in SOURCES:
        extra(path, LIMITS["manifestBytes"], "original-reader-source")
    monitoring = report.get("sourceMonitoring")
    require(isinstance(monitoring, dict) and monitoring.get("schemaVersion") == 1 and monitoring.get("sourceCount") == len(registry["sources"]), "Source monitoring count/schema mismatch")
    monitor_rows = monitoring.get("monitors")
    require(isinstance(monitor_rows, list), "Source monitoring rows missing")
    monitor_by_path = {}
    for monitor in monitor_rows:
        require(isinstance(monitor, dict), "Malformed monitor row")
        path = monitor.get("manifestPath")
        require(isinstance(path, str) and path not in monitor_by_path, "Duplicate/missing monitor path")
        monitor_by_path[path] = monitor
    expected_monitors, gate_bindings = set(), []
    for source in registry["sources"]:
        require(isinstance(source, dict), "Malformed source registry row")
        path = source.get("candidateManifest")
        if path is None:
            continue
        require(isinstance(path, str) and re.fullmatch(r"Scripts/Runtime/UpstreamCandidates/[a-z][a-z0-9-]+\.json", path), "Unsafe candidate path")
        require(path not in expected_monitors and path in monitor_by_path, "Missing/duplicate candidate monitor")
        expected_monitors.add(path)
        candidate = extra(path, 262144, "candidate-manifest", parse=True)
        monitor = monitor_by_path[path]
        require(isinstance(candidate, dict) and candidate.get("mode") == "monitor-only", "Candidate is not monitor-only")
        for flag in ("productDependency", "automaticPromotion", "otaCodeUpdates"):
            require(candidate.get(flag) is False, "Candidate product flag is not false: " + flag)
        for flag in ("productDependency", "distributionAllowed", "automaticPromotion", "nativeAcceptanceVerified"):
            require(monitor.get(flag) is False, "Monitor product flag is not false: " + flag)
        require(monitor.get("metadataStatus") == "MONITOR_ONLY", "Monitor metadata status differs")
        require(monitor.get("manifestSHA256") == local[path]["sha256"], "Candidate/report digest mismatch")
        require(monitor.get("repository") == source.get("repository") == candidate.get("repository"), "Candidate repository binding differs")
        require(monitor.get("sourceRevision") == source.get("revision") == candidate.get("sourceRevision"), "Candidate source binding differs")
        require(json_equal(monitor.get("release"), candidate.get("release")) and json_equal(monitor.get("reportedGates"), candidate.get("gates")), "Candidate reported release/gates differ")
        gates = candidate.get("gates")
        checks = monitor.get("evidenceChecks")
        require(isinstance(gates, dict) and isinstance(checks, list), "Gate evidence shape missing")
        by_gate = {}
        for check in checks:
            require(isinstance(check, dict) and isinstance(check.get("gate"), str) and check["gate"] not in by_gate, "Duplicate/missing gate evidence check")
            by_gate[check["gate"]] = check
        passed = {name for name, gate in gates.items() if isinstance(gate, dict) and gate.get("status") in PASSED}
        require(set(by_gate) == passed, "Passed-gate evidence set differs")
        for name in sorted(passed):
            gate, check = gates[name], by_gate[name]
            evidence_path = safe_relative(gate.get("evidencePath"), ascii_only=True)
            digest = gate.get("evidenceSHA256")
            require(isinstance(digest, str) and DIGEST.fullmatch(digest), "Passed gate digest missing")
            payload = extra(evidence_path, 1048576, "passed-gate:" + name, parse=name == "nativePOC")
            info = local[evidence_path]
            require(info["bytes"] > 0 and info["sha256"] == digest, "Passed gate bytes differ from candidate")
            require(check.get("path") == evidence_path and check.get("sha256") == digest and check.get("bytes") == info["bytes"], "Report passed-gate binding differs")
            if name == "nativePOC":
                require(isinstance(payload, dict), "Native POC payload is not an object")
                for flag in ("distribution_admitted", "g0_accepted", "g1_accepted", "native_acceptance_verified", "physical_device_acceptance", "production_integration", "security_clearance", "full_source_rebuild", "performance_comparison"):
                    require(payload.get(flag) is False, "Native evidence product flag is not false: " + flag)
            gate_bindings.append({"candidatePath": path, "gate": name, "path": evidence_path, "sha256": digest, "bytes": info["bytes"], "reportedResult": check.get("result")})
    require(set(monitor_by_path) == expected_monitors, "Report contains unregistered monitors")
    extra_snapshot = git(root, ["ls-files", "-t", "--stage", "-z", "--", *[":(top,literal)" + path for path in sorted(extras)]])
    extra_entries = index_rows(extra_snapshot)
    require(set(extra_entries) == set(extras), "An explicit source/gate payload is not committed")
    entries = dict(manifests)
    for path, entry in extra_entries.items():
        require(path not in entries or entries[path] == entry, "Conflicting Git index identity")
        entries[path] = entry
    caps = {path: LIMITS["manifestBytes"] for path in manifests}
    caps.update({path: value["cap"] for path, value in extras.items()})
    hashes, native_data, aggregate_all = hash_git_blobs(root, entries, caps)
    fallback = 0
    parity_rows = []
    for path, entry in sorted(manifests.items()):
        blob = hashes[entry["gitBlobID"]]
        if path not in local:
            try:
                local[path], _ = read_regular(root / path, LIMITS["manifestBytes"])
            except FileNotFoundError:
                require(entry["skipWorktree"], "Missing manifest without skip-worktree: " + path)
                local[path] = None
        source = "working-tree" if local[path] is not None else "git-index-blob"
        if local[path] is not None:
            require(local[path]["sha256"] == blob["sha256"] and local[path]["bytes"] == blob["bytes"], "Working manifest differs from HEAD: " + path)
        else:
            fallback += 1
        if path != NATIVE:
            row = by_path[path]
            require(row.get("gitBlobID") == entry["gitBlobID"] and row.get("sha256") == blob["sha256"], "Report manifest blob/digest differs: " + path)
            require(row.get("matchesIndex") is True and row.get("contentSource") == source, "Report manifest origin/index parity differs: " + path)
        parity_rows.append({"path": path, "gitBlobID": entry["gitBlobID"], **blob, "contentSource": source})
    explicit_rows = []
    for path, entry in sorted(extra_entries.items()):
        blob = hashes[entry["gitBlobID"]]
        require(local[path]["sha256"] == blob["sha256"] and local[path]["bytes"] == blob["bytes"], "Explicit input differs from HEAD: " + path)
        explicit_rows.append({"path": path, "roles": extras[path]["roles"], "gitBlobID": entry["gitBlobID"], **blob})
    evidence = report.get("readEvidence")
    require(isinstance(evidence, dict), "Inventory readEvidence missing")
    manifest_bytes = sum(hashes[entry["gitBlobID"]]["bytes"] for entry in manifests.values())
    native_hash = hashes[manifests[NATIVE]["gitBlobID"]]["sha256"]
    native_source = "working-tree" if local[NATIVE] is not None else "git-index-blob"
    expected_read = {"filenameQuery": "original manifest basenames and native lock only", "filenameBytes": len(snapshot),
                     "eligibleFilesIncludingNativeLock": len(manifests), "gitBlobFallbackCount": fallback, "workingTreeOverrides": [],
                     "aggregateManifestBytes": manifest_bytes, "nativeLockContentSource": native_source, "nativeLockSHA256": native_hash,
                     "limits": LIMITS}
    require(json_equal(evidence, expected_read), "Inventory readEvidence differs from independent Git/worktree observations")
    require(json_equal(report.get("nativeLock"), strict_json(native_data)), "Report native lock content differs from its Git blob")
    for path, info in local.items():
        target = root / path
        if info is None:
            require(not os.path.lexists(target), "Sparse input appeared during verification: " + path)
        else:
            require(os.path.realpath(target) == str(target) and file_state(target.lstat()) == info["state"], "Input changed during verification: " + path)
    require(file_state(Path(report_info["path"]).lstat()) == report_info["state"], "Report changed during verification")
    require(git(root, ["rev-parse", "HEAD"], 256).decode().strip() == head, "HEAD moved during verification")
    git(root, ["diff-index", "--cached", "--quiet", head, "--"], 1024)
    require(git(root, ["ls-files", "-t", "--stage", "-z", "--", *PATHSPECS]) == snapshot, "Manifest index changed during verification")
    require(git(root, ["ls-files", "-t", "--stage", "-z", "--", *[":(top,literal)" + path for path in sorted(extras)]]) == extra_snapshot, "Explicit-input index changed during verification")
    receipt.update({"status": "PASS", "sourceSHA": head, "nodeToolReported": report["nodeTool"], "indexMatchesHEAD": True,
                    "allOriginalManifestPathsAndGitBlobIDsMatchHEAD": True, "allSelectedInputSHA256MatchHEAD": True,
                    "workingTreeOverrides": [], "manifestCount": len(rows), "eligibleFilesIncludingNativeLock": len(manifests),
                    "gitBlobFallbackCount": fallback, "aggregateManifestBytes": manifest_bytes, "aggregateAllSelectedBytes": aggregate_all,
                    "manifestParity": parity_rows, "explicitInputParity": explicit_rows, "passedGatePayloadParity": gate_bindings,
                    "monitorCount": len(monitor_rows), "allSelectedProductFlagsFalse": True, "readEvidenceMatched": expected_read})


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", required=True)
    parser.add_argument("--expected-head", required=True)
    parser.add_argument("--report", required=True)
    parser.add_argument("--report-sha256", required=True)
    parser.add_argument("--output", required=True)
    args = parser.parse_args()
    private = Path(__file__).resolve().parent
    output = Path(os.path.abspath(args.output))
    require(output.parent.resolve(strict=True) == private, "Output must be a new file beside this private verifier")
    require(not os.path.lexists(output), "Refusing to replace an existing verification receipt")
    require(private != Path(args.root).resolve() and private not in Path(args.root).resolve().parents,
            "Private verifier cannot be an ancestor of the repository")
    require(Path(args.root).resolve() not in private.parents, "Private verifier/output cannot be inside the repository")
    receipt = {"schemaVersion": 1, "status": "FAILED", "scope": "One-off final inventory/Git parity only; no updater or acceptance mechanism",
               "startedUTC": datetime.now(timezone.utc).isoformat(), "argv": sys.argv, "pythonVersion": sys.version,
               "verifierSHA256": sha256(Path(__file__).read_bytes()), "limits": LIMITS,
               "inventoryExecutedByVerifier": False, "loaderExecutedByVerifier": False,
               "nativeReceiptSemanticsReexecuted": False, "nativeAcceptanceVerified": False,
               "productDependency": False, "distributionAllowed": False, "automaticPromotion": False,
               "physicalDeviceAcceptance": False, "runtimeAcceptance": False,
               "limitation": "Binds an already executed original report and selected current Git bytes; the parent retains the actual inventory execution receipt. Does not prove whole-repository worktree cleanliness or perform native/product/device/license acceptance."}
    started = time.monotonic()
    try:
        verify(args, receipt)
    except Exception as error:
        receipt["error"] = type(error).__name__ + ": " + str(error)
    receipt["finishedUTC"] = datetime.now(timezone.utc).isoformat()
    receipt["durationSeconds"] = time.monotonic() - started
    encoded = (json.dumps(receipt, indent=2, sort_keys=True, allow_nan=False) + "\n").encode()
    require(len(encoded) <= LIMITS["reportBytes"], "Verification receipt exceeds its output budget")
    fd = os.open(output, os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_NOFOLLOW", 0), 0o600)
    with os.fdopen(fd, "wb") as stream:
        stream.write(encoded)
    print(json.dumps({"status": receipt["status"], "path": str(output), "bytes": len(encoded), "sha256": sha256(encoded), "error": receipt.get("error")}))
    return 0 if receipt["status"] == "PASS" else 1


if __name__ == "__main__":
    sys.exit(main())
