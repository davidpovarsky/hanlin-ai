#!/usr/bin/env python3
"""One-off saved-text evidence projection; no runtime, host, network or service probes."""
from pathlib import Path
import ast, collections, hashlib, json, os, re, subprocess, sys

FROZEN = "9f0343230f7f6e7f5c74640dd8c497061b7c67cd"
CONFIG = [
    (3, "20261208", "ea6c895fca54ada0509859e9acfc695f1d0dde79", 120, 3),
    (4, "20261208", "a47de6b69c79f71b592ea8a8fe9b34d2ad4aa14a", 240, 3),
    (5, "20261209", "f85b80ef69daf6dad2ec0786eb342ce9d08ccefc", 240, 5),
]
DISPATCH = "Scripts/Runtime/linux-poc/simulator/candidate-0804/dispatch.py"
GIB = 1024 ** 3

def sha(data):
    return hashlib.sha256(data).hexdigest()

def encoded(value):
    return (json.dumps(value, indent=2, sort_keys=True) + "\n").encode()

class Reader:
    def __init__(self, repo):
        self.repo = repo
        self.cache = {}
        self.inputs = []
        self.total = 0
        self.env = {
            "HOME": os.environ["HOME"], "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
            "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1",
            "GIT_TERMINAL_PROMPT": "0",
        }

    def read(self, path, revision=FROZEN):
        key = (revision, path)
        if key not in self.cache:
            result = subprocess.run(
                ["/usr/bin/git", "-C", str(self.repo), "show", revision + ":" + path],
                capture_output=True, timeout=15, env=self.env, check=True,
            )
            data = result.stdout
            assert len(data) <= 2 * 1024 * 1024
            data.decode("utf-8")
            self.total += len(data)
            assert self.total <= 4 * 1024 * 1024
            self.cache[key] = data
            self.inputs.append({"revision": revision, "path": path,
                                "bytes": len(data), "sha256": sha(data)})
        return self.cache[key]

    def json(self, path, revision=FROZEN):
        return json.loads(self.read(path, revision))

def elapsed_seconds(value):
    parts = [int(x) for x in value.split(":")]
    assert 1 <= len(parts) <= 3
    answer = 0
    for part in parts:
        answer = answer * 60 + part
    return answer

def readiness_markers(data):
    text = data.decode()
    pattern = re.compile(r"^\[([^\]]+)\] Status=(\d+), isTerminal=(YES|NO), Elapsed=([0-9:]+)\.$")
    records = []
    for line in text.splitlines():
        match = pattern.match(line)
        if match:
            records.append({
                "at": match[1], "status": int(match[2]), "terminal": match[3],
                "elapsed_seconds": elapsed_seconds(match[4]), "stage_lines": [],
                "reason": None, "migration_elapsed_seconds": None,
            })
        elif records:
            stripped = line.strip()
            if stripped.startswith("Reason:"):
                records[-1]["reason"] = stripped[len("Reason:"):]
            elif stripped.startswith("Migration Elapsed:"):
                m = re.fullmatch(r"Migration Elapsed:([0-9:]+) seconds", stripped)
                assert m, stripped
                records[-1]["migration_elapsed_seconds"] = elapsed_seconds(m[1])
            elif stripped.startswith("Waiting"):
                records[-1]["stage_lines"].append(stripped)
    assert records
    changes = []
    reasons = {}
    previous = None
    for row in records:
        key = (row["status"], row["terminal"], tuple(row["stage_lines"]), row["reason"])
        if key != previous:
            changes.append(dict(row))
            previous = key
        if row["reason"] is not None:
            reasons.setdefault(row["reason"], {"first": row, "last": row, "samples": 0})
            reasons[row["reason"]]["last"] = row
            reasons[row["reason"]]["samples"] += 1
    return {
        "stdout_bytes": len(data), "stdout_sha256": sha(data),
        "status_record_count": len(records),
        "status_counts": dict(collections.Counter(str(x["status"]) for x in records)),
        "terminal_yes_count": sum(x["terminal"] == "YES" for x in records),
        "first_record": records[0], "last_record": records[-1],
        "observed_marker_transitions": changes, "reasons": reasons,
        "interpretation": "Polling markers only; repeated or changing labels are not task completion or root-cause evidence.",
    }

def function_source(code, name):
    tree = ast.parse(code)
    matches = [x for x in ast.walk(tree)
               if isinstance(x, (ast.FunctionDef, ast.AsyncFunctionDef)) and x.name == name]
    assert len(matches) == 1, (name, len(matches))
    return ast.get_source_segment(code, matches[0])

def resource_projection(reader, prefix, stem):
    raw = reader.read(prefix + "/inner/receipts/" + stem + "-resources.jsonl")
    rows = [json.loads(line) for line in raw.decode().splitlines()]
    summary = reader.json(prefix + "/inner/receipts/" + stem + "-resource-summary.json")
    assert sha(raw) == summary["samples_sha256"]
    good = [x for x in rows if "group_rss_bytes" in x]
    assert good
    memories = [
        x["memory_pressure"]["free_percent"] for x in rows
        if isinstance(x.get("memory_pressure"), dict) and "free_percent" in x["memory_pressure"]
    ]
    errors = [
        {k: v for k, v in row.items() if k not in {"owned_processes", "memory_pressure"}}
        for row in rows if "error" in row
    ]
    return {
        "raw_rows": len(rows), "successful_rows": len(good),
        "recorded_samples": summary["samples"],
        "reason": summary["reason"], "thread_closed": summary["thread_closed"],
        "error_rows": errors,
        "maximum_sampled_owned_rss_bytes": max(x["group_rss_bytes"] for x in good),
        "maximum_sampled_workspace_allocated_bytes": max(x["owned_allocated_bytes"] for x in good),
        "minimum_sampled_host_free_disk_bytes": min(x["free_disk_bytes"] for x in good),
        "memory_pressure_samples": len(memories),
        "memory_pressure_free_percent_range": [min(memories), max(memories)] if memories else None,
        "callback_error": summary.get("caller_cancellation_callback_error"),
        "summary_fields": sorted(summary),
    }

def main():
    assert len(sys.argv) == 3
    repo, output = map(Path, sys.argv[1:])
    assert not output.exists()
    reader = Reader(repo)
    attempts = []
    excerpts = {"schema": 1, "scope": "Exact frozen authored control source excerpts; never imported or executed."}
    for number, day, controller, ready_limit, probe_limit in CONFIG:
        prefix = "docs/runtime/linux/simulator-0804-attempt-r%d-%s" % (number, day)
        summary = reader.json(prefix + "/inner/receipts/summary.json")
        ready = reader.json(prefix + "/inner/receipts/simulator-readiness.json")
        resolver = reader.json(prefix + "/inner/receipts/original-resolver.json")
        cleanup = reader.json(prefix + "/inner/receipts/cleanup.json")
        source = reader.json(prefix + "/inner/receipts/source-identity.json")
        consumed = reader.json(prefix + "/inner/receipts/consumed-before-test.json")
        spec_path = "Scripts/Runtime/linux-poc/simulator/candidate-0804/dispatch-specification-r%d.json" % number
        spec = reader.json(spec_path, controller)
        code = reader.read(DISPATCH, controller).decode()
        assert source["controller_revision"] == controller
        assert sha(code.encode()) == source["source_files"][DISPATCH]["sha256"]
        assert spec["limits"]["readiness_seconds"] == ready_limit
        assert ready["timeout_seconds"] == ready_limit
        assert summary["status"] == "FAILED"
        assert summary["failed_phase"] == "single-owned-simulator-boot"
        assert summary.get("executed_test") is None
        assert resolver["exit"] == 0 and resolver["timed_out"] is False
        assert cleanup["complete"] is True and cleanup["errors"] == []
        assert cleanup["remaining_matching_identities"] == []
        marks = readiness_markers(reader.read(prefix + "/inner/receipts/simulator-readiness.stdout.log"))
        assert marks["terminal_yes_count"] == 0
        assert marks["stdout_sha256"] == ready["stdout_sha256"]
        stderr = reader.read(prefix + "/inner/receipts/simulator-readiness.stderr.log")
        assert sha(stderr) == ready["stderr_sha256"]
        device = [json.loads(x) for x in reader.read(prefix + "/inner/receipts/owned-device-resources.jsonl").decode().splitlines()]
        assert all(x["udid"] == cleanup["owned_udid"] for x in device)
        before_device = json.loads(reader.read(prefix + "/inner/receipts/cleanup-owned-device-before.stdout.log"))
        own_rows = [
            x for group in before_device.get("devices", {}).values() for x in group
            if x.get("udid") == cleanup["owned_udid"]
        ]
        assert len(own_rows) == 1
        cancellation = function_source(code, "cancellation")
        create_boot = function_source(code, "create_and_boot")
        guarded = function_source(code, "guarded")
        excerpts["R%d" % number] = {
            "controller": controller, "dispatcher_sha256": sha(code.encode()),
            "cancellation": cancellation, "create_and_boot": create_boot, "guarded": guarded,
            "active_seconds": spec["limits"]["active_seconds"],
            "readiness_seconds": ready_limit, "runtime_device_probe_max_seconds": probe_limit,
        }
        attempts.append({
            "attempt": number, "frozen_prefix": prefix, "controller_revision": controller,
            "observed_head": source["observed_head"], "source_proof": source,
            "configured_readiness_seconds": ready_limit,
            "configured_runtime_device_probe_max_seconds": probe_limit,
            "controller_started": summary["started_at"], "controller_finished": summary["finished_at"],
            "controller_duration_seconds": summary["duration_seconds"],
            "readiness": {k: v for k, v in ready.items() if k != "command"},
            "resolver": {k: v for k, v in resolver.items() if k != "command"},
            "markers": marks, "resource": {
                "resolver": resource_projection(reader, prefix, "original-resolver"),
                "readiness": resource_projection(reader, prefix, "simulator-readiness"),
            },
            "device_allocation_samples": {
                "count": len(device), "first": device[0], "last": device[-1],
                "maximum_bytes": max(x["allocated_bytes"] for x in device),
                "sample_durations_recorded": False,
            },
            "consumed_identity": {
                "revision": consumed["package_revision"],
                "original_manifest_sha256": consumed["upstream_manifest_sha256"],
                "lock_sha256": consumed["lock_sha256"],
                "origin_hash": consumed["resolved"]["originHash"],
                "simulator_slices": [
                    {k: x[k] for k in ("target", "bytes", "sha256")}
                    for x in consumed["actual_simulator_slices"]
                ],
                "workspace_state_sha256": consumed["workspace_state_sha256"],
            },
            "owned_simulator": summary["owned_device"],
            "cleanup": {
                "before_cleanup_state": own_rows[0]["state"],
                "final_state": cleanup["final_owned_device_state"],
                "allocated_bytes_after_shutdown": cleanup["final_owned_device_allocated_bytes"],
                "complete": cleanup["complete"], "errors": cleanup["errors"],
                "remaining_matching_identities": cleanup["remaining_matching_identities"],
                "observed_identity_count": len(cleanup["observed_owned_identities"]),
                "other_devices_targeted": cleanup["other_devices_targeted"],
            },
            "target_build_and_xctest": "NOT_RUN",
        })
    launcher = reader.read("Scripts/Runtime/linux-poc/run_poc.py", CONFIG[-1][2]).decode()
    guard = reader.read("Scripts/Runtime/linux-poc/vmm_driver.py", CONFIG[-1][2]).decode()
    excerpts["originalInvoke"] = function_source(launcher, "invoke")
    guardlines = guard.splitlines()
    keep = set()
    for i, line in enumerate(guardlines):
        if any(t in line for t in ("caller_cancellation_callback_error", "cancellation_requested()", "thread.join(", "thread_closed", "def allocated_bytes", "os.walk(")):
            keep.update(range(max(0, i - 3), min(len(guardlines), i + 6)))
    excerpts["sharedGuardSelectedLines"] = [{"line": i + 1, "text": guardlines[i]} for i in sorted(keep)]
    common = []
    for key in ("revision", "original_manifest_sha256", "lock_sha256", "origin_hash", "simulator_slices"):
        assert all(x["consumed_identity"][key] == attempts[0]["consumed_identity"][key] for x in attempts)
        common.append(key)
    guard_path = "Scripts/Runtime/linux-poc/vmm_driver.py"
    fixture_path = "Scripts/Runtime/linux-poc/simulator/Tests/SwiptermSimulatorTests/NativeRuntimeSimulatorTests.swift"
    for key in (guard_path, fixture_path):
        assert all(x["source_proof"]["source_files"][key] == attempts[0]["source_proof"]["source_files"][key] for x in attempts)
    assert len({x["owned_simulator"]["udid"] for x in attempts}) == 3
    assert len({x["owned_simulator"]["runtime"] for x in attempts}) == 1
    r3, r4, r5 = attempts
    assert r3["readiness"]["timed_out"] and r5["readiness"]["timed_out"]
    assert not r4["readiness"]["timed_out"]
    assert r3["resource"]["readiness"]["reason"] is None and r5["resource"]["readiness"]["reason"] is None
    assert r4["resource"]["readiness"]["reason"] == "caller_cancellation_callback_error"
    conclusions = [
        "R3 and R5 ended on the original readiness phase deadlines of120 and240 seconds; R4 ended earlier because the original owned-device measurement callback timed out at3 seconds.",
        "R5 did not reproduce R4's callback error. Its39 recorded device measurements and closed reason-null observer establish only that this attempt reached the240-second readiness timeout without that recorded callback failure.",
        "R3 and R5 last reported nonterminal Data Migration with AddressBookLegacy.migrator. This is the state visible to the poller, not a demonstrated causal fault, deadlock, engine problem, or evidence that another timeout increase would succeed.",
        "Booted in the pre-cleanup device-state record is distinct from readiness completion. All three devices remained nonterminal in bootstatus and ended Shutdown through their owned cleanup.",
        "All three used the same original0804 package, manifest, generated lock identity, originHash, Simulator-slice hashes, original fixture and shared guard. Their own UDIDs and execution times were different, so this is not a controlled performance comparison.",
        "R5 sampled resource values remained inside recorded caps and no guard reason was recorded. These samples do not establish all-system peak usage, causality, or absence of contention in unobserved intervals.",
        "No target/library build, XCTest,11 fixture rows, or guest engine execution was reached in these attempts. Current0804 Simulator acceptance remains unestablished.",
    ]
    limits = [
        "No new device/process/service/cache/du/help/job/API/native/archive or physical-device action was used.",
        "No R6 source change, timeout increase, simulator reuse/reset/delete, service restart, or next operation is implemented or authorized by this diagnosis.",
        "No unified system-service logs, migration-process stacks, internal migrator diagnostics or completion record were captured here; the cause cannot be resolved from the saved bootstatus labels alone.",
        "Runtime device-probe durations were not retained; successful allocation rows do not prove exact latency or a future five-second completion guarantee.",
        "The shared observer's16-second join is not proved by summing nominal subprocess limits because its filesystem walk has no separate hard sub-deadline.",
        "Guard-summary default runtime_deadline_seconds metadata is not substituted for the actual command receipt's120/240-second readiness timeout.",
    ]
    analysis = {
        "schema": 1, "status": "SAVED_RECORD_DIAGNOSIS_ONLY",
        "frozen_repository_revision": FROZEN, "attempts": attempts,
        "common_consumed_identity_fields": common,
        "original_fixture_and_shared_guard_equal": True,
        "conclusions": conclusions, "limits": limits,
        "root_cause": "NOT_ESTABLISHED",
        "next_operation": "NOT_AUTHORIZED",
        "acceptance": {k: False for k in ("G0", "G1", "current0804Simulator", "physicalDevice", "product", "securityClearance", "distribution")},
    }
    table = "\n".join(
        "| R%d | %s | %s | %s | %s | %s |" % (
            x["attempt"], x["configured_readiness_seconds"],
            x["readiness"]["duration_seconds"], x["readiness"]["timed_out"],
            x["resource"]["readiness"]["reason"] or "none",
            x["markers"]["last_record"]["reason"],
        ) for x in attempts
    )
    readme = """# Saved Simulator R3/R4/R5 readiness diagnosis

R3 and R5 reached their original readiness timeouts. R4 was stopped earlier by a measurement callback error. None reached the original target/library build or XCTest; none establishes current0804 Simulator acceptance.

| Attempt | Readiness cap, seconds | Actual wait, seconds | timed_out | Guard reason | Last observed migration reason |
|---|---:|---:|---|---|---|
""" + table + """

## What the records support

""" + "\n\n".join(conclusions) + """

## Limits and next decision

""" + "\n\n".join(limits) + """

The analysis reads only exact Git-retained text from frozen outcome9f034323 and original controller revisions. Input identities, selected source excerpts and the one-off projector are retained for review. It does not read original binary/archive bodies or repeat their hashes. Original evidence and all historical failure/PENDING statuses remain unchanged.

No causal repair is prescribed. Any additional diagnostic capture would require a separate root decision that identifies the smallest necessary evidence and preserves other owners' devices and services. This artifact does not authorize or implement such capture.
"""
    output.mkdir()
    files = {
        "analysis.json": encoded(analysis),
        "retained-inputs.json": encoded({"schema": 1, "inputs": reader.inputs,
                                        "input_count": len(reader.inputs), "total_text_bytes": reader.total}),
        "frozen-control-excerpts.json": encoded(excerpts),
        "README.md": readme.encode(),
        "derive_saved_readiness.py": Path(__file__).read_bytes(),
    }
    for name, data in files.items():
        with (output / name).open("xb") as f:
            f.write(data)
    manifest = {"schema": 1, "scope": "Saved-text-only diagnosis; excludes this manifest",
                "files": [{"path": n, "bytes": len(d), "sha256": sha(d)} for n, d in sorted(files.items())]}
    with (output / "manifest.json").open("xb") as f:
        f.write(encoded(manifest))
    print(json.dumps({
        "output": str(output), "input_count": len(reader.inputs),
        "input_text_bytes": reader.total, "analysis_sha256": sha(files["analysis.json"]),
        "manifest_sha256": sha(encoded(manifest)),
        "comparison": [{"attempt": x["attempt"], "duration": x["readiness"]["duration_seconds"],
                        "timed_out": x["readiness"]["timed_out"],
                        "reason": x["resource"]["readiness"]["reason"],
                        "last_migration": x["markers"]["last_record"],
                        "device_samples": x["device_allocation_samples"]["count"]}
                       for x in attempts],
        "root_cause": "NOT_ESTABLISHED", "new_native_action": False,
    }))

if __name__ == "__main__":
    main()
