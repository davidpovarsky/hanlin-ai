import pathlib,json,hashlib,subprocess,os,stat,datetime
H=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3")
D=H/"legacy-wait-cancellation-root-integration01"
W=pathlib.Path("/mnt/development/projects/worktrees/hanlin-finite-openui-integration-3be487f3")
WCI=pathlib.Path("/mnt/development/projects/worktrees/hanlin-shortcuts-sdk-ingress-3be487f3")
sha=lambda b:hashlib.sha256(b).hexdigest()
def save(p,v):
 assert not p.exists();b=(json.dumps(v,ensure_ascii=False,indent=2)+"\n").encode();p.write_bytes(b);return {"path":str(p),"bytes":len(b),"sha256":sha(b)}
def git(*a):
 r=subprocess.run(["git","-C",str(W),*a],capture_output=True,timeout=45);assert r.returncode==0,(a,r.returncode,r.stderr.decode());return r.stdout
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

head="7c2454c971953e31fa08090cbcec19e534f13123"
assert git("rev-parse","HEAD").decode().strip()==head and git("status","--porcelain=v1","-z")==b""
j=json.loads((D/"COMMIT-JOIN.json").read_bytes())
pub=json.loads((H/"openui-expo-root-integration02/publication01/LOCAL-COMMIT.json").read_bytes())
paths=sorted(set(x["path"] for x in j["rows"])|set(x["path"] for x in pub["rows"]))
gd=pathlib.Path(git("rev-parse","--absolute-git-dir").decode().strip());sp=gd/"info/sparse-checkout";old=sp.read_bytes()
assert sha(old)=="980f0e12c96fa7c52034c303253e81d2c643b47752756e8207d031958edab617"
assert git("config","--worktree","--get","core.sparseCheckout").strip()==b"true" and git("config","--worktree","--get","core.sparseCheckoutCone").strip()==b"false"
common=pathlib.Path("/mnt/development/projects/git-mirrors/hanlin-ai.git/config");commonBefore=sha(common.read_bytes())
beforeWCI=wci();assert beforeWCI==json.loads((D/"PREMERGE.json").read_bytes())["WCI"]
rowsBefore=old.decode().splitlines()
add=["/"+p for p in paths if "/"+p not in rowsBefore]
assert len(add)==161 and all(not any(c in p for c in ["\n","\r","\t","*","?","[","]","\\"]) for p in add)
(D/"SPARSE-BEFORE.original").write_bytes(old)
data=("\n".join(add)+"\n").encode();(D/"SPARSE-ADD.paths").write_bytes(data)
save(D/"SPARSE-MATERIALIZATION-PREFLIGHT.json",{"head":head,"paths":paths,"add":add,"oldSparseSHA256":sha(old),"WCI":beforeWCI,"commonConfigSHA256":commonBefore,"noMergeReplay":True})
r=subprocess.run(["git","-C",str(W),"sparse-checkout","add","--stdin"],input=data,capture_output=True,timeout=45)
(D/"SPARSE-ADD.stdout").write_bytes(r.stdout);(D/"SPARSE-ADD.stderr").write_bytes(r.stderr);assert r.returncode==0,(r.returncode,r.stderr.decode())
new=sp.read_bytes();assert new.decode().splitlines()==rowsBefore+add
assert sha(common.read_bytes())==commonBefore
assert git("rev-parse","HEAD").decode().strip()==head and git("status","--porcelain=v1","-z")==b""
for x in j["rows"]+pub["rows"]:
 b=(W/x["path"]).read_bytes();assert len(b)==x["bytes"] and sha(b)==x["sha256"]
 assert git("rev-parse",head+":"+x["path"]).decode().strip()==x.get("gitBlob",x.get("blob"))
assert wci()==beforeWCI
receipt={"utc":datetime.datetime.now(datetime.timezone.utc).isoformat(),"commit":head,"parents":git("show","-s","--format=%P",head).decode().split(),"tree":git("rev-parse",head+"^{tree}").decode().strip(),"changedPaths":67,"all67DonorGitBlobsAndNowPhysicalBytesExact":True,"all98DocumentationCommitGitBlobsAndNowPhysicalBytesExact":True,"sparse":{"oldSHA256":sha(old),"newSHA256":sha(new),"oldLines":len(rowsBefore),"addedExactPaths":len(add),"allOldPatternsRetainedByteForByte":True,"commonConfigUnchanged":True},"rootClean":True,"WCIUnchangedDuringMergeAndMaterialization":True,"WCIHistoricalDriftStillOpen":True,"originalMergeJob":"job_43d995cf5bec","originalJobStatus":"FAILED_POST_COMMIT_PHYSICAL_READ","mergeReplayed":False,"sourceCommitJoinSHA256":sha((D/"COMMIT-JOIN.json").read_bytes()),"diagnosticSHA256":sha((D/"POSTMERGE-SPARSE-DIAGNOSTIC.json").read_bytes()),"tests":{"methods":10,"cases":19,"status":"ALL_NOT_RUN"},"publicPush":False}
ri=save(D/"SOURCE-INTEGRATION.json",receipt)
print(json.dumps({"receipt":ri,"integration":receipt}),flush=True)
