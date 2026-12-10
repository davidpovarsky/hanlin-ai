import pathlib,json,hashlib,subprocess,stat,datetime,resource,sys
H=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3")
D=H/"openui-expo-root-integration02/publication01"
E=H/"peer-root-docs-wait-reach-integration01"
E.mkdir(exist_ok=True)
assert not (E/"DOCS-COMMIT-CHECKS.json").exists()
G=pathlib.Path("/mnt/development/projects/git-mirrors/hanlin-ai.git")
C="1d2b5a48faa0d927bf5484e6e2ae539fe5883e40";P="be486ad2968add681ac046271069589c5d3cc447"
prefix="docs/miniapp-sdk/evidence/openui-expo-presentation-integration-20261209-3be487f3/"
sha=lambda b:hashlib.sha256(b).hexdigest()
def git(*args,input=None):
 r=subprocess.run(["git","--no-optional-locks","--git-dir",str(G),*args],input=input,capture_output=True,timeout=20)
 assert r.returncode==0,(args,r.returncode,r.stderr.decode())
 return r.stdout
def save(name,value):
 b=(json.dumps(value,ensure_ascii=False,indent=2)+"\n").encode()
 with (E/name).open("xb") as f:f.write(b)
 return {"path":str(E/name),"bytes":len(b),"sha256":sha(b)}
raw=(D/"LOCAL-COMMIT.json").read_bytes();assert sha(raw)=="7b64bbb58074da09281c427fac64bb3bae3701982b1dad87eea10883109c325c";receipt=json.loads(raw)
parents=git("show","-s","--format=%P",C).decode().split();assert parents==[P]
tree=git("rev-parse",C+"^{tree}").decode().strip();assert tree==receipt["tree"]=="9b8ead8bab6285b8e5f5b4f2a5d47b76c58148ab"
paths=git("diff-tree","--no-commit-id","--name-only","-r","-z",C).decode().split("\0");paths=[x for x in paths if x]
assert paths==[r["path"] for r in receipt["rows"]] and len(paths)==98
assert all("\n" not in p and "\r" not in p for p in paths)
specs=[C+":"+p for p in paths]
batch=git("cat-file","--batch",input=("\n".join(specs)+"\n").encode())
bodies={};gitrows=[];at=0
for p,r in zip(paths,receipt["rows"]):
 end=batch.index(b"\n",at);header=batch[at:end].decode().split();at=end+1
 assert len(header)==3 and header[1]=="blob"
 size=int(header[2]);body=batch[at:at+size];at+=size
 assert batch[at:at+1]==b"\n";at+=1
 assert header[0]==r["blob"] and size==r["bytes"] and sha(body)==r["sha256"],p
 assert hashlib.sha1(b"blob "+str(size).encode()+b"\0"+body).hexdigest()==header[0]
 bodies[p]=body;gitrows.append(r|{"gitBlobExact":True})
assert at==len(batch)
entries={}
for rawrow in git("ls-tree","-r","-z",C,"--",*paths).split(b"\0"):
 if not rawrow:continue
 meta,p=rawrow.split(b"\t",1);mode,kind,oid=meta.decode().split();entries[p.decode()]={"mode":mode,"kind":kind,"blob":oid}
assert set(entries)==set(paths)
assert all(entries[p]["kind"]=="blob" and entries[p]["mode"]=="100644" for p in paths)
mfpath=prefix+"MANIFEST.json";mfb=bodies[mfpath];assert sha(mfb)==receipt["proofManifestSHA256"]=="45febe945fb5482ba3df5998ea999567ecaf8e04f15179abd5c68f4dbc0422d3"
mf=json.loads(mfb);assert mf["sourceCommit"]==P and len(mf["files"])==mf["payloadCount"]==93
assert set(paths)==set(receipt["productDocumentPaths"])|{prefix+r["path"] for r in mf["files"]}|{mfpath}
origins=[];authored=[]
for r in mf["files"]:
 p=prefix+r["path"];body=bodies[p]
 assert len(body)==r["bytes"] and sha(body)==r["sha256"]
 assert entries[p]["mode"]==("100755" if r["mode"]&0o111 else "100644")
 if r.get("origin"):
  origin=pathlib.Path(r["origin"]);raw=origin.read_bytes();s=origin.lstat()
  assert stat.S_ISREG(s.st_mode) and not stat.S_ISLNK(s.st_mode)
  assert raw==body and stat.S_IMODE(s.st_mode)==r["originMode"],r["path"]
  origins.append({"path":p,"origin":str(origin),"bytes":len(body),"sha256":sha(body),"mode":r["mode"],"originMode":r["originMode"],"byteExact":True})
 else: authored.append({"path":p,"bytes":len(body),"sha256":sha(body)})
assert len(origins)==92 and len(authored)==1 and authored[0]["path"]==prefix+"README.md"
summary=json.loads((H/"openui-expo-root-integration02/audits02/SUMMARY.json").read_bytes())
assert set(receipt["productDocumentPaths"])==set(summary["changedOutputs"])
docs=[]
for p in receipt["productDocumentPaths"]:
 assert sha(bodies[p])==summary["afterOutputs"][p]
 docs.append({"path":p,"bytes":len(bodies[p]),"sha256":sha(bodies[p]),"matchesAcceptedAudit":True})
before=json.loads((D/"PROOF-COPY-JOIN.json").read_bytes())["wciBefore"]
assert before["head"]=="c45647429f16ad77da8a307c3bd3cd4af4678040" and before["statusZSHA256"]=="7744aa2598a1cbe6294c85a22041d4b6ec4ca1f05ddbc312915bf54d4e98aee4" and before["identities"][0]["sha256"]=="166a46e3c70c8e8b67e43090c3a5a31d7b043e9dc84d1e4c794ffdd7ad6206b0"
provider=json.loads((D/"PROVIDER-COMMIT.json").read_bytes())["structuredContent"]["job"]
assert provider["id"]=="job_c07ca75fe307" and provider["status"]=="succeeded" and provider["exit_code"]==0 and not provider["output_truncated"]
out=json.loads(provider["output"]);assert out["commit"]==C and out["receipt"]["sha256"]==sha((D/"LOCAL-COMMIT.json").read_bytes())
assert receipt["diffChecks"]["PRODUCT"]["returncode"]==0 and receipt["diffChecks"]["FULL"]["returncode"]==2
for label in ["PRODUCT","FULL"]:
 for stream in ["stdout","stderr"]:
  b=(D/(label+"-DIFF-CHECK."+stream)).read_bytes()
  assert sha(b)==receipt["diffChecks"][label][stream+"SHA256"]
full=(D/"FULL-DIFF-CHECK.stdout").read_text();warnings=[x for x in full.splitlines() if ": trailing whitespace." in x]
assert len(warnings)==12 and all(x.startswith(prefix+"Root/GENERATED-DOCUMENTS.patch:") for x in warnings)
copied=[]
for name in ["LOCAL-COMMIT.json","PREPARE-AND-COMMIT.py","PREPARE-AND-COMMIT02.py","WCI-ISOLATION-DECISION.json","PROVIDER-COMMIT.json","PROOF-COPY-JOIN.json","STAGING.json","PRODUCT-DIFF-CHECK.stdout","PRODUCT-DIFF-CHECK.stderr","FULL-DIFF-CHECK.stdout","FULL-DIFF-CHECK.stderr"]:
 b=(D/name).read_bytes();target=E/("RootDocs-"+name)
 with target.open("xb") as f:f.write(b)
 copied.append({"path":target.name,"origin":str(D/name),"bytes":len(b),"sha256":sha(b)})
result={"atUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"commit":C,"parents":parents,"tree":tree,"all98FixedGitBlobsExact":True,"gitModeAll100644":True,"documents":docs,"proofManifestSHA256":sha(mfb),"proofPayloadRows":93,"proofPathsIncludingManifest":94,"all92OriginsByteAndDeclaredModeExact":True,"manifestPhysicalPayloadModesDecimal":sorted({r["mode"] for r in mf["files"]}),"physicalModeBoundary":"All93 recorded copied payload modes are0664 and Git100644. Origin physical modes are checked against their separately recorded originMode; no chmod or physical-mode normalization, and no current ROOTW physical snapshot is inferred while Root performs a later merge.","origins":origins,"authoredEvidence":authored,"rows":gitrows,"wciBeforeAuthenticatesCurrent44Snapshot":True,"postWCIPreservationEvidence":"Natural successful original transaction reached its exact wci()==beforeWCI assertion before receipt. Full original before identity rows and actual provider/receipt retained; no separate after vector is invented.","worktreeStateBoundary":"Fixed Git objects were checked. No current ROOTW status or HEAD was assumed while Root's later Wait merge may run.","diffChecks":{"product":0,"full":2,"retainedPatchContextWarnings":12,"warningScopeOnlyRetainedGeneratedDocumentsPatch":True},"copiedPrimaryEvidence":copied,"resources":{"selfMaxRSSBytes":resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024,"childMaxRSSBytes":resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss*1024}}
info=save("DOCS-COMMIT-CHECKS.json",result)
with (E/"DOCS-COMMIT-READ.py").open("xb") as f:f.write(pathlib.Path(__file__).read_bytes())
print(json.dumps({"receipt":info,"commit":C,"parents":parents,"tree":tree,"paths":98,"docs":4,"proofPaths":94,"origins":92,"allExact":True,"diffChecks":result["diffChecks"],"resources":result["resources"]}))
