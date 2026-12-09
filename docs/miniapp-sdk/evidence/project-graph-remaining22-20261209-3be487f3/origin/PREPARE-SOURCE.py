import pathlib,json,hashlib,subprocess,datetime,os,resource,shutil,ast
resource.setrlimit(resource.RLIMIT_AS,(256*1024**2,256*1024**2))
H=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3");E=H/"project-graph-remaining22-source01";R=pathlib.Path("/mnt/development/projects/worktrees/hanlin-finite-openui-integration-3be487f3");HEAD="0ea778e8f98f528e87e0bb901826d1c5b2a3a496"
mem=int(next(x.split()[1] for x in pathlib.Path("/proc/meminfo").read_text().splitlines() if x.startswith("MemAvailable:")))*1024;free=shutil.disk_usage(H).free
assert free>=5*1024**3 and mem>=1024**3,(free,mem)
E.mkdir(exist_ok=False);W=E/"source";W.mkdir();(E/"temporary").mkdir()
sha=lambda b:hashlib.sha256(b).hexdigest()
def save(p,b):
 p.parent.mkdir(parents=True,exist_ok=True)
 with p.open("xb") as f:f.write(b)
 os.chmod(p,0o644)
def git(*args,input=None):
 r=subprocess.run(["git","--no-optional-locks","-c","core.packedGitWindowSize=8m","-c","core.packedGitLimit=16m","-c","core.preloadIndex=false","-c","index.threads=1","-C",str(R),*args],input=input,capture_output=True,timeout=30);assert r.returncode==0,r.stderr.decode();return r.stdout
assert git("rev-parse","HEAD").decode().strip()==HEAD and git("status","--porcelain=v1","-z")==b""
oldp=H/"miniapps-provider-product-projection-source01/immutable01/TEST-INPUT-VECTOR-ACTUAL.json";oldb=oldp.read_bytes();assert sha(oldb)=="24fbfd5838b8567100f07a6b9e515a390fe20971ca4f08e77a0f23b26d6616c8";old=json.loads(oldb)
exact={x["path"] for x in old["files"]}|{"HanlinMiniAppsApp/Info.plist"}|{"Packages/"+p+"/"+n for p in ("HanlinAgentSDK","HanlinPlatform") for n in ("Package.swift","Package.resolved")}
raw=git("ls-tree","-r","-l","-z",HEAD,"--",*sorted(exact),"AI_HLY","HanlinMiniAppsExtensions")
rows=[]
for rec in raw.split(b"\0"):
 if not rec:continue
 meta,p=rec.split(b"\t");mode,kind,oid,size=meta.split();p=p.decode()
 if p in exact or (p.startswith("AI_HLY/") and p.endswith(".swift")) or (p.startswith("HanlinMiniAppsExtensions/") and (p.endswith("/Info.plist") or p.endswith(".entitlements"))):
  assert kind==b"blob" and mode in (b"100644",b"100755")
  rows.append({"path":p,"gitMode":mode.decode(),"gitObject":oid.decode(),"bytes":int(size)})
assert exact.issubset({x["path"] for x in rows}) and len(rows)==len({x["path"] for x in rows})
assert sum(x["bytes"] for x in rows)<16*1024**2
request=("\n".join(x["gitObject"] for x in rows)+"\n").encode();out=git("cat-file","--batch",input=request);pos=0
for row in rows:
 end=out.index(b"\n",pos);oid,kind,n=out[pos:end].split();n=int(n);b=out[end+1:end+1+n];pos=end+2+n
 assert oid.decode()==row["gitObject"] and kind==b"blob" and n==row["bytes"] and out[end+1+n:end+2+n]==b"\n"
 row["sha256"]=sha(b);row["physicalMode"]=0o755 if row["gitMode"]=="100755" else 0o644
 save(W/row["path"],b);os.chmod(W/row["path"],row["physicalMode"])
assert pos==len(out)
lookup={x["path"]:x for x in rows}
for x in old["files"]:
 expected="eaeacb1d3c3f100da1c212a21a7e3214c81037f47f545d0d02f5465299baff57" if x["path"].endswith("/miniapps_provider_sources.json") else x["sha256"]
 assert lookup[x["path"]]["sha256"]==expected
source=(W/"Scripts/CI/IntegrationValidation/test_project_graph.py").read_bytes();assert sha(source)=="fa83591696980221556f0ae86575f756a8848127752ece28e6a050d4137d5182"
cls=next(x for x in ast.parse(source).body if isinstance(x,ast.ClassDef) and x.name=="ProjectGraphTests");methods=[x.name for x in cls.body if isinstance(x,ast.FunctionDef) and x.name.startswith("test_")]
omit=["test_registered_graph","test_reject_declared_but_unlinked_product"];selectors=["test_project_graph.ProjectGraphTests."+n for n in methods if n not in omit];assert len(methods)==24 and len(selectors)==22
manifest={"schema":"EXACT_GIT_SOURCE_FOR_REMAINING_ORIGINAL_22_PROJECT_GRAPH_METHODS","sourceCommit":HEAD,"testSHA256":sha(source),"files":rows,"payloadCount":len(rows),"payloadBytes":sum(x["bytes"] for x in rows),"allAISwiftPaths":sum(x["path"].startswith("AI_HLY/")for x in rows),"original15VectorSHA256":sha(oldb),"priorTwoExcluded":omit,"selectors":selectors,"preservedOriginalTests":True,"nativeAcceptance":"NOT_RUN","sourceSnapshotOnly":True,"currentOriginalGitClosure":"Complete tracked AI_HLY *.swift; complete extension Info.plist/entitlements; original module imports/PBX/provider/Package and sibling manifest existence inputs. No invented content."}
mb=(json.dumps(manifest,ensure_ascii=False,indent=2)+"\n").encode();save(E/"SOURCE-MANIFEST.json",mb)
orig=H/"miniapps-provider-product-projection-source01/immutable01/driver-source01/RUN.py";ob=orig.read_bytes();assert sha(ob)=="4002156666527dcc814e7b7a4dc093d87ed0301e8e86971fb66ecde9cdbe6f8c";s=ob.decode();loop=s[s.index("for name,argv in commands:"):s.index('assert git("rev-parse","HEAD").decode().strip()==head',s.index("for name,argv in commands:"))];save(E/"ORIGINAL-EXECUTION-LOOP.py",loop.encode())
actual=[p.relative_to(W).as_posix() for p in W.rglob("*") if p.is_file()];assert set(actual)==set(lookup)
for row in rows:assert sha((W/row["path"]).read_bytes())==row["sha256"]
alloc=sum(p.lstat().st_blocks*512 for p in [E,*E.rglob("*")]);assert alloc<64*1024**2
res={"atUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"sourceCommit":HEAD,"manifestSHA256":sha(mb),"payloadCount":len(rows),"payloadBytes":manifest["payloadBytes"],"selectors":selectors,"loopSHA256":sha(loop.encode()),"loopBytes":len(loop.encode()),"allocationBytes":alloc,"freeBytes":free,"memAvailableBytes":mem,"testsExecuted":0,"sourceRoot":str(W)}
save(E/"PREPARATION.json",(json.dumps(res,indent=2)+"\n").encode());print(json.dumps(res))
