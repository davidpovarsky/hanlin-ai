import os,pathlib,json,hashlib,stat,subprocess,resource,tarfile,io,re,datetime
resource.setrlimit(resource.RLIMIT_AS,(128*1024**2,128*1024**2))
H=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3")
A=pathlib.Path("/mnt/development/projects/evidence/hanlin-shortcuts-request-file-3be487f3/share-system-fixture-source-restoration-proposal01/immutable01")
E=H/"peer-share-system-fixture-restoration01"
HAN=pathlib.Path("/mnt/development/projects/worktrees/hanlin-legacy-wait-cancellation-3be487f3")
SDK=pathlib.Path("/mnt/development/projects/worktrees/shortcuts-host-installer-3be487f3")
old="79033c4ff9715d5f3a87acd93fe598d46668a525"; base="0ea778e8f98f528e87e0bb901826d1c5b2a3a496"
expectedMF="a6ac0a4140ba48940b9a109f7e19b86fb8d6b635fd62c98a04556b344543c8ea"
def sha(b): return hashlib.sha256(b).hexdigest()
def raw(p):
 s=p.lstat(); assert stat.S_ISREG(s.st_mode) and not p.is_symlink(),str(p)
 b=p.read_bytes(); t=p.lstat()
 assert (s.st_dev,s.st_ino,s.st_size,s.st_mtime_ns)==(t.st_dev,t.st_ino,t.st_size,t.st_mtime_ns),str(p)
 return b,s
def desc(p):
 b,s=raw(p); return {"path":str(p),"bytes":len(b),"sha256":sha(b),"mode":format(stat.S_IMODE(s.st_mode),"04o")}
env=dict(os.environ,GIT_OPTIONAL_LOCKS="0",GIT_CONFIG_NOSYSTEM="1",GIT_CONFIG_GLOBAL="/dev/null",GIT_NO_REPLACE_OBJECTS="1")
def git(repo,*args):
 cmd=["git","--no-optional-locks","-c","core.packedGitWindowSize=8m","-c","core.packedGitLimit=16m","-c","core.preloadIndex=false","-c","index.threads=1","-C",str(repo),*args]
 p=subprocess.run(cmd,stdin=subprocess.DEVNULL,capture_output=True,env=env,timeout=8)
 assert p.returncode==0,(args,p.returncode,p.stderr.decode(errors="replace")[:300])
 return p.stdout
mfbytes,_=raw(A/"MANIFEST.json"); assert sha(mfbytes)==expectedMF
mf=json.loads(mfbytes); rows=mf["files"]; assert len(rows)==54
assert len({r["path"] for r in rows})==54
actual={str(p.relative_to(A)) for p in A.rglob("*") if p.is_file() or p.is_symlink()}
assert actual=={r["path"] for r in rows}|{"MANIFEST.json"},sorted(actual^{r["path"] for r in rows})
payloadBytes=0
for r in rows:
 b,s=raw(A/r["path"])
 assert (len(b),sha(b),format(stat.S_IMODE(s.st_mode),"04o"))==(r["bytes"],r["sha256"],r["mode"]),r["path"]
 payloadBytes+=len(b)
assert payloadBytes==mf["payloadBytes"]
origins=json.loads((A/"ORIGIN-COPIES.json").read_bytes())
originChecks=[]; archives={}
def archive(repo,commit,path,expected):
 k=(str(repo),commit,path)
 if k not in archives:
  b=git(repo,"show",commit+":"+path)
  assert sha(b)==expected,(path,sha(b),expected)
  blob=git(repo,"rev-parse",commit+":"+path).decode().strip()
  archives[k]=(b,blob)
 return archives[k]
for r in origins:
 copy,_=raw(A/r["copy"]); kind=r["kind"]
 if kind=="frozenPriorAudit":
  original,s=raw(pathlib.Path(r["origin"]))
  assert format(stat.S_IMODE(s.st_mode),"04o")==r["observedMode"]
  assert original==copy
 elif kind=="fixedGit":
  original=git(r["repo"],"show",r["commit"]+":"+r["path"])
  blob=git(r["repo"],"rev-parse",r["commit"]+":"+r["path"]).decode().strip()
  assert original==copy and blob==r["gitBlob"]
 elif kind=="fixedGitAuthenticatedArchiveMember":
  ab,blob=archive(r["repo"],r["commit"],r["archive"],r["archiveSHA256"])
  assert blob==r["archiveGitBlob"]
  with tarfile.open(fileobj=io.BytesIO(ab),mode="r:gz") as tf:
   members=[m for m in tf.getmembers() if m.name==r["member"]]
   assert len(members)==1 and members[0].isfile()
   m=members[0]; original=tf.extractfile(m).read()
   assert format(m.mode,"04o")==r["memberMode"]
  assert original==copy
 else: raise AssertionError(kind)
 assert len(copy)==r["bytes"] and sha(copy)==r["sha256"]
 originChecks.append({"copy":r["copy"],"kind":kind,"bytes":len(copy),"sha256":sha(copy),"equal":True})
selectedOriginalChecks=[]
for r in json.loads((A/"OriginalAudit/SOURCE-READSET.json").read_bytes()):
 p=A/"OriginalAudit"/r["copy"]
 if not p.exists(): continue
 cb,_=raw(p)
 if r["kind"]=="fixedGit":
  repo=SDK if r["copy"].startswith("OriginalSDK/") else HAN
  ob=git(repo,"show",r["commit"]+":"+r["path"])
  assert git(repo,"rev-parse",r["commit"]+":"+r["path"]).decode().strip()==r["gitBlob"]
 elif r["kind"]=="fixedGitAuthenticatedArchiveMember":
  ab,_=archive(HAN,r["commit"],r["archive"],r["archiveSHA256"])
  with tarfile.open(fileobj=io.BytesIO(ab),mode="r:gz") as tf:
   ms=[m for m in tf.getmembers() if m.name==r["member"]]
   assert len(ms)==1 and ms[0].isfile()
   ob=tf.extractfile(ms[0]).read()
 else: raise AssertionError(r["kind"])
 assert ob==cb and len(cb)==r["bytes"] and sha(cb)==r["sha256"],r["copy"]
 selectedOriginalChecks.append({"copy":str(p.relative_to(A)),"kind":r["kind"],"bytes":len(cb),"sha256":sha(cb),"equal":True})
archiveChecks=[]
for a in json.loads((A/"ARCHIVE-LINEAGE.json").read_bytes()):
 ab,blob=archive(HAN,a["commit"],a["path"],a["sha256"])
 assert len(ab)==a["bytes"] and blob==a["gitBlob"]
 with tarfile.open(fileobj=io.BytesIO(ab),mode="r:gz") as tf: count=len(tf.getmembers())
 assert count==a["memberCount"]
 archiveChecks.append({"commit":a["commit"],"path":a["path"],"bytes":len(ab),"sha256":sha(ab),"gitBlob":blob,"members":count,"extractedToFilesystem":False})
reversals=[]
for r in json.loads((A/"REVERSE-OPERATIONS.json").read_bytes())["operations"]:
 if r["kind"]=="trackedTreeRollback":
  assert git(HAN,"ls-tree",base,"--",r["path"])==b""
  assert git(HAN,"ls-tree",old,"--",r["path"])==b""
  reversals.append({"path":r["path"],"kind":r["kind"],"baseAbsent":True,"appliedToFilesystem":False}); continue
 cb=(A/"Proposed"/r["path"]).read_bytes()
 needle=r["fromUTF8"].encode(); repl=r["toUTF8"].encode()
 assert cb.count(needle)==r["exactOccurrences"]==1 and sha(cb)==r["newSHA256"]
 rev=cb.replace(needle,repl)
 original=(A/"OriginalAudit/OriginalFixture/HanlinSystemShareLab.swift").read_bytes() if r["kind"]=="semanticInverseToAuthenticatedHistoricalFixture" else git(HAN,"show",base+":"+r["path"])
 assert rev==original and sha(rev)==r["originalSHA256"]
 reversals.append({"path":r["path"],"kind":r["kind"],"candidateSHA256":sha(cb),"wholeReverseSHA256":sha(rev),"wholeBytesEqual":True,"addedBytes":len(cb)-len(rev)})
pkg="Packages/HanlinAppExtensionsSDK/Package.swift"
assert git(HAN,"show",base+":"+pkg)==git(HAN,"show",old+":"+pkg)==(A/"FixedGit/hanlin"/pkg).read_bytes()
ap=json.loads((A/"APP-AUGMENTATION-REVERSAL.json").read_bytes())
aug=(A/"HistoricalAugmentation/ActionsLabApp.swift").read_bytes()
assert sha(aug)==ap["historicalSHA256"]
for op in sorted(ap["threeInsertions"],key=lambda r:r["augmentedStart"],reverse=True):
 lo,hi=op["augmentedStart"],op["augmentedEnd"]
 assert aug[lo:hi]==op["insertedUTF8"].encode()
 aug=aug[:lo]+aug[hi:]
assert aug==(A/"FixedGit/sdk/Examples/ActionsLab/Sources/ActionsLabApp.swift").read_bytes() and sha(aug)==ap["currentSHA256"]
products={r["path"] for r in json.loads((A/"REVERSE-OPERATIONS.json").read_bytes())["operations"]}
vectors=[
 ("historicalA2UI837",H/"presentation-a2ui-original-generator-source03/SOURCE-MANIFEST.json","db1a7ef04e5ef264f3fe3b19f8ff54c127c87cd4e497115ceacbfdded56b4338",837,[pkg]),
 ("authoredA2UI14",H/"presentation-a2ui-original-extraction-source03/SOURCE-FILES.json","818268e6f1db7757d9e0bfb5329bf89894be8245f910901c145951d3cca237a4",14,[]),
 ("standaloneSDK44",H/"sdk-1f1-native-phase-a-source01/immutable02/controller/EXPECTED-CURRENT44.json","e8917a48f7abba35b5e25c5210b64563f14873a8f2c4126a50e6070e9c132bae",44,[])]
vc=[]
for name,p,digest,count,hit in vectors:
 b,_=raw(p); assert sha(b)==digest
 fs=json.loads(b)["files"]; assert len(fs)==count
 selected=[r for r in fs if r["path"] in products]
 assert sorted(r["path"] for r in selected)==hit
 vc.append({"name":name,"path":str(p),"sha256":digest,"rowCount":count,"intersection":selected,"scope":"membership only; historical manifest not regenerated"})
testPath="Evidence/ShortcutsExecutionTargets-20261207/cold-window01/itorah-source/Examples/ActionsLab/HanlinShareSystemTests/HanlinShareSystemTests.swift"
tb=(A/"OriginalAudit/Readset"/testPath).read_bytes()
names=re.findall(rb"\bfunc (test[A-Za-z0-9_]+)\s*\(",tb)
assert len(names)==11 and len(set(names))==11
assert tb==git(HAN,"show",base+":"+testPath)==git(HAN,"show",old+":"+testPath)
report={"schemaVersion":1,"scope":"independent source/evidence only; no original code/helper/tests/native executed","owner":"/root/shortcuts_source","checkedAtUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"proposal":desc(A/"MANIFEST.json"),"payloadCount":len(rows),"payloadBytes":payloadBytes,"completeMembershipAndModes":True,"originCount":len(originChecks),"origins":originChecks,"selectedOriginalReadsetCount":len(selectedOriginalChecks),"selectedOriginalReadset":selectedOriginalChecks,"archives":archiveChecks,"wholeReversals":reversals,"basePackageEquality":{"from":old,"to":base,"sha256":sha(git(HAN,"show",base+":"+pkg))},"historicalAppReversal":{"insertions":3,"wholeBytesEqualCurrentSDK":True,"currentSDKCommit":ap["currentSDKCommit"],"currentSHA256":sha(aug),"actualAppEdit":False},"vectors":vc,"originalUI":{"path":testPath,"bytes":len(tb),"sha256":sha(tb),"methodCount":len(names),"methods":[n.decode() for n in names],"equalAt79033And0ea":True,"newCandidateExecution":"NOT_RUN"},"reviewerResource":{"memoryLimitBytes":128*1024**2,"maxRSSKiB":resource.getrusage(resource.RUSAGE_SELF).ru_maxrss,"newArchiveCopies":0},"actualOperationalFreezePending":True}
E.mkdir(exist_ok=False)
out=(json.dumps(report,indent=2,sort_keys=True)+"\n").encode()
with (E/"PROPOSAL-CHECKS.json").open("xb") as f:f.write(out)
print(json.dumps({"path":str(E/"PROPOSAL-CHECKS.json"),"bytes":len(out),"sha256":sha(out),"payloadCount":len(rows),"payloadBytes":payloadBytes,"origins":len(originChecks),"selectedOriginalReadset":len(selectedOriginalChecks),"archives":archiveChecks,"reversals":reversals,"vectorCounts":[{"name":r["name"],"rows":r["rowCount"],"hits":[x["path"] for x in r["intersection"]]} for r in vc],"uiMethods":len(names),"memory":report["reviewerResource"]}))
