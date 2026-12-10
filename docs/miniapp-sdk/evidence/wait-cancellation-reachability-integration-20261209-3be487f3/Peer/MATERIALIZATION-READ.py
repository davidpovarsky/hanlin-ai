import pathlib,json,hashlib,subprocess,stat,datetime,resource
H=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3");D=H/"legacy-wait-cancellation-root-integration01";E=H/"peer-root-docs-wait-reach-integration01"
W=pathlib.Path("/mnt/development/projects/worktrees/hanlin-finite-openui-integration-3be487f3");WCI=pathlib.Path("/mnt/development/projects/worktrees/hanlin-shortcuts-sdk-ingress-3be487f3")
sha=lambda b:hashlib.sha256(b).hexdigest()
def git(w,*args):
 r=subprocess.run(["git","--no-optional-locks","-C",str(w),*args],capture_output=True,timeout=20);assert r.returncode==0,(args,r.stderr.decode());return r.stdout
ib=(D/"SOURCE-INTEGRATION.json").read_bytes();assert sha(ib)=="41364b77a47a5c27dd7cc196b6a699df66a0512e37587c3d6f7060a0574c29f2";integration=json.loads(ib)
pref=json.loads((D/"SPARSE-MATERIALIZATION-PREFLIGHT.json").read_bytes());premerge=json.loads((D/"PREMERGE.json").read_bytes())
assert integration["commit"]=="7c2454c971953e31fa08090cbcec19e534f13123"
old=(D/"SPARSE-BEFORE.original").read_bytes();add=(D/"SPARSE-ADD.paths").read_bytes()
assert sha(old)==pref["oldSparseSHA256"]==integration["sparse"]["oldSHA256"]=="980f0e12c96fa7c52034c303253e81d2c643b47752756e8207d031958edab617"
gd=pathlib.Path(git(W,"rev-parse","--absolute-git-dir").decode().strip());sp=gd/"info/sparse-checkout";current=sp.read_bytes()
assert sha(current)==integration["sparse"]["newSHA256"]=="7fa5d0d29a7cee329ca77593a77ac0688557a02a30805f69b13d3d79495fa9be"
oldlines=old.splitlines(keepends=True);newlines=current.splitlines(keepends=True);addlines=add.splitlines(keepends=True)
assert len(oldlines)==680 and len(addlines)==161 and current==old+add
assert [x.decode().rstrip("\n") for x in addlines]==pref["add"]
common=pathlib.Path("/mnt/development/projects/git-mirrors/hanlin-ai.git/config");assert sha(common.read_bytes())==pref["commonConfigSHA256"]
join=json.loads((D/"COMMIT-JOIN.json").read_bytes());docs=json.loads((H/"openui-expo-root-integration02/publication01/LOCAL-COMMIT.json").read_bytes())
scope={x["path"]:{"bytes":x["bytes"],"sha256":x["sha256"]} for x in join["rows"]}
for x in docs["rows"]:scope[x["path"]]={"bytes":x["bytes"],"sha256":x["sha256"]}
assert len(scope)==165 and sorted(scope)==pref["paths"]
excluded={"docs/miniapp-sdk/extension-reachability.json","docs/miniapp-sdk/extension-reachability.md"}
physical=[]
for p,expected in scope.items():
 if p in excluded:continue
 q=W/p;b=q.read_bytes();s=q.lstat()
 assert stat.S_ISREG(s.st_mode) and not stat.S_ISLNK(s.st_mode) and len(b)==expected["bytes"] and sha(b)==expected["sha256"],p
 physical.append({"path":p,"bytes":len(b),"sha256":sha(b),"mode":stat.S_IMODE(s.st_mode),"gitMode":"100755" if s.st_mode&0o111 else "100644","exact":True})
assert len(physical)==163 and all(x["gitMode"]=="100644" for x in physical)
wpre=premerge["WCI"];head=git(WCI,"rev-parse","HEAD").decode().strip();status=git(WCI,"status","--porcelain=v1","-z")
assert head==wpre["head"] and sha(status)==wpre["statusZSHA256"];assert git(WCI,"diff","--cached","--name-only")==b""
ids=[]
for r in wpre["identities"]:
 p=pathlib.Path(r["path"]);s=p.lstat();b=p.read_bytes()
 observed={"path":str(p),"bytes":len(b),"sha256":sha(b),"mode":stat.S_IMODE(s.st_mode),"uid":s.st_uid,"nlink":s.st_nlink,"dev":s.st_dev,"inode":s.st_ino,"mtimeNS":s.st_mtime_ns,"ctimeNS":s.st_ctime_ns}
 assert observed==r,str(p);ids.append(observed)
copies=[]
for name in ["MERGE.py","MERGE.stdout","MERGE.stderr","PREMERGE.json","SOURCE-INTEGRATION.json","SPARSE-MATERIALIZATION-PREFLIGHT.json","SPARSE-BEFORE.original","SPARSE-ADD.paths","SPARSE-ADD.stdout","SPARSE-ADD.stderr"]:
 p=D/name;b=p.read_bytes();q=E/("RootWait-"+name)
 with q.open("xb") as f:f.write(b)
 copies.append({"path":q.name,"origin":str(p),"bytes":len(b),"sha256":sha(b)})
result={"atUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"sourceIntegrationSHA256":sha(ib),"originalMergeJobRemainsFailed":True,"mergeNotReplayed":True,"fixedMerge":integration["commit"],"oldSparseSHA256":sha(old),"newSparseSHA256":sha(current),"oldLines":680,"addedExactPaths":161,"wholeNewSparseBytesEqualOldPlusExactAdd":True,"commonConfigSHA256":sha(common.read_bytes()),"all163NonReachabilityPhysicalPathsExact":True,"physicalRows":physical,"excludedCurrentPhysicalDocs":sorted(excluded),"exclusionReason":"Root may run the separately reviewed reachability writer concurrently; these two doc blobs were already fixed-Git checked and their new physical bytes will be reviewed from the actual audit output evidence.","wciCurrent44HeadStatusAndFourMetadataIdentitiesExactToPremerge":True,"WCI":wpre,"copiedPrimaries":copies,"resourceMaxRSSBytes":{"self":resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024,"child":resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss*1024},"limits":"No sparse-checkout command, materialization, index/branch mutation, original producer, test or Mac call by reviewer. WCI historical tracked disappearance remains unresolved."}
b=(json.dumps(result,ensure_ascii=False,indent=2)+"\n").encode()
with (E/"MATERIALIZATION-READBACK.json").open("xb") as f:f.write(b)
with (E/"MATERIALIZATION-READ.py").open("xb") as f:f.write(pathlib.Path(__file__).read_bytes())
print(json.dumps({"path":str(E/"MATERIALIZATION-READBACK.json"),"bytes":len(b),"sha256":sha(b),"physicalPaths":163,"oldSparseLines":680,"appendedPatterns":161,"commonConfigUnchanged":True,"WCIExactToPremerge":True,"resources":result["resourceMaxRSSBytes"]},ensure_ascii=False))