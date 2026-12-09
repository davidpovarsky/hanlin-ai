import os,json,pathlib,subprocess,hashlib,stat,time,resource
resource.setrlimit(resource.RLIMIT_AS,(256*1024*1024,256*1024*1024))
E=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/miniapps-provider-product-projection-source01")
W=pathlib.Path("/mnt/development/projects/worktrees/hanlin-miniapps-provider-products-3be487f3")
B="hanlin/miniapps-provider-products-20261209-3be487f3"
C="7c2454c971953e31fa08090cbcec19e534f13123"
assert not W.exists()
vector=json.loads((E/"TEST-INPUT-VECTOR.json").read_bytes())
env={k:v for k,v in os.environ.items() if not k.startswith("GIT_")};env.update({"GIT_OPTIONAL_LOCKS":"0","GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":"/dev/null","GIT_NO_REPLACE_OBJECTS":"1"})
flags=["-c","core.packedGitWindowSize=8m","-c","core.packedGitLimit=16m"]
git=["git","--git-dir=/mnt/development/projects/git-mirrors/hanlin-ai.git",*flags]
assert subprocess.run(git+["show-ref","--verify","--quiet","refs/heads/"+B],env=env,capture_output=True,timeout=3).returncode==1
records=[]
def run(argv,stdin=None):
 q=subprocess.run(argv,env=env,input=stdin,capture_output=True,timeout=15)
 rec={"argv":argv,"returncode":q.returncode,"stdout":q.stdout.decode(),"stderr":q.stderr.decode()}
 records.append(rec)
 (E/"WORKTREE-SETUP-PROGRESS.json").write_text(json.dumps(records,indent=2)+"\n")
 assert q.returncode==0,rec
 return q.stdout
run(git+["worktree","add","--no-checkout","-b",B,str(W),C])
own=["git","-C",str(W),*flags]
patterns="".join("/"+x["path"]+"\n" for x in vector["files"]).encode()
run(own+["sparse-checkout","set","--no-cone","--stdin"],patterns)
head=run(own+["rev-parse","HEAD"]).decode().strip();assert head==C
status=run(own+["status","--porcelain=v1","-z"]);assert status==b""
rows=[]
for row in vector["files"]:
 p=W/row["path"];b=p.read_bytes();s=p.lstat()
 assert not p.is_symlink() and stat.S_ISREG(s.st_mode) and len(b)==row["bytes"] and hashlib.sha256(b).hexdigest()==row["sha256"] and stat.S_IMODE(s.st_mode)==row["physicalMode"]
 rows.append(dict(row,exact=True))
physical=[str(p.relative_to(W)) for p in W.rglob("*") if p.is_file() and p.name!=".git"]
assert set(physical)=={x["path"] for x in vector["files"]},physical
gd=pathlib.Path(run(own+["rev-parse","--absolute-git-dir"]).decode().strip())
index=(gd/"index").read_bytes()
allocated=sum(p.lstat().st_blocks*512 for base in [E,W,gd] for p in [base,*base.rglob("*")])
assert allocated<256*1024*1024
record={"schema":"ISOLATED_MINIAPPS_PRODUCT_WORKTREE_SETUP_1","baseCommit":C,"branch":B,"worktree":str(W),"gitDirectory":str(gd),"commands":records,"rows":rows,"physicalTrackedFiles":len(physical),"statusHex":status.hex(),"index":{"bytes":len(index),"sha256":hashlib.sha256(index).hexdigest()},"allocatedBytes":allocated,"maximumIncrementalDiskBytes":256*1024*1024,"peakRSSKiB":resource.getrusage(resource.RUSAGE_SELF).ru_maxrss,"maxChildRSSKiB":resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss}
out=(json.dumps(record,indent=2)+"\n").encode();p=E/"WORKTREE-SETUP.json"
with p.open("xb") as f:f.write(out)
os.chmod(p,0o644)
print(json.dumps({"path":str(p),"sha256":hashlib.sha256(out).hexdigest(),"physicalFiles":len(physical),"head":head,"gitDirectory":str(gd),"allocatedBytes":allocated,"statusClean":True,"peakRSSKiB":record["peakRSSKiB"],"maxChildRSSKiB":record["maxChildRSSKiB"]}))
