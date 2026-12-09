import pathlib,json,hashlib,subprocess,stat,resource,os
B=pathlib.Path("/mnt/development/projects/evidence/hanlin-shortcuts-request-file-3be487f3/legacy-wait-cancellation-source01")
P=B/"publication01/LOCAL-COMMIT.json";raw=P.read_bytes();sha=lambda b:hashlib.sha256(b).hexdigest()
assert sha(raw)=="666730bc08f3e2c4601d4381f58e630b698ab6c9488f6707f6f1f9e53c69a5e6"
R=json.loads(raw);W=pathlib.Path(R["worktree"]);C=R["commit"];parent="e89f12cd52755bafe3873d4547c133de5a153f7e"
assert C=="79033c4ff9715d5f3a87acd93fe598d46668a525"
def git(*args,data=None):
 p=subprocess.run(["git","--no-optional-locks","-C",str(W),*args],input=data,capture_output=True,timeout=15)
 assert p.returncode==0,(args,p.stderr.decode());return p.stdout
assert git("rev-parse","HEAD").decode().strip()==C
assert git("symbolic-ref","--short","HEAD").decode().strip()==R["branch"]
assert git("rev-parse",C+"^{tree}").decode().strip()==R["tree"]=="f99834a17875c6b336efd03d0fcc92907e58939c"
assert git("rev-list","--parents","-n","1",C).decode().split()==[C,parent]
status=git("status","--porcelain=v1","-z","--untracked-files=all");assert status==b"",status
indexlock=pathlib.Path(git("rev-parse","--git-path","index.lock").decode().strip())
if not indexlock.is_absolute():indexlock=W/indexlock
assert not indexlock.exists()
changed=git("diff-tree","--no-commit-id","--name-only","-r",C).decode().splitlines()
assert changed==sorted(R["changedPaths"]) and len(changed)==67
assert {x["path"] for x in R["rows"]}==set(changed) and len(R["rows"])==67
index={}
for entry in git("ls-files","-s","-z","--",*changed).split(b"\0"):
 if not entry:continue
 meta,p=entry.decode().split("\t",1);mode,blob,stage=meta.split();assert stage=="0";index[p]=(mode,blob)
assert set(index)==set(changed)
content=git("cat-file","--batch",data="".join(C+":"+p+"\n" for p in changed).encode());pos=0;blobs={};gitIds={}
for p in changed:
 end=content.index(b"\n",pos);header=content[pos:end].split();assert len(header)==3 and header[1]==b"blob"
 size=int(header[2]);pos=end+1;b=content[pos:pos+size];assert content[pos+size:pos+size+1]==b"\n";pos+=size+1
 blobs[p]=b;gitIds[p]=header[0].decode()
assert pos==len(content)
rowBy={x["path"]:x for x in R["rows"]};checks=[]
for p in changed:
 r=rowBy[p];f=W/p;s=f.lstat();b=f.read_bytes()
 assert stat.S_ISREG(s.st_mode) and not f.is_symlink()
 assert b==blobs[p] and len(b)==r["bytes"] and sha(b)==r["sha256"]
 assert gitIds[p]==r["gitBlob"] and index[p]==(r["gitMode"],r["gitBlob"]) and r["gitMode"]=="100644"
 assert oct(stat.S_IMODE(s.st_mode))==r["physicalMode"] and s.st_uid==r["physicalUID"] and s.st_nlink==r["physicalNlink"]==1
 physical={"device":s.st_dev,"inode":s.st_ino,"mtimeNS":s.st_mtime_ns,"ctimeNS":s.st_ctime_ns}
 assert all(physical[k]==r[k] for k in physical),(p,physical,{k:r[k] for k in physical})
 checks.append({"path":p,"bytes":len(b),"sha256":sha(b),"gitBlob":gitIds[p],"gitMode":r["gitMode"],"physicalMode":r["physicalMode"],"gitIndexPhysicalBytesExact":True,"allRecordedPhysicalIdentityFieldsExact":True})
origin=[]
for r in R["originJoins"]:
 p=pathlib.Path(r["source"]);b=p.read_bytes();dest=r["destination"]
 assert len(b)==r["bytes"] and sha(b)==r["sha256"] and b==blobs[dest]
 origin.append({"source":str(p),"destination":dest,"bytes":len(b),"sha256":sha(b),"originGitIndexPhysicalExact":True})
assert len(origin)==63 and len({r["destination"] for r in origin})==63
mf=(B/"immutable01/MANIFEST.json").read_bytes();assert sha(mf)=="2ee990d9b4722ca3b9fe5c5f1e890316e82b23ac1b878f3c95f827d2e08803d5"
m=json.loads(mf);mrows=m.get("files",m.get("payloads"));assert isinstance(mrows,list) and len(mrows)==43
prefix="docs/miniapp-sdk/evidence/legacy-wait-cancellation-source01/"
for r in mrows:
 rel=r["path"];b=blobs[prefix+"immutable01/"+rel]
 assert len(b)==r["bytes"] and sha(b)==r["sha256"]
products=["Packages/HanlinPlatform/Sources/HanlinScriptExtensions/HanlinInvocationSnippet.swift","Packages/HanlinPlatform/Tests/HanlinScriptExtensionsTests/HanlinGetInvocationResultTests.swift"]
for p in products:
 assert blobs[p]==(B/"immutable01/Source"/p).read_bytes()
 assert git("show",parent+":"+p)==(B/"immutable01/Original"/p).read_bytes()
prodpatch=git("diff",parent,C,"--binary","--",*products);accepted=(B/"immutable01/PRODUCT.patch").read_bytes()
assert prodpatch==accepted,(sha(prodpatch),sha(accepted))
metadata=sorted(set(changed)-set(products)-{r["destination"] for r in origin})
assert metadata==[prefix+"publication/COPY-MAP.json",prefix+"publication/SCOPE.json"]
metadataRows=[{"path":p,"bytes":len(blobs[p]),"sha256":sha(blobs[p]),"text":blobs[p].decode()} for p in metadata]
peerpath=prefix+"peer-source/REVIEW.json"
assert sha(blobs[peerpath])=="939ea235a611d0a3bf8a03d28d5f731ff800935604bf2c434137f09aa0342c9c"
assert R["tests"]=={"cases":19,"methods":10,"status":"ALL_NOT_RUN"}
endstatus=git("status","--porcelain=v1","-z","--untracked-files=all");assert endstatus==status and git("rev-parse","HEAD").decode().strip()==C
out={"commit":C,"parent":parent,"tree":R["tree"],"branch":R["branch"],"authorWorktree":str(W),"cleanBeforeAndAfter":True,"indexLockAbsent":True,"exactChangedPaths":changed,"counts":{"allPaths":67,"products":2,"copiedProof":63,"publicationMetadata":2,"acceptedManifestPayloads":43},"rows":checks,"originJoins":origin,"acceptedManifestSHA256":sha(mf),"productPatchSHA256":sha(prodpatch),"acceptedSourcePeerSHA256":sha(blobs[peerpath]),"metadata":metadataRows,"tests":R["tests"],"noReplay":True,"resources":{"selfMaxRSSBytes":resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024,"childMaxRSSBytes":resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss*1024}}
E=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/peer-legacy-wait-donor-publication-source01")
E.mkdir(exist_ok=False)
def put(name,b):
 p=E/name
 with p.open("xb") as f:f.write(b)
 assert p.read_bytes()==b
 return {"path":str(p),"bytes":len(b),"sha256":sha(b),"mode":stat.S_IMODE(p.stat().st_mode)}
checkrow=put("CHECKS.json",(json.dumps(out,ensure_ascii=False,indent=2)+"\n").encode())
scriptrow=put("METADATA-CHECK.py",pathlib.Path(__file__).read_bytes())
scope=json.loads(next(x["text"] for x in metadataRows if x["path"].endswith("/SCOPE.json")))
cm=json.loads(next(x["text"] for x in metadataRows if x["path"].endswith("/COPY-MAP.json")))
print(json.dumps({"root":str(E),"checks":checkrow,"script":scriptrow,"commit":C,"parent":parent,"tree":R["tree"],"counts":out["counts"],"cleanBeforeAndAfter":True,"indexLockAbsent":True,"productPatchSHA256":sha(prodpatch),"tests":R["tests"],"resources":out["resources"],"scope":scope,"copyMapShape":{"keys":list(cm),"lengths":{k:len(v) for k,v in cm.items() if isinstance(v,list)}},"metadata":[{k:v for k,v in x.items() if k!="text"} for x in metadataRows]},ensure_ascii=False))
