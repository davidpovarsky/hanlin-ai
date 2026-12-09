import pathlib,subprocess,json,hashlib,re,resource
W=pathlib.Path("/mnt/development/projects/worktrees/hanlin-finite-openui-integration-3be487f3")
H=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3");A=H/"openui-expo-root-integration02/audits02"
C="be486ad2968add681ac046271069589c5d3cc447"
sha=lambda b:hashlib.sha256(b).hexdigest()
def original(p):
 r=subprocess.run(["git","--no-optional-locks","-C",str(W),"show",C+":"+p],capture_output=True,timeout=10);assert r.returncode==0;r.stderr.decode();return r.stdout
pre=json.loads((A/"PRE.json").read_bytes());summary=json.loads((A/"SUMMARY.json").read_bytes())
out={}
compiler=[]
for k in ["compilerAlias","reportedCompiler"]:
 item=pre[k];p=pathlib.Path(item["path"]);h=hashlib.sha256()
 with p.open("rb") as f:
  for part in iter(lambda:f.read(131072),b""):h.update(part)
 assert h.hexdigest()==item["sha256"];compiler.append({"role":k,"path":str(p),"bytes":p.stat().st_size,"sha256":h.hexdigest(),"declaredOrReportedVersion":item.get("declaredVersion",item.get("version"))})
out["compiler"]=compiler
p="docs/miniapp-sdk/MANIFEST_REFERENCE.md";a=original(p).decode();b=(W/p).read_text()
normalize=lambda t:re.sub(r"((?:miniapp-authoring\.mjs|host-services\.ts):)\d+",r"\1LINE",t)
assert normalize(a)==normalize(b)
out["manifestMarkdown"]={"onlyLineAnchorsForTwoReviewedFiles":True,"baseSHA256":sha(a.encode()),"currentSHA256":sha(b.encode())}
p="docs/miniapp-sdk/extension-reachability.md";a=original(p).decode();b=(W/p).read_text()
oldCommit="57d53ea69dc5ba43ea943c6e9b7006c504e76dbe"
assert a.count(oldCommit)==1
a=a.replace(oldCommit,C)
oldAnchor="Packages/HanlinExpoUI/src/host-services.ts#L195";newAnchor="Packages/HanlinExpoUI/src/host-services.ts#L201"
count=a.count(oldAnchor);assert count>0
assert a.replace(oldAnchor,newAnchor)==b
out["reachabilityMarkdown"]={"onlyCommitAndExpoAnchor":True,"commitCount":1,"expoAnchorCount":count,"currentSHA256":sha(b.encode())}
closureRaw=(A/"ROOT-PHYSICAL-CLOSURE.json").read_bytes();closure=json.loads(closureRaw)
assert sha(closureRaw)=="396811625c4ae808810cede3f81b1fda7beddf92607fa6c105b5999895d4a3ef"
assert closure["summarySHA256"]==sha((A/"SUMMARY.json").read_bytes()) and closure["naturalExit"]==0 and closure["signalsSent"]==[]
expected=[]
for n,_ in pre["commands"]:
 r=json.loads((A/(n+".json")).read_bytes())
 for k in ["pid","pgid"]:expected.append((n,k,r[k],"ESRCH"))
assert len(closure["observations"])==2
for s in closure["observations"]:assert sorted((r["name"],r["kind"],r["id"],r["state"]) for r in s["rows"])==sorted(expected)
providerRaw=(A/"PROVIDER-JOB.json").read_bytes();provider=json.loads(providerRaw);output=[json.loads(x) for x in provider["output"].splitlines()]
assert provider["id"]==closure["providerJob"]=="job_91ad5ad75b3b"
assert provider["status"]=="succeeded" and provider["exit_code"]==0 and provider["error"] is None and not provider["output_truncated"]
assert len(output)==5 and output[-1]["summarySHA256"]==sha((A/"SUMMARY.json").read_bytes())
for r in output[:4]:
 record=next(x for x in summary["records"] if x["name"]==r["name"]);assert r["resultSHA256"]==record["resultSHA256"] and r["returncode"]==0
out["rootClosureJoin"]={"sha256":sha(closureRaw),"observations":[x["utc"] for x in closure["observations"]],"knownPIDPGIDRowsPerObservation":len(expected),"allExactRecordsAbsentTwice":True,"signalsSent":[],"scope":"Only four recorded child leaders and their groups; no arbitrary descendants/global-idle claim","providerSHA256":sha(providerRaw),"providerId":provider["id"],"providerTimeoutSeconds":provider["timeout_s"],"providerNatural0":True}
B=pathlib.Path("/mnt/development/projects/evidence/hanlin-shortcuts-request-file-3be487f3/legacy-wait-cancellation-source01/immutable01")
inv=json.loads((W/"docs/miniapp-sdk/source-inventory.json").read_bytes());reach=json.loads((W/"docs/miniapp-sdk/extension-reachability.json").read_bytes())
symbols=["ControlWidget","CSSearchableIndex","CoreSpotlight","IndexedEntity","UIInputViewController","UNNotificationContentExtension","CameraCaptureIntent","LockedCameraCaptureExtension","LockedCameraCaptureUIScene"]
wait=[]
for p in ["Packages/HanlinPlatform/Sources/HanlinScriptExtensions/HanlinInvocationSnippet.swift","Packages/HanlinPlatform/Tests/HanlinScriptExtensionsTests/HanlinGetInvocationResultTests.swift"]:
 old=original(p);new=(B/"Source"/p).read_bytes()
 matches={label:[s for s in symbols if re.search(r"\b"+s+r"\b",data.decode())] for label,data in [("before",old),("candidate",new)]}
 assert matches=={"before":[],"candidate":[]} and not p.startswith("AI_HLY/")
 assert p not in {r["path"] for r in inv["sources"]}
 assert p not in {r["file"] for r in reach["sourceRefs"].values()}
 wait.append({"path":p,"fixedBe486SHA256":sha(old),"candidateSHA256":sha(new),"direct104Member":False,"directSourceRefMember":False,"AIHLYShareCallerCandidate":False,"optionalSurfaceMatches":matches,"allSwiftScanInput":True})
out["waitDependency"]=wait
out["resources"]={"selfMaxRSSBytes":resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024,"childMaxRSSBytes":resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss*1024}
print(json.dumps(out,ensure_ascii=False))
