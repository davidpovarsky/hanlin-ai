from pathlib import Path
import subprocess,json,hashlib,gzip,zlib,re,datetime,os
H=Path("/mnt/development/projects/evidence/hanlin-two-wave-native-20261126/handoff")
D=H/"widget-components-query-c6d3d3ab-r1"
B=H/"w1-cb31-layout-components-terminal-r1"
G="/mnt/development/projects/git-mirrors/hanlin-ai.git"
WT=Path("/mnt/development/projects/worktrees/hanlin-widget-components-query-c6d3d3ab-20261128")
BASE="c6d3d3ab2747b7b4b1323a4e2e03d81117ee8d71"
OLD="cb31dc2ad8c08569e32a1e8267974031763b5ef8"
UI="AI_HLYUITests/HanlinEntrypointSystemSurfaceUITests.swift"
def sha(b):return hashlib.sha256(b).hexdigest()
def desc(p):
 b=p.read_bytes();return {"path":str(p),"bytes":len(b),"sha256":sha(b)}
def write(path,data):
 path.parent.mkdir(parents=True,exist_ok=True);path.write_bytes(data)
def report(name,v):write(D/"diagnosis-r1"/name,(json.dumps(v,indent=2)+"\n").encode())
def git(*a):return subprocess.check_output(["git","--git-dir",G,*a])
handoff=json.loads((B/"handoff-r1/handoff.json").read_text())
assert sha((B/"handoff-r1/handoff.json").read_bytes())=="3fcd3c131e109356926e4b68fe6c72ca4d6a640de3da89b8006dfa06e5784fb0"
manifest=json.loads((B/"handoff-r1/MANIFEST.json").read_text())
assert len(manifest["members"])==72
for row in manifest["members"]:
 b=Path(row["path"]).read_bytes();assert len(b)==row["bytes"] and sha(b)==row["sha256"],row["path"]
rawmap=json.loads((B/"handoff-r1/raw-member-bindings.json").read_text())
assert len(rawmap["members"])==63
verified=[]
for row in rawmap["members"]:
 raw=Path(row["retained"]["path"]).read_bytes()
 assert len(raw)==row["retained"]["bytes"] and sha(raw)==row["retained"]["sha256"]
 if sha(raw)!=row["rawSHA256"]:raw=gzip.decompress(raw)
 assert len(raw)==row["rawBytes"] and sha(raw)==row["rawSHA256"]
 crc=f"{zlib.crc32(raw)&0xffffffff:08x}";assert crc==row["crc32"]
 verified.append({"case":row["case"],"member":row["member"],"retained":row["retained"],"rawBytes":len(raw),"rawSHA256":sha(raw),"actualCRC32":crc})
report("external-evidence-verification.json",{"recordedAt":datetime.datetime.now(datetime.timezone.utc).isoformat(),"handoff":desc(B/"handoff-r1/handoff.json"),"manifest":desc(B/"handoff-r1/MANIFEST.json"),"payloadCount":72,"payloadBytes":sum(r["bytes"] for r in manifest["members"]),"rawMemberCount":63,"rawBytes":sum(r["rawBytes"] for r in verified),"rawMembers":verified,"wholeArtifactsFetched":False,"newAcquisition":False})
old=git("show",OLD+":"+UI);base=git("show",BASE+":"+UI);candidate=(WT/UI).read_bytes()
assert sha(base)=="56249308b733b0d01b055acd90fa3e74cc8f79f665bb70b725ee4fe92b71126b"
assert sha(candidate)=="451bd15eaf3b40ee8e55a3fd59855c8eaff9a1ecde40bcf4a37ddfce822c91fc"
def function(s,name):
 t=s.decode();ms=list(re.finditer(r"^    (?:(?:private|fileprivate|public|internal|static|class|override|final|nonisolated)\s+)*func\s+"+re.escape(name)+r"\s*\(",t,re.M));assert len(ms)==1,name
 m=ms[0];e=re.search(r"^    }\n",t[m.end():],re.M);assert e
 b=t[m.start():m.end()+e.end()].encode()
 return {"line":t[:m.start()].count("\n")+1,"bytes":len(b),"sha256":sha(b)},b
names=["widgetComponentPlacement","widgetComponentsObservation","confirmWidgetComponents","captureWidgetComponents","testMiniAppsLargeWidgetComponentsTrackActualNativeState","widgetLayoutElements","confirmWidgetLayout","testMiniAppsMediumWidgetNativeControlsStayVisibleAcrossStateAndRotation","widgetStateControls"]
functions={}
for name in names:
 a,ab=function(old,name);b,bb=function(base,name);c,cb=function(candidate,name)
 functions[name]={"old":a,"base":b,"candidate":c,"oldBaseEqual":ab==bb,"baseCandidateEqual":bb==cb}
 if name!="widgetStateControls":assert ab==bb
 if name!="widgetComponentPlacement":assert bb==cb
 if name in ["widgetComponentPlacement","widgetComponentsObservation","confirmWidgetComponents","captureWidgetComponents","testMiniAppsLargeWidgetComponentsTrackActualNativeState","widgetLayoutElements","confirmWidgetLayout"]:
  write(D/"diagnosis-r1/source-excerpts"/(name+".swift"),ab)
rows={}
media=[]
for case in ["layout","components"]:
 h=handoff["cases"][case]
 core=B/"selected-core-r1"/case/"artifact-selected-members/paired-product"
 lp=core/"paired-tests.log.gz";compressed=lp.read_bytes();raw=gzip.decompress(compressed);ls=raw.decode().splitlines()
 assert sha(raw)==h["rawLog"]["rawSHA256"]
 write(D/"diagnosis-r1"/("native-"+case+".log.gz"),compressed)
 method=h["testIdentifier"].split("/")[-1].removesuffix("()")
 starts=[i+1 for i,v in enumerate(ls) if v==f"Test Case '-[AI_HLYUITests.HanlinEntrypointSystemSurfaceUITests {method}]' started."]
 assert len(starts)==1
 allowance=[i+1 for i,v in enumerate(ls) if "exceeded execution time allowance of 7 minutes" in v and method in v];assert len(allowance)==1
 events=[]
 for i,v in enumerate(ls):
  if (("t =" in v and any(t in v for t in ["Tap ","Press ","Added attachment"])) or any(t in v for t in ["exceeded execution time allowance","caught error:"])):
   events.append({"line":i+1,"text":v})
 identitypaths=list((core/"shortcut-observer").glob("*/identity.json"));assert len(identitypaths)==1
 ip=identitypaths[0];identity=json.loads(ip.read_text())
 assert identity["status"]=="READY" and identity["sourceSHA"]==OLD
 expectedName=("Widget Components Pilot" if case=="components" else "Interactive Widget Matrix")+" · expo · "+identity["native"]["instance"]["displayName"]
 tap=[{"line":i+1,"text":v} for i,v in enumerate(ls) if 'Tap "'+expectedName+'" StaticText' in v];assert len(tap)==1
 inputPaths=list(core.glob("widget-"+case+"-inputs.json"));assert len(inputPaths)==1
 inputs=json.loads(inputPaths[0].read_text())
 assert inputs["sourceSHA"]==OLD and inputs["sourceFiles"][UI]["sha256"]==sha(old)
 overlay=core.parent/"prepared-native/upstream-inputs.patch";op=overlay.read_bytes()
 overlayPaths=re.findall(r"^diff --git a/(.*?) b/.*$",op.decode(),re.M);assert UI not in overlayPaths
 summary=json.loads((core/"test-summary.json").read_text())
 observer=json.loads((core/"shortcut-observer/observer.json").read_text())
 own=[]
 for item in h["ownMedia"]:
  p=Path(item["retainedPath"]);d=desc(p);assert d["sha256"]==item["sha256"]
  assert item["ownCase"]["testIdentifier"]==h["testIdentifier"] and item["ownCase"]["deviceId"]==h["device"]["deviceId"]
  own.append({**d,"ownCase":item["ownCase"]})
 media+=own
 rows[case]={"runID":h["runID"],"sourceSHA":OLD,"test":h["testIdentifier"],"device":h["device"],"summary":summary,"summaryAuthority":desc(core/"test-summary.json"),"startLines":starts,"allowanceLines":allowance,"rawLog":h["rawLog"],"selectedNativeEvents":events,"observer":observer,"identityAuthority":desc(ip),"identityStatus":identity["status"],"attemptID":identity["attemptID"],"requestID":identity["runID"],"nativeIdentity":identity["native"]["identity"],"nativeInstanceDisplayName":identity["native"]["instance"]["displayName"],"expectedPickerName":expectedName,"exactNameTap":tap,"inputAuthority":desc(inputPaths[0]),"sourceFileRow":inputs["sourceFiles"][UI],"preparedOverlay":{"authority":desc(overlay),"changedPaths":overlayPaths,"uiChanged":False},"sourceLimit":"Reported Git plus explicit source-file input row and observed tracked overlay; no separately retained compiled whole-UI source-file hash or whole artifact digest."}
 if case=="components":
  axp=next(Path(m["path"]) for m in own if Path(m["path"]).name=="07714075-54BF-4837-B414-E9E105E4C77C.txt")
  ax=axp.read_text().splitlines()
  matches=[{"line":i+1,"text":v} for i,v in enumerate(ax) if "Button," in v and "label: '"+expectedName+"'" in v]
  assert len(matches)==1
  rows[case]["exactOwnConfigurationAXName"]=matches
  rows[case]["configurationAXOwnerHeader"]=ax[0]
  write(D/"diagnosis-r1/components-configuration-ax-excerpt.txt",("\n".join(ax[32:53])+"\n").encode())
  rows[case]["configurationAXExcerpt"]={"originalLines":[33,53],"authority":desc(axp)}
  sp=next(Path(m["path"]) for m in own if Path(m["path"]).name=="94EA9FA1-6B0B-4AF3-8B19-0705962DB7A2.txt")
  stack=sp.read_text().splitlines()
  assert any(re.fullmatch(r"PID:\s+33977",v) for v in stack)
  assert any(h["device"]["deviceId"] in v for v in stack[:30])
  hits=[i for i,v in enumerate(stack) if "HanlinEntrypointSystemSurfaceUITests." in v]
  spans=[(0,35)]+[(max(0,i-2),min(len(stack),i+12)) for i in hits]
  spans.sort();merged=[]
  for a,b in spans:
   if merged and a<=merged[-1][1]:merged[-1]=(merged[-1][0],max(merged[-1][1],b))
   else:merged.append((a,b))
  excerptRows=[]
  for a,b in merged:
   data=("\n".join(stack[a:b])+"\n").encode()
   out=D/"diagnosis-r1/stack-excerpts"/f"L{a+1:05d}-L{b:05d}.txt";write(out,data)
   excerptRows.append({"path":str(out.relative_to(D)),"originalLines":[a+1,b],"bytes":len(data),"sha256":sha(data)})
  rows[case]["ownStack"]={"authority":desc(sp),"header":stack[:30],"sourceFrames":[{"line":i+1,"text":stack[i]} for i in hits],"excerpts":excerptRows,"interpretation":"Post-allowance diagnostic samples the still-running observation0 placement filter; not a pre-deadline profiler or cleanup stack."}
report("case-timelines-and-identities.json",rows)
report("own-media-qualification.json",{"members":media,"visuallyInspected":[{"path":next(x["path"] for x in media if x["path"].endswith("E90DED8E-2A3C-4A7B-AAE6-6251FBA8928B.png")),"sha256":"6731bbbe2101253890e237fb75a9ab14abe171007f234174f3ec8b24bad4d48a","observed":"Actual Hanlin Script configuration panel, Widget instance row and a visually truncated Widget Components title. Full name independently appears in the paired AX Button and original exact-name tap; not inferred from pixels."},{"path":next(x["path"] for x in media if x["path"].endswith("6F2C7CCF-3B7D-49BE-AE89-A2611B47CED2.png")),"sha256":"4366b3adec8262dd9538c221fb0bfd2cce4acdc9690a4dc4bbad88c95e97398d","observed":"Actual unconfigured Hanlin Widget / Choose a widget instance before configuration; not evidence of a configured component render."}],"imagesAltered":False,"newImageFetch":False,"limit":"No claim that all seven component AX elements, real Add/count transition, layout/rotation or successful completion were observed."})
sdkp=H/"sdk13-3e987a59-pass-r1/actual-miniapp-sdk.json.gz";sdkraw=gzip.decompress(sdkp.read_bytes());sdk=json.loads(sdkraw)
sdkpaths=[x["path"] for x in sdk["sourceInputs"]];assert len(sdkpaths)==396 and UI not in sdkpaths
hostp=H/"post-icu-bundle-closure-main04e33c45-readonly-r1/git-input-and-tree-qualification.json";host=json.loads(hostp.read_text())
hostrows=host["heads"]["d4d1b5e14e9f418e33878539b4e64642896dd3b2"]["hostRows"];assert len(hostrows)==99 and UI not in [x["path"] for x in hostrows]
report("source-and-impact.json",{"nativeSource":OLD,"base":BASE,"candidateChangedPaths":[UI],"nativeUI":{"bytes":len(old),"sha256":sha(old),"gitBlob":git("rev-parse",OLD+":"+UI).decode().strip()},"baseUI":{"bytes":len(base),"sha256":sha(base)},"candidateUI":{"bytes":len(candidate),"sha256":sha(candidate)},"functions":functions,"all52CurrentTestBodiesExact":True,"memberCounts":{"total":219,"testMethods":52,"nonTestMethods":167,"changedNonTestMethods":1,"unchangedNonTestMethods":166},"impact":{"sdkAuthority":desc(sdkp),"sdkRawSHA256":sha(sdkraw),"sdkInputCount":396,"changedPathIntersection":[],"hostAuthority":desc(hostp),"hostInputCount":99,"hostChangedPathIntersection":[],"qualification":"Path-impact check for this sole UI test helper delta, not a requalification or rerun of historical SDK/Host acceptance."},"runtimeFixturesObserversWorkflowsChanged":False,"compilerTestsNativeRuns":0})
report("qualification.json",{"status":"SOURCE_ONLY_CANDIDATE_NATIVE_PENDING","recordedAt":datetime.datetime.now(datetime.timezone.utc).isoformat(),"owner":"/root/w2_source_resume","rootRequestedBase":BASE,"originalNativeSource":OLD,"originalResults":{"layout":"1 FAIL /0 PASS, original420 s","components":"1 FAIL /0 PASS, original420 s"},"findings":{"layout":"Exact original call graph uses widgetStateControls; current base already contains the separately reviewed8d correction. The later stale-Matrix error follows the original allowance failure and does not independently establish duplicate state. No additional Layout edit.","components":"Own full AX label, original name-selection tap and READY installed-instance identity agree. Original configuration0 was captured before420 s. The own runner stack remains in the original widgetComponentPlacement filter; repeated remote CGRect access is a concrete redundant-query behavior. The source amendment caches CGRect values per helper call while preserving all original candidates, order, eligibility, cardinality, containment, ambiguity and window/host predicates."},"sourceSemantics":{"candidateHelperSHA256":"3a25eb635e14d8d93551f839d2ce7e120191354dc76210c23c127cd12244d04a","allCandidatesEvaluated":True,"earlyBreakAdded":False,"returnLiveElements":True,"atomicAXSnapshotClaim":False,"cacheAcrossCallsActionsRotation":False,"limitsUnchanged":["32 candidates","25 s marker wait","420 s case","all52 case bodies","all original caller/assertion/identifier/fixture semantics"]},"remaining":["Whole final UI Apple compilation is root/Mac owned and not run here.","Actual original Layout/Components native acceptance remains failed/missing; source does not establish timing success.","No independent duplicate/stale instance or product-renderer cause inferred from late errors."],"counts":{"peerPayloadsRehashed":72,"rawMembersSHAAndCRCRechecked":63,"ownMediaBound":9,"newArtifactAcquisitions":0,"newNativeRuns":0,"compilerRuns":0,"testRuns":0},"priorAccessInterruption":{"kind":"Read-only Sentinel disconnect before implementation","request":"hreq_1ffd41639107490a","ping":"hreq_03c59f9ec1c8440b","sourceMutationBeforeInterruption":False},"review":"Root review pending exact full candidate; scratch helper direction previously reviewed. No independent approval fabricated."})
readme="""# Components placement query: source-only candidate

The original cb31 Layout and Components cases each failed their original 420-second allowance. Their raw logs, own media, exact instance names and source boundaries remain retained. This packet rehashes all72 W1 payloads and all63 raw member SHA/CRC bindings without another artifact acquisition.

The sole source change is widgetComponentPlacement(count:) in the UI test file on exact c6d. It evaluates every original <=32 candidate in the same order, retains every eligibility/cardinality/containment/ambiguity/window/host condition, and returns the same live elements. Only CGRect values are read once per helper call and reused for local comparisons. There is no early success, wait increase or cross-action cache.

All52 test bodies and166 other non-test member functions remain exact. The whole-file inverse recovers the original365253-byte56249308 source. No fixtures, observers, workflows, production code or SDK/Host inputs change.

Components' own configuration AX exposes the exact fresh name; the PNG alone is visibly truncated. Its diagnostic stack is post-allowance and remains in observation0, not cleanup. Layout uses the separately reviewed widgetStateControls correction already in the base. Its late stale-Matrix message is not treated as proof of duplicate state.

No compiler, portable test, native test, watcher or dispatch ran in this lane. Native fitness remains unproved. The final Apple/source and actual UI gates remain root/Mac/W1-owned.
"""
write(D/"README.md",readme.encode())
# All packet files are owner-written; the immutable manifest binds current source/evidence.
for p in D.rglob("*"):assert p.stat().st_uid==1002 and p.stat().st_gid==1002,str(p)
members=[{"path":str(p.relative_to(D)),"bytes":p.stat().st_size,"sha256":sha(p.read_bytes())} for p in sorted(D.rglob("*")) if p.is_file() and p.name!="MANIFEST.json"]
mp=D/"MANIFEST.json";write(mp,(json.dumps({"schemaVersion":1,"status":"FROZEN_SOURCE_CANDIDATE_REVIEW_PACKET","root":str(D),"members":members,"count":len(members),"bytes":sum(r["bytes"] for r in members)},indent=2)+"\n").encode())
print(json.dumps({"manifest":desc(mp),"payloadCount":len(members),"payloadBytes":sum(r["bytes"] for r in members),"qualification":desc(D/"diagnosis-r1/qualification.json"),"caseBindings":desc(D/"diagnosis-r1/case-timelines-and-identities.json"),"candidate":desc(D/"candidate-r1/candidate.swift"),"sourcePatch":desc(D/"candidate-r1/source.patch"),"nativeNew":0}))
