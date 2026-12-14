"""Read only saved Simulator0804 R1 review observations; no producer/tool replay."""
import hashlib
import json
from pathlib import Path
from datetime import datetime, timezone

BASE = Path(__file__).resolve().parent
def read_observation(name):
    envelope = json.loads((BASE / name).read_text())
    result = envelope["toolResult"]
    assert result["returncode"] == 0, (name, result.get("returncode"))
    return json.loads(result["output"])
def sha(data):
    return hashlib.sha256(data).hexdigest()
def decode(entry):
    return json.loads(entry["text"])
def identity(entry):
    return {k: entry[k] for k in ("bytes", "sha256")}

first = read_observation("closed-first-outcome-and-dispatch.json")
second = read_observation("closed-input-resource-and-stage-records.json")
frozen = read_observation("frozen-text-closure-and-terminal.json")
closed = {x["relative"]: x for x in frozen["files"]}
assert len(closed) == 52 == frozen["fileCount"]
assert frozen["totalBytes"] == sum(x["bytes"] for x in closed.values()) == 183392
assert all(x["matchesFrozenBlob"] and x["gitBlob"] == x["worktreeGitBlob"] for x in closed.values())
assert frozen["closureCommit"] == "1428f74c6525793ab65ca218bd8bb8bb7ce7c1b5"
manifest = decode(closed["manifest.json"])
assert len(manifest["files"]) == 51
assert {x["path"] for x in manifest["files"]} == set(closed) - {"manifest.json"}
for item in manifest["files"]:
    assert identity(item) == identity(closed[item["path"]]), item["path"]

records = {}
record_matches = []
for obs in (first, second):
    for item in obs["files"]:
        if obs is first:
            relative = ("inner/receipts/" if item["area"] == "inner" else "outer/") + item["name"]
        else:
            relative = "inner/receipts/" + item["name"]
        assert relative in closed, relative
        assert identity(item) == identity(closed[relative]), relative
        if "text" in item:
            raw = item["text"].encode("utf-8")
            assert len(raw) == item["bytes"] and sha(raw) == item["sha256"], relative
        if relative in records:
            assert records[relative] == item
        records[relative] = item
        record_matches.append(relative)
for item in closed.values():
    if "text" in item:
        raw = item["text"].encode("utf-8")
        assert len(raw) == item["bytes"] and sha(raw) == item["sha256"], item["relative"]

summary = decode(records["inner/receipts/summary.json"])
cleanup = decode(records["inner/receipts/cleanup.json"])
resolver = decode(records["inner/receipts/original-resolver.json"])
resource = decode(records["inner/receipts/original-resolver-resource-summary.json"])
source = decode(records["inner/receipts/source-identity.json"])
before = decode(records["inner/receipts/inputs-before.json"])
after = decode(records["inner/receipts/inputs-after-failure.json"])
start = decode(records["outer/dispatch-start.json"])
outer = decode(records["outer/dispatch-result.json"])
terminal = decode(closed["outer/sentinel-job.json"])
outcome = decode(closed["outcome.json"])
history = decode(closed["outer/notification-retention-reader-history.json"])
job = terminal["job"]
assert terminal["ok"] is True
assert job["id"] == outcome["jobID"] == "job_68c1578666be"
assert job["status"] == "succeeded" and job["exit_code"] == 0
assert job["output_truncated"] is False
assert json.loads(job["output"]) == outer
assert outer["exitCode"] == 1 and outer["outerTimedOut"] is False
assert resolver["exit"] == 74 and resolver["timed_out"] is False
assert summary["status"] == "FAILED"
assert summary["failed_phase"] == "network-denied-original-resolver"
assert summary["automatic_retry"] is outer["automaticRetry"] is start["automaticRetry"] is False
assert resolver["stderr_sha256"] == records["inner/receipts/original-resolver.stderr.log"]["sha256"]
assert resolver["stdout_sha256"] == records["inner/receipts/original-resolver.stdout.log"]["sha256"]
assert "sandbox-exec: sandbox_apply: Operation not permitted" in records["inner/receipts/original-resolver.stderr.log"]["text"]
assert outer["innerSummarySHA256"] == outcome["summarySHA256"] == records["inner/receipts/summary.json"]["sha256"]
assert outer["stdoutSHA256"] == records["outer/controller.stdout"]["sha256"]
assert outer["stderrSHA256"] == records["outer/controller.stderr"]["sha256"]
assert records["outer/controller.stderr"]["bytes"] == 0
assert summary["cleanup"] == outer["innerOutcome"]["cleanup"] == cleanup
assert summary["source"] == source
assert summary["controller_pid"] == start["ownedPID"] == outer["ownedPID"] == 67056
assert start["ownedPGID"] == 67056
assert start["reviewSHA256"] == records["outer/independent-source-review.json"]["sha256"] == "4f06e4bf853d45be27d6a8f019f9485c0b972fa609c355327f6ef1c0351f0d21"
assert source["controller_revision"] == start["sourceController"] == outcome["sourceController"] == "24d4708717a3a6f716d652be77e4e032f4b646ca"
assert source["observed_head"] == start["sourceHead"] == outcome["sourceHeadAtDispatch"] == "4b01c077339bf528c58e54cda75847e4d8c79f97"
assert source["specification_sha256"] == records["inner/receipts/dispatch-plan.json"]["sha256"] == outer["specSHA256After"] == "6d8eeca65095d90092dde7413367dd1801f10ba1e12fbb5ea753bce42700a3cd"
assert source["source_files"]["Scripts/Runtime/linux-poc/simulator/candidate-0804/dispatch.py"]["sha256"] == outer["sourceSHA256After"] == "2ceeae831875cba217a9eff9559520ed1ea104d6cdc1bec738f8e551e1806f07"
assert len(source["source_files"]) == 9
assert source["full_status_lines"] == ["?? .storage-pin"]
assert source["allowed_untracked_ownership_marker"] == ".storage-pin"
assert summary["package_revision"] == outcome["upstreamPackageRevision"] == "12384d711b95fce50da5ec43acba78e3be45c0b6"
assert closed["consumer/Package.swift"]["sha256"] == source["source_files"]["Scripts/Runtime/linux-poc/simulator/candidate-0804/Package.swift"]["sha256"]
assert closed["consumer/Tests/SwiptermSimulatorTests/NativeRuntimeSimulatorTests.swift"]["sha256"] == source["source_files"]["Scripts/Runtime/linux-poc/simulator/Tests/SwiptermSimulatorTests/NativeRuntimeSimulatorTests.swift"]["sha256"] == "70f5faaa48e7258d749f66448f58475156a31411f283678c9fe7d86b7c88f21d"
assert closed["consumer/resolver-network-denied.sb"]["sha256"] == source["source_files"]["Scripts/Runtime/linux-poc/simulator/candidate-0804/resolver-network-denied.sb"]["sha256"]

assert before["donor_mutation_requested"] is after["donor_mutation_requested"] is False
assert len(before["inputs"]) == len(after["inputs"]) == 31
assert before["inputs"] == after["inputs"]
assert all(x["actual_source_sha256"] == x["sha256"] for x in before["inputs"])
assert before["at"] != after["at"]
assert all(not x["exists"] and not x["isSymlink"] for x in second["laterStageOutputObservations"])
assert len(second["laterStageOutputObservations"]) == 12
assert "inner/receipts/inputs-after.json" not in closed
assert "inner/receipts/original-xctest.json" not in closed
assert "inner/receipts/consumed-before-test.json" not in closed
assert "owned_device" not in summary and "executed_test" not in summary
assert outer["innerOutcome"]["owned_device"] is outer["innerOutcome"]["executed_test"] is None
assert all(v is False for v in outcome["acceptance"].values())
for k in ("G0_accepted","G1_accepted","distribution_allowed","physical_device_acceptance","product_acceptance","security_clearance"):
    assert summary[k] is False

resource_entry = records["inner/receipts/original-resolver-resources.jsonl"]
rows = [json.loads(x) for x in resource_entry["text"].splitlines()]
assert len(rows) == resource["samples"] == 4
assert sha(resource_entry["text"].encode()) == resource["samples_sha256"]
assert resource["reason"] is None and resource["thread_closed"] is True
assert all(row["group_rss_bytes"] == sum(p["rss_bytes"] for p in row["owned_processes"]) for row in rows)
observed = {(p["pid"], p["started"]) for row in rows for p in row["owned_processes"]}
cleanup_ids = {(p["pid"], p["started"]) for p in cleanup["observed_owned_identities"]}
assert observed == cleanup_ids and len(observed) == 3
assert {x[0] for x in observed} == {67080,67084,67088}
assert cleanup["complete"] is True and cleanup["errors"] == []
assert cleanup["remaining_matching_identities"] == []
assert cleanup["device_creation_attempted"] is False and cleanup["owned_udid"] is None
assert cleanup["other_devices_targeted"] is False and cleanup["delete_erase_or_restart_requested"] is False
assert outer["ownedLeaderReaped"] is True and outer["signalsSent"] == []
assert all("error" not in row for row in rows)
peak = max(x["group_rss_bytes"] for x in rows)
max_allocated = max(x["owned_allocated_bytes"] for x in rows)
minimum_free = min(x["free_disk_bytes"] for x in rows)
assert peak == outcome["resourceObservations"]["maxOwnedGroupRSSBytes"] == 467042304
assert max_allocated == outcome["resourceObservations"]["maxSampledWorkspaceAllocatedBytes"] == 112500736
assert minimum_free == outcome["resourceObservations"]["minimumSampledFreeDiskBytes"] == 41867837440
assert summary["workspace_allocated_bytes"] == outcome["resourceObservations"]["finalWorkspaceAllocatedBytes"] == 123678720
assert summary["free_disk_bytes"] == outcome["resourceObservations"]["finalFreeDiskBytes"] == 41856442368
memory_rows = [x["memory_pressure"] for x in rows if "memory_pressure" in x]
assert len(memory_rows) == 1 and memory_rows[0]["free_percent"] == 67 and memory_rows[0]["exit"] == 0
assert summary["network_scope"]["profileStatus"] == "SOURCE_PREPARED_NOT_APPLIED"
all_commands = "\n".join(p["command"] for p in cleanup["observed_owned_identities"])
for key in ("manifestDiagnosticArgument","temporaryObjectArgument"):
    assert outcome["incidentalPaths"][key] in all_commands
assert outcome["incidentalPaths"]["errorResultPathInStderr"] in records["inner/receipts/original-resolver.stderr.log"]["text"]
assert "swift-driver" in all_commands and "swift-frontend" in all_commands
assert "/Package.swift" in all_commands
assert history["firstOutcomePreserved"] is True
assert history["nativeCommandRepeated"] is False and history["sourceJobReadRepeated"] is False

result = {
    "schema":1,
    "atUTC":datetime.now(timezone.utc).isoformat(),
    "kind":"Read-only derivation from saved closed text observations",
    "status":"ALL_RECORD_BINDINGS_CONSISTENT",
    "closureCommit":frozen["closureCommit"],
    "frozenTextFiles":len(closed),
    "frozenTextBytes":frozen["totalBytes"],
    "manifestPayloadBindings":len(manifest["files"]),
    "rawPreviouslyObservedRecordsMatchingClosure":len(record_matches),
    "allFrozenGitBlobIdentitiesMatched":True,
    "jobID":job["id"],
    "exitLayers":{"sentinelTool":job["exit_code"],"controller":outer["exitCode"],"resolver":resolver["exit"]},
    "timings":{"sentinelSeconds":job["duration_s"],"outerSeconds":outer["elapsedSeconds"],"controllerSeconds":summary["duration_seconds"],"resolverSeconds":resolver["duration_seconds"],"controllerStartedUTC":summary["started_at"],"controllerFinishedUTC":summary["finished_at"]},
    "sourceController":source["controller_revision"],
    "sourceHeadAtDispatch":source["observed_head"],
    "sourceFiles":len(source["source_files"]),
    "copiedInputRecordsEqual":len(before["inputs"]),
    "inputSnapshotTimestampChangeOnly":True,
    "directlyObservedAbsentLaterPaths":second["laterStageOutputObservations"],
    "ownerOutcomeAdditionalAbsentPaths":outcome["absentUnreachedPaths"],
    "sampledResourceRows":len(rows),
    "maxSampledOwnedRSSBytes":peak,
    "maxSampledWorkspaceAllocatedBytes":max_allocated,
    "minSampledHostFreeBytes":minimum_free,
    "finalWorkspaceAllocatedBytes":summary["workspace_allocated_bytes"],
    "finalHostFreeBytes":summary["free_disk_bytes"],
    "memoryPressureObservationCount":len(memory_rows),
    "observedOwnedIdentities":[{"pid":pid,"rawHostStartIdentity":started} for pid,started in sorted(observed)],
    "cleanupReceiptSaysComplete":True,
    "cleanupRemainingMatchingIdentities":[],
    "outerControllerReaped":True,
    "outerSignals":[],
    "originalTargetBuildAndXCTest":"NOT_RUN",
    "originalManifestCompilation":"ATTEMPTED_driver_and_frontend_observed",
    "limitations":[
        "This reader compares retained records and text hashes only; it does not re-execute any command, probe process, or read/hash original archives, libraries, caches or binaries.",
        "Sampled RSS is not an absolute peak; whole-host/system-service resource attribution is not established.",
        "Package resolution failed, so current simulator dependency consumption and execution are not qualified.",
        "Exact nested sandbox callsite is not traced. No engine/kernel incompatibility or comprehensive network-isolation result is inferred.",
        "Raw host-local process start strings are retained as opaque PID identity values.",
        "The owner's additional absence list is distinguished from the reviewer's 12 previously observed named paths.",
        "Retained Sentinel JSON is serialization of the already received terminal tool response, not a new job read or a claim about transport bytes."
    ]
}
target=BASE/"derived-record-bindings.json"
if target.exists():
    raise FileExistsError("Preserve existing derivation")
target.write_text(json.dumps(result,indent=2,sort_keys=True)+"\n")
print(json.dumps({"result":str(target),"bytes":target.stat().st_size,"sha256":sha(target.read_bytes()),"status":result["status"],"recordBindings":len(record_matches)},sort_keys=True))

