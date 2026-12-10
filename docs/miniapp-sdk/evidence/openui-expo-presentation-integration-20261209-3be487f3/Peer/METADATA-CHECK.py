import pathlib,json,hashlib,subprocess,resource,ast,re,collections,difflib
H=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3")
E=H/"openui-expo-root-integration02";A=E/"audits02"
W=pathlib.Path("/mnt/development/projects/worktrees/hanlin-finite-openui-integration-3be487f3")
C="be486ad2968add681ac046271069589c5d3cc447"
sha=lambda b:hashlib.sha256(b).hexdigest()
def git(*args,data=None):
 r=subprocess.run(["git","--no-optional-locks","-C",str(W),*args],input=data,capture_output=True,timeout=15)
 assert r.returncode==0,(args,r.stderr.decode())
 return r.stdout
def fixed(paths):
 r=git("cat-file","--batch",data="".join(C+":"+p+"\n" for p in paths).encode());i=0;ans={}
 for p in paths:
  j=r.index(b"\n",i);head=r[i:j].split();assert head[1]==b"blob",head
  n=int(head[2]);i=j+1;b=r[i:i+n];assert r[i+n:i+n+1]==b"\n";i+=n+1;ans[p]=b
 assert i==len(r);return ans
pre=json.loads((A/"PRE.json").read_bytes());summary=json.loads((A/"SUMMARY.json").read_bytes())
paths=list(pre["inputHashes"]);bs=fixed(paths);inputrows=[]
for p in paths:
 actual=sha((W/p).read_bytes());expected=pre["inputHashes"][p];g=sha(bs[p]);assert actual==expected==g,(p,actual,expected,g)
 inputrows.append({"path":p,"sha256":g,"bytes":len(bs[p]),"preRecorded":True,"fixedGitEqual":True,"currentPhysicalEqual":True})
assert len(inputrows)==104
binding=json.loads((E/"AUDIT-CONTROLLER-BINDING.json").read_bytes())
donor=(H/"finite-openui-root-integration01/audits01/RUN.py").read_bytes()
b1=(E/"ORIGINAL-AUDIT-BOUND.py").read_bytes();b2=(E/"ORIGINAL-AUDIT-BOUND02.py").read_bytes()
v=b1.decode()
for x in reversed(binding["replacements"]):
 assert v.count(x["new"])==x["count"],x
 v=v.replace(x["new"],x["old"])
assert v.encode()==donor
ops=[{"before":"openui-expo-root-integration02/audits01","after":"openui-expo-root-integration02/audits02","count":1},{"before":"9d0a2ba436fbe0bc39bb95ffee00b9746e70bef5","after":C,"count":1},{"before":"msg-e4c3fdca1f854f5a8f027ad68735a0f1","after":"msg-8c522e26690e4336ad062c6e6181375c","count":1}]
v=b2.decode()
for x in reversed(ops):
 assert v.count(x["after"])==x["count"];v=v.replace(x["after"],x["before"])
assert v.encode()==b1
assert (A/"RUN.py").read_bytes()==b2
funcs=lambda b:{n.name:ast.dump(n,include_attributes=False) for n in ast.parse(b).body if isinstance(n,(ast.FunctionDef,ast.AsyncFunctionDef))}
assert funcs(donor)==funcs(b1)==funcs(b2)
records=[]
for name,argv in pre["commands"]:
 rp=A/(name+".json");raw=rp.read_bytes();rec=json.loads(raw);so=(A/(name+".stdout")).read_bytes();se=(A/(name+".stderr")).read_bytes()
 sr=next(r for r in summary["records"] if r["name"]==name)
 assert sha(raw)==sr["resultSHA256"]
 assert rec["stdout"].encode()==so and rec["stderr"].encode()==se
 assert sha(so)==rec["stdoutSHA256"] and sha(se)==rec["stderrSHA256"]
 assert rec["argv"]==argv and rec["cwd"]==str(W)
 assert rec["returncode"]==0 and rec["timedOut"] is False and rec["signals"]==[] and se==b""
 assert rec["knownClosure"]=={"pid":"ESRCH","pgid":"ESRCH"}
 records.append({"path":str(rp),"bytes":len(raw),"sha256":sha(raw),"pid":rec["pid"],"pgid":rec["pgid"],"seconds":rec["elapsedSeconds"],"argvExact":True,"rawStdoutAndStderrExact":True,"natural0":True,"knownClosure":rec["knownClosure"]})
docs=list(summary["afterOutputs"]);db=fixed(docs);current={p:(W/p).read_bytes() for p in docs}
for p in docs:assert sha(db[p])==summary["beforeOutputs"][p] and sha(current[p])==summary["afterOutputs"][p]
oldInv=json.loads(db[docs[0]]);newInv=json.loads(current[docs[0]])
assert {r["path"]:r["sha256"] for r in newInv["sources"]}==pre["inputHashes"]
oldReach=json.loads(db["docs/miniapp-sdk/extension-reachability.json"]);newReach=json.loads(current["docs/miniapp-sdk/extension-reachability.json"])
assert {r["path"]:r["sha256"] for r in newReach["sdkSources"]}==pre["inputHashes"]
clean=lambda o:{k:v for k,v in o.items() if k!="line"}
ex=[]
for family in ["nativeScript","expo"]:
 if family not in oldInv:continue
 a=oldInv[family].get("publicExports",[]);b=newInv[family].get("publicExports",[])
 assert [clean(x) for x in a]==[clean(x) for x in b]
 ex.append({"family":family,"count":len(b),"allOtherExportFieldsExact":True})
refchecks=[]
for k,r in newReach["sourceRefs"].items():
 if isinstance(r,dict) and "file" in r:
  physical=(W/r["file"]).is_file();b=(W/r["file"]).read_bytes() if physical else fixed([r["file"]])[r["file"]];assert sha(b)==r["sha256"];refchecks.append({"key":k,"file":r["file"],"line":r.get("line"),"sha256":r["sha256"],"reviewReadSource":"physical" if physical else "fixed-be486-Git-fallback"})
extra=[]
for name in ["ROOT-PHYSICAL-CLOSURE.json","PROVIDER-JOB.json"]:
 p=A/name;b=p.read_bytes();extra.append({"path":str(p),"bytes":len(b),"sha256":sha(b),"text":b.decode()})
out={"inputRows":inputrows,"controller":{"originalSHA256":sha(donor),"bound01SHA256":sha(b1),"bound02ActualSHA256":sha(b2),"firstFourReverseGroupsExact":True,"secondThreeReverseGroups":ops,"allFunctionsExact":list(funcs(b2)),"actualRunExact":True},"records":records,"exports":ex,"sourceRefsVerified":len(refchecks),"sourceRefReads":refchecks,"expoFacade":newReach["sourceRefs"]["expoFacade"],"reachabilityUnchanged":{"matrix":oldReach["matrix"]==newReach["matrix"],"originalLibrarySurfaces":oldReach["originalLibrarySurfaces"]==newReach["originalLibrarySurfaces"],"localPresentationSurfaces":oldReach["localPresentationSurfaces"]==newReach["localPresentationSurfaces"],"acceptance":oldReach["acceptance"]==newReach["acceptance"],"optionalSurfaceSymbolScan":oldReach["optionalSurfaceSymbolScan"]==newReach["optionalSurfaceSymbolScan"]},"counts":{"sources":len(inputrows),"matrix":len(newReach["matrix"]),"extraRows":len(extra)},"actualRootRows":extra,"observedCurrentHead":git("rev-parse","HEAD").decode().strip(),"observedStatus":git("status","--porcelain=v1","--untracked-files=no").decode(),"selfMaxRSSBytes":resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024,"childMaxRSSBytes":resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss*1024}
print(json.dumps(out,ensure_ascii=False))
