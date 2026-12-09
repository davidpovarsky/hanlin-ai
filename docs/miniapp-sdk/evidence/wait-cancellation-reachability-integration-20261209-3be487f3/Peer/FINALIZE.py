import pathlib,json,hashlib,stat,datetime,resource,subprocess,sys
H=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3");E=H/"peer-root-docs-wait-reach-integration01";G=pathlib.Path("/mnt/development/projects/git-mirrors/hanlin-ai.git")
sha=lambda b:hashlib.sha256(b).hexdigest()
review=json.loads(sys.argv[1]);assert not (E/"REVIEW.json").exists()
checks=[
 ("DOCS-COMMIT-CHECKS.json","7ea9ee6b11caa3e0ae35868500ffb380796a41ac68d86ef47d20b4a59ac91237"),
 ("WAIT-MERGE-GIT-CHECKS.json","29f044cb8df6f5326846555d4ee92981c38f6dc3c56110ee1acf53d75a0db13a"),
 ("MATERIALIZATION-READBACK.json","cb500fe6c7b473245db1be365e0581084350ac384fff576036fefb85e31aa1ec"),
 ("REACHABILITY-BINDING-PEER.json","5b2b27c6b6951281a530875540b827e806435a653b041f002e317cdd7272f816"),
 ("REACHABILITY-ACTUAL-CHECKS.json","b947637ff03a591d6a4f2f4fca22cf6975cb63014b612dd43eeea7dfa2486c1d")]
loaded={}
for name,h in checks:
 b=(E/name).read_bytes();assert sha(b)==h,name;loaded[name]=json.loads(b)
originRows=[]
for r in loaded["DOCS-COMMIT-CHECKS.json"]["copiedPrimaryEvidence"]:originRows.append(r)
for r in loaded["MATERIALIZATION-READBACK.json"]["copiedPrimaries"]:originRows.append(r)
for r in loaded["REACHABILITY-BINDING-PEER.json"]["copies"]:originRows.append({"path":r["copy"],"origin":r["origin"],"bytes":r["bytes"],"sha256":r["sha256"]})
for r in loaded["REACHABILITY-ACTUAL-CHECKS.json"]["copies"]:originRows.append(r)
diag=E/"RootWait-POSTMERGE-SPARSE-DIAGNOSTIC.json"
originRows.append({"path":diag.name,"origin":str(H/"legacy-wait-cancellation-root-integration01/POSTMERGE-SPARSE-DIAGNOSTIC.json"),"bytes":diag.stat().st_size,"sha256":sha(diag.read_bytes())})
assert len({r["path"] for r in originRows})==len(originRows)
for r in originRows:
 p=E/r["path"];b=p.read_bytes();assert len(b)==r["bytes"] and sha(b)==r["sha256"]
 if r["origin"].startswith("/"):
  source=pathlib.Path(r["origin"]).read_bytes()
 else:
  cmd=["git","--no-optional-locks","--git-dir",str(G),"show",r["origin"]]
  g=subprocess.run(cmd,capture_output=True,timeout=20);assert g.returncode==0,g.stderr.decode();source=g.stdout
 assert source==b,r["path"]
 r["originReadbackExact"]=True
def put(name,data):
 b=(json.dumps(data,ensure_ascii=False,indent=2)+"\n").encode();p=E/name
 with p.open("xb") as f:f.write(b)
 return {"path":str(p),"bytes":len(b),"sha256":sha(b)}
oi=put("ORIGINS.json",{"allExact":True,"count":len(originRows),"rows":originRows,"physicalIntegerBoundary":"Original JSON documents were copied and checked as exact bytes, without JavaScript numeric reserialization."})
review["frozenAtUTC"]=datetime.datetime.now(datetime.timezone.utc).isoformat()
review["copiedReadset"]={"origins":len(originRows),"originManifestSHA256":oi["sha256"],"allExact":True}
ri=put("REVIEW.json",review)
with (E/"FINALIZE.py").open("xb") as f:f.write(pathlib.Path(__file__).read_bytes())
rows=[]
for p in sorted(E.rglob("*")):
 if p.is_dir():continue
 s=p.lstat();assert stat.S_ISREG(s.st_mode) and not stat.S_ISLNK(s.st_mode),str(p)
 b=p.read_bytes();rows.append({"path":str(p.relative_to(E)),"bytes":len(b),"sha256":sha(b),"mode":stat.S_IMODE(s.st_mode)})
mi=put("MANIFEST.json",{"schemaVersion":1,"root":str(E),"payloadCount":len(rows),"payloadBytes":sum(r["bytes"] for r in rows),"files":rows,"scope":review["scope"]})
rr=rows+[{"path":"MANIFEST.json","bytes":mi["bytes"],"sha256":mi["sha256"],"mode":stat.S_IMODE((E/"MANIFEST.json").lstat().st_mode)}]
for r in rr:
 p=E/r["path"];b=p.read_bytes();assert len(b)==r["bytes"] and sha(b)==r["sha256"] and stat.S_IMODE(p.lstat().st_mode)==r["mode"]
rb=put("READBACK.json",{"schemaVersion":1,"manifestSHA256":mi["sha256"],"allExact":True,"copiedOriginsExact":len(originRows),"files":[r|{"exact":True} for r in rr]})
allocated=E.stat().st_blocks*512+sum(p.lstat().st_blocks*512 for p in E.rglob("*"))
assert allocated<16777216,allocated
print(json.dumps({"root":str(E),"review":ri,"manifest":mi,"readback":rb,"origins":oi,"payloadCount":len(rows),"payloadBytes":sum(r["bytes"] for r in rows),"totalFiles":len([p for p in E.rglob("*") if p.is_file()]),"allocatedBytes":allocated,"resourceMaxRSSBytes":{"self":resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024,"child":resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss*1024}},ensure_ascii=False))
