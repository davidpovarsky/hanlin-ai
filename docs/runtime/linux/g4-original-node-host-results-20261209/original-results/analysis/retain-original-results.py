from pathlib import Path,PurePosixPath
import json,hashlib,datetime,re,shutil
work=Path("/Users/m1/builds/hanlin-linux-g4-node-host-ff770f81-r1")
out=Path("/Users/m1/builds/hanlin-linux-g4-node-results-ff770f81")
recon=Path("/Users/m1/builds/hanlin-linux-g4-host-reconciliation-ff770f81-d691")
qual=Path("/Users/m1/builds/hanlin-linux-g4-source-qualification-ff770f81")
assert not out.exists()
def sha(b):return hashlib.sha256(b).hexdigest()
def meta(p):b=p.read_bytes();return {"path":str(p),"bytes":len(b),"sha256":sha(b)}
def bind(p,h):b=p.read_bytes();assert sha(b)==h,str(p);return b
source=bind(work/"receipts/source-manifest.json","237859874da49ceec0197cb6063077ea9a003ed52cca4b8c5077f79727c475a0")
sm=json.loads(source);assert sm["fileCount"]==162
for row in sm["files"]:
 p=work/row["stagedPath"];assert not p.is_symlink();b=bind(p,row["sha256"]);assert len(b)==row["bytes"]
lock=bind(work/"Host/node_modules/.package-lock.json","b3b2fd4a4582353d26a8afbbff4e7ca83186c20171032dabad51a82c2ec5bcd2")
assert len(json.loads(lock)["packages"])==166
bind(recon/"manifest.json","43910d10bcd66861fd84d2a064eac948d86a796c8769d50e6ae690228fc5ffb3")
bind(recon/"reconciliation.json","18423edf4f713f1e57703205646542881c0a0cea447f005d052b2704e512620e")
bind(qual/"closed/g4-host-source-qualification-manifest.json","e2ff0bc84f75c54d4041222917aada749a95ca0ebde9700a4f434fb1f4bef0b6")
stems=[("g4-npm-install","job_21279ff82794",1,None),("g4-npm-install-r2","job_ab1879339f37",0,None),("g4-node-lifecycle","job_6063e702db23",0,3),("g4-node-mcp-ordering","job_e9696a653f4d",0,5),("g4-node-typescript","job_5c2f306aa7ea",0,2)]
operations=[]
for stem,jid,exitcode,passed in stems:
 r=work/"receipts";op=json.loads((r/(stem+"-operation.json")).read_text());terminal=json.loads((r/(stem+"-sentinel-job.json")).read_text());command=json.loads((r/(stem+".json")).read_text());g=json.loads((r/(stem+"-resource-summary.json")).read_text());resources=[json.loads(x) for x in (r/(stem+"-resources.jsonl")).read_text().splitlines() if x.strip()]
 assert terminal["job"]["id"]==jid and terminal["job"]["exit_code"]==exitcode
 assert command["exit"]==exitcode and not command["timed_out"]
 assert g["reason"] is None and g["thread_closed"] and g["samples"]==len(resources)>0
 for name in (stem+".json",stem+"-resource-summary.json",stem+"-resources.jsonl",stem+".stdout.log",stem+".stderr.log"):
  x=op[name];b=bind(r/name,x["sha256"]);assert len(b)==x["bytes"]
 if passed is not None:
  assert op["status"]=="ORIGINAL_SELECTED_HOST_FIXTURE_PASS" and op["sourceFilesAfterUnchanged"]==162
  tap=op["tapSummary"];assert tap["tests"]==tap["pass"]==passed and tap["fail"]==tap["cancelled"]==tap["skipped"]==tap["todo"]==0
 else:tap=None
 if stem=="g4-npm-install-r2":
  assert op["status"]=="ORIGINAL_NPM_LOCKED_STAGING_PASS" and op["sourceFilesAfterUnchanged"]==162
 if stem=="g4-npm-install":
  assert op["status"]!="ORIGINAL_NPM_LOCKED_STAGING_PASS"
  assert b'double-loading config "/dev/null"' in (r/(stem+".stderr.log")).read_bytes()
 operations.append({"stem":stem,"jobID":jid,"status":op["status"],"exit":command["exit"],"startedUTC":op["startedUTC"],"finishedUTC":op["finishedUTC"],"commandSeconds":command["duration_seconds"],"tapSummary":tap,"guardSamples":len(resources),"guardReason":g["reason"],"guardThreadClosed":g["thread_closed"],"maximumObservedSampledGroupRSSBytes":max(x["group_rss_bytes"] for x in resources),"maximumObservedOwnedWorkspaceAllocatedBytes":max(x["owned_allocated_bytes"] for x in resources),"minimumObservedHostFreeDiskBytes":min(x["free_disk_bytes"] for x in resources),"minimumObservedHostMemoryFreePercent":min(x["memory_pressure"]["free_percent"] for x in resources if isinstance(x.get("memory_pressure"),dict) and isinstance(x["memory_pressure"].get("free_percent"),int)),"memoryPressureSamples":sum(1 for x in resources if isinstance(x.get("memory_pressure"),dict) and isinstance(x["memory_pressure"].get("free_percent"),int)),"operation":meta(r/(stem+"-operation.json")),"terminal":meta(r/(stem+"-sentinel-job.json"))})
public={};custody=[]
def retain(p,dest,publish=True,reason=None):
 assert p.is_file() and not p.is_symlink();b=p.read_bytes();m={"sourcePath":str(p),"bytes":len(b),"sha256":sha(b),"publicPath":dest if publish else None,"privateReason":reason}
 custody.append(m)
 if publish:
  rel=PurePosixPath(dest);assert not rel.is_absolute() and ".." not in rel.parts and dest not in public
  b.decode("utf-8");assert b"\x00" not in b;public[dest]=b
for p in sorted((work/"receipts").iterdir()):
 if p.is_file():
  private=p.name in ("g4-node-mcp-ordering-resource-summary.json","g4-node-mcp-ordering-resources.jsonl")
  retain(p,"receipts/"+p.name,not private,"Raw child command contains ephemeral fixture authorization material." if private else None)
for p in sorted((work/"mcp-evidence").rglob("*")):
 if p.is_file():retain(p,"mcp-evidence/"+str(p.relative_to(work/"mcp-evidence")),False,"Original HTTP/IPC/journal/ownership evidence retained privately, including local fixture authorization material.")
for p in sorted(recon.rglob("*")):
 if p.is_file():
  b=p.read_bytes()
  try:b.decode("utf-8");textok=b"\x00" not in b
  except UnicodeDecodeError:textok=False
  retain(p,"latest-source-reconciliation/"+str(p.relative_to(recon)),textok,None if textok else "Original raw Git tree bytes remain in source reconciliation custody.")
for p in sorted(qual.rglob("*")):
 if p.is_file():retain(p,"source-qualification/"+str(p.relative_to(qual)))
retain(Path("/Users/m1/builds/hanlin-linux-g4-node-result-retention-reader-ff770f81/first-reader-failure.json"),"analysis/first-reader-failure.json")
retain(work/"Host/node_modules/.package-lock.json","dependency-staging/installed-lock.snapshot.json")
for n in ("npm-user.config","npm-global.config"):retain(work/"home"/n,"dependency-staging/"+n)
assert sum(1 for x in custody if "/mcp-evidence/" in x["sourcePath"])==90
assert sum(x["bytes"] for x in custody if "/mcp-evidence/" in x["sourcePath"])==147954
fixture_tokens=set()
for x in [json.loads(s) for s in (work/"receipts/g4-node-mcp-ordering-resources.jsonl").read_text().splitlines() if s.strip()]:
 for proc in x.get("owned_processes",[]):
  parts=proc.get("command","").split()
  for i,part in enumerate(parts):
   if part.endswith("/Host/host.mjs") and len(parts)>i+3:fixture_tokens.add(parts[i+3])
for name,b in public.items():
 for token in fixture_tokens:assert token.encode() not in b,"Private fixture token in proposed public text "+name
now=datetime.datetime.now(datetime.timezone.utc).isoformat()
summary={"schema":1,"status":"TEN_ORIGINAL_DESKTOP_HOST_TESTS_PASS_PENDING_INDEPENDENT_RESULT_REVIEW","retainedUTC":now,"conversationID":"conv-ff770f81be75451e8b0afb40f1d7e7da","rootAgentID":"agent-a4b425662a294f3ca79451d7597b6ff7","privateWorkspace":str(work),"sourceManifestSHA256":sha(source),"stagedSourceFilesAfterUnchanged":162,"materializedHostRevision":sm["hostRevision"],"latestQualifiedMiniAppsRevision":"d691168fc02e2f658efde5b447ff6c8230d42bc0","hostTree":sm["hostTree"],"latestSourceReconciliationSHA256":"18423edf4f713f1e57703205646542881c0a0cea447f005d052b2704e512620e","sourceQualificationSHA256":"f97a3c09ff3b1a3f0a20f51dc00bb343327b2913fa4e27aec262648ebfdd2447","actualDesktopNode":"24.22.1","declaredHostNode":"24.5.0","nodeVersionDeviation":True,"npm":"11.19.1","lockedTypeScript":"6.0.3","lockedNodeTypes":"24.5.2","lockedDependencyRowsInstalled":166,"installedLockSHA256":sha(lock),"initialNpmConfigurationFailurePreserved":True,"correctedAttemptExplicitlyAuthorizedAndSeparate":True,"originalTestSourcesModified":False,"newTestFramework":False,"automaticOperationRetry":False,"testCount":10,"passed":10,"failed":0,"cancelled":0,"skipped":0,"operations":operations,"privateMcpEvidence":{"files":90,"bytes":147954,"rawPreserved":True,"publicRawCopies":0},"publicCopyPolicy":"Text receipts only; raw MCP HTTP/IPC/journals/ownership and process-command resources, raw binary Git tree remain privately hash-bound. No installed package bodies or Node binary copied to public Git.","resourceLimitations":["One or two ordinary guard samples per command; sampled maxima are not measured peaks.","Owned allocated bytes include the existing fixture tree and dependency installation, not an isolated product storage delta.","No CPU utilization/energy/thermal/physical footprint or benchmark percentile was measured by this functional campaign.","Original guard join does not prove a hard bound on filesystem accounting completion."],"cleanupLimitations":["Successful original harness exit and guard observer thread closure are retained.","Original fixture code performs scoped temporary-root/child cleanup; this closure performs no live process or job query.","No arbitrary descendant-tree or host-wide clearance claimed."],"networkLimitations":["Selected Worker/TS groups require no external network after locked staging by inspected source.","Original MCP fixture uses owned loopback server; no OS egress-denial enforcement claimed.","npm dependency staging is a separate explicit network operation with install scripts disabled."],"G0Approved":False,"G1Approved":False,"G4Complete":False,"G6Approved":False,"embeddedNodeMobileAcceptance":False,"SwiftBrokerAcceptance":False,"SwiptermProductIntegrationAcceptance":False,"bothAppsEndToEndAcceptance":False,"physicalDeviceAcceptance":False,"performanceRoutingAcceptance":False,"distributionAllowed":False,"testOrNetworkReplaysDuringRetention":0,"retentionReaderCorrection":{"firstAttemptFailedBeforeOutputWrite":True,"error":"KeyError: memory_pressure","correctedAggregation":"Use only present numeric memory-pressure observations and report their count; later original rows can omit periodically sampled memory_pressure.","originalFailureRetained":"analysis/first-reader-failure.json","testsReplayed":0}}
def encoded(v):return (json.dumps(v,sort_keys=True,indent=2,ensure_ascii=False)+"\n").encode()
private={"schema":1,"retainedUTC":now,"fileCount":len(custody),"totalBytes":sum(x["bytes"] for x in custody),"files":custody,"sourceArtifactsUnmodified":True,"retentionOnly":True}
privateb=encoded(private);summary["privateCustody"]={"path":str(out/"private-custody.json"),"bytes":len(privateb),"sha256":sha(privateb)}
public["closure.json"]=encoded(summary)
public["private-custody-reference.json"]=encoded({"schema":1,"privateCustody":summary["privateCustody"],"files":[x for x in custody if x["publicPath"] is None],"rawBytesAltered":False})
public["analysis/retain-original-results.py"]=Path(__file__).read_bytes()
lines=["# Original desktop Node Host functional results","","Ten selected existing tests passed through the unchanged original process guard. This is a desktop fixture result; G0/G1/G4/G6 remain open.","","| Original operation | Outcome | Command seconds | Guard samples |","|---|---:|---:|---:|"]
for op in operations:lines.append("| "+op["stem"]+" | "+str(op["tapSummary"]["pass"])+" PASS" +" | "+str(op["commandSeconds"])+" | "+str(op["guardSamples"])+" |" if op["tapSummary"] else "| "+op["stem"]+" | exit "+str(op["exit"])+" | "+str(op["commandSeconds"])+" | "+str(op["guardSamples"])+" |")
lines += ["","The first npm operation failed before configuration resolution because the same /dev/null file was selected as user and global config. Its original failure remains intact. The separate corrected attempt used two distinct empty owned config files and installed all166 locked dependency rows with scripts disabled. TypeScript6.0.3 and @types/node24.5.2 were observed.","","Worker interruption/reopen, timeout and cancellation:3 PASS. Original real-Host MCP cancellation ordering:5 PASS. Actual TypeScript project compilation (>128 argv, emitted output/locked compiler identity) and expected failing diagnostics:2 PASS.","","Actual desktop Node24.22.1 differs from declared24.5.0. The complete staged Host tree68c3114d is unchanged from the current MiniApps d691168f; all162 staged source files and the installed lock remain unchanged after all groups. Older root/Apple/release Host trees differ in four unrelated MiniApps files; only the explicitly reviewed consumed-input parity applies to those branches.","","Original MCP90-file/147954-byte HTTP/IPC/journal/ownership evidence and token-bearing process records remain privately hash-bound. Public metadata never substitutes for those raw records. Source qualification was retained later from original saved observations; it is not backdated.","","Command timings and sparse sampled RSS/allocation are descriptive fixture observations, with no CPU/energy/thermal measurement or performance ranking. No embedded Node Mobile, Swift Broker, Swipterm product, two-app, physical-device, automatic-routing or distribution acceptance follows. No test, collection or live process query was replayed for this closure.","","Independent actual-result review is pending. Raw operation status and earlier source-only NOT_RUN documents are preserved without rewriting."]
public["README.md"]=("\n".join(lines)+"\n").encode()
for x in custody:assert sha(Path(x["sourcePath"]).read_bytes())==x["sha256"],x["sourcePath"]
out.mkdir();(out/"public").mkdir()
(out/"private-custody.json").write_bytes(privateb)
for rel,b in sorted(public.items()):
 p=out/"public"/rel;p.parent.mkdir(parents=True,exist_ok=True)
 with p.open("xb") as f:f.write(b)
rows=[{"path":rel,"bytes":len(b),"sha256":sha(b)} for rel,b in sorted(public.items())]
manifest={"schema":1,"scope":"Every proposed public text except this manifest; private original raw evidence is separately hash-bound.","fileCount":len(rows),"totalBytes":sum(x["bytes"] for x in rows),"files":rows,"distributionAllowed":False,"productAcceptance":False}
mb=encoded(manifest);(out/"public/manifest.json").write_bytes(mb)
print(json.dumps({"status":summary["status"],"privateRoot":str(out),"publicFilesIncludingManifest":len(rows)+1,"publicPayloadBytes":manifest["totalBytes"],"manifest":meta(out/"public/manifest.json"),"closure":meta(out/"public/closure.json"),"privateCustody":summary["privateCustody"],"operations":[{k:v for k,v in x.items() if k not in ("operation","terminal")} for x in operations]}))
