#!/usr/bin/env python3
"""Derive the R5 peer review solely from already saved immutable text observations."""
import datetime, hashlib, json, pathlib, re
BASE=pathlib.Path("/workspace/scratch/0eb5500e7ead/review-compatibility-0804")
OBS=BASE/"simulator-0804-r5-result-observations"
CLOSED=BASE/"closed"
def sha(data): return hashlib.sha256(data).hexdigest()
def observation(name):
    d=json.loads((OBS/name).read_bytes())
    r=d["toolResult"]
    assert r["returncode"]==0
    return json.loads(r["output"])
def jtext(item): return json.loads(item["text"])
inv=observation("frozen-inventory-and-outcome.json")
core=observation("frozen-core-command-and-cleanup-records.json")
gen=observation("frozen-generated-state-spec-and-retention.json")
binding=observation("frozen-inputs-resource-schema-and-command-streams.json")
resource=observation("frozen-resource-device-and-log-derivation.json")
REV="9f0343230f7f6e7f5c74640dd8c497061b7c67cd"
assert all(x["revision"]==REV for x in [inv,core,gen,binding,resource])
inventory={x["path"]:x for x in inv["inventory"]}
assert len(inventory)==inv["fileCount"]==101
assert sum(x["bytes"] for x in inventory.values())==inv["totalBytes"]==1100294
manifest=jtext(inv["selected"]["manifest.json"])
assert inv["selected"]["manifest.json"]["sha256"]=="58d70b0ac4b7e40cc65e9aa2466a3b6069d2ab520eda203d01a687047d359056"
assert set(x["path"] for x in manifest["files"])==set(inventory)-{"manifest.json"}
assert len(manifest["files"])==manifest["fileCount"]==100
assert sum(x["bytes"] for x in manifest["files"])==manifest["totalBytes"]==1082664
for row in manifest["files"]: assert row==inventory[row["path"]]
files={}
for collection in [core["files"],gen["files"]]:
    for row in collection:
        assert row["sha256"]==inventory[row["path"]]["sha256"]
        assert row["bytes"]==inventory[row["path"]]["bytes"]
        if "text" in row:
            raw=row["text"].encode()
            assert len(raw)==row["bytes"] and sha(raw)==row["sha256"]
            files[row["path"]]=row
def get(path): return jtext(files[path])
outcome=jtext(inv["selected"]["outcome.json"])
assert inv["selected"]["outcome.json"]["sha256"]=="cabaf22654191b5e388a4d8844316e2b3be9132fe8b2fc42b39c11e230eb80b9"
summary=get("inner/receipts/summary.json")
outer=get("outer/dispatch-result.json")
terminal=get("outer/sentinel-job.json")["job"]
start=get("outer/dispatch-start.json")
authorization=get("outer/root-authorization.json")
cleanup=get("inner/receipts/cleanup.json")
source=get("inner/receipts/source-identity.json")
plan=get("inner/receipts/dispatch-plan.json")
resolver=get("inner/receipts/original-resolver.json")
readiness=get("inner/receipts/simulator-readiness.json")
consumed=get("inner/receipts/consumed-before-test.json")
lock=get("inner/Package.resolved")
state=get("inner/SourcePackages/workspace-state.json")
assert terminal["id"]=="job_3630c546e687" and terminal["exit_code"]==0
assert terminal["status"]=="succeeded" and terminal["output_truncated"] is False
assert json.loads(terminal["output"])==outer
assert outer["exitCode"]==1 and outer["outerTimedOut"] is False
assert outer["signalsSent"]==[] and outer["automaticRetry"] is False
assert outer["innerSummarySHA256"]==inventory["inner/receipts/summary.json"]["sha256"]
assert outer["stdoutSHA256"]==inventory["outer/controller.stdout"]["sha256"]
assert outer["stderrSHA256"]==inventory["outer/controller.stderr"]["sha256"]
assert summary["status"]=="FAILED" and summary["failed_phase"]=="single-owned-simulator-boot"
assert summary["automatic_retry"] is False and summary["attempt"]==5
assert cleanup==summary["cleanup"]==outer["innerOutcome"]["cleanup"]
assert outer["ownedPID"]==summary["controller_pid"]==62453
assert outer["ownedLeaderReaped"] is True
assert cleanup["complete"] is True and cleanup["errors"]==[]
assert cleanup["remaining_matching_identities"]==[]
assert summary["source"]==source
prior_bytes=(CLOSED/"simulator-0804-r5-source-review.json").read_bytes()
prior=json.loads(prior_bytes)
assert sha(prior_bytes)=="1f014f500922db2de64d4eb119ace02f50e63c98aeaf627b7f84f9c5557addca"
assert inventory["outer/independent-source-review.json"]["sha256"]==sha(prior_bytes)
assert source["controller_revision"]==prior["sourceCommit"]=="f85b80ef69daf6dad2ec0786eb342ce9d08ccefc"
assert source["observed_head"]==start["sourceHead"]==authorization["sourceHead"]=="6f90ae7ffeea94661a6d019f4cfef69b34b6ff5e"
assert source["full_status_lines"]==["?? .storage-pin"]
expected_sources={x["path"]:{"bytes":x["bytes"],"sha256":x["sha256"]} for x in prior["independentComparisons"]["sourceInputs"]}
assert source["source_files"]==expected_sources
assert plan["sourceFiles"]=={k:v["sha256"] for k,v in expected_sources.items()}
assert source["specification_sha256"]==prior["specification"]["sha256"]==inventory["inner/receipts/dispatch-plan.json"]["sha256"]
assert outer["sourceSHA256After"]==prior["dispatcher"]["sha256"]
assert outer["specSHA256After"]==prior["specification"]["sha256"]
assert plan["limits"]==prior["preservedLimits"]==binding["preflight"]["resourceBudget"]
assert start["reviewSHA256"]==authorization["reviewSHA256"]==sha(prior_bytes)
assert start["preflightSHA256"]==authorization["preflightSHA256"]==inventory["outer/preflight.json"]["sha256"]
assert authorization["approvedOuterSHA256"]==inventory["outer/outer-dispatch.py"]["sha256"]==inventory["outer/approved-outer.py"]["sha256"]
assert authorization["authorizeExactlyOneR5"] is True
assert authorization["productionOrDistributionAuthorized"] is False
assert binding["preflight"]["workspaceAbsent"] is True
assert resolver["command"]==["/usr/bin/nice","-n","19"]+plan["commands"]["resolve"]
assert resolver["exit"]==0 and resolver["timed_out"] is False and resolver["timeout_seconds"]==120
assert "--disable-sandbox" not in resolver["command"]
udid=cleanup["owned_udid"]
assert readiness["command"]==["/usr/bin/nice","-n","19","/usr/bin/xcrun","simctl","bootstatus",udid,"-b"]
assert readiness["exit"]==-9 and readiness["timed_out"] is True and readiness["timeout_seconds"]==240
assert readiness["duration_seconds"]==240.131416583
assert resolver["duration_seconds"]==3.383577417
commands=[]
for c in binding["commands"]:
    rec=c["receipt"]
    assert rec["stdout_sha256"]==c["stdoutObserved"]["sha256"]
    assert rec["stderr_sha256"]==c["stderrObserved"]["sha256"]
    stem=c["stem"].split("/")[-1]
    commands.append({"stem":stem,"command":rec["command"],"exit":rec["exit"],"timedOut":rec["timed_out"],"seconds":rec.get("duration_seconds",rec.get("seconds")),"startedUTC":rec["started_at"],"finishedUTC":rec["finished_at"],"stdout":c["stdoutObserved"],"stderr":c["stderrObserved"]})
assert len(commands)==18
assert [(x["stem"],x["exit"],x["timedOut"]) for x in commands if x["exit"]!=0]==[("simulator-readiness",-9,True)]
assert all("test" not in x["command"] for x in commands)
command_by={x["stem"]:x for x in commands}
assert command_by["copied-cache-manifest"]["stdout"]["sha256"]==consumed["upstream_manifest_sha256"]=="442ebf1c2d2fc5efd9f59ae919dc83bc42a55a7ecca902e125aee6d71557b3bf"
assert consumed["resolved"]==lock and consumed["lock_sha256"]==inventory["inner/Package.resolved"]["sha256"]
assert consumed["workspace_state_sha256"]==inventory["inner/SourcePackages/workspace-state.json"]["sha256"]
assert consumed["package_revision"]==plan["packageRevision"]=="12384d711b95fce50da5ec43acba78e3be45c0b6"
assert lock["originHash"]==inventory["inner/Package.swift"]["sha256"]
assert lock["pins"]==[{"identity":"swiptermkit","kind":"remoteSourceControl","location":"https://github.com/swipt-automation/SwiptermKit.git","state":{"revision":plan["packageRevision"]}}]
assert state["object"]["dependencies"][0]["state"]["checkoutState"]["revision"]==plan["packageRevision"]
assert len(state["object"]["dependencies"])==1 and len(state["object"]["artifacts"])==2
for artifact in state["object"]["artifacts"]:
    expected_name=artifact["targetName"]+".xcframework.zip"
    assert artifact["source"]["checksum"]==plan["networkScope"]["artifactSHA256"][expected_name]
    assert artifact["source"]["url"] in plan["networkScope"]["artifactURLs"]
    assert artifact["path"].startswith(plan["workspace"]+"/SourcePackages/artifacts/")
assert consumed["lock_authored_by_dispatcher"] is False
assert consumed==summary["consumed_before_test"]
assert binding["beforeAfterRecordComparisons"]=={"inputs":True}
assert len(binding["before"]["inputs"])==30
assert len({x["source"] for x in binding["before"]["inputs"]})==30
assert len({x["target"] for x in binding["before"]["inputs"]})==30
assert all(x["sha256"]==x["actual_source_sha256"] for x in binding["before"]["inputs"])
assert all(x["target"].startswith(plan["workspace"]+"/") for x in binding["before"]["inputs"])
for row in binding["before"]["inputs"]:
    saved="inner/"+row["target"][len(plan["workspace"])+1:]
    if saved in inventory: assert row["bytes"]==inventory[saved]["bytes"] and row["sha256"]==inventory[saved]["sha256"]
retention=next(x["record"] for x in gen["files"] if x["path"]=="retention-observation.json")
assert len(retention["selected_files"])==retention["selected_file_count"]==93
assert sum(x["bytes"] for x in retention["selected_files"])==retention["selected_bytes"]==1007084
assert all(x==inventory[x["path"]] for x in retention["selected_files"])
assert all(x["path"] not in inventory for x in retention["actual_absences"])
assert resource["cleanupIdentityBinding"]["matchesCleanup"] is True
assert resource["cleanupIdentityBinding"]["observedUnionCount"]==len(cleanup["observed_owned_identities"])==6
for phase,rows in [("original-resolver",3),("simulator-readiness",185)]:
    x=resource["resource"][phase]
    assert x["rowCount"]==x["successfulRows"]==x["recordedSamples"]==rows
    assert x["reason"] is None and x["threadClosed"] is True
    assert x["errorRows"]==[] and x["samplesHashMatches"] is True and x["monotonicUTC"] is True
    assert x["sha256"]==inventory["inner/receipts/"+phase+"-resources.jsonl"]["sha256"]
assert resource["deviceAllocation"]["rows"]==39 and resource["deviceAllocation"]["allOwnDevice"] is True
assert resource["deviceAllocation"]["maxBytes"]==482082816
assert resource["devices"]["simulator-availability"]["ownMatches"]==[]
assert resource["devices"]["cleanup-owned-device-after"]["ownMatches"][0]["device"]["state"]=="Shutdown"
assert resource["devices"]["cleanup-owned-device-after"]["ownMatches"][0]["device"]["udid"]==udid
assert cleanup["final_owned_device_state"]=="Shutdown" and cleanup["final_owned_device_allocated_bytes"]==478920704
du=next(x for x in binding["commands"] if x["stem"].endswith("cleanup-owned-device-storage"))
assert int(du["stdoutText"].split()[0])*1024==cleanup["final_owned_device_allocated_bytes"]
assert resource["readinessLog"]["statusCount"]==240 and resource["readinessLog"]["terminalYes"]==0
assert resource["readinessLog"]["sha256"]==readiness["stdout_sha256"]
assert resource["resolverStderr"]["sha256"]==resolver["stderr_sha256"]
def dt(value): return datetime.datetime.fromisoformat(value)
assert dt(terminal["started_at"])<=dt(outer["startedUTC"])<=dt(summary["started_at"])<dt(resolver["started_at"])<dt(resolver["finished_at"])<dt(readiness["started_at"])<dt(readiness["finished_at"])<=dt(cleanup["started_at"])<dt(cleanup["finished_at"])<=dt(summary["finished_at"])<=dt(outer["finishedUTC"])<=dt(terminal["finished_at"])
assert (dt(cleanup["finished_at"])-dt(cleanup["started_at"])).total_seconds()<plan["limits"]["cleanup_seconds"]
assert all(v is False for v in outcome["acceptance"].values())
assert outcome["classification"]=="ORIGINAL_SIMCTL_READINESS_240_SECOND_TIMEOUT_BEFORE_TARGET_BUILD_OR_XCTEST"
result={
 "schema":1,"status":"RETAINED_RECORD_BINDINGS_CONSISTENT",
 "revision":REV,"manifestPayloadsVerified":100,"totalFilesIncludingManifest":101,"totalBytes":1100294,
 "rawSnapshotFiles":93,"rawSnapshotBytes":1007084,
 "sourceReviewReusedSHA256":sha(prior_bytes),"sourceFilesBound":8,
 "job":{"id":terminal["id"],"status":terminal["status"],"wrapperExit":terminal["exit_code"],"controllerExit":outer["exitCode"],"outerTimedOut":outer["outerTimedOut"],"outerSignals":outer["signalsSent"],"automaticRetry":False},
 "timing":{"jobStartedUTC":terminal["started_at"],"jobFinishedUTC":terminal["finished_at"],"outerSeconds":outer["elapsedSeconds"],"controllerSeconds":summary["duration_seconds"],"resolverSeconds":resolver["duration_seconds"],"readinessSeconds":readiness["duration_seconds"],"cleanupSeconds":(dt(cleanup["finished_at"])-dt(cleanup["started_at"])).total_seconds()},
 "commands":commands,"readiness":readiness,"resolver":resolver,
 "generatedState":consumed,"originalInputCount":30,"originalInputsEqualBeforeAfterFailure":True,
 "resources":resource["resource"],"deviceAllocation":resource["deviceAllocation"],"cleanup":cleanup,
 "readinessLog":resource["readinessLog"],"retainedSuccessPathAbsences":retention["actual_absences"],
 "reportedAfterFailureInputTime":binding["afterNonRecords"]["at"],
 "limits":plan["limits"],
 "sharedGuardSummaryDefaultRuntimeDeadlineSeconds":180,
 "sharedGuardDefaultMetadataQualification":"The unchanged shared summary records its generic default180. Actual readiness command receipt and accepted caller specification explicitly use240; the default field is not substituted for the observed command timeout.",
 "acceptance":outcome["acceptance"],
 "readerActions":{"immutableTextOnly":True,"projectCodeImported":False,"nativeActions":0,"tests":0,"APIRequests":0,"archiveOrBinaryPayloadReads":0,"liveDeviceProcessJobQueries":0}
}
out=OBS/"derived-r5-result-bindings.json"
assert not out.exists()
out.write_text(json.dumps(result,indent=2,ensure_ascii=False)+"\n")
print(json.dumps({"status":result["status"],"output":str(out),"bytes":out.stat().st_size,"sha256":sha(out.read_bytes()),"verifiedFiles":101,"commandPairs":18,"inputRecords":30,"resourceRows":[3,185],"deviceSamples":39,"cleanupIdentities":6},indent=2))

