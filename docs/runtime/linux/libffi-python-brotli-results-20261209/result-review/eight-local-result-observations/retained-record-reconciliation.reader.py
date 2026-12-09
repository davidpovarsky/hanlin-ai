import subprocess,json,hashlib,base64,datetime,time
REF="964d79ac701676fb11605236c7fb8b24806e3b09"
P="docs/runtime/linux/libffi-python-brotli-results-20261209"
SOURCE="a70850fdfa4d77ee3cad01a12575507ffcd1d0f8"
EXPECTED_MANIFEST="f6f7964623034df4b76c17e507e13934d9f8c275cbf32de11ba8113fd271803c"
PROFILES=("libffi","python3","brotli");COUNTS={"libffi":3,"python3":3,"brotli":2}
cache={};read_bytes=0;deadline=time.monotonic()+25
def require(value,message):
 if not value:raise AssertionError(message)
def sha(raw):return hashlib.sha256(raw).hexdigest()
def ident(raw):return {"bytes":len(raw),"sha256":sha(raw)}
def blob(ref,path):
 global read_bytes
 require(len(ref)==40 and all(c in "0123456789abcdef" for c in ref),"immutable ref")
 require(not path.startswith("/") and ".." not in path.split("/"),"safe path")
 key=(ref,path)
 if key not in cache:
  remaining=deadline-time.monotonic();require(remaining>0,"bounded retained-record read")
  p=subprocess.run(["git","show",ref+":"+path],stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=min(8,remaining),check=True)
  require(len(p.stdout)<=1000000,"bounded text blob")
  read_bytes+=len(p.stdout);require(read_bytes<=12000000,"bounded aggregate text")
  cache[key]=p.stdout
 return cache[key]
def content(path):return blob(REF,P+"/"+path)
def obj(path):return json.loads(content(path))
def same(raw,record,label):
 require(len(raw)==record["bytes"] and sha(raw)==record["sha256"],"identity "+label)
def canonical(record):
 raw=blob(record["gitCommit"],record["path"]);same(raw,record,record["path"])
 gb=record.get("gitBlobID",record.get("gitBlob"))
 if gb:require(hashlib.sha1(b"blob "+str(len(raw)).encode()+b"\0"+raw).hexdigest()==gb,"canonical Git blob")
 return raw
def utc(value):return datetime.datetime.fromisoformat(value.replace("Z","+00:00"))
manifest=obj("manifest.json");require(sha(content("manifest.json"))==EXPECTED_MANIFEST,"frozen manifest")
p=subprocess.run(["git","ls-tree","-r","--name-only",REF,"--",P],stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=8,check=True)
paths=p.stdout.decode().splitlines()
require(len(paths)==80 and len(set(paths))==80,"80 exact result paths")
entries=manifest["files"];require(len(entries)==manifest["fileCount"]==79,"79 manifest payloads")
require(len({r["path"] for r in entries})==79,"no duplicate manifest paths")
require(set(paths)=={P+"/manifest.json"}|{P+"/"+r["path"] for r in entries},"manifest exact Git set")
for entry in entries:same(content(entry["path"]),entry,entry["path"])
require(sum(r["bytes"] for r in entries)==manifest["totalBytes"]==258230,"manifest total")
closure=obj("closure.json");ledger=obj("ledger-delta.json");refs=obj("canonical-input-references.json");copies=obj("copy-map.json")["copies"]
require(sha(content("closure.json"))=="83631b09191f55b4390c674b0c815beada282c49219e255c1fb9f16e94e89a5c","frozen closure")
require(sha(content("ledger-delta.json"))=="fc738e1bc54a16c51f1e5ca199e21c80a6e93b0346793e822120978beaf1137b","frozen ledger")
require(len(refs["references"])==12 and refs["rootCanonicalSourcePeerOuterPayloadsRecopied"] is False,"12 original canonical references")
by_private={}
for row in refs["references"]:
 raw=canonical(row["canonical"])
 require(row["privateOriginalPath"] not in by_private,"unique private canonical path")
 require(row["byteIdentityVerifiedAtClosure"] is True and row["payloadRecopiedToPublicResult"] is False,"canonical copy scope")
 by_private[row["privateOriginalPath"]]=(raw,row["canonical"])
for key in ("rootAuthorization","sourceBatch","sourceReview","previousFullCustodyBinding"):canonical(refs[key])
require(refs["sourceReview"]["sha256"]=="f7dca57a54047ab49594f95e741b125e1ac68ac4c8a82a73eba092420c7c913e","reuse exact independent root source review")
require(len(copies)==71,"71 retained copy-map entries")
by_origin={}
for row in copies:
 same(content(row["path"]),row,row["path"]);require(row["origin"] not in by_origin,"unique copy origin");by_origin[row["origin"]]=row
raw_copies=[row for row in copies if any(row["path"].startswith(x+"/") for x in PROFILES)]
require(len(raw_copies)==closure["publicRawTextCopies"]==67,"67 exact original raw copies")
original=json.loads(canonical(ledger["originalSourceLedger"]))
previous=json.loads(canonical(ledger["precedingAdditiveDelta"]))
cumulative=json.loads(canonical(ledger["previousFullCustodyBinding"]))
require(ledger["previousFullCustodyBinding"]==refs["previousFullCustodyBinding"],"same previous-full proof")
require(previous["literalChecksumRowAccountingOnly"]["withReferencedCustodyAfter"]==106,"previous immutable result 106")
require(cumulative["total"]==266 and cumulative["custodiedRowsBefore"]==106 and cumulative["missingRowsBefore"]==160,"full previous proof counts")
require(cumulative["originalLedger"]==ledger["originalSourceLedger"] and cumulative["priorLedgerOrPayloadChanged"] is False,"unchanged original ledger binding")
require(cumulative["allCumulativeRowIdentitiesDistinctAndInOriginalLedger"] is True and cumulative["selectedRowsAreOriginalUnresolvedAndNotPreviouslyCollectedInReferencedChain"] is True,"prior proof disposition")
groups={g["originPackage"]:g for g in original["originGroups"]}
missing="NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE"
all_original={}
for origin,g in groups.items():
 for row in g["literalChecksumRows"]:
  k=(origin,row["filename"],row["declaredSHA512"])
  require(k not in all_original,"distinct original literal row identity");all_original[k]=row
require(len(all_original)==266 and original["counts"]["literalChecksumRows"]==266,"266 literal row identities")
base={k for k,v in all_original.items() if v["custody"]!=missing}
require(len(base)==original["counts"]["literalChecksumRowsWithReferencedCustody"]==76,"76 original referenced rows")
prior_rows=set();expected_after=106
for delta in cumulative["savedAdditiveChainNewestFirst"]:
 accounting=delta["accounting"];require(accounting["withReferencedCustodyAfter"]==expected_after,"contiguous retained additive proof")
 require(accounting["withReferencedCustodyAfter"]-accounting["withReferencedCustodyBefore"]==len(delta["rows"]),"prior delta count")
 for row in delta["rows"]:
  k=(row["origin"],row["filename"],row["declaredSHA512"])
  require(k in all_original and k not in base and k not in prior_rows,"prior full-proof row original/distinct")
  prior_rows.add(k)
 expected_after=accounting["withReferencedCustodyBefore"]
require(expected_after==76 and len(prior_rows)==30 and len(base|prior_rows)==106,"76+30 prior full identity set")
selected_proof={(r["origin"],r["filename"],r["declaredSHA512"]) for r in cumulative["selectedRows"]}
require(len(selected_proof)==8 and all(r["alreadyReferenced"] is False for r in cumulative["selectedRows"]),"8 previously uncollected proof rows")
ledger_rows={(r["originPackage"],r["declaredFilename"]):r for r in ledger["rows"]}
require(len(ledger_rows)==len(ledger["rows"])==8,"eight unique new ledger rows")
result={"schema":1,"reviewer":"/root/quality_upstream","scope":"Immutable retained text only; no collector/source import, request, signature, job/process query, archive read/parse or test.",
 "revision":REF,"prefix":P,"manifest":ident(content("manifest.json")),"closure":ident(content("closure.json")),"ledgerIdentity":ident(content("ledger-delta.json")),
 "publicBlobParity":{"files":80,"payloadFiles":79,"payloadBytes":258230,"totalBytes":258230+len(content("manifest.json"))},
 "copyMap":{"originalRawCopies":67,"otherSavedReaderCopies":len(copies)-67,"canonicalReferences":12},"profiles":[],"rows":[]}
totraw=totdecoded=capture_count=0;last_outer_end=None;last_close=None;newkeys=set()
for profile in PROFILES:
 pre=profile+"/";summary=obj(pre+"capture/summary.json");marker=obj(pre+"capture/one-campaign-marker.json")
 start=obj(pre+"dispatch/dispatch-start.json");dispatch=obj(pre+"dispatch/dispatch-result.json");terminal=obj(pre+"dispatch/sentinel-job.json");job=terminal["job"];close=obj(pre+"dispatch/root-closeout.json")
 cm=obj(pre+"capture/manifest.json");attempt=next(a for a in closure["attempts"] if a["profile"]==profile)
 spec_record=attempt["specification"];spec=json.loads(canonical(spec_record))
 canonical(attempt["sourceScope"])
 require(sha(blob(attempt["source"]["gitCommit"],attempt["source"]["path"]))==attempt["source"]["sha256"],"executed collector source identity only")
 require(spec["collector_sha256"]==attempt["source"]["sha256"]==summary["collectorSHA256"]==dispatch["collectorSHA256"]==marker["collectorSHA256"],"collector identity chain")
 require(summary["controllerCommit"]==marker["controllerCommit"]==dispatch["expectedCommit"]==SOURCE,"actual source commit")
 require(summary["specSHA256"]==marker["specSHA256"]==dispatch["specSHA256"]==spec_record["sha256"],"actual spec identity")
 require(dispatch["independentSourceReviewSHA256"]==refs["sourceReview"]["sha256"],"source-review binding")
 require(dispatch["argv"]==["/usr/bin/nice","-n","19","/Applications/Xcode.app/Contents/Developer/usr/bin/python3",dispatch["cwd"]+"/"+attempt["source"]["path"],"--execute-authorized-once","--expected-commit",SOURCE,"--expected-spec-sha256",spec_record["sha256"]],"actual original argv")
 require(dispatch["exitCode"]==0 and dispatch["ownedLeaderExited"] is True and dispatch["actions"]==[] and dispatch["retryCount"]==0,"normal one outer result")
 require(dispatch["sourceUnchangedAfter"] is True and dispatch["specUnchangedAfter"] is True,"saved unchanged source/spec")
 require(job["id"]==attempt["jobID"]==close["jobID"] and terminal["ok"] is True and job["status"]=="succeeded" and job["exit_code"]==0 and job["output_truncated"] is False,"exact saved successful terminal")
 require(json.loads(job["output"])==dispatch,"terminal exact nested dispatch JSON")
 for k,v in start.items():require(dispatch[k]==v,"unchanged start/result "+k)
 require(dispatch["outerProcessDeadlineSeconds"]==600 and job["timeout_s"]==660 and dispatch["terminationGraceSeconds"]==10 and dispatch["killGraceSeconds"]==5,"actual 600 outer /660 Sentinel")
 require(marker["limits"]==spec["limits"] and spec["limits"]["work_seconds"]==570 and spec["limits"]["closeout_reserve_seconds"]==30 and spec["limits"]["campaign_seconds"]==600 and spec["limits"]["request_seconds"]==20,"original collector deadlines")
 require(spec["limits"]["maximum_requests"]==COUNTS[profile] and marker["externalCredentialsUsed"] is False and marker["proxyEnvironmentIgnored"] is True,"exact request scope/no supplied credentials")
 require(marker["runtimeOrTestOrArchiveOrSignatureOrIndexExecution"] is False and marker["sourceShellEvaluation"] is False,"no additional collector behavior")
 require(summary["authenticatedInputs"]==summary["requestsStarted"]==len(summary["inputs"])==COUNTS[profile],"exact count")
 require(summary["failure"] is None and summary["inputsNotStarted"]==[] and summary["alternateRequests"]==summary["automaticRetries"]==0,"no failure/fallback/retry")
 require(summary["status"]=="ALL_"+str(COUNTS[profile])+"_EXACT_RECIPE_SUPPORT_CONTENTS_AUTHENTICATED" and summary["durationSeconds"]<570,"actual bounded completion")
 for key in ("G0Approved","distributionAllowed","legalClearance","productAcceptance","securityClearance","securityBehaviorOrReproducerExecuted","sourcePatchesApplied","sourceShellEvaluated"):require(summary[key] is False,"false "+key)
 require(summary["sourceArchivesFetched"]==0 and summary["redirectsAllowed"] is False,"no archive/redirect")
 require(utc(dispatch["startedUTC"])<=utc(summary["startedAtUTC"])<=utc(summary["finishedAtUTC"])<=utc(dispatch["finishedUTC"]),"nested time")
 if last_outer_end is not None:require(last_outer_end<utc(dispatch["startedUTC"]) and last_close<utc(dispatch["startedUTC"]),"serial attempts after saved closeout")
 last_outer_end=utc(dispatch["finishedUTC"]);last_close=utc(close["closedUTC"])
 for stream in ("collector.stdout","collector.stderr"):same(content(pre+"dispatch/"+stream),dispatch[stream],stream)
 require(content(pre+"dispatch/collector.stderr")==b"","empty stderr")
 jsonl=[json.loads(line) for line in content(pre+"dispatch/collector.stdout").splitlines()]
 require(len(jsonl)==COUNTS[profile]+1,"original progress+final JSONL")
 final=jsonl[-1];require(final["event"]=="campaign_closed" and final["summarySHA256"]==sha(content(pre+"capture/summary.json")) and final["failure"] is None,"stdout closes exact summary")
 for key in ("aggregateDecodedBytes","aggregateResponseBytes","authenticatedInputs","requestsStarted","status"):require(final[key]==summary[key],"stdout summary "+key)
 require(close["normalLeaderReaped"] is True and close["tmpEmpty"] is True and close["savedPID"]==dispatch["pid"],"saved leader/tmp scope")
 require(close["laterNumericPIDProbe"]=={"exit":1,"stdout":"","stderr":""},"saved later numeric-PID absence")
 require(close["arbitraryDescendantClearanceClaimed"] is False and close["sourceAndSpecUnchanged"] is True and close["acceptedForSerialNextDecision"] is True,"limited saved cleanup/admission")
 for name,path in (("summarySHA256","capture/summary.json"),("terminalSHA256","dispatch/sentinel-job.json"),("dispatchSHA256","dispatch/dispatch-result.json"),("captureManifestSHA256","capture/manifest.json")):require(close[name]==sha(content(pre+path)),"closeout binds "+path)
 require(utc(close["closedUTC"])>utc(dispatch["finishedUTC"]),"later saved closeout")
 require(close["authenticatedInputs"]==COUNTS[profile] and close["decodedBytes"]==summary["aggregateDecodedBytes"] and close["responseBytes"]==summary["aggregateResponseBytes"] and close["collectorSeconds"]==summary["durationSeconds"],"closeout actual counts")
 require(close["freeDiskBytesForNextDecision"]>=close["rootRequiredFreeBytes"]==6710886400,"recorded serial capacity only")
 require(len(cm["files"])==close["capturePayloadsVerified"]==attempt["originalCapturePayloadCount"],"capture count bound")
 for f in cm["files"]:
  private=spec["output_root"]+"/"+f["path"]
  if private in by_private:raw=by_private[private][0]
  else:
   require(private in by_origin,"every original captured payload retained");raw=content(by_origin[private]["path"])
  same(raw,f,"original capture "+private)
 capture_count+=len(cm["files"]);cumraw=cumdecoded=0;last_req=None
 for index,(row,wanted,progress) in enumerate(zip(summary["inputs"],spec["inputs"],jsonl[:-1]),1):
  require(row["requestNumber"]==index and row["filename"]==wanted["filename"],"exact actual order")
  q=pre+"capture/"+row["requestDirectory"]+"/"
  request=obj(q+"request.json");response=obj(q+"response-receipt.json");auth=obj(q+"authenticated-source.json")
  raw=content(q+"response.body");api=json.loads(raw);decoded=content(q+"decoded-source.txt")
  digest=sha(decoded);sha512=hashlib.sha512(decoded).hexdigest();gitblob=hashlib.sha1(b"blob "+str(len(decoded)).encode()+b"\0"+decoded).hexdigest()
  require(request["number"]==index and request["method"]=="GET" and request["url"]==wanted["url"]==response["responseURL"],"one approved exact URL")
  require(request["authorizationOrCookiesSent"] is False and request["redirectsAllowed"] is False and request["retries"]==0 and request["requestDeadlineSeconds"]==20,"request limits")
  require(response["httpStatus"]==row["httpStatus"]==200 and response["error"] is None and response["responseBodyComplete"] is True,"actual HTTP200 complete")
  require(len(raw)==response["responseBodyBytes"]==response["responseBytesObserved"] and sha(raw)==response["responseBodySHA256"],"raw response identity")
  require(base64.b64encode(decoded).decode("ascii")==api["content"],"saved API base64/decoded bytes")
  require(api["size"]==auth["size"]==row["decodedBytes"]==len(decoded) and api["encoding"]==auth["encoding"]=="base64","decoded size/encoding")
  require(api["ref"]==api["commit_id"]==auth["ref"]==auth["commit_id"]==row["expectedAportsCommit"]==request["expectedAportsCommit"]==groups[profile]["aportsCommitDeclared"],"exact original ref")
  require(api["file_path"]==auth["file_path"]==row["expectedPath"]==request["expectedPath"]==wanted["path"],"exact original path")
  require(api["file_name"]==auth["file_name"]==wanted["filename"],"exact filename")
  require(api["content_sha256"]==auth["content_sha256"]==auth["decodedSHA256"]==row["decodedSHA256"]==response["decodedSourceSHA256"]==digest,"all retained SHA256 bindings")
  require(sha512==wanted["expectedSHA512FromExactRecipe"]==request["expectedRecipeSHA512"]==row["expectedRecipeSHA512"]==row["decodedSHA512"]==auth["decodedSHA512"]==response["decodedSourceSHA512"],"exact original recipe SHA512")
  require(gitblob==api["blob_id"]==auth["blob_id"]==auth["computedGitBlob"]==row["gitBlob"]==response["gitBlob"],"exact saved Git blob")
  require(auth["originalRecipeSHA512Verified"] is True,"recorded source authentication")
  for hk,hv in auth["matchedSafeIdentityHeaders"].items():require(response["safeHeaders"][hk]==hv,"retained safe response header")
  require(response["durationSeconds"]<20 and len(raw)<=spec["limits"]["maximum_response_bytes"] and len(decoded)<=spec["limits"]["maximum_decoded_bytes"],"per-request bounds")
  if last_req is not None:require(last_req<=utc(request["startedAtUTC"]),"serial requests")
  last_req=utc(response["finishedAtUTC"])
  require(response["aggregateResponseBytesBefore"]==cumraw,"raw aggregate before")
  cumraw+=len(raw);cumdecoded+=len(decoded)
  require(response["aggregateResponseBytesAfter"]==cumraw and progress["aggregateResponseBytes"]==cumraw and progress["aggregateDecodedBytes"]==cumdecoded,"progress cumulative bytes")
  require(progress["event"]=="support_file_closed" and progress["filename"]==row["filename"] and progress["requestsCompleted"]==index,"progress identity")
  key=(profile,row["filename"],sha512);require(key in all_original and key not in base|prior_rows and key not in newkeys and key in selected_proof,"exact uniquely new original checksum row");newkeys.add(key)
  lr=ledger_rows[(profile,row["filename"])]
  require(all_original[key]["custody"]==lr["previousCustody"]==missing,"originally unresolved row")
  require(lr["sha256"]==digest and lr["bytes"]==len(decoded) and lr["gitBlob"]==gitblob and lr["declaredSHA512"]==sha512 and lr["actualHTTPStatus"]==200,"actual new ledger identity")
  require(lr["aportsRevision"]==groups[profile]["aportsCommitDeclared"] and lr["recipeSHA256"]==groups[profile]["exactRecipe"]["sha256"],"exact ledger recipe")
  require(lr["retainedDecodedText"]==q+"decoded-source.txt" and lr["retainedAuthentication"]==q+"authenticated-source.json","ledger retained path")
  same(content(lr["summary"]["path"]),lr["summary"],"ledger summary")
  result["rows"].append({"profile":profile,"request":index,"filename":row["filename"],"httpStatus":200,"decodedBytes":len(decoded),"responseBytes":len(raw),"sha256":digest,"recipeSHA512":sha512,"gitBlob":gitblob,"aportsCommit":api["ref"],"lastCommitID":api["last_commit_id"],"url":request["url"],"requestSeconds":response["durationSeconds"],"exactPreviouslyUnresolvedRow":True,"apiBody":ident(raw),"authentication":ident(content(q+"authenticated-source.json"))})
 require(cumraw==summary["aggregateResponseBytes"] and cumdecoded==summary["aggregateDecodedBytes"],"profile actual bytes")
 require(cumraw<=spec["limits"]["maximum_aggregate_response_bytes"] and cumdecoded<=spec["limits"]["maximum_aggregate_decoded_bytes"],"aggregate bounds")
 totraw+=cumraw;totdecoded+=cumdecoded
 for name,path in (("summary","capture/summary.json"),("terminal","dispatch/sentinel-job.json"),("dispatch","dispatch/dispatch-result.json"),("savedRootCloseout","dispatch/root-closeout.json"),("originalCaptureManifest","capture/manifest.json")):same(content(pre+path),attempt[name],"closure "+name)
 require(attempt["decodedBytes"]==cumdecoded and attempt["rawResponseBytes"]==cumraw and attempt["pid"]==dispatch["pid"] and attempt["sentinelTimeoutSeconds"]==660,"closure observations")
 result["profiles"].append({"profile":profile,"job":job["id"],"count":COUNTS[profile],"status":summary["status"],"collectorSeconds":summary["durationSeconds"],"outerSeconds":dispatch["elapsedSeconds"],"outerStartedUTC":dispatch["startedUTC"],"outerFinishedUTC":dispatch["finishedUTC"],"sentinelSeconds":job["duration_s"],"decodedBytes":cumdecoded,"responseBytes":cumraw,"stdoutRecords":len(jsonl),"capturePayloads":len(cm["files"]),"pid":dispatch["pid"],"cleanupScope":"Saved normal leader reap, one later numeric-PID absence and empty owned tmp only; no arbitrary descendant/host clearance.","cleanupAtUTC":close["closedUTC"],"summary":ident(content(pre+"capture/summary.json")),"terminal":ident(content(pre+"dispatch/sentinel-job.json")),"cleanup":ident(content(pre+"dispatch/root-closeout.json")),"limits":spec["limits"],"sourceUnchangedAfter":True,"specUnchangedAfter":True,"sentinelTimeoutSeconds":660})
require(totraw==closure["rawAPIResponseBytes"]==19204 and totdecoded==closure["decodedOriginalSourceTextBytes"]==11609 and capture_count==closure["originalCaptureManifestPayloadsVerified"]==52,"exact totals")
require(newkeys==selected_proof and len(newkeys)==8 and len(base|prior_rows|newkeys)==114,"exact 106+8 distinct custody")
account=ledger["literalChecksumRowAccountingOnly"]
require(account["total"]==266 and account["withReferencedCustodyBefore"]==106 and account["withReferencedCustodyAfter"]==114 and account["withoutReferencedCustodyAfter"]==152 and account["withoutReferencedCustodyBefore"]==160,"exact literal-row accounting")
require(account["archiveFilenameHintsWithoutCustodyBefore"]==account["archiveFilenameHintsWithoutCustodyAfter"]==32 and ledger["newDistinctRows"]==8 and ledger["priorSnapshotModified"] is False,"no archive/prior rewrite")
require(len(ledger["excludedUncollectedArchives"])==ledger["excludedUncollectedArchiveCount"]==3,"three excluded source archives")
for row in ledger["excludedUncollectedArchives"]:
 key=(row["originPackage"],row["filename"],row["declaredSHA512"])
 require(key in all_original and key not in base|prior_rows|newkeys,"archive remains unresolved")
 require(row["archivePayloadOpened"] is False and row["archiveRequestPrepared"] is False and row["referencedCustodyEstablished"] is False,"excluded archive scope")
for key in ("completeCorrespondingSource","noticeInventoryComplete","buildInputCompletenessEstablished","sourceCodeBehaviorAnalyzed","sourceDeclarationsReparsedOrEvaluated","distributionAllowed","productAcceptance"):require(ledger[key] is False,"ledger limited scope "+key)
history=obj("analysis/reader-correction.json");failed=obj("analysis/reader-attempt-r1-result.json");history2=obj("analysis/schema-reading-observation.json")
require(history["initialAssumption"]=={"field":"job.timeout_s","seconds":640} and history["actualSavedValueAllThree"]==660 and history["originalCollectorReplay"] is False,"reader-only correction")
require(failed["ok"] is False and failed["returncode"]==1 and "job['timeout_s']==640" in failed["output"],"first saved reader failure retained")
require(history2["firstClosureReaderAttemptPassed"] is False and history2["collectorOrOperationReplayed"] is False and history2["serialAdmissionIsProductAcceptance"] is False,"reader failure distinct")
for entry in history["savedTerminals"]:
 same(content(entry["profile"]+"/dispatch/sentinel-job.json"),entry,"reader correction saved terminal")
result["totals"]={"http200":8,"decodedBytes":totdecoded,"responseBytes":totraw,"capturePayloadsBound":capture_count,"originalRawCopies":67,"canonicalReferences":12,"serialOrderVerified":True,"automaticRetries":0,"alternativeRequests":0}
result["ledger"]={"before":106,"newDistinctRows":8,"after":114,"total":266,"missing":152,"originalFrozenCustody":76,"priorDistinctAdditionsInBoundCumulativeProof":30,"archiveFilenameHintsWithoutCustody":32,"selectedExcludedArchives":ledger["excludedUncollectedArchives"],"profileLiteralCoverage":ledger["declaredRecipeRowCoverageAfterThisLocalInputCustody"],"previousFullCustodyBinding":ledger["previousFullCustodyBinding"],"originalSourceLedger":ledger["originalSourceLedger"],"precedingAdditiveDelta":ledger["precedingAdditiveDelta"]}
result["history"]={"ownerReaderOnlyFailureRetained":True,"wrongHistoricalSentinelMargin":640,"actualSavedSentinelMargin":660,"unchangedOuterSeconds":600,"unchangedCollectorWorkAndCloseout":[570,30],"correction":ident(content("analysis/reader-correction.json")),"failedReaderResult":ident(content("analysis/reader-attempt-r1-result.json")),"actualOperationsFailedOrReplayed":False}
result["limits"]=["Retained HTTPS API byte/content/ref/Git-blob and exact recipe checksum custody, not a signed source attestation.","Prior cumulative proof is reused by exact identity; only retained ledger/row bookkeeping is checked, not old archive payloads or behaviors.","Original last_commit_id is retained separately and not equated to requested ref/commit_id.","No source patch application, source shell evaluation, build, runtime, signature, security reproducer, archive or new request.","114/266 literal recipe-row custody is not complete corresponding source, complete notice inventory, legal/security/product/device acceptance or permission to distribute.","Saved later numeric-PID absence and tmp-empty observation do not establish arbitrary descendant or host-wide clearance."]
result["status"]="CONSISTENT_EIGHT_RETAINED_REQUEST_RESULTS_AND_ADDITIVE_114_OF_266_CUSTODY"
result["newOperations"]={"networkRequests":0,"collectorImportsOrInvocations":0,"tests":0,"jobOrProcessQueries":0,"archiveReadsOrParses":0,"sourceEvaluation":0}
result["readBudget"]={"retainedTextBytes":read_bytes,"distinctGitBlobs":len(cache),"maximumSingleTextBytes":1000000,"maximumAggregateTextBytes":12000000}
print(json.dumps(result,sort_keys=True))
