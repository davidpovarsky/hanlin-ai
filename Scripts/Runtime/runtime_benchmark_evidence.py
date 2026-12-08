"""Validate raw runtime measurements for the existing acceptance collector.

This module executes no workloads, installs no packages and makes no routing
decision. Hash consistency is not authentication or physical-device acceptance.
"""

from __future__ import annotations

import hashlib
import importlib.util
import io
import json
import math
from pathlib import Path
import re
from typing import Any


_spec = importlib.util.spec_from_file_location(
    "hanlin_performance_statistics", Path(__file__).parents[1] / "CI/analyze_performance_results.py")
assert _spec is not None and _spec.loader is not None
_statistics = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_statistics)

STATUSES = {"NOT_RUN", "UNAVAILABLE", "BLOCKED", "EXECUTED"}
VARIANTS = {"baseline", "candidate-off", "candidate-on", "upstream", "reference", "remote"}
METRICS = ("cpuMs", "peakRSSBytes", "physicalFootprintBytes", "energyJoules", "storageBytes",
           "ipaBytes", "rootfsBytes", "bootMs", "installMs", "cancelMs", "networkMs", "uiHitchMs")
SHA256 = re.compile(r"^[0-9a-f]{64}$")
SHA1 = re.compile(r"^[0-9a-f]{40}$")

# Evidence intake is bounded before hashing or JSON decoding. These are tooling
# input limits, not limits imposed on an application runtime or workload.
MAX_MANIFEST_BYTES = 4 * 1024 * 1024
MAX_RAW_BYTES = 16 * 1024 * 1024
MAX_RECEIPT_BYTES = 1024 * 1024
MAX_RECORD_BYTES = 64 * 1024
MAX_SAMPLES = 10_000


class EvidenceError(ValueError):
    pass


def _require(condition: bool, message: str) -> None:
    if not condition:
        raise EvidenceError(message)


def _text(value: Any, label: str) -> str:
    _require(isinstance(value, str) and bool(value.strip()), f"{label}: nonempty string required")
    return value


def _hash(value: Any, label: str, revision: bool = False) -> str:
    _require(isinstance(value, str) and (SHA1 if revision else SHA256).fullmatch(value) is not None,
             f"{label}: exact lowercase {'Git SHA' if revision else 'SHA-256'} required")
    return value


def _number(value: Any, label: str, minimum: float = 0) -> float:
    _require(type(value) in (int, float) and math.isfinite(value) and value >= minimum,
             f"{label}: finite number >= {minimum} required")
    return value


def _json(text: str, label: str) -> Any:
    def pairs(values):
        result = {}
        for key, value in values:
            _require(key not in result, f"{label}: duplicate JSON key {key}")
            result[key] = value
        return result
    try:
        return json.loads(text, object_pairs_hook=pairs,
                          parse_constant=lambda value: (_ for _ in ()).throw(EvidenceError(f"{label}: {value}")))
    except (ValueError, TypeError) as exc:
        raise EvidenceError(f"{label}: {exc}") from exc


def _read_bounded(path: Path, label: str, limit: int, expected: int | None = None) -> bytes:
    _require(path.is_file(), f"{label}: regular file required")
    size = path.stat().st_size
    _require(size <= limit, f"{label}: size limit {limit} bytes exceeded")
    if expected is not None:
        _require(size == expected, f"{label}: artifact byte count mismatch")
    with path.open("rb") as stream:
        data = stream.read(limit + 1)
    _require(len(data) <= limit, f"{label}: size limit {limit} bytes exceeded")
    _require(len(data) == size, f"{label}: artifact changed during read")
    return data


def _artifact(root: Path, reference: Any, label: str,
              limit: int = MAX_RECEIPT_BYTES) -> tuple[Path, bytes]:
    _require(isinstance(reference, dict), f"{label}: artifact reference required")
    name = _text(reference.get("path"), label + ".path")
    _require("\\" not in name and "\0" not in name, f"{label}: invalid artifact path")
    relative = Path(name)
    _require(not relative.is_absolute() and not any(p in (".", "..") for p in name.split("/")),
             f"{label}: artifact must stay inside evidence directory")
    path = root / relative
    for ancestor in (path, *path.parents):
        if ancestor == root:
            break
        _require(not ancestor.is_symlink(), f"{label}: symlink artifact rejected")
    _require(path.resolve().is_relative_to(root.resolve()), f"{label}: artifact escapes evidence directory")
    _require(path.is_file(), f"{label}: artifact missing")
    expected = reference.get("bytes")
    _require(type(expected) is int and expected >= 0, f"{label}: artifact byte count required")
    _require(expected <= limit, f"{label}: size limit {limit} bytes exceeded")
    data = _read_bounded(path, label, limit, expected)
    _require(hashlib.sha256(data).hexdigest() == _hash(reference.get("sha256"), label + ".sha256"),
             f"{label}: artifact hash mismatch")
    return path, data


def _measurement(root: Path, row: dict, observed: dict, global_ids: set) -> dict:
    environment = observed.get("environment", {})
    _require(isinstance(environment, dict), "environment object required")
    _require(environment.get("kind") in {"physical", "simulator", "host", "remote"}, "invalid environment kind")
    for key in ("platform", "osVersion", "hardwareModel", "architecture", "toolchain"):
        _text(environment.get(key), "environment." + key)
    _hash(environment.get("deviceIdentitySHA256"), "environment.deviceIdentitySHA256")
    build = observed.get("build", {})
    for key in ("product", "configuration", "buildID"):
        _text(build.get(key), "build." + key)
    _require(build["product"] == row["consumer"], "product does not match requested consumer")
    _hash(build.get("sourceSHA"), "build.sourceSHA", True)
    _hash(build.get("artifactSHA256"), "build.artifactSHA256")
    _require(build.get("variant") == row["variant"], "build variant does not match matrix row")
    engine = observed.get("engine", {})
    _require(engine.get("id") == row["engineID"], "engine identity does not match matrix row")
    for key in ("version", "sourceURL"):
        _text(engine.get(key), "engine." + key)
    _require(engine["sourceURL"].startswith("https://"), "engine source must use HTTPS")
    provenance = engine.get("provenanceKind")
    _require(provenance in {"upstream-git", "system-framework", "package-integrity"}, "unknown engine provenance kind")
    if provenance == "upstream-git":
        _hash(engine.get("sourceSHA"), "engine.sourceSHA", True)
    else:
        _text(engine.get("sourceRevision"), "engine.sourceRevision")
        if provenance == "system-framework":
            _text(engine.get("bundleIdentifier"), "engine.bundleIdentifier")
        else:
            _text(engine.get("packageIntegrity"), "engine.packageIntegrity")
    _hash(engine.get("binarySHA256"), "engine.binarySHA256")
    if "swipterm" in row["engineID"] or row["engineID"] in {"ish", "openminis"}:
        _hash(engine.get("kernelSHA256"), "engine.kernelSHA256")
        _hash(engine.get("rootfsSHA256"), "engine.rootfsSHA256")
        _text(engine.get("kernelVersion"), "engine.kernelVersion")
        _text(engine.get("rootfsVersion"), "engine.rootfsVersion")
    workload = observed.get("workload", {})
    _require(workload.get("id") == row["workloadID"], "workload does not match matrix row")
    _text(workload.get("version"), "workload.version")
    for key in ("inputSHA256", "argumentsSHA256", "expectedOutputSHA256"):
        _hash(workload.get(key), "workload." + key)
    _text(observed.get("collector"), "collector")
    _require(observed.get("evidenceKind") == "raw-execution", "synthetic/fixture evidence cannot be a measurement")
    _require(observed.get("independentInvocations") is True, "independent invocation assertion required")
    _require(observed.get("clock") == "monotonic", "monotonic measurement clock required")
    raw_path, raw = _artifact(root, observed.get("rawSamples"), "rawSamples", MAX_RAW_BYTES)
    samples = []
    for index, line in enumerate(io.BytesIO(raw), 1):
        _require(len(line) <= MAX_RECORD_BYTES, "rawSamples: record size limit exceeded")
        if not line.strip():
            continue
        _require(len(samples) < MAX_SAMPLES, "rawSamples: sample count limit exceeded")
        samples.append(_json(line.decode("utf-8"), str(raw_path) + f":{index}"))
    _require(bool(samples), "no raw measurement samples")
    warmups, timed = [], []
    sequence, rounds = set(), set()
    started_timing = False
    failures = []
    for sample in samples:
        _require(isinstance(sample, dict), "raw sample object required")
        _require(sample.get("rowID") == row["id"], "sample belongs to another matrix row")
        _require(type(sample.get("concurrency")) is int and sample["concurrency"] == row["concurrency"],
                 "sample concurrency mismatch")
        for key in ("sampleID", "invocationID"):
            identity = (key, _text(sample.get(key), key))
            _require(identity not in global_ids, f"duplicate {key}; samples are not independent")
            global_ids.add(identity)
        ordinal = sample.get("sequence")
        _require(type(ordinal) is int and ordinal >= 0 and ordinal not in sequence, "invalid/duplicate sample sequence")
        sequence.add(ordinal)
        _require(sample.get("phase") in {"warmup", "timed"}, "unknown sample phase")
        if sample["phase"] == "warmup":
            _require(not started_timing, "warmup recorded after timed sample")
            warmups.append(sample)
        else:
            started_timing = True
            round_id = _text(sample.get("roundID"), "roundID")
            _require(round_id not in rounds, "duplicate timed round")
            rounds.add(round_id)
            timed.append(sample)
        _number(sample.get("wallMs"), "wallMs")
        _require(sample.get("status") in {"passed", "failed", "crashed", "cancelled", "timed-out", "interrupted"},
                 "unknown sample status")
        digest = sample.get("outputSHA256")
        if sample["status"] != "passed" or digest != workload["expectedOutputSHA256"]:
            failures.append(sample["sampleID"])
        _hash(digest, "sample.outputSHA256")
        conditions = sample.get("conditions", {})
        for key in ("thermalState", "powerState", "networkState", "cacheState"):
            _text(conditions.get(key), "conditions." + key)
        _require(conditions["cacheState"] == row["cacheState"], "sample cache state mismatch")
        _require(type(conditions.get("lowPowerMode")) is bool, "lowPowerMode must be recorded")
        battery = conditions.get("batteryPercent")
        if environment["kind"] == "physical":
            _require(0 <= _number(battery, "batteryPercent") <= 100, "invalid battery percent")
        elif battery is not None:
            _number(battery, "batteryPercent")
        unavailable = sample.get("unavailableMetrics", {})
        _require(isinstance(unavailable, dict), "unavailableMetrics object required")
        for metric in METRICS:
            if sample.get(metric) is None:
                _text(unavailable.get(metric), "unavailableMetrics." + metric)
            else:
                _number(sample[metric], metric)
                _require(metric not in unavailable, f"{metric} both measured and unavailable")
    _require([s["sequence"] for s in samples] == sorted(sequence), "sample sequence must be chronological")
    minimum = 30 if row["measurementClass"] == "short" else 5
    enough = len(warmups) >= 5 and len(timed) >= minimum
    physical = environment["kind"] == "physical" and environment["platform"] in {"iOS", "iPadOS"}
    identities = []
    if physical:
        for key in ("deviceReceipt", "signingReceipt"):
            path, data = _artifact(root, observed.get(key), key)
            receipt = _json(data.decode("utf-8"), key)
            _require(isinstance(receipt, dict) and receipt.get("status") == "EXECUTED_PASS", f"{key}: original passing receipt required")
            _require(receipt.get("artifactSHA256") == build["artifactSHA256"], f"{key}: binary identity mismatch")
            _require(receipt.get("sourceSHA") == build["sourceSHA"], f"{key}: source identity mismatch")
            if key == "deviceReceipt":
                _require(receipt.get("deviceIdentitySHA256") == environment["deviceIdentitySHA256"], "device receipt mismatch")
                _require(receipt.get("platform") == environment["platform"] and receipt.get("physical") is True,
                         "physical device receipt mismatch")
            else:
                _text(receipt.get("verificationCommand"), "original signing verification command")
                _hash(receipt.get("signedExecutableSHA256"), "signed executable")
            identities.append(str(path))
    stats = _statistics.compute_statistics([s["wallMs"] for s in timed]) if timed else None
    metric_stats = {}
    for metric in METRICS:
        values = [s[metric] for s in timed if s.get(metric) is not None]
        metric_stats[metric] = {"status": "MEASURED" if len(values) == len(timed) and values else "PARTIAL" if values else "UNAVAILABLE",
                                "measuredCount": len(values), "statistics": _statistics.compute_statistics(values) if values else None}
    return {"id": row["id"], "status": "FAILED" if failures else "MEASURED" if enough else "INSUFFICIENT_SAMPLES",
            "warmupCount": len(warmups), "timedCount": len(timed), "requiredTimedCount": minimum,
            "failureCount": len(failures), "errorRate": len(failures) / len(samples), "failedSampleIDs": failures,
            "wallMs": stats, "metrics": metric_stats, "environment": environment, "build": build,
            "engine": engine, "workload": workload, "physicalDeviceEvidence": physical,
            "rawSamples": observed["rawSamples"], "receiptPaths": identities,
            "timedSequence": [{"roundID": s["roundID"], "sequence": s["sequence"], "conditions": s["conditions"]} for s in timed]}


def _comparison(spec: dict, rows: dict, requirements: dict) -> dict:
    _require(isinstance(spec, dict), "comparison object required")
    identity = _text(spec.get("id"), "comparison.id")
    baseline = _text(spec.get("baseline"), "comparison.baseline")
    candidate = _text(spec.get("candidate"), "comparison.candidate")
    _require(baseline in requirements and candidate in requirements and baseline != candidate,
             "comparison must reference two distinct matrix rows")
    before, after = rows.get(spec.get("baseline")), rows.get(spec.get("candidate"))
    result = {"id": identity, "baseline": spec.get("baseline"), "candidate": spec.get("candidate"),
              "status": "NOT_COMPARABLE", "p95DeltaPercent": None, "routingDecision": "UNCHANGED"}
    if not before or not after or before["status"] != "MEASURED" or after["status"] != "MEASURED":
        return dict(result, reason="Both rows require sufficient successful raw measurements")
    if not before["physicalDeviceEvidence"] or not after["physicalDeviceEvidence"]:
        return dict(result, reason="Host/simulator/remote measurements do not qualify a physical-device comparison")
    b, a = requirements[before["id"]], requirements[after["id"]]
    if any(b[k] != a[k] for k in ("workloadID", "cacheState", "concurrency", "measurementClass")):
        return dict(result, reason="Workload execution dimensions differ")
    if before["environment"] != after["environment"] or before["workload"] != after["workload"]:
        return dict(result, reason="Device/toolchain/workload/input/expected-output identity differs")
    if before["build"]["configuration"] != after["build"]["configuration"]:
        return dict(result, reason="Build configurations differ")
    if b["variant"] == "baseline" and a["variant"] in {"candidate-off", "candidate-on"} and b["consumer"] != a["consumer"]:
        return dict(result, reason="Feature regression requires the same application consumer")
    left, right = before["timedSequence"], after["timedSequence"]
    if [s["roundID"] for s in left] != [s["roundID"] for s in right]:
        return dict(result, reason="Timed rounds were not paired")
    ordered = sorted([(s["sequence"], "b") for s in left] + [(s["sequence"], "a") for s in right])
    if len({s[0] for s in ordered}) != len(ordered) or any(ordered[i][1] == ordered[i - 1][1] for i in range(1, len(ordered))):
        return dict(result, reason="Paired samples were not alternated in recorded sequence")
    for l, r in zip(left, right):
        if any(l["conditions"][k] != r["conditions"][k] for k in ("thermalState", "powerState", "lowPowerMode", "networkState")):
            return dict(result, reason="Paired thermal/power/network conditions differ")
    p95 = before["wallMs"]["p95"]
    if p95 <= 0:
        return dict(result, reason="Baseline p95 must be positive for a ratio")
    return dict(result, status="MEASURED_COMPARISON", p95DeltaPercent=(after["wallMs"]["p95"] / p95 - 1) * 100,
                reason="Descriptive comparison only; baseline-derived thresholds and statistical review remain required")


def collect(path: Path) -> dict:
    path = path.resolve()
    manifest_bytes = _read_bounded(path, "manifest", MAX_MANIFEST_BYTES)
    manifest = _json(manifest_bytes.decode("utf-8"), str(path))
    _require(isinstance(manifest, dict) and type(manifest.get("schemaVersion")) is int and manifest["schemaVersion"] == 1,
             "benchmark schemaVersion must be 1")
    campaign = _text(manifest.get("campaignID"), "campaignID")
    _hash(manifest.get("sourceSHA"), "sourceSHA", True)
    matrix, observations = manifest.get("matrix"), manifest.get("observations", [])
    _require(isinstance(matrix, list) and bool(matrix), "nonempty explicit comparison matrix required")
    _require(isinstance(observations, list), "observations must be an array")
    requirements, actual, results, global_ids = {}, {}, [], set()
    for row in matrix:
        _require(isinstance(row, dict), "matrix row object required")
        for key in ("id", "engineID", "workloadID"):
            _text(row.get(key), "matrix." + key)
        _require(row.get("consumer") in {"hanlin-ai", "hanlin-miniapps", "swipterm-upstream", "ish", "openminis", "piston"},
                 "unknown matrix consumer")
        _require(row["id"] not in requirements, "duplicate matrix row")
        _require(row.get("variant") in VARIANTS, "unknown variant")
        _require(row.get("cacheState") in {"cold", "warm", "first-run"}, "unknown cache state")
        _require(type(row.get("concurrency")) is int and row["concurrency"] in (1, 2, 4), "concurrency must be 1, 2 or 4")
        _require(row.get("measurementClass") in {"short", "long"}, "unknown measurement class")
        requirements[row["id"]] = row
    for observed in observations:
        _require(isinstance(observed, dict), "observation object required")
        identity = observed.get("id")
        _require(identity in requirements and identity not in actual, "unknown/duplicate observation row")
        _require(observed.get("status") in STATUSES, "unknown observation status")
        actual[identity] = observed
    for identity, row in requirements.items():
        observed = actual.get(identity)
        if observed is None:
            results.append({"id": identity, "status": "MISSING", "reason": "No observation supplied", "wallMs": None})
        elif observed["status"] == "EXECUTED":
            try:
                if row["variant"] in {"candidate-off", "candidate-on"}:
                    _require(observed.get("build", {}).get("sourceSHA") == manifest["sourceSHA"],
                             "candidate source does not match campaign")
                results.append(_measurement(path.parent, row, observed, global_ids))
            except (EvidenceError, OSError, UnicodeError, TypeError, AttributeError) as exc:
                results.append({"id": identity, "status": "INVALID_EVIDENCE", "reason": str(exc), "wallMs": None})
        else:
            _text(observed.get("reason"), "unmeasured reason")
            _require("rawSamples" not in observed, "unmeasured row cannot carry measured samples")
            if observed["status"] == "UNAVAILABLE":
                _artifact(path.parent, observed.get("capabilityEvidence"), "capabilityEvidence")
            results.append({"id": identity, "status": observed["status"], "reason": observed["reason"], "wallMs": None})
    comparison_specs = manifest.get("comparisons", [])
    _require(isinstance(comparison_specs, list), "comparisons must be an array")
    comparisons = [_comparison(spec, {row["id"]: row for row in results}, requirements) for spec in comparison_specs]
    _require(len({item["id"] for item in comparisons}) == len(comparisons), "duplicate comparison ID")
    failed = any(row["status"] in {"FAILED", "INVALID_EVIDENCE"} for row in results)
    complete = all(row["status"] == "MEASURED" for row in results)
    return {"schemaVersion": 1, "campaignID": campaign, "sourceSHA": manifest["sourceSHA"],
            "manifestSHA256": hashlib.sha256(manifest_bytes).hexdigest(),
            "status": "FAILED" if failed else "MEASUREMENTS_COMPLETE" if complete else "INCOMPLETE",
            "rows": results, "matrix": matrix, "comparisons": comparisons,
            "physicalAcceptance": "NOT_ESTABLISHED_BY_INTAKE", "eligibleToChangeRouting": False,
            "authentication": "Artifact hashes verify consistency; existing release/device owners must authenticate original receipts"}


def markdown(report: dict) -> str:
    lines = ["# Runtime benchmark evidence", "", f"Campaign: `{report['campaignID']}`", "",
             f"Status: **{report['status']}**. Physical acceptance and routing defaults remain unchanged.", "",
             "| Consumer | Engine | Workload | Variant | Cache | Parallel | Status | Timed / warmup | Median ms | p95 ms | Variance ms² |",
             "|---|---|---|---|---|---:|---|---:|---:|---:|---:|"]
    rows = {row["id"]: row for row in report["rows"]}
    def cell(value):
        return str(value).replace("|", "\\|").replace("\n", " ")
    for required in report["matrix"]:
        row = rows[required["id"]]
        stats = row.get("wallMs")
        values = [required["consumer"], required["engineID"], required["workloadID"], required["variant"], required["cacheState"],
                  required["concurrency"], row["status"], f"{row.get('timedCount', 0)} / {row.get('warmupCount', 0)}"]
        values += [f"{stats[key]:.4f}" if stats else "—" for key in ("median", "p95", "variance")]
        lines.append("| " + " | ".join(cell(v) for v in values) + " |")
    lines.extend(["", "Missing/unavailable values are never zero-duration measurements. Raw receipt validity does not establish device acceptance.", ""])
    return "\n".join(lines)
