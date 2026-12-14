import json, pathlib, hashlib, re, datetime, math, traceback
P=pathlib.Path("/Users/m1/builds/hanlin-linux-g4-node-results-ff770f81/public")
R=pathlib.Path("/Users/m1/builds/hanlin-linux-g4-retained-review-ff770f81")
W="/Users/m1/builds/hanlin-linux-g4-node-host-ff770f81-r1"
def load(path):
    data=pathlib.Path(path).read_bytes()
    if len(data)>2*1024*1024: raise ValueError("Unexpected oversized retained text")
    return json.loads(data)
def sha(path): return hashlib.sha256(pathlib.Path(path).read_bytes()).hexdigest()
checks=[]
def check(label,value):
    checks.append({"check":label,"passed":bool(value)})
def safe_id(row):
    if not isinstance(row,dict): return {"type":type(row).__name__}
    return {k:v for k,v in row.items() if k in ("pid","pgid","ppid","start","start_time","lstart","startTime","started_at","process_group","started")}
manifest=load(P/"manifest.json")
mmap={v["path"]:v for v in manifest["files"]}
custody=load(P.parent/"private-custody.json")
cmap={v["sourcePath"]:v for v in custody["files"]}
def exact_private(path):
    if path not in cmap: raise ValueError("Unlisted private text requested")
    row=cmap[path]
    if row["privateReason"]=="Original raw Git tree bytes remain in source reconciliation custody.": raise ValueError("Excluded binary custody")
    if row["bytes"]>2*1024*1024: raise ValueError("Oversized private text")
    return load(path)
closure=load(P/"closure.json")
out={"schema":1,"reviewer":"/root/upstream_gate","scope":"Retained text consistency only. No original source import, runtime, signature, native, network, job, process or device replay.","startedUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"operations":[],"mcp":{}}
for claim in closure["operations"]:
    stem=claim["stem"];D=P/"receipts"
    op=load(D/(stem+"-operation.json"));intent=load(D/(stem+"-intent.json"));inv=load(D/(stem+".json"));running=load(D/(stem+"-running.json"));terminal_record=load(D/(stem+"-sentinel-job.json"));terminal=terminal_record["job"]
    stdout=(D/(stem+".stdout.log")).read_bytes();stderr=(D/(stem+".stderr.log")).read_bytes()
    check(stem+":intent fields retained except evolving status", all(op.get(k)==v for k,v in intent.items() if k!="status"))
    check(stem+":exact argv across intent/operation/invocation/running", op["command"]==intent["command"]==inv["command"]==running["command"])
    check(stem+":invocation/running ownership and start", all(inv.get(k)==v for k,v in running.items()))
    check(stem+":raw stream hashes", hashlib.sha256(stdout).hexdigest()==inv["stdout_sha256"] and hashlib.sha256(stderr).hexdigest()==inv["stderr_sha256"])
    check(stem+":command/exit/duration match closure",inv["exit"]==claim["exit"] and inv["duration_seconds"]==claim["commandSeconds"] and inv["timeout_seconds"]==180 and inv["timed_out"] is False)
    check(stem+":saved terminal identity/status/exit",terminal["id"]==claim["jobID"] and terminal["exit_code"]==inv["exit"] and terminal["status"]==("failed" if inv["exit"] else "succeeded") and terminal["output_truncated"] is False and terminal["timeout_s"]==240)
    check(stem+":operation and terminal closed references",sha(D/(stem+"-operation.json"))==claim["operation"]["sha256"] and sha(D/(stem+"-sentinel-job.json"))==claim["terminal"]["sha256"])
    try:
        terminal_value=json.loads(terminal["output"])
        terminal_equal=terminal_value==op
    except (ValueError,TypeError):
        terminal_value=None;terminal_equal=False
    check(stem+":terminal output equals saved operation",terminal_equal)
    if "execution" in op: check(stem+":operation execution equals raw invocation",op["execution"]==inv)
    if stem=="g4-node-mcp-ordering":
        resource=exact_private(W+"/receipts/"+stem+"-resource-summary.json")
        resource_raw=pathlib.Path(W+"/receipts/"+stem+"-resources.jsonl").read_bytes()
    else:
        resource=load(D/(stem+"-resource-summary.json"))
        resource_raw=(D/(stem+"-resources.jsonl")).read_bytes()
    rows=[json.loads(x) for x in resource_raw.splitlines() if x]
    check(stem+":resource sample hash and count",resource["samples_sha256"]==hashlib.sha256(resource_raw).hexdigest() and resource["samples"]==len(rows)==claim["guardSamples"])
    check(stem+":resource reason and observer closure",resource["reason"] is None and resource["thread_closed"] is True)
    mem=[r["memory_pressure"]["free_percent"] for r in rows if isinstance(r.get("memory_pressure"),dict) and type(r["memory_pressure"].get("free_percent")) in (int,float)]
    metrics={"maximumObservedOwnedWorkspaceAllocatedBytes":max(r["owned_allocated_bytes"] for r in rows),"maximumObservedSampledGroupRSSBytes":max(r["group_rss_bytes"] for r in rows),"minimumObservedHostFreeDiskBytes":min(r["free_disk_bytes"] for r in rows),"memoryPressureSamples":len(mem),"minimumObservedHostMemoryFreePercent":min(mem) if mem else None}
    for key,value in metrics.items():check(stem+":"+key,claim[key]==value)
    numeric=[r[k] for r in rows for k in ["owned_allocated_bytes","group_rss_bytes","free_disk_bytes","raw_log_bytes"]]+mem
    check(stem+":finite nonnegative resource values",all(type(v) in (int,float) and math.isfinite(v) and v>=0 for v in numeric))
    check(stem+":recorded resource owner is invocation PID",resource["owned_identity"].get("pid")==inv["owned_pid"])
    result={"stem":stem,"jobID":terminal["id"],"exit":inv["exit"],"seconds":inv["duration_seconds"],"ownedPID":inv["owned_pid"],"resourceOwner":safe_id(resource["owned_identity"]),"recordedDescendantCount":len(resource["known_descendants"]),"resourceRows":len(rows),"resourceMetrics":metrics,"terminalOutputEqualsOperation":terminal_equal,"terminalOutputJSONType":type(terminal_value).__name__,"sourceFilesAfterUnchanged":op.get("sourceFilesAfterUnchanged"),"rawStdoutSHA256":inv["stdout_sha256"],"rawStderrSHA256":inv["stderr_sha256"],"status":op["status"]}
    if stem.startswith("g4-node-"):
        fields=re.findall(r"^# (tests|suites|pass|fail|cancelled|skipped|todo) (\d+)$",stdout.decode(),re.M)
        counts={k:int(v) for k,v in fields}
        names=re.findall(r"^ok \d+ - (.+)$",stdout.decode(),re.M)
        check(stem+":unique TAP counts and zero non-pass outcomes",len(fields)==7 and len(counts)==7 and counts==op["tapSummary"]==claim["tapSummary"] and counts["tests"]==counts["pass"]==op["profile"]["expectedPass"] and all(counts[k]==0 for k in ("fail","cancelled","skipped","todo")))
        check(stem+":exact TAP test names",len(names)==op["profile"]["expectedPass"] and (not op["profile"]["names"] or names==op["profile"]["names"]))
        check(stem+":unchanged current source and same original install",op["sourceFilesAfterUnchanged"]==162 and op["sourceManifestSHA256"]==closure["sourceManifestSHA256"] and op["latestSourceReconciliationSHA256"]==closure["latestSourceReconciliationSHA256"] and op["npmInstallOperationSHA256"]==sha(D/"g4-npm-install-r2-operation.json"))
        check(stem+":no promotion/source mutation/retry",op["newTestHarness"] is False and op["sourceTestsModified"] is False and op["automaticRetry"] is False and op["embeddedNodeMobileOrBrokerOrPhysicalOrProductAcceptance"] is False and op["performanceComparisonAcceptance"] is False)
        result["tap"]=counts;result["testNames"]=names
    out["operations"].append(result)
# Metadata-only public copy-to-custody consistency; no public or private body replay.
public_pairs=[r for r in custody["files"] if r.get("publicPath")]
pair_mismatches=[]
for row in public_pairs:
    rel=row["publicPath"]
    rel=rel[len(str(P))+1:] if rel.startswith(str(P)+"/") else rel
    expected=mmap.get(rel)
    if not expected or expected["bytes"]!=row["bytes"] or expected["sha256"]!=row["sha256"]:
        pair_mismatches.append(rel)
check("custody referenced public copies match manifest metadata",not pair_mismatches)
out["publicCustodyPairs"]={"count":len(public_pairs),"mismatches":pair_mismatches}
# Selected original source bytes already in public manifest, against source staging and qualification rows.
source_manifest=load(P/"receipts/source-manifest.json")
out["sourceManifestShape"]={"keys":list(source_manifest)}
rows=source_manifest.get("files",source_manifest.get("sources",[]))
out["sourceManifestShape"]["rowCount"]=len(rows)
out["sourceManifestShape"]["rowKeys"]=list(rows[0]) if rows else []
qualified=load(P/"source-qualification/closed/g4-host-source-qualification.json")
qmap={r["path"]:r for r in qualified["inputParity"]}
selected={"package.json":"selected-0-before.stdout","package-lock.json":"selected-1-before.stdout","Tests/execution-jobs.test.mjs":"selected-2-before.stdout","Tests/mcp-cancellation-ordering.test.mjs":"selected-3-before.stdout","Tests/typescript-jobs.test.mjs":"selected-4-before.stdout"}
for name,filename in selected.items():
    b=(P/"latest-source-reconciliation/commands"/filename).read_bytes()
    check("selected source "+name,hashlib.sha256(b).hexdigest()==qmap[name]["sha256"] and len(b)==qmap[name]["bytes"])
# Independent safe projection of the original retained MCP functional evidence.
def frame_view(f):
    return {"method":f.get("method"),"id":f.get("id"),"requestId":f.get("params",{}).get("requestId"),"tool":f.get("params",{}).get("name")}
def value_view(v):
    allowed=("executionID","state","cancelled","interruptionRequested","cancellationRequested","interruptionReason","completedAt","memoryOnlyFailure","neverStarted")
    result={k:v[k] for k in allowed if k in v}
    result["hasResult"]=v.get("result") is not None
    if isinstance(v.get("result"),dict):result["result"]={k:v["result"].get(k) for k in ("executionID","exitCode","wasCancelled","didTimeOut")}
    return result
for case in ["header-is-not-submission","joined-cancel","joined-interrupt","false-ack-terminal","missing-and-failed-ack"]:
    root=W+"/mcp-evidence/"+case+"/"
    http=exact_private(root+"http.json");frames=exact_private(root+"frames.json");ownership=exact_private(root+"ownership.json");ipc=exact_private(root+"ipc.json")
    observed=[x["params"]["frame"] for x in frames if x.get("method")=="notifications/fixture-observed"]
    submitted=[]
    import base64
    for index,event in enumerate(http):
        if event["method"]=="POST" and event["route"].endswith("/stdin"):
            body=event["body"]
            frame=json.loads(base64.b64decode(body["data"],validate=True))
            submitted.append({"httpIndex":index,"executionID":body["executionID"],"frame":frame,"header":event["value"]})
    actions=[(i,e) for i,e in enumerate(http) if e["method"]=="POST" and re.search(r"/(cancel|interrupt)$",e["route"])]
    case_result={"observedFrames":[frame_view(x) for x in observed],"submittedFrames":[{"httpIndex":x["httpIndex"],"executionID":x["executionID"],"frame":frame_view(x["frame"]),"header":value_view(x["header"])} for x in submitted],"ipcTypes":[v.get("type") for v in ipc],"ownership":{"serverID":ownership["serverID"],"generation":ownership["generation"],"node":ownership["node"],"childExit":ownership["childExit"],"cleanupErrors":ownership["cleanupErrors"],"jobIDs":ownership["jobs"]}}
    check(case+":original fixture cleanup retained",ownership["cleanupErrors"]==[] and ownership["childExit"]=={"code":None,"signal":"SIGTERM"} and ownership["node"]=="v24.22.1")
    check(case+":actual server start and stop",http[0]["route"].endswith("/"+ownership["serverID"]+"/start") and http[0]["status"]==200 and http[-1]["route"].endswith("/"+ownership["serverID"]+"/stop") and http[-1]["status"]==200 and http[-1]["value"]["state"]=="stopped")
    if case=="header-is-not-submission":
        cancels=[f for f in observed if f.get("method")=="notifications/cancelled"]
        check(case+":one original cancellation notification",len(cancels)==1)
        request=cancels[0]["params"]["requestId"]
        relevant=[f for f in observed if f.get("id")==request or (f.get("method")=="notifications/cancelled" and f.get("params",{}).get("requestId")==request)]
        pending=[x for x in submitted if x["frame"].get("id")==request]
        check(case+":queued header followed by observed cancel then tools call",len(pending)==1 and pending[0]["header"]["state"]=="queued" and [f.get("method") for f in relevant]==["notifications/cancelled","tools/call"])
        operation=pending[0]["executionID"]
        terminal=[e["value"] for e in http if e["method"]=="GET" and e["route"].endswith("/"+operation) and e["value"].get("state")=="completed"]
        check(case+":exact original operation terminal completed",bool(terminal) and terminal[-1]["result"]["executionID"]==operation)
        case_result.update({"affectedRequestID":request,"operationID":operation,"relevantObservedFrames":[frame_view(f) for f in relevant],"terminal":value_view(terminal[-1])})
    elif case in ("joined-cancel","joined-interrupt"):
        check(case+":one exact positive operation action",len(actions)==1)
        i,action=actions[0];operation=action["route"].split("/")[-2]
        pending=[x for x in submitted if x["executionID"]==operation]
        request=pending[0]["frame"]["id"]
        status=http[i+1]
        expected_state="cancelled" if case=="joined-cancel" else "interrupted"
        ack_field="cancelled" if case=="joined-cancel" else "interruptionRequested"
        check(case+":positive ACK then nonterminal exact operation",action["status"]==200 and action["value"].get(ack_field) is True and status["method"]=="GET" and status["route"].endswith("/"+operation) and status["status"]==200 and status["value"]["state"] in ("queued","running") and status["value"].get("result") is None)
        target=[e["value"] for e in http if e["method"]=="GET" and e["route"].endswith("/"+operation) and e["value"].get("state")==expected_state]
        check(case+":cancelled/interrupted terminal identity",bool(target) and target[-1]["result"]["executionID"]==operation and target[-1]["result"]["wasCancelled"] is True and target[-1]["result"]["didTimeOut"] is False)
        if case=="joined-interrupt":check(case+":reason preserved",target[-1]["interruptionReason"]=="Original operation owner interrupted")
        check(case+":no original tools frame and exactly one cancellation frame",not any(f.get("id")==request for f in observed) and sum(f.get("method")=="notifications/cancelled" and f.get("params",{}).get("requestId")==request for f in observed)==1)
        check(case+":sibling and next frames preserved",sum(f.get("method")=="tools/call" and str(f.get("id","")).startswith("sibling-") for f in observed)==1 and sum(f.get("method")=="tools/call" and str(f.get("id","")).startswith("next-") for f in observed)==1)
        journal=exact_private(root+"jobs/node/"+operation+"/job.json")
        check(case+":original journal matches exact terminal fields",all(journal.get(k)==target[-1].get(k) for k in ("executionID","state","cancellationRequested","completedAt","result","interruptionReason")))
        case_result.update({"affectedRequestID":request,"operationID":operation,"action":value_view(action["value"]),"statusAfterAck":value_view(status["value"]),"terminal":value_view(target[-1]),"journalState":journal["state"]})
    elif case=="false-ack-terminal":
        check(case+":one false ACK",len(actions)==1 and actions[0][1]["status"]==200 and actions[0][1]["value"].get("cancelled") is False)
        i,action=actions[0];operation=action["route"].split("/")[-2];status=http[i+1]
        check(case+":false ACK followed by completed exact terminal",status["method"]=="GET" and status["route"].endswith("/"+operation) and status["status"]==200 and status["value"]["state"]=="completed" and status["value"]["result"]["executionID"]==operation and math.isfinite(status["value"]["completedAt"]))
        check(case+":next job frame preserved",sum(f.get("method")=="tools/call" and str(f.get("id","")).startswith("next-") for f in observed)==1)
        case_result.update({"operationID":operation,"action":value_view(action["value"]),"statusAfterAck":value_view(status["value"])})
    else:
        check(case+":one failed ACK",len(actions)==1 and actions[0][1]["status"]==400 and actions[0][1]["value"].get("cancelled") is not True)
        i,action=actions[0];operation=action["route"].split("/")[-2]
        earlier=[e for e in http[:i] if e["method"]=="GET" and e["route"].endswith("/"+operation)]
        status=http[i+1]
        check(case+":missing then original memory-only failure",bool(earlier) and earlier[-1]["status"]==404 and status["status"]==200 and status["value"]["executionID"]==operation and status["value"].get("memoryOnlyFailure") is True and status["value"].get("neverStarted") is False and status["value"].get("result") is None)
        witness=[r for path,r in cmap.items() if path.startswith(root+"jobs/node/"+operation+"/") and pathlib.Path(path).name=="preexisting-owned-witness"]
        check(case+":exact retained witness remains",len(witness)==1 and pathlib.Path(witness[0]["sourcePath"]).read_text()=="preserve the unknown history")
        case_result.update({"operationID":operation,"initialStatus":earlier[-1]["status"],"failedAckStatus":action["status"],"statusAfterAck":value_view(status["value"])})
    out["mcp"][case]=case_result
out["checks"]=checks
out["failedChecks"]=[x for x in checks if not x["passed"]]
out["status"]="ALL_RETAINED_BINDINGS_MATCH" if not out["failedChecks"] else "REVIEW_FINDINGS_REQUIRE_DISPOSITION"
out["finishedUTC"]=datetime.datetime.now(datetime.timezone.utc).isoformat()
dest=R/"observations/09-mechanical-and-functional-binding.json"
with dest.open("x") as f:json.dump(out,f,ensure_ascii=False,indent=2,sort_keys=True);f.write("\n")
print(json.dumps({"status":out["status"],"checkCount":len(checks),"failedChecks":out["failedChecks"],"sourceManifestShape":out["sourceManifestShape"],"publicCustodyPairs":out["publicCustodyPairs"],"operationMetrics":[{"stem":r["stem"],"resourceRows":r["resourceRows"],"resourceMetrics":r["resourceMetrics"],"terminalOutputEqualsOperation":r["terminalOutputEqualsOperation"]} for r in out["operations"]],"path":str(dest),"sha256":sha(dest)},ensure_ascii=False))
