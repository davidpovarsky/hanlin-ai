import subprocess,json,hashlib,base64,datetime,posixpath
REF="f398587cb0a065e1fd2ad9c0f2e50216b7dfcf92"
PREFIX="docs/runtime/linux/ordinary-local-source-results-20261209"
EXPECTED_MANIFEST="23ad3275ec7a9f1c827493fbe6b4ea7cef53ce21f1d7a7bbc7bbc33e4d9167de"
SOURCE="1b41c57d91f5c14eaff36560eb115fe2b5c9c894"
PROFILES=("bzip2","ncurses","readline")
COUNTS={"bzip2":6,"ncurses":1,"readline":2}
cache={}
def require(value,message):
    if not value: raise AssertionError(message)
def sha(b):return hashlib.sha256(b).hexdigest()
def blob(ref,path):
    require(len(ref)==40 and all(c in "0123456789abcdef" for c in ref),"immutable commit")
    require(not path.startswith("/") and ".." not in path.split("/"),"safe Git-relative path")
    key=(ref,path)
    if key not in cache:
        p=subprocess.run(["git","show",ref+":"+path],stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=12,check=True)
        require(len(p.stdout)<=1000000,"bounded retained text")
        cache[key]=p.stdout
    return cache[key]
def content(path):return blob(REF,PREFIX+"/"+path)
def obj(path):return json.loads(content(path))
def ident(b):return {"bytes":len(b),"sha256":sha(b)}
def same(b,record,label):
    require(len(b)==record["bytes"] and sha(b)==record["sha256"],"identity: "+label)
def canonical(record):
    b=blob(record["gitCommit"],record["path"]);same(b,record,record["path"])
    claimed=record.get("gitBlobID",record.get("gitBlob"))
    if claimed:require(hashlib.sha1(b"blob "+str(len(b)).encode()+b"\0"+b).hexdigest()==claimed,"Git blob: "+record["path"])
    return b
def utc(value):return datetime.datetime.fromisoformat(value.replace("Z","+00:00"))
def leaf_values(value,key):
    found=[]
    if isinstance(value,dict):
        for k,v in value.items():
            if k==key:found.append(v)
            found.extend(leaf_values(v,key))
    elif isinstance(value,list):
        for item in value:found.extend(leaf_values(item,key))
    return found
m=obj("manifest.json");require(sha(content("manifest.json"))==EXPECTED_MANIFEST,"frozen manifest")
paths=subprocess.run(["git","ls-tree","-r","--name-only",REF,"--",PREFIX],stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=12,check=True).stdout.decode().splitlines()
require(len(paths)==82,"82 frozen Git paths")
require(set(paths)=={PREFIX+"/manifest.json"}|{PREFIX+"/"+r["path"] for r in m["files"]},"manifest exact file set")
require(len(m["files"])==m["fileCount"]==81,"81 manifest payloads")
for entry in m["files"]:same(content(entry["path"]),entry,entry["path"])
require(sum(r["bytes"] for r in m["files"])==m["totalBytes"]==221013,"manifest byte count")
closure=obj("closure.json");ledger=obj("ledger-delta.json");refs=obj("canonical-input-references.json");copy=obj("copy-map.json")
require(len(refs["references"])==12,"12 canonical references")
canonical_by_private={}
for r in refs["references"]:
    b=canonical(r["canonical"])
    require(r["byteIdentityVerifiedAtClosure"] is True and r["payloadRecopiedToPublicResult"] is False,"canonical reference scope")
    require(r["privateOriginalPath"] not in canonical_by_private,"unique canonical private path")
    canonical_by_private[r["privateOriginalPath"]]=(b,r["canonical"])
for name in ("rootAuthorization","sourceBatch","sourceReview"):canonical(refs[name])
copies=copy["copies"];require(len(copies)==73,"73 copy-map entries including retention reader")
by_origin={}
for row in copies:
    same(content(row["path"]),row,row["path"])
    require(row["origin"] not in by_origin,"unique saved source path")
    by_origin[row["origin"]]=row
raw_copies=[r for r in copies if any(r["path"].startswith(p+"/") for p in PROFILES)]
require(len(raw_copies)==72,"72 original raw copies")
old=json.loads(canonical(ledger["originalSourceLedger"]))
previous=json.loads(canonical(ledger["precedingAdditiveDelta"]))
require(old["counts"]["literalChecksumRows"]==266 and old["counts"]["literalChecksumRowsWithReferencedCustody"]==76,"original 266/76 retained ledger")
require(97 in leaf_values(previous,"withReferencedCustodyAfter"),"previous exact additive 97")
groups={g["originPackage"]:g for g in old["originGroups"] if g["originPackage"] in PROFILES}
require(set(groups)==set(PROFILES),"three original ledger origins")
ledger_by_key={(r["originPackage"],r["declaredFilename"]):r for r in ledger["rows"]}
require(len(ledger_by_key)==len(ledger["rows"])==9,"nine distinct additive rows")
out={"schema":1,"reviewer":"/root/quality_upstream","scope":"Saved immutable Git text only; no collector/import/request/job/process/archive/source evaluation.",
     "revision":REF,"prefix":PREFIX,"manifest":ident(content("manifest.json")),"publicBlobParity":{"files":82,"payloadFiles":81,"payloadBytes":221013,"totalBytes":236400},
     "copyMap":{"originalRawCopies":72,"retentionReaderCopy":1,"canonicalReferences":12},"profiles":[],"rows":[]}
total_response=total_decoded=capture_count=0
last_end=None
seen_ledger=set()
for profile in PROFILES:
    pre=profile+"/";summary=obj(pre+"capture/summary.json");marker=obj(pre+"capture/one-campaign-marker.json")
    start=obj(pre+"dispatch/dispatch-start.json");dispatch=obj(pre+"dispatch/dispatch-result.json")
    terminal=obj(pre+"dispatch/sentinel-job.json");job=terminal["job"];close=obj(pre+"dispatch/root-closeout.json")
    cm=obj(pre+"capture/manifest.json");attempt=next(a for a in closure["attempts"] if a["profile"]==profile)
    spec_record=attempt["specification"];spec=json.loads(canonical(spec_record))
    require(spec["collector_sha256"]==attempt["source"]["sha256"],"spec collector")
    canonical(attempt["sourceScope"])
    require(sha(blob(attempt["source"]["gitCommit"],attempt["source"]["path"]))==attempt["source"]["sha256"],"compact closure source identity")
    require(summary["controllerCommit"]==dispatch["expectedCommit"]==marker["controllerCommit"]==SOURCE,"actual source commit")
    require(summary["collectorSHA256"]==dispatch["collectorSHA256"]==marker["collectorSHA256"]==spec["collector_sha256"],"actual collector binding")
    require(summary["specSHA256"]==dispatch["specSHA256"]==marker["specSHA256"]==spec_record["sha256"],"actual spec binding")
    require(dispatch["independentSourceReviewSHA256"]==refs["sourceReview"]["sha256"],"actual independent review binding")
    require(dispatch["exitCode"]==0 and dispatch["ownedLeaderExited"] is True and dispatch["actions"]==[] and dispatch["retryCount"]==0,"outer normal exit")
    require(dispatch["sourceUnchangedAfter"] is True and dispatch["specUnchangedAfter"] is True,"source/spec after bound")
    require(job["status"]=="succeeded" and job["exit_code"]==0 and job["output_truncated"] is False and terminal["ok"] is True,"saved terminal success")
    require(json.loads(job["output"])==dispatch,"saved terminal embeds exact dispatch result")
    require(job["id"]==attempt["jobID"],"job identity")
    for k,v in start.items():require(dispatch[k]==v,"start/result unchanged: "+k)
    require(dispatch["outerProcessDeadlineSeconds"]==600 and job["timeout_s"]==640,"finite original outer budgets")
    require(marker["limits"]==spec["limits"] and marker["limits"]["maximum_requests"]==COUNTS[profile],"unchanged original per-profile bounds")
    require(summary["authenticatedInputs"]==summary["requestsStarted"]==len(summary["inputs"])==COUNTS[profile],"exact row count")
    require(summary["failure"] is None and summary["inputsNotStarted"]==[] and summary["alternateRequests"]==summary["automaticRetries"]==0,"no failed/skipped/retried rows")
    require(summary["durationSeconds"]<marker["limits"]["work_seconds"]==570,"finite work")
    require(summary["status"]==f'ALL_{COUNTS[profile]}_EXACT_RECIPE_SUPPORT_CONTENTS_AUTHENTICATED',"qualified status")
    for k in ("G0Approved","distributionAllowed","legalClearance","productAcceptance","securityClearance","securityBehaviorOrReproducerExecuted","sourcePatchesApplied","sourceShellEvaluated"):
        require(summary[k] is False,"false acceptance/execution field "+k)
    require(summary["sourceArchivesFetched"]==0 and summary["redirectsAllowed"] is False,"no archive/redirect")
    require(utc(dispatch["startedUTC"])<=utc(summary["startedAtUTC"])<=utc(summary["finishedAtUTC"])<=utc(dispatch["finishedUTC"]),"nested actual intervals")
    if last_end is not None:require(last_end<utc(dispatch["startedUTC"]),"serial outer attempts")
    last_end=utc(dispatch["finishedUTC"])
    for stream in ("collector.stdout","collector.stderr"):same(content(pre+"dispatch/"+stream),dispatch[stream],stream)
    require(content(pre+"dispatch/collector.stderr")==b"","empty stderr")
    jsonl=[json.loads(line) for line in content(pre+"dispatch/collector.stdout").splitlines()]
    require(len(jsonl)==COUNTS[profile]+1,"progress JSONL count")
    final=jsonl[-1];require(final["event"]=="campaign_closed" and final["summarySHA256"]==sha(content(pre+"capture/summary.json")) and final["failure"] is None,"final stdout/summary")
    for key in ("aggregateDecodedBytes","aggregateResponseBytes","authenticatedInputs","requestsStarted","status"):require(final[key]==summary[key],"JSONL final "+key)
    require(close["normalLeaderReaped"] is True and close["oneLaterNumericPIDProbeAbsent"] is True and close["tmpEmpty"] is True,"scoped saved cleanup")
    require(close["summarySHA256"]==sha(content(pre+"capture/summary.json")) and close["terminalSHA256"]==sha(content(pre+"dispatch/sentinel-job.json")),"cleanup actual result bindings")
    require(utc(close["atUTC"])>utc(dispatch["finishedUTC"]),"cleanup later than operation")
    for f in cm["files"]:
        private=spec["output_root"]+"/"+f["path"]
        if private in canonical_by_private:b=canonical_by_private[private][0]
        else:
            require(private in by_origin,"every original capture payload retained")
            b=content(by_origin[private]["path"])
        same(b,f,"original capture "+private)
    capture_count+=len(cm["files"])
    cumulative_response=cumulative_decoded=0
    last_request_end=None
    for index,(row,wanted,progress) in enumerate(zip(summary["inputs"],spec["inputs"],jsonl[:-1]),1):
        require(row["requestNumber"]==index and row["filename"]==wanted["filename"],"actual exact request order")
        reqbase=pre+"capture/"+row["requestDirectory"]+"/"
        request=obj(reqbase+"request.json");response=obj(reqbase+"response-receipt.json");auth=obj(reqbase+"authenticated-source.json")
        raw=content(reqbase+"response.body");api=json.loads(raw);decoded=content(reqbase+"decoded-source.txt")
        digest=sha(decoded);sha512=hashlib.sha512(decoded).hexdigest();gitblob=hashlib.sha1(b"blob "+str(len(decoded)).encode()+b"\0"+decoded).hexdigest()
        require(request["number"]==index and request["method"]=="GET" and request["url"]==wanted["url"]==response["responseURL"],"exact approved request URL")
        require(request["authorizationOrCookiesSent"] is False and request["redirectsAllowed"] is False and request["retries"]==0 and request["requestDeadlineSeconds"]==20,"single credential-free bounded request")
        require(response["httpStatus"]==row["httpStatus"]==200 and response["error"] is None and response["responseBodyComplete"] is True,"complete successful response")
        require(len(raw)==response["responseBodyBytes"]==response["responseBytesObserved"] and sha(raw)==response["responseBodySHA256"],"raw response custody")
        require(base64.b64encode(decoded).decode("ascii")==api["content"],"saved encoded/decoded text relationship")
        require(api["size"]==auth["size"]==row["decodedBytes"]==len(decoded) and api["encoding"]==auth["encoding"]=="base64","decoded size/encoding")
        require(api["ref"]==api["commit_id"]==auth["ref"]==auth["commit_id"]==row["expectedAportsCommit"]==request["expectedAportsCommit"]==groups[profile]["aportsCommitDeclared"],"exact original revision")
        require(api["file_path"]==auth["file_path"]==row["expectedPath"]==request["expectedPath"]==wanted["path"],"exact source path")
        require(api["file_name"]==auth["file_name"]==wanted["filename"],"exact filename")
        require(api["content_sha256"]==auth["content_sha256"]==auth["decodedSHA256"]==row["decodedSHA256"]==response["decodedSourceSHA256"]==digest,"API/record/current text SHA256")
        require(sha512==wanted["expectedSHA512FromExactRecipe"]==request["expectedRecipeSHA512"]==row["expectedRecipeSHA512"]==row["decodedSHA512"]==auth["decodedSHA512"]==response["decodedSourceSHA512"],"exact recipe SHA512")
        require(gitblob==api["blob_id"]==auth["blob_id"]==auth["computedGitBlob"]==row["gitBlob"]==response["gitBlob"],"Git blob identity")
        require(auth["originalRecipeSHA512Verified"] is True,"recorded recipe verification")
        require(response["durationSeconds"]<20 and len(raw)<=spec["limits"]["maximum_response_bytes"] and len(decoded)<=spec["limits"]["maximum_decoded_bytes"],"actual per-request bounds")
        if last_request_end is not None:require(last_request_end<=utc(request["startedAtUTC"]),"serial requests")
        last_request_end=utc(response["finishedAtUTC"])
        require(response["aggregateResponseBytesBefore"]==cumulative_response,"raw accumulation before")
        cumulative_response+=len(raw);cumulative_decoded+=len(decoded)
        require(response["aggregateResponseBytesAfter"]==cumulative_response and progress["aggregateResponseBytes"]==cumulative_response and progress["aggregateDecodedBytes"]==cumulative_decoded,"progress accumulation")
        require(progress["filename"]==row["filename"] and progress["requestsCompleted"]==index and progress["event"]=="support_file_closed","exact progress row")
        lk=(profile,row["filename"]);require(lk not in seen_ledger,"no additive duplicate");seen_ledger.add(lk)
        lr=ledger_by_key[lk];oldrows=[x for x in groups[profile]["literalChecksumRows"] if x["filename"]==row["filename"] and x["declaredSHA512"]==sha512]
        require(len(oldrows)==1 and oldrows[0]["custody"]==lr["previousCustody"]=="NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE","unique originally unresolved row")
        require(lr["sha256"]==digest and lr["bytes"]==len(decoded) and lr["gitBlob"]==gitblob and lr["declaredSHA512"]==sha512,"new ledger matches actual text")
        require(lr["aportsRevision"]==groups[profile]["aportsCommitDeclared"] and lr["recipeSHA256"]==groups[profile]["exactRecipe"]["sha256"],"ledger exact recipe origin")
        require(lr["retainedDecodedText"]==reqbase+"decoded-source.txt" and lr["retainedAuthentication"]==reqbase+"authenticated-source.json","ledger exact retained paths")
        same(content(lr["summary"]["path"]),lr["summary"],"ledger summary")
        out["rows"].append({"profile":profile,"request":index,"filename":row["filename"],"status":200,"decodedBytes":len(decoded),"responseBytes":len(raw),"sha256":digest,"recipeSHA512":sha512,"gitBlob":gitblob,"aportsCommit":api["ref"],"url":request["url"],"requestSeconds":response["durationSeconds"],"originalLedgerUniqueUnresolvedMatch":True,"apiBody":ident(raw),"authentication":ident(content(reqbase+"authenticated-source.json"))})
    require(cumulative_response==summary["aggregateResponseBytes"] and cumulative_decoded==summary["aggregateDecodedBytes"],"profile aggregates")
    require(cumulative_response<=spec["limits"]["maximum_aggregate_response_bytes"] and cumulative_decoded<=spec["limits"]["maximum_aggregate_decoded_bytes"],"aggregate bounds")
    total_response+=cumulative_response;total_decoded+=cumulative_decoded
    out["profiles"].append({"profile":profile,"job":job["id"],"count":COUNTS[profile],"collectorStatus":summary["status"],"collectorSeconds":summary["durationSeconds"],"outerSeconds":dispatch["elapsedSeconds"],"outerStartedUTC":dispatch["startedUTC"],"outerFinishedUTC":dispatch["finishedUTC"],"requests":summary["requestsStarted"],"decodedBytes":cumulative_decoded,"rawResponseBytes":cumulative_response,"stdoutRecords":len(jsonl),"capturePayloads":len(cm["files"]),"sourceUnchangedAfter":dispatch["sourceUnchangedAfter"],"specUnchangedAfter":dispatch["specUnchangedAfter"],"pid":dispatch["pid"],"cleanupScope":"Saved normal leader reap and one later numeric PID absence/tmp-empty observation only; no fresh or arbitrary descendant clearance.","cleanupAtUTC":close["atUTC"],"summary":ident(content(pre+"capture/summary.json")),"terminal":ident(content(pre+"dispatch/sentinel-job.json")),"cleanup":ident(content(pre+"dispatch/root-closeout.json")),"limits":marker["limits"]})
require(total_response==19243 and total_decoded==11335 and capture_count==57,"exact total custody")
require(seen_ledger==set(ledger_by_key),"all nine actual rows and no extra")
account=ledger["literalChecksumRowAccountingOnly"]
require(account["total"]==266 and account["withReferencedCustodyBefore"]==97 and account["withReferencedCustodyAfter"]==106 and account["withoutReferencedCustodyAfter"]==160,"97+9=106 of266")
require(account["withoutReferencedCustodyBefore"]==169 and account["archiveFilenameHintsWithoutCustodyBefore"]==account["archiveFilenameHintsWithoutCustodyAfter"]==32,"unchanged other gaps")
require(ledger["newDistinctRows"]==9 and ledger["priorSnapshotModified"] is False and ledger["excludedAppendedReadlinePatchCount"]==3,"additive-only/exclusions")
for excluded in ledger["excludedAppendedReadlinePatchRows"]:
    require(("readline",excluded["filename"]) not in seen_ledger,"excluded patch not collected")
    require(any(r["filename"]==excluded["filename"] and r["declaredSHA512"]==excluded["declaredSHA512"] for r in groups["readline"]["literalChecksumRows"]),"excluded row preserved")
out["totals"]={"http200":9,"decodedBytes":total_decoded,"rawResponseBytes":total_response,"capturePayloadsBound":capture_count,"serialOrderVerified":True,"automaticRetries":0,"alternativeRequests":0}
out["ledger"]={"before":97,"addedDistinctRows":9,"after":106,"totalLiteralRows":266,"withoutReferencedCustody":160,"originalFrozenCustody":76,"unresolvedArchiveFilenameHints":32,"excludedReadlineAppendedPatches":ledger["excludedAppendedReadlinePatchRows"],"coverage":{"bzip2":"7/7 declared rows with earlier archive","ncurses":"2/2 declared rows with earlier archive","readline":"3/6 declared rows; three appended patches excluded"},"originalLedger":ledger["originalSourceLedger"],"previousDelta":ledger["precedingAdditiveDelta"]}
out["history"]={"readerOnlyLookupFailure":obj("analysis/schema-reading-observation.json")["disposition"],"operationFailure":False,"savedFile":ident(content("analysis/schema-reading-observation.json"))}
out["limits"]=["Recorded HTTPS API/ref/content/Git-blob and exact recipe checksum custody only, not a signed attestation.","No source behavior, patch application, archive, dependency build, runtime or security reproducer evaluation.","Declared checksum-row custody is not complete corresponding source, complete notices, target-selected build inputs, legal/security/product/physical acceptance or redistribution permission.","Canonical copies are linked by exact retained manifests/Git bytes; this reviewer did not revisit current private/raw paths.","No additional live PID/descendant observation; saved numeric-PID absence remains scoped."]
out["status"]="CONSISTENT_NINE_RETAINED_REQUEST_RESULTS_AND_ADDITIVE_106_OF_266_CUSTODY"
out["newOperations"]={"networkRequests":0,"collectorImportsOrInvocations":0,"tests":0,"jobOrProcessQueries":0,"archiveReadsOrParses":0,"sourceEvaluation":0}
print(json.dumps(out,sort_keys=True))

