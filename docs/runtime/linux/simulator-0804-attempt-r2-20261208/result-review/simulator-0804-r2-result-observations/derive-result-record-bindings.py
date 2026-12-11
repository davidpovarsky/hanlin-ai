from pathlib import Path
import json, hashlib, datetime
BASE = Path("/workspace/scratch/0eb5500e7ead/review-compatibility-0804")
OBS = BASE / "simulator-0804-r2-result-observations"
def h(b): return hashlib.sha256(b).hexdigest()
def load_capture(path):
    outer = json.loads(path.read_text())
    result = outer["toolResult"]
    assert result["ok"] is True and result["returncode"] == 0
    assert not result.get("_truncation", {}).get("response_truncated", False)
    return json.loads(result["output"])
inventory = load_capture(OBS / "frozen-text-inventory.json")
meta = {r["relative"]: r for r in inventory["files"]}
assert len(meta) == 54 and sum(r["bytes"] for r in meta.values()) == 171513
assert all(r["matchesFrozenBlob"] is True for r in meta.values())
texts = {}
for p in sorted(OBS.glob("frozen-text-slice-*.json")):
    for row in load_capture(p)["files"]:
        name = row["relative"]
        assert name not in texts
        raw = row["text"].encode()
        assert len(raw) == meta[name]["bytes"] and h(raw) == meta[name]["sha256"]
        assert row["gitBlob"] == meta[name]["gitBlob"]
        texts[name] = row["text"]
assert len(texts) == 51
def doc(name): return json.loads(texts[name])
accepted_path = BASE / "closed/simulator-0804-r2-source-review.json"
assert h(accepted_path.read_bytes()) == "acf300d5bf5fec899b00b22f44058e8e5e348f68a79686de51ca4e888dd8092f"
accepted = json.loads(accepted_path.read_text())
assert meta["outer/independent-source-review.json"]["sha256"] == h(accepted_path.read_bytes())
assert meta["outer/independent-source-review.json"]["bytes"] == len(accepted_path.read_bytes())
for path in ["Tests/SwiptermSimulatorTests/NativeRuntimeSimulatorTests.swift",
             "Tests/SwiptermSimulatorTests/Resources/README.md"]:
    assert meta["inner/" + path]["sha256"] == accepted["frozenIdentity"]["sourceFiles"]["Scripts/Runtime/linux-poc/simulator/" + path]
manifest = doc("manifest.json")
assert len(manifest["entries"]) == 53
assert {e["path"] for e in manifest["entries"]} == set(meta) - {"manifest.json"}
for row in manifest["entries"]:
    assert row["bytes"] == meta[row["path"]]["bytes"]
    assert row["sha256"] == meta[row["path"]]["sha256"]
summary = doc("inner/receipts/summary.json")
outcome = doc("outcome.json")
spec = doc("inner/receipts/dispatch-plan.json")
identity = doc("inner/receipts/source-identity.json")
resolver = doc("inner/receipts/original-resolver.json")
cleanup = doc("inner/receipts/cleanup.json")
resources = doc("inner/receipts/original-resolver-resource-summary.json")
samples = [json.loads(line) for line in texts["inner/receipts/original-resolver-resources.jsonl"].splitlines()]
before = doc("inner/receipts/inputs-before.json")
after = doc("inner/receipts/inputs-after-failure.json")
outer = doc("outer/dispatch-result.json")
start = doc("outer/dispatch-start.json")
terminal = doc("outer/sentinel-job.json")["job"]
preflight = doc("outer/preflight.json")
auth = doc("outer/authorization.json")
policy = doc("inner/receipts/resolver-policy.json")
env = doc("inner/receipts/minimal-environment.json")
retention = doc("retention-observation.json")
custody = doc("private-custody.json")
supplement = doc("outer-stream-supplement.json")
source = accepted["frozenIdentity"]
assert identity["controller_revision"] == source["sourceCommit"] == outcome["rootController"] == start["sourceController"] == preflight["controllerRevision"]
assert identity["observed_head"] == outcome["observedExecutionHEAD"] == preflight["sourceHead"] == start["sourceHead"] == "d4b493a50dfced43b9ff8715520838453e51d37e"
assert identity["full_status_lines"] == ["?? .storage-pin"] == preflight["fullStatus"]
assert identity == summary["source"] == outcome["sourceIdentity"]
assert {k:v["sha256"] for k,v in identity["source_files"].items()} == source["sourceFiles"]
assert {r["path"]:r["sha256"] for r in preflight["sourceFiles"]} == source["sourceFiles"]
assert identity["specification_sha256"] == source["specification"]["sha256"] == meta["inner/receipts/dispatch-plan.json"]["sha256"] == outer["specSHA256After"]
assert source["dispatcherSHA256"] == outer["sourceSHA256After"]
assert spec["limits"] == accepted["limits"] == preflight["resourceBudget"]
assert spec["sourceFiles"] == {k:v for k,v in source["sourceFiles"].items()}
assert summary["workspace"] == source["workspace"] == spec["workspace"] == preflight["workspace"]
assert summary["package_revision"] == source["upstreamPackageRevision"] == outcome["packageRevision"]
assert meta["inner/Package.swift"]["sha256"] == source["sourceFiles"]["Scripts/Runtime/linux-poc/simulator/candidate-0804/Package.swift"]
assert preflight["workspaceAbsent"] and preflight["capacityPass"] and preflight["rootAuthorizedOneBoundedAttempt"]
assert preflight["reviewSHA256"] == start["reviewSHA256"] == auth["sourceReviewSHA256"] == h(accepted_path.read_bytes())
assert auth["preflightSHA256"] == start["preflightSHA256"] == meta["outer/preflight.json"]["sha256"]
assert auth["approvedOuterSHA256"] == meta["outer/approved-outer.py"]["sha256"] == meta["outer/outer-dispatch.py"]["sha256"]
assert terminal["id"] == outcome["jobID"] == "job_b85d78d5286d"
assert terminal["exit_code"] == 0 and terminal["status"] == "succeeded" and terminal["output_truncated"] is False
assert json.loads(terminal["output"]) == outer
assert outer["exitCode"] == 1 and outer["outerTimedOut"] is False and outer["automaticRetry"] is False
assert outer["innerSummarySHA256"] == meta["inner/receipts/summary.json"]["sha256"]
assert outer["innerOutcome"]["status"] == summary["status"] == "FAILED"
assert outer["innerOutcome"]["failed_phase"] == summary["failed_phase"] == "original-swiftpm-resolver-local-manifest-cache"
assert outer["innerOutcome"]["error"] == summary["error"]
assert outer["innerOutcome"]["executed_test"] is None and outer["innerOutcome"]["owned_device"] is None
assert resolver["command"] == ["/usr/bin/nice","-n","19"] + accepted["resolverArgv"]
assert resolver["exit"] == 1 and resolver["timed_out"] is False and resolver["timeout_seconds"] == spec["limits"]["resolver_seconds"] == 120
assert resolver["stderr_sha256"] == meta["inner/receipts/original-resolver.stderr.log"]["sha256"]
assert resolver["stdout_sha256"] == meta["inner/receipts/original-resolver.stdout.log"]["sha256"]
assert meta["inner/receipts/original-resolver.stdout.log"]["bytes"] == 0
assert outer["stderrSHA256"] == meta["outer/controller.stderr"]["sha256"]
assert outer["stdoutSHA256"] == meta["outer/controller.stdout"]["sha256"]
assert meta["outer/controller.stderr"]["bytes"] == 0
controller_stdout = doc("outer/controller.stdout")
for key in ["status","started_at","finished_at","duration_seconds"]:
    assert controller_stdout[key] == summary[key]
stderr = texts["inner/receipts/original-resolver.stderr.log"]
for text in ["swift-frontend -frontend -c -primary-file " + summary["workspace"] + "/Package.swift",
             "/usr/bin/clang " + summary["workspace"] + "/tmp/",
             "-module-cache-path " + summary["workspace"] + "/swift-cache",
             "Fetched https://github.com/swipt-automation/SwiptermKit.git from cache (0.01s)",
             "12384d711b95fce50da5ec43acba78e3be45c0b6^{commit}",
             "fatal: not a git repository: '" + summary["workspace"] + "/SourcePackages/repositories/SwiptermKit-6a01125a'"]:
    assert text in stderr
assert "sandbox_apply" not in stderr
assert "--disable-sandbox" not in resolver["command"] and "/usr/bin/sandbox-exec" not in resolver["command"]
assert policy["original_swiftpm_sandbox_disabled"] is False
assert policy["extra_outer_seatbelt_applied"] is False
assert policy["manifest_cache_mode"] == "local"
assert policy["package_resolved_preseeded"] is False
assert policy["netrc_enabled"] is False and policy["keychain_enabled_for_swiftpm_resolver"] is False
assert policy["network_scope"] == summary["network_scope"] == spec["networkScope"]
assert policy["network_scope"]["osEnforcedEndpointAllowlist"] is False
assert policy["network_scope"]["skipUpdateIsOfflineEnforcement"] is False
assert env["HOME"] == "/Users/m1" and env["GIT_CONFIG_GLOBAL"] == "/dev/null" and env["GIT_CONFIG_NOSYSTEM"] == "1"
assert not any(k.startswith(("GH_","GITHUB_","AWS_")) or "TOKEN" in k or "PROXY" in k.upper() for k in env)
assert before["donor_mutation_requested"] is False and after["donor_mutation_requested"] is False
assert len(before["inputs"]) == len(after["inputs"]) == 30
assert before["inputs"] == after["inputs"]
assert len({x["target"] for x in before["inputs"]}) == 30
assert all(x["actual_source_sha256"] == x["sha256"] for x in before["inputs"])
actual_input_map = {x["target"]:x for x in before["inputs"]}
staged_text_matches = 0
for row in before["inputs"]:
    rel = "inner/" + row["target"].removeprefix(summary["workspace"] + "/")
    if rel in meta:
        assert row["sha256"] == meta[rel]["sha256"] and row["bytes"] == meta[rel]["bytes"]
        staged_text_matches += 1
assert staged_text_matches == 5
assert next(x for x in before["inputs"] if x["target"].endswith("/config"))["sha256"] == spec["donorBareConfigurationSHA256"]
assert retention["actual_absences"] == outcome["absences"]
assert outcome["absences"]["receipts/inputs-after-failure.json"] is False
assert all(v for k,v in outcome["absences"].items() if k != "receipts/inputs-after-failure.json")
assert "inner/Package.resolved" not in meta and "inner/receipts/consumed-before-test.json" not in meta
assert summary["cleanup"] == cleanup == outer["innerOutcome"]["cleanup"]
assert cleanup["complete"] is True and cleanup["errors"] == []
assert cleanup["device_creation_attempted"] is False and cleanup["owned_udid"] is None
assert cleanup["delete_erase_or_restart_requested"] is False and cleanup["other_devices_targeted"] is False
assert cleanup["remaining_matching_identities"] == []
assert outer["ownedLeaderReaped"] is True and outer["ownedPID"] == summary["controller_pid"] == 90891 and outer["signalsSent"] == []
assert resources["reason"] is None and resources["thread_closed"] is True and resources["samples"] == len(samples) == 1
assert resources["samples_sha256"] == meta["inner/receipts/original-resolver-resources.jsonl"]["sha256"]
sample = samples[0]
observed={(x["pid"],x["started"]) for x in sample["owned_processes"]}
assert observed == {(90917,"Tue Dec 8 23:30:37 2026"),(90919,"Tue Dec 8 23:30:37 2026")}
assert observed == {(x["pid"],x["started"]) for x in cleanup["observed_owned_identities"]}
assert sample["group_rss_bytes"] == sum(x["rss_bytes"] for x in sample["owned_processes"]) == 22937600
assert sample["group_rss_bytes"] < spec["limits"]["owned_group_rss_bytes"]
assert sample["owned_allocated_bytes"] == 62464000 < spec["limits"]["workspace_allocated_bytes"]
assert summary["workspace_allocated_bytes"] == 66252800 < spec["limits"]["workspace_allocated_bytes"]
assert sample["free_disk_bytes"] == 39562645504 > spec["limits"]["host_free_disk_bytes"]
assert summary["free_disk_bytes"] == 39561895936 > spec["limits"]["host_free_disk_bytes"]
assert sample["memory_pressure"]["free_percent"] == 68
assert outcome["resourceObservations"]["maxSampledOwnedRSSBytes"] == sample["group_rss_bytes"]
assert outcome["resourceObservations"]["finalOwnedAllocationBytes"] == summary["workspace_allocated_bytes"]
def dt(x): return datetime.datetime.fromisoformat(x)
times=[terminal["started_at"], start["startedUTC"], summary["started_at"], before["at"],
       resolver["started_at"], resolver["finished_at"], after["at"], cleanup["started_at"],
       cleanup["finished_at"], summary["finished_at"], outer["finishedUTC"], terminal["finished_at"]]
assert [dt(x) for x in times] == sorted(dt(x) for x in times)
for row in outcome["primaryReceipts"]:
    assert row["bytes"] == meta[row["path"]]["bytes"] and row["sha256"] == meta[row["path"]]["sha256"]
assert outcome["originalSourceAndSpecUnchangedAfter"] is True
for key in ["G0Accepted","G1Accepted","currentCandidateSimulatorAccepted","physicalDeviceAccepted","productAccepted","securityClearance","distributionAllowed"]:
    assert outcome[key] is False
for name, row in supplement["files"].items():
    assert row["bytes"] == meta["outer/" + name]["bytes"] and row["sha256"] == meta["outer/" + name]["sha256"]
assert custody["textFilesCopied"] == len(retention["inner_inventory"]) + len(retention["outer_inventory"]) + len(supplement["files"]) == 48
result={
 "schema":1,"status":"RETAINED_R2_FIRST_FAILURE_RECORDS_CONSISTENT",
 "atUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),
 "resultCommit":inventory["commit"],"frozenFiles":54,"frozenTextBytes":171513,
 "allFrozenGitBlobsMatch":True,"manifestPayloads":53,"textSlicesParsed":51,
 "acceptedSourceReviewSHA256":h(accepted_path.read_bytes()),"sourceFileBindings":8,
 "actualControllerCommit":identity["observed_head"],"reviewedControllerCommit":identity["controller_revision"],
 "sourceAndSpecUnchangedAfterReported":True,"commandMatchesAcceptedSource":True,
 "jobID":terminal["id"],"wrapperExit":0,"controllerExit":1,"resolverExit":1,
 "resolverTimedOut":False,"outerTimedOut":False,"automaticRetry":False,
 "resolverError":"fatal: not a git repository: owned SourcePackages/repositories/SwiptermKit-6a01125a",
 "preciseCacheLayoutCauseEstablishedByThisReview":False,
 "manifestCompileAndLinkDiagnosticsPresent":True,"targetBuildDeviceXCTestReached":False,
 "originalInputRecordsEqualBeforeAfterFailure":30,"stagedTextIdentitiesIndependentlyMatched":5,
 "originalInputBinaryHashesRepeated":False,"successPathInputsAfterFabricated":False,
 "recordedAbsences":outcome["absences"],"sourceStagingRecords":before["inputs"],
 "cleanupObservedPIDStartIdentities":cleanup["observed_owned_identities"],
 "outerControllerReaped":True,"noRemainingMatchingRecordedIdentities":True,
 "noHostWideOrUnobservedDescendantClaim":True,
 "resourceSamples":1,"sampledOwnedRSSBytes":22937600,"sampledOwnedAllocatedBytes":62464000,
 "finalOwnedAllocatedBytes":66252800,"sampledFreeDiskBytes":39562645504,
 "finalFreeDiskBytes":39561895936,"sampledMemoryFreePercent":68,
 "samplingLimitation":"One short sample is not a true peak, engine performance or stability measurement.",
 "compilerObjectAndModuleCachePathsObservedUnderOwnedWorkspace":True,
 "completeCachePrivacyOrEndpointSecurityClaim":False,
 "originalSandboxDisableFlagAbsent":True,"additionalOuterSeatbeltUsed":False,
 "networkOfflineClaim":False,"fetchedFromCacheLogIsNotEndpointTrace":True,
 "limits":spec["limits"],"actualResolverSeconds":resolver["duration_seconds"],
 "actualControllerSeconds":summary["duration_seconds"],"actualOuterSeconds":outer["elapsedSeconds"],
 "actualWrapperSecondsReported":terminal["duration_s"],"signalsSent":[],
 "copiedTextEvidence":48,"physicalProductSecurityDistributionAcceptance":False,
 "reviewerActivity":"Saved text/JSON record comparison only; no native, cache-layout, process, job, archive, signature, HTTP, helper import or control replay."
}
dest=OBS/"derived-result-record-bindings.json"
with dest.open("x") as out: json.dump(result,out,sort_keys=True,indent=2);out.write("\n")
print(json.dumps({"path":str(dest),"bytes":dest.stat().st_size,"sha256":h(dest.read_bytes()),"status":result["status"]},sort_keys=True))

