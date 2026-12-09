import os,json,pathlib,subprocess,hashlib,stat,resource
resource.setrlimit(resource.RLIMIT_AS,(256*1024*1024,256*1024*1024))
E=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/miniapps-provider-product-projection-source01")
W=pathlib.Path("/mnt/development/projects/worktrees/hanlin-miniapps-provider-products-3be487f3")
C="7c2454c971953e31fa08090cbcec19e534f13123"
vector=json.loads((E/"TEST-INPUT-VECTOR.json").read_bytes())
env={k:v for k,v in os.environ.items() if not k.startswith("GIT_")};env.update({"GIT_OPTIONAL_LOCKS":"0","GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":"/dev/null","GIT_NO_REPLACE_OBJECTS":"1"})
git=["git","-C",str(W),"-c","core.packedGitWindowSize=8m","-c","core.packedGitLimit=16m"]
records=[]
def run(args):
 q=subprocess.run(git+args,env=env,capture_output=True,timeout=15)
 records.append({"argv":git+args,"returncode":q.returncode,"stdout":q.stdout.decode(),"stderr":q.stderr.decode()})
 assert q.returncode==0,records[-1]
 return q.stdout
assert run(["rev-parse","HEAD"]).decode().strip()==C
assert run(["ls-files","--stage","-z"])==b""
assert [str(p.relative_to(W)) for p in W.rglob("*") if p.is_file()]==[".git"]
old=(E/"WORKTREE-SETUP-PROGRESS.json").read_bytes();assert hashlib.sha256(old).hexdigest()=="3063dc97e390f9f8c1b73849e871131bac665036ba4bbcacf66a30423c4e1aa8"
run(["read-tree","-mu",C])
status=run(["status","--porcelain=v1","-z"]);assert status==b""
rows=[]
for row in vector["files"]:
 f=W/row["path"];b=f.read_bytes();s=f.lstat()
 assert stat.S_ISREG(s.st_mode) and not f.is_symlink() and hashlib.sha256(b).hexdigest()==row["sha256"] and len(b)==row["bytes"] and stat.S_IMODE(s.st_mode)==row["physicalMode"]
 rows.append(dict(row,exact=True))
physical=[str(p.relative_to(W)) for p in W.rglob("*") if p.is_file() and p.name!=".git"]
assert set(physical)=={x["path"] for x in rows}
gd=pathlib.Path(run(["rev-parse","--absolute-git-dir"]).decode().strip());ib=(gd/"index").read_bytes()
allocated=sum(p.lstat().st_blocks*512 for base in [E,W,gd] for p in [base,*base.rglob("*")])
assert allocated<256*1024*1024
record={"schema":"ISOLATED_MINIAPPS_PRODUCT_WORKTREE_SETUP_2","baseCommit":C,"branch":"hanlin/miniapps-provider-products-20261209-3be487f3","worktree":str(W),"gitDirectory":str(gd),"initialSetupDiagnostic":{"path":"WORKTREE-SETUP-PROGRESS.json","sha256":hashlib.sha256(old).hexdigest(),"reason":"Original --no-checkout created an empty own index. sparse-checkout set recorded patterns but did not populate it; no product or test execution occurred. Exact original read-tree -mu fixedCommit initializes that verified empty private index."},"commands":records,"rows":rows,"physicalTrackedFiles":len(physical),"statusHex":status.hex(),"index":{"bytes":len(ib),"sha256":hashlib.sha256(ib).hexdigest()},"allocatedBytes":allocated,"peakRSSKiB":resource.getrusage(resource.RUSAGE_SELF).ru_maxrss,"maxChildRSSKiB":resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss}
b=(json.dumps(record,indent=2)+"\n").encode();p=E/"WORKTREE-SETUP.json"
with p.open("xb") as f:f.write(b)
os.chmod(p,0o644)
print(json.dumps({"path":str(p),"sha256":hashlib.sha256(b).hexdigest(),"files":len(rows),"statusClean":True,"allocatedBytes":allocated,"index":record["index"],"peakRSSKiB":record["peakRSSKiB"],"maxChildRSSKiB":record["maxChildRSSKiB"]}))
