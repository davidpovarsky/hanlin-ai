import pathlib,json,hashlib,re,datetime,ast,os
review=pathlib.Path("/Users/m1/builds/hanlin-linux-g4-cli-result-review-ff770f81")
obs=review/"observations";readers=review/"readers";readers.mkdir(exist_ok=True)
source_path=readers/"04-reconcile-cli-retained-records.py"
with source_path.open("xb") as f:f.write(pathlib.Path(__file__).read_bytes())
os.chmod(source_path,0o444)
def require(value,message):
 if not value:raise AssertionError(message)
def sha(raw):return hashlib.sha256(raw).hexdigest()
def utc(value):return datetime.datetime.fromisoformat(value.replace("Z","+00:00"))
inventory=json.loads((obs/"01-frozen-receipt-inventory.json").read_bytes())
records=json.loads((obs/"02-saved-operation-and-invocation-observation.json").read_bytes())["records"]
bindings=json.loads((obs/"03-bound-existing-source-and-dependency-metadata.json").read_bytes())["records"]
byname={r["name"]:r for r in inventory["inventory"]};stem="g4-node-cli-alternate-24221"
def data(suffix):return records[stem+suffix]["record"]
op=data("-operation.json");intent=data("-intent.json");run=data(".json");running=data("-running.json");guard=data("-resource-summary.json");samples=data("-resources.jsonl");terminal=data("-sentinel-job.json");invocation=data("-invocation.py")
want_names=[
 "actual CLI Worker resolves extensionless scripts and directory mains using Node resolution",
 "actual CommonJS CLI main preserves argv, cwd, environment, binary stdin and late stdout",
 "CLI cancellation stops the actual main and retains partial output; launch environment is frozen"]
want_pattern="^("+"|".join(want_names)+")$"
require(inventory["count"]==len(byname)==12 and inventory["totalBytes"]==31970,"twelve exact saved receipts")
for name,want in {
 stem+"-sentinel-job.json":"c90f759be0288b456f3b928624ceb5e56958e4ace5d78cbe1d2385e8694c31cb",
 stem+"-operation.json":"98576d995e8b24dac7ad4fcefab6b29292ec20f0af0ae1b6b7a403646c2555e6",
 stem+"-invocation.py":"ce7f2d98c1860489f8f534639cd045cd9f497b295379153bb2fc2a5ad61c44dd"}.items():require(byname[name]["sha256"]==want,"parent frozen identity")
require(op["status"]=="ORIGINAL_SELECTED_HOST_FIXTURE_PASS" and intent["status"]=="STARTED","intent/result status")
for key,value in intent.items():
 if key!="status":require(op[key]==value,"unchanged intent field "+key)
require(op["execution"]==run,"exact execution record")
job=terminal["job"];projection=json.loads(job["output"])
require(terminal["ok"] is True and job["id"]=="job_136077b70271" and job["status"]=="succeeded" and job["exit_code"]==0 and job["error"] is None and job["output_truncated"] is False,"saved successful terminal")
require(projection=={k:v for k,v in op.items() if k!="environment"},"exact terminal projection omits environment only")
require(set(op)-set(projection)=={"environment"} and not(set(projection)-set(op)),"single projection omission")
require(job["timeout_s"]==240 and op["callerCancellationDeadlineSeconds"]==200 and op["timeoutSeconds"]==run["timeout_seconds"]==running["timeout_seconds"]==180,"240/200/180 deadlines")
require(utc(job["started_at"])<=utc(op["startedUTC"])<=utc(run["started_at"])<utc(run["finished_at"])<=utc(op["finishedUTC"])<=utc(job["finished_at"]),"nested actual intervals")
require(run["exit"]==0 and run["timed_out"] is False and run["duration_seconds"]==1.371187333 and op["totalSeconds"]==1.599858208,"actual success/durations")
require(op["command"]==run["command"]==running["command"],"same actual command")
require(op["command"][:7]==["/usr/bin/nice","-n","19","/Users/m1/builds/hanlin-linux-upstream-ff770f81/build/upstream-tooling/node-v24.22.1-darwin-arm64/bin/node","--test","--test-concurrency=1","--test-reporter=tap"],"original desktop selected invocation")
require(op["command"][7]=="--test-name-pattern="+want_pattern and op["command"][8:]==[
 "/Users/m1/builds/hanlin-linux-g4-node-host-ff770f81-r1/Host/Tests/cli-entry-resolution.test.mjs",
 "/Users/m1/builds/hanlin-linux-g4-node-host-ff770f81-r1/Host/Tests/execution-jobs.test.mjs"],"exact selected names/files")
profile=op["profile"];require(profile["names"]==want_names and profile["pattern"]==want_pattern and profile["expectedPass"]==3 and profile["mcpEvidence"] is False,"approved profile")
tap=byname[stem+".stdout.log"]["text"];require(sha(tap.encode())==byname[stem+".stdout.log"]["sha256"]==run["stdout_sha256"],"raw TAP bytes")
require(byname[stem+".stderr.log"]["bytes"]==0 and run["stderr_sha256"]==byname[stem+".stderr.log"]["sha256"],"empty stderr")
subtests=re.findall(r"^# Subtest: (.*)$",tap,re.M);oks=re.findall(r"^ok ([0-9]+) - (.*)$",tap,re.M)
require(subtests==want_names and oks==[(str(i+1),n) for i,n in enumerate(want_names)],"exact three actual TAP names/order")
require(not re.search(r"^not ok |^Bail out!",tap,re.M) and re.findall(r"^1\.\.([0-9]+)$",tap,re.M)==["3"],"TAP exact plan/no failed branch")
summary={}
for key in ("tests","suites","pass","fail","cancelled","skipped","todo"):
 values=re.findall(r"^# "+key+r" ([0-9]+)\s*$",tap,re.M);require(len(values)==1,"unambiguous TAP "+key);summary[key]=int(values[0])
require(summary==op["tapSummary"]=={"tests":3,"suites":0,"pass":3,"fail":0,"cancelled":0,"skipped":0,"todo":0},"three-pass zero-skip summary")
durations=[float(x) for x in re.findall(r"^  duration_ms: ([0-9.]+)$",tap,re.M)]
require(len(durations)==3 and all(x>0 for x in durations),"three actual per-test times")
require(op["actualDesktopNodeVersion"]=="24.22.1" and op["declaredHostNodeVersion"]=="24.5.0" and op["explicitAlternateDesktopVersionScope"] is True and op["declared2450Acceptance"] is False,"explicit alternate version")
for key in ("automaticRetry","sourceTestsModified","newTestHarness","embeddedNodeMobileOrBrokerOrPhysicalOrProductAcceptance","performanceComparisonAcceptance"):require(op[key] is False,"limited operation "+key)
require(op["freshOwnedWorkDirectory"]=="/Users/m1/builds/hanlin-linux-g4-node-cli-ff770f81-r1" and op["reusedReadOnlyStaging"]=="/Users/m1/builds/hanlin-linux-g4-node-host-ff770f81-r1","new work/read-only original staging")
expected_env_keys={"GIT_CONFIG_GLOBAL","GIT_CONFIG_NOSYSTEM","GIT_TERMINAL_PROMPT","HOME","LANG","LC_ALL","NPM_CONFIG_CACHE","NPM_CONFIG_GLOBALCONFIG","NPM_CONFIG_USERCONFIG","PATH","PYTHONDONTWRITEBYTECODE","PYTHONNOUSERSITE","TMPDIR"}
require(set(op["environment"])==expected_env_keys,"explicit recorded environment only")
for key,suffix in {"HOME":"/home","TMPDIR":"/tmp","NPM_CONFIG_CACHE":"/npm-cache","NPM_CONFIG_USERCONFIG":"/home/npm-user.config","NPM_CONFIG_GLOBALCONFIG":"/home/npm-global.config"}.items():require(op["environment"][key]==op["freshOwnedWorkDirectory"]+suffix,"private new environment "+key)
require("HANLIN_MCP_ORDERING_EVIDENCE" not in op["environment"] and "NODE_OPTIONS" not in op["environment"],"no extra outer hook or MCP evidence")
source=bindings["sourceManifest"];npm=bindings["priorNpmStaging"];lock=bindings["installedLockSnapshot"];reconciliation=bindings["maintainedSourceReconciliation"];reviewed=bindings["consumedAlternateSourceReview"]
require(source["sha256"]==op["sourceManifestSHA256"] and source["fileCount"]==source["metadata"]["fileCount"]==op["sourceFilesAfterUnchanged"]==162,"162 exact source roster/caller after-check")
require(source["metadata"]["hostRevision"]==op["materializedHostRevision"]=="7b71827eaf285d8550cf5459d013105256fe314c","actual materialized revision")
require(source["metadata"]["hostTree"]==source["metadata"]["computedHostTree"]==op["hostTree"]=="68c3114d851d281ce67c57e16cb84a2c8d9f69fc","exact full Host tree")
selected={r["stagedPath"]:r for r in source["selectedRows"]}
for item in profile["files"]:require(selected["Host/"+item["path"]]["sha256"]==item["sha256"],"selected source file binding")
require(selected["Host/cli-preload.mjs"]["sha256"]=="f1443f786a3fe2e80c735c819242c311399f666cbaf80c6d89813e2903e5a833","original CLI preload")
require(selected["original-poc/vmm_driver.py"]["sha256"]=="69c32d2871d39ba9d1397d8da4ae8bfcf1d9cdde52eb7bb2623556a6059787b4" and selected["original-poc/run_poc.py"]["sha256"]=="aa218760f02ca270c516123f373e2ec737c13bc6c00895db7574593c274b0578","unchanged original guard/invoke metadata")
require(npm["sha256"]==op["npmInstallOperationSHA256"] and npm["record"]["status"]=="ORIGINAL_NPM_LOCKED_STAGING_PASS","prior accepted install record")
require(npm["record"]["nodeSHA256"]==op["nodeSHA256"]=="6f32069480ec14d52b6d7b1f3c7124cfbbc46203abf5ddf5c65b127435f3f329","same recorded authenticated executable")
require(npm["record"]["actualDesktopNode"]["version"]=="v24.22.1" and npm["record"]["actualDesktopNode"]["arch"]=="arm64" and npm["record"]["actualDesktopNode"]["platform"]=="darwin","actual prior toolchain metadata reused")
require(npm["record"]["originalHostLockSHA256After"]==selected["Host/package-lock.json"]["sha256"]=="4a1f2ecaae83c3f68cb02b605c03323260bc4bbb32923865d5c654be5736c7b4","unchanged original lock")
require(lock["sha256"]==npm["record"]["installedLock"]["sha256"]=="b3b2fd4a4582353d26a8afbbff4e7ca83186c20171032dabad51a82c2ec5bcd2" and lock["packageCount"]==npm["record"]["installedLock"]["packageRows"]==166,"exact prior installed lock snapshot")
require(op["sourceReviewSHA256"]==profile["sourceReviewSHA256"]==reviewed["sha256"]=="a6364edd6132adb6bdbdc39d68626c85baa0cb744962ff4d083d549249d8d0a9" and profile["sourceReviewBytes"]==reviewed["bytes"]==15205,"consumed alternate source qualification")
require(reconciliation["sha256"]==op["latestSourceReconciliationSHA256"] and reconciliation["record"]["newObservedRevision"]==op["currentQualifiedHostRevision"]=="82b6bdcf6409d5d0fe02392e15fc3fe54c810959" and reconciliation["record"]["entireHostTreeEqual"] is True and reconciliation["record"]["expectedHostTree"]==op["hostTree"],"retained maintained-source equality, not rerun")
tree=ast.parse(invocation)
guard_calls=[x for x in ast.walk(tree) if isinstance(x,ast.Call) and isinstance(x.func,ast.Attribute) and x.func.attr=="guarded_invoke"]
source_bind_calls=[x for x in ast.walk(tree) if isinstance(x,ast.Call) and isinstance(x.func,ast.Name) and x.func.id=="bind_source"]
require(len(guard_calls)==1 and len(source_bind_calls)==2,"saved one-shot wrapper source structure")
require(invocation.count("assert sha(staging/'Host/node_modules/.package-lock.json')=='b3b2fd4a4582353d26a8afbbff4e7ca83186c20171032dabad51a82c2ec5bcd2'")==2,"saved pre/post installed-lock assertions")
require("record['sourceFilesAfterUnchanged']=bind_source();assert record['sourceFilesAfterUnchanged']==162" in invocation and "record['status']='ORIGINAL_SELECTED_HOST_FIXTURE_FAILED'" in invocation,"postcheck failure cannot remain PASS in frozen wrapper")
require(guard["samples"]==len(samples)==1 and guard["reason"] is None and guard["thread_closed"] is True,"one usable closed guard sample")
require(guard["samples_sha256"]==byname[stem+"-resources.jsonl"]["sha256"] and guard["known_descendants"]=={},"raw sample linkage and sparse descendants")
pid=run["owned_pid"];require(pid==run["owned_process_group"]==running["owned_pid"]==running["owned_process_group"]==guard["owned_identity"]["pid"]==guard["owned_identity"]["pgid"]==21875,"owned leader/group linkage")
limits=guard["limits"];require(limits["maximum_owned_group_rss_bytes"]==4294967296 and limits["maximum_owned_allocated_bytes"]==2147483648 and limits["minimum_host_free_disk_bytes"]==6442450944 and limits["minimum_memory_pressure_free_percent"]==20 and limits["maximum_raw_log_bytes"]==33554432 and limits["sample_seconds"]==1,"original guard bounds")
sample=samples[0]
require(sample["owned_processes"]==[guard["owned_identity"]] and sample["group_rss_bytes"]==32768 and sample["owned_allocated_bytes"]==28672 and sample["raw_log_bytes"]==0,"actual sparse sample values")
require(sample["memory_pressure"]["exit"]==0 and sample["memory_pressure"]["free_percent"]==69 and sample["free_disk_bytes"]==13699063808,"actual observed host resources")
require(sample["group_rss_bytes"]<=limits["maximum_owned_group_rss_bytes"] and sample["owned_allocated_bytes"]<=limits["maximum_owned_allocated_bytes"] and sample["free_disk_bytes"]>=limits["minimum_host_free_disk_bytes"],"sample was within bounds")
require(op["initialMemoryFreePercent"]==69 and op["initialFreeDiskBytes"]==13703237632,"saved preflight")
require(utc(run["started_at"])<=utc(sample["at"])<=utc(run["finished_at"]),"sample falls inside command interval")
for suffix in (".json","-resource-summary.json","-resources.jsonl",".stdout.log",".stderr.log"):
 name=stem+suffix;require(op[name]=={"bytes":byname[name]["bytes"],"sha256":byname[name]["sha256"]},"operation binds raw receipt "+name)
require(profile["ownerPublicSHA256"]=="8907553c8c56224112d967b05f5d975e8dbf8a87db4c28963a9a639cdbfc1159" and profile["sourceRefsSHA256"]=="1be9cfb085bcf5f1b130e6a343f50579a77c81b816661cf41eefadd58ebc492a","parent supplied coordination/ref receipt identities")
require(utc(profile["ownerCaptureUTC"])<utc(op["startedUTC"]) and utc(profile["sourceRefsCaptureUTC"])<utc(op["startedUTC"]),"saved coordination/ref observations predate actual operation")
out={
 "schema":1,"reviewer":"/root/quality_upstream","status":"CONSISTENT_SINGLE_ORIGINAL_THREE_CLI_PASS_ON_ALTERNATE_DESKTOP_NODE_24_22_1",
 "reviewedAtUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"jobID":job["id"],
 "terminalProjection":{"equal":True,"onlyOmittedKey":"environment","terminalBytes":byname[stem+"-sentinel-job.json"]["bytes"],"terminalSHA256":byname[stem+"-sentinel-job.json"]["sha256"]},
 "tap":{"rawBytes":byname[stem+".stdout.log"]["bytes"],"rawSHA256":run["stdout_sha256"],"names":want_names,"summary":summary,"individualTestDurationMilliseconds":durations,"reportedWholeNodeTestMilliseconds":288.101708,"claim":"Functional assertion results only, not benchmark or performance comparison."},
 "timing":{"guardedCommandSeconds":run["duration_seconds"],"operationSeconds":op["totalSeconds"],"supervisorSeconds":job["duration_s"],"commandStartedUTC":run["started_at"],"commandFinishedUTC":run["finished_at"],"operationStartedUTC":op["startedUTC"],"operationFinishedUTC":op["finishedUTC"],"supervisorStartedUTC":job["started_at"],"supervisorFinishedUTC":job["finished_at"],"commandLimitSeconds":180,"callerCancellationLimitSeconds":200,"supervisorLimitSeconds":240,"timedOut":False},
 "sourceAndDependencies":{"materializedRevision":op["materializedHostRevision"],"currentQualifiedRevision":op["currentQualifiedHostRevision"],"hostTree":op["hostTree"],"sourceManifestSHA256":op["sourceManifestSHA256"],"callerBeforeAfterSourceFileCount":162,"sourceReconciliationSHA256":op["latestSourceReconciliationSHA256"],"sourceReviewSHA256":op["sourceReviewSHA256"],"nodeSHA256":op["nodeSHA256"],"recordedNodeVersion":op["actualDesktopNodeVersion"],"declaredNodeVersion":op["declaredHostNodeVersion"],"originalHostLockSHA256":selected["Host/package-lock.json"]["sha256"],"installedLockSHA256":lock["sha256"],"installedLockRows":166,"installedLockBeforeAfterAssertions":2,"originalSourceBindingCalls":2,"payloadRehashPerformedByReviewer":False,"dependencyPayloadFileRehashClaimed":False},
 "guard":{"originalSHA256":selected["original-poc/vmm_driver.py"]["sha256"],"invocationsInFrozenWrapper":1,"reason":None,"threadClosed":True,"samples":1,"knownDescendants":{},"ownedPID":pid,"ownedPGID":pid,"observedLeaderStartString":guard["owned_identity"]["started"],"sampledGroupRSSBytes":32768,"sampledOwnedAllocatedBytes":28672,"sampledRawLogBytes":0,"sampledHostMemoryFreePercent":69,"sampledFreeDiskBytes":13699063808,"limits":limits,"cleanupScope":"Normal successful command return and closed original guard thread are retained. One sample observed the leader; empty known_descendants is not an exhaustive descendant-absence or host-wide clearance result. No separate live post-run process query was made by this reviewer.","resourceClaim":"No peak, continuous coverage, complete child census, or guaranteed observer-join duration is inferred."},
 "scope":{"newOriginalFixtures":3,"previousSeparateRecordedDesktopFixtures":10,"combinedRecordedDesktopFixtureCount":13,"fullG4Acceptance":False,"declared24_5Acceptance":False,"alternate24_22_1Observation":True,"embeddedNodeMobileOrBrokerOrPhysicalOrProductAcceptance":False,"performanceComparisonAcceptance":False,"automaticRetry":False,"sourceOrDependencyEdits":False,"newNpmInstallation":False},
 "freshnessAndOwnership":{"basis":"Parent supplied closed public-coordination and source-ref identities, linked by actual intent/profile. No raw inbox/heartbeat or live ref/process/device query was read.","ownerPublicSHA256":profile["ownerPublicSHA256"],"sourceRefsSHA256":profile["sourceRefsSHA256"],"ownerCaptureUTC":profile["ownerCaptureUTC"],"sourceRefsCaptureUTC":profile["sourceRefsCaptureUTC"],"fullHostReconciliationReused":True},
 "limitations":["The selected tests' internal byte/hash and environment assertions are evidenced by unchanged source plus actual TAP PASS; cleaned temporary stdin/stdout fixtures were not separately reopened or retained by this reviewer.","The Node version is bound to the previously authenticated executable identity, rehashed by the actual invocation before launch; this reviewer did not execute another version command or hash the binary.","The 162 source pre/post checks and installed lock assertions are evidenced by the exact executed wrapper and successful operation record; current staged sources or dependency payloads were not re-audited.","Historical source-preparation NOT_RUN fields and exact24.5 proposal remain unchanged; this is a new additive actual result on24.22.1.","Three new fixture results plus10 earlier distinct results give13 recorded desktop fixtures, not fullG4, declared-engine, native/device or product acceptance."],
 "newReviewerOperations":{"tests":0,"jobQueries":0,"processOrDeviceQueries":0,"toolchainInvocations":0,"sourceAuditReplays":0,"networkRequests":0,"binaryOrArchiveReads":0}
}
path=obs/"04-independent-retained-record-reconciliation.json"
with path.open("x") as f:json.dump(out,f,sort_keys=True,indent=2);f.write("\n")
os.chmod(path,0o444)
print(json.dumps({"status":out["status"],"observation":{"path":str(path),"bytes":path.stat().st_size,"sha256":sha(path.read_bytes())},"tap":out["tap"],"timing":out["timing"],"sourceAndDependencies":out["sourceAndDependencies"],"guard":{"samples":1,"reason":None,"threadClosed":True,"knownDescendants":{},"cleanupScope":out["guard"]["cleanupScope"]}},sort_keys=True))
