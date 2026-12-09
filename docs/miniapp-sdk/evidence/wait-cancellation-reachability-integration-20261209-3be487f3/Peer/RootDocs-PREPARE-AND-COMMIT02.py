import pathlib,json,hashlib,subprocess,stat,datetime,os
H=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3")
W=pathlib.Path("/mnt/development/projects/worktrees/hanlin-finite-openui-integration-3be487f3")
D=H/"openui-expo-root-integration02/publication01"
P=H/"peer-openui-expo-combined-audits02"
A=H/"openui-expo-root-integration02/audits02"
B=W/"docs/miniapp-sdk/evidence/openui-expo-presentation-integration-20261209-3be487f3"
sha=lambda b:hashlib.sha256(b).hexdigest()
def save(p,v):
 b=(json.dumps(v,ensure_ascii=False,indent=2)+"\n").encode();assert not p.exists();p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes(b);return {"path":str(p),"bytes":len(b),"sha256":sha(b)}
def git(*args,timeout=30):
 r=subprocess.run(["git","-C",str(W),*args],capture_output=True,timeout=timeout);assert r.returncode==0,(args,r.returncode,r.stderr.decode());return r.stdout
expected="be486ad2968add681ac046271069589c5d3cc447"
assert git("rev-parse","HEAD").decode().strip()==expected
summary=json.loads((A/"SUMMARY.json").read_bytes());docs=list(summary["changedOutputs"])
assert set(git("diff","--name-only").decode().splitlines())==set(docs) and git("diff","--cached")==b""
for f,h in summary["afterOutputs"].items():assert sha((W/f).read_bytes())==h
m=json.loads((P/"MANIFEST.json").read_bytes());assert sha((P/"MANIFEST.json").read_bytes())=="23548a867272fc79a5d28264220575b0355f927771f7524ffc4a523c533341f5"
assert sha((P/"REVIEW.json").read_bytes())=="1255d96e3043a6f707c586c1a3621f928b5ed3ed2634abeb4f241a0539613d19"
assert sha((P/"READBACK.json").read_bytes())=="18f6fae8600f7208fe608dc9502c33d71916548a6d636082d5e1f702685bae56"
for x in m["files"]:
 p=P/x["path"];b=p.read_bytes();assert sha(b)==x["sha256"] and len(b)==x["bytes"] and stat.S_IMODE(p.stat().st_mode)==x["mode"]
assert {str(p.relative_to(P)) for p in P.rglob("*") if p.is_file()}=={x["path"] for x in m["files"]}|{"MANIFEST.json","READBACK.json"}
WCI=pathlib.Path("/mnt/development/projects/worktrees/hanlin-shortcuts-sdk-ingress-3be487f3")
def wci():
 def query(*args):return subprocess.check_output(["git","--no-optional-locks","-C",str(WCI),*args])
 h=query("rev-parse","HEAD").decode().strip()
 s=query("status","--porcelain=v1","-z")
 assert h=="c45647429f16ad77da8a307c3bd3cd4af4678040" and sha(s)=="7744aa2598a1cbe6294c85a22041d4b6ec4ca1f05ddbc312915bf54d4e98aee4"
 assert query("diff","--cached","--name-only")==b""
 assert query("symbolic-ref","HEAD").decode().strip()=="refs/heads/hanlin/shortcuts-sdk-ingress-20261209-3be487f3"
 gd=pathlib.Path(query("rev-parse","--absolute-git-dir").decode().strip())
 assert gd==pathlib.Path("/mnt/development/projects/git-mirrors/hanlin-ai.git/worktrees/hanlin-shortcuts-sdk-ingress-3be487f3")
 assert not (gd/"index.lock").exists()
 paths=[gd/"index",gd/"HEAD",WCI/".git",pathlib.Path("/mnt/development/projects/git-mirrors/hanlin-ai.git/refs/heads/hanlin/shortcuts-sdk-ingress-20261209-3be487f3")]
 identities=[]
 for p in paths:
  st=p.lstat();assert stat.S_ISREG(st.st_mode) and not p.is_symlink()
  identities.append({"path":str(p),"bytes":st.st_size,"sha256":sha(p.read_bytes()),"mode":stat.S_IMODE(st.st_mode),"uid":st.st_uid,"nlink":st.st_nlink,"dev":st.st_dev,"inode":st.st_ino,"mtimeNS":st.st_mtime_ns,"ctimeNS":st.st_ctime_ns})
 assert identities[0]["sha256"]=="166a46e3c70c8e8b67e43090c3a5a31d7b043e9dc84d1e4c794ffdd7ad6206b0"
 return {"head":h,"statusZSHA256":sha(s),"historicalStatusZSHA256":"52829d46a323ea33e736d5039c115cbedae0dd359a5b400710e27d3062aabf94","historicalDriftStillOpen":True,"identities":identities}
beforeWCI=wci()
for path,expectedHash in json.loads((H/"media-taskworkspace-root-integration01/PREMERGE.json").read_bytes())["all104AuditSourceHashes"].items():
 assert sha((W/path).read_bytes())==expectedHash
B.mkdir(parents=True,exist_ok=False);rows=[]
def copy(src,dest):
 src=pathlib.Path(src);b=src.read_bytes();target=B/dest;target.parent.mkdir(parents=True,exist_ok=True);assert not target.exists();target.write_bytes(b)
 assert target.read_bytes()==b
 rows.append({"path":dest,"bytes":len(b),"sha256":sha(b),"mode":stat.S_IMODE(target.stat().st_mode),"origin":str(src),"originMode":stat.S_IMODE(src.stat().st_mode)})
for p in sorted(A.iterdir()):
 assert p.is_file() and not p.is_symlink()
 copy(p,"Audits/"+p.name)
for x in m["files"]:copy(P/x["path"],"Peer/"+x["path"])
for n in ["MANIFEST.json","READBACK.json"]:copy(P/n,"Peer/"+n)
for n in ["ROOT-SEMANTIC-REVIEW.json","GITHUB-BEFORE.json","GENERATED-DOCUMENTS.patch"]:copy(D/n,"Root/"+n)
for src,dst in [
 ("openui-expo-root-integration02/audits01/RUN.py","PriorFailure/RUN.py"),
 ("openui-expo-root-integration02/AUDIT-PREFLIGHT-FAILED.json","PriorFailure/PROVIDER-JOB.json"),
 ("openui-expo-root-integration02/AUDIT-CONTROLLER-BINDING.json","PriorFailure/CONTROLLER-BINDING.json"),
 ("openui-expo-root-integration02/OPENUI-COMMIT-JOIN.json","Integration/OPENUI-COMMIT-JOIN.json"),
 ("openui-expo-root-integration02/EXPO-COMMIT-JOIN.json","Integration/EXPO-COMMIT-JOIN.json"),
 ("openui-expo-root-integration02/SOURCE-INTEGRATION.json","Integration/OPENUI-EXPO-INTEGRATION.json"),
 ("media-taskworkspace-root-integration01/COMMIT-JOIN.json","Integration/PRESENTATION-COMMIT-JOIN.json"),
 ("media-taskworkspace-root-integration01/SOURCE-INTEGRATION.json","Integration/PRESENTATION-INTEGRATION.json"),
 ("media-taskworkspace-root-integration01/AUDIT-CONTROLLER-BINDING.json","Integration/AUDIT-CONTROLLER-BINDING.json"),
 ("result-reader-cancellation-root-integration01/COMMIT-JOIN.json","Integration/READER-COMMIT-JOIN.json"),
 ("result-reader-cancellation-root-integration01/SOURCE-INTEGRATION.json","Integration/READER-INTEGRATION.json")
]:copy(H/src,dst)
for src,dst in [
 ("openui-expo-root-integration02/publication01/WCI-ISOLATION-DECISION.json","WorktreeIncident/ROOT-DECISION.json"),
 ("openui-expo-root-integration02/publication01/PREPARE-AND-COMMIT.py","WorktreeIncident/ORIGINAL-FAILED-SCRIPT.py"),
 ("openui-expo-root-integration02/publication-preflight-diagnostic01/PROVIDER-FAILED.json","WorktreeIncident/PROVIDER-FAILED.json"),
 ("openui-expo-root-integration02/publication-preflight-diagnostic01/INITIAL-DIAGNOSTIC.json","WorktreeIncident/INITIAL-DIAGNOSTIC.json"),
 ("wci-status-drift-readonly01/STATUS-DELTA.json","WorktreeIncident/STATUS-DELTA.json"),
 ("wci-status-drift-readonly01/WORKTREE-SEPARATION.json","WorktreeIncident/WORKTREE-SEPARATION.json"),
 ("wci-status-drift-readonly01/HISTORICAL-13-RECONSTRUCTED.z","WorktreeIncident/HISTORICAL-13-RECONSTRUCTED.z"),
 ("wci-status-drift-readonly01/WCI-STATUS.z","WorktreeIncident/WCI-STATUS.z")
]:copy(H/src,dst)
readme="""# OpenUI, Expo and canonical Presentation integration

Audited product commit: be486ad2968add681ac046271069589c5d3cc447.
This documentation child preserves the exact original four-command evidence and
failed earlier preflight. The original commands completed naturally on 2026-12-09
16:25:30–16:26:09 UTC. 104 source inputs, 223 local public exports and 100
canonical Host-runtime reachability cells are consistent. The TypeScript alias
declares 6.0.2 and delegates to the authenticated retained 6.0.3 entrypoint.

OpenUI authoring, Expo commit acknowledgment, the reader cancellation regression
and canonical MediaReplay/TaskWorkspace fixture are integrated through their
original owners and APIs. Four generated documents change only source identity,
reviewed OpenUI/Expo hashes and moved source locations. All API fields, manifest
semantics, 100 cell states and native acceptance qualifiers are unchanged.

The original runner records one post-wait ESRCH result per child leader/group.
Root separately observed the same four recorded PID/PGID pairs absent twice;
neither observation establishes arbitrary-descendant or global-host closure.
The initial 5 GiB preflight failure remains a failure and launched no producer.

Source and Root reviews are included. MediaReplay's 16 native UI methods and
the reader file's 8 methods / 15 authored cases remain NOT_RUN. Existing Expo
and OpenUI outcomes retain their original exact input vectors; no new native
or combined product-suite pass is inferred. Legacy Wait's subsequent source
cut is outside this commit and has separate acceptance.

TaskWorkspace uses the original HanlinPresentationSDK catalog and optional
TaskVisualizationKit adapter. This fixture does not install that optional
catalog into the production application or qualify Share/Snippet operation.

An earlier publication attempt stopped before copying or staging because an
older separate worktree had 31 newly absent tracked paths, in addition to its
13 historical changes. Their cause and authorization remain unresolved. The
original failure and exact delta are retained under WorktreeIncident. Root's
independent worktree has separate index, HEAD and branch identity; its 104
audit source hashes and four outputs remain exact. This documentation commit
preserves the older worktree's current 44-row status and index/HEAD/ref file
identities before and after the operation. It does not repair, dismiss or
relabel the historical worktree drift.

No dependency lock, main branch, release ownership, signing or distribution
changes are made by this documentation child. The complete preceding PR
description is retained byte-for-byte as a field in Root/GITHUB-BEFORE.json.
"""
rp=B/"README.md";rp.write_text(readme);rows.append({"path":"README.md","bytes":rp.stat().st_size,"sha256":sha(rp.read_bytes()),"mode":stat.S_IMODE(rp.stat().st_mode),"origin":None})
manifest={"schema":"ROOT_OPENUI_EXPO_PRESENTATION_INTEGRATION_EVIDENCE_1","sourceCommit":expected,"payloadCount":len(rows),"payloadBytes":sum(x["bytes"] for x in rows),"files":rows,"nativeAcceptance":False}
mi=save(B/"MANIFEST.json",manifest)
paths=sorted(docs+[str(p.relative_to(W)) for p in B.rglob("*") if p.is_file()])
save(D/"PROOF-COPY-JOIN.json",{"utc":datetime.datetime.now(datetime.timezone.utc).isoformat(),"manifest":mi,"copiedOrigins":sum(x["origin"] is not None for x in rows),"allRowsExact":True,"paths":paths,"wciBefore":beforeWCI})
for x in rows:assert sha((B/x["path"]).read_bytes())==x["sha256"]
assert git("diff","--cached")==b""
git("add","--sparse","--force","--",*paths)
assert git("diff","--cached","--name-only").decode().splitlines()==paths
checks={}
for label,scope in [("PRODUCT",docs),("FULL",paths)]:
 r=subprocess.run(["git","-C",str(W),"diff","--cached","--check","--",*scope],capture_output=True,timeout=30)
 (D/(label+"-DIFF-CHECK.stdout")).write_bytes(r.stdout);(D/(label+"-DIFF-CHECK.stderr")).write_bytes(r.stderr)
 checks[label]={"returncode":r.returncode,"stdoutSHA256":sha(r.stdout),"stderrSHA256":sha(r.stderr),"stdoutBytes":len(r.stdout)}
 if label=="PRODUCT":assert r.returncode==0,r.stdout.decode()
 else:assert r.returncode in [0,2]
save(D/"STAGING.json",{"base":expected,"paths":paths,"pathCount":len(paths),"checks":checks,"proofManifest":mi})
r=subprocess.run(["git","-C",str(W),"commit","-m","Refresh SDK inventory for OpenUI, Expo and canonical presentation integration"],capture_output=True,timeout=45)
(D/"COMMIT.stdout").write_bytes(r.stdout);(D/"COMMIT.stderr").write_bytes(r.stderr)
assert r.returncode==0,r.stderr.decode()
head=git("rev-parse","HEAD").decode().strip();parents=git("show","-s","--format=%P",head).decode().split();assert parents==[expected]
assert git("status","--porcelain=v1","-z")==b""
assert git("diff-tree","--no-commit-id","--name-only","-r",head).decode().splitlines()==paths
tree=git("rev-parse",head+"^{tree}").decode().strip()
assert wci()==beforeWCI
commitRows=[]
for path in paths:
 blob=git("rev-parse",head+":"+path).decode().strip();body=(W/path).read_bytes()
 assert hashlib.sha1(b"blob "+str(len(body)).encode()+b"\0"+body).hexdigest()==blob
 commitRows.append({"path":path,"blob":blob,"bytes":len(body),"sha256":sha(body)})
receipt={"utc":datetime.datetime.now(datetime.timezone.utc).isoformat(),"commit":head,"parents":parents,"tree":tree,"pathCount":len(paths),"productDocumentPaths":docs,"proofPaths":len(paths)-len(docs),"proofManifestSHA256":mi["sha256"],"rows":commitRows,"rootClean":True,"WCIUnchangedDuringThisOperation":True,"diffChecks":checks,"publicPush":False,"sourceAcceptanceOnly":True}
ri=save(D/"LOCAL-COMMIT.json",receipt)
print(json.dumps({"commit":head,"tree":tree,"parents":parents,"pathCount":len(paths),"proofManifest":mi,"receipt":ri,"diffChecks":checks,"rootClean":True,"WCIUnchangedDuringThisOperation":True}),flush=True)
