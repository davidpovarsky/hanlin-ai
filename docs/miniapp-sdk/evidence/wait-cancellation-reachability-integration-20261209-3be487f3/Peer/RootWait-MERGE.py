import pathlib,json,hashlib,subprocess,stat,os,datetime
H=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3")
W=pathlib.Path("/mnt/development/projects/worktrees/hanlin-finite-openui-integration-3be487f3")
WCI=pathlib.Path("/mnt/development/projects/worktrees/hanlin-shortcuts-sdk-ingress-3be487f3")
D=H/"legacy-wait-cancellation-root-integration01"
sha=lambda b:hashlib.sha256(b).hexdigest()
def save(p,d):
 assert not p.exists(),str(p)
 b=(json.dumps(d,ensure_ascii=False,indent=2)+"\n").encode();p.write_bytes(b)
 return {"path":str(p),"bytes":len(b),"sha256":sha(b)}
def git(*args,timeout=30):
 r=subprocess.run(["git","-C",str(W),*args],capture_output=True,timeout=timeout)
 assert r.returncode==0,(args,r.returncode,r.stderr.decode())
 return r.stdout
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

join=D/"COMMIT-JOIN.json";assert sha(join.read_bytes())=="e198ffb36dfce5585e36a906663eb85e569a322eb63b6f70675b2129ff0c58ba"
j=json.loads(join.read_bytes())
before="1d2b5a48faa0d927bf5484e6e2ae539fe5883e40";donor="79033c4ff9715d5f3a87acd93fe598d46668a525"
assert git("rev-parse","HEAD").decode().strip()==before
assert git("status","--porcelain=v1","-z")==b""
assert git("symbolic-ref","--short","HEAD").decode().strip()=="hanlin/finite-openui-integration-20261209-3be487f3"
git("merge-base","--is-ancestor","e89f12cd52755bafe3873d4547c133de5a153f7e",before)
assert git("show","-s","--format=%P",donor).decode().split()==["e89f12cd52755bafe3873d4547c133de5a153f7e"]
beforeWCI=wci()
pre={"utc":datetime.datetime.now(datetime.timezone.utc).isoformat(),"head":before,"donor":donor,"joinSHA256":sha(join.read_bytes()),"WCI":beforeWCI}
save(D/"PREMERGE.json",pre)
r=subprocess.run(["git","-C",str(W),"merge","--no-ff","--no-edit",donor],capture_output=True,timeout=45)
(D/"MERGE.stdout").write_bytes(r.stdout);(D/"MERGE.stderr").write_bytes(r.stderr)
assert r.returncode==0,(r.returncode,r.stdout.decode(),r.stderr.decode())
head=git("rev-parse","HEAD").decode().strip()
parents=git("show","-s","--format=%P",head).decode().split();assert parents==[before,donor]
assert git("status","--porcelain=v1","-z")==b""
paths=git("diff","--name-only",before,head).decode().splitlines()
assert paths==sorted(x["path"] for x in j["rows"])
for x in j["rows"]:
 p=x["path"];b=(W/p).read_bytes()
 assert sha(b)==x["sha256"] and len(b)==x["bytes"]
 assert git("rev-parse",head+":"+p).decode().strip()==x["gitBlob"]
assert wci()==beforeWCI
r={"utc":datetime.datetime.now(datetime.timezone.utc).isoformat(),"commit":head,"parents":parents,"tree":git("rev-parse",head+"^{tree}").decode().strip(),"changedPaths":len(paths),"all67DonorBlobsAndPhysicalBytesExact":True,"sourceCommitJoinSHA256":sha(join.read_bytes()),"rootClean":True,"WCIUnchangedDuringOperation":True,"WCIHistoricalDriftStillOpen":True,"tests":{"methods":10,"cases":19,"status":"ALL_NOT_RUN"},"publicPush":False}
receipt=save(D/"SOURCE-INTEGRATION.json",r)
print(json.dumps({"integration":r,"receipt":receipt}),flush=True)
