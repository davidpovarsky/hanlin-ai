from pathlib import Path
import hashlib,json,os,stat,subprocess,re,datetime,resource
E=Path("/mnt/development/projects/evidence/hanlin-shortcuts-request-file-3be487f3/result-reader-task-cancellation-source01/immutable01")
out=Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/peer-result-reader-task-cancellation-source01")
mfraw=(E/"MANIFEST.json").read_bytes();assert hashlib.sha256(mfraw).hexdigest()=="693d0eecd173d34d8b708ef207b965d81b8ac6e2e89419295d4e4b93b8c16c9e"
mf=json.loads(mfraw);declared=mf["files"];verified=[]
for row in declared:
 p=E/row["path"];pre=p.lstat();assert stat.S_ISREG(pre.st_mode) and not p.is_symlink()
 b=p.read_bytes();post=p.lstat()
 assert (pre.st_dev,pre.st_ino,pre.st_size,pre.st_mtime_ns,pre.st_mode)==(post.st_dev,post.st_ino,post.st_size,post.st_mtime_ns,post.st_mode)
 assert len(b)==row["bytes"] and hashlib.sha256(b).hexdigest()==row["sha256"] and stat.S_IMODE(pre.st_mode)==row["mode"]
 verified.append(dict(row,stableRead=True))
physical={p.relative_to(E).as_posix() for p in E.rglob("*") if p.is_file() or p.is_symlink()}
assert physical=={r["path"] for r in declared}|{"MANIFEST.json"}
assert len(declared)==30 and sum(r["bytes"] for r in declared)==720192
target="Packages/HanlinPlatform/Tests/HanlinScriptExtensionsTests/HanlinGetInvocationResultTests.swift"
old=(E/"Original"/target).read_bytes();new=(E/"Source"/target).read_bytes();ins=(E/"TEST-METHOD-INSERTION.swift").read_bytes()
assert len(old)==11525 and len(new)==13732 and len(ins)==2207
assert new.count(ins)==1 and new.replace(ins,b"",1)==old
oldNames=re.findall(rb"\bfunc\s+(\w+)\s*\(",old)
newNames=re.findall(rb"\bfunc\s+(\w+)\s*\(",new)
added=b"preCancelledReaderTaskPreservesBothInvocationsAndAllowsAnExactRetry"
assert [x for x in newNames if x!=added]==oldNames and newNames.count(added)==1
assert len(oldNames)==10 and len(newNames)==11
assert old.count(b"@Test")==7 and new.count(b"@Test")==8
assert ins.count(b"try HanlinInvocationResultFile.read(selectedID, from: store)")==1
assert ins.index(b"withUnsafeCurrentTask { $0?.cancel() }") < ins.index(b"#expect(Task.isCancelled)") < ins.index(b"try HanlinInvocationResultFile.read(selectedID, from: store)")
assert b"Task.sleep" not in ins and b"Task.detached" not in ins
rev=json.loads((E/"REVERSE-OPERATIONS.json").read_bytes())
assert rev["oldSHA256"]==hashlib.sha256(old).hexdigest() and rev["newSHA256"]==hashlib.sha256(new).hexdigest()
assert rev["literalSHA256"]==hashlib.sha256(ins).hexdigest() and rev["occurrences"]==1 and rev["restoredBytes"]==len(old)
membership=[]
for name,count,sha in (
 ("A2UI-837.json",837,"5ee48eaa35c325a789e1205d887468d282265b7e1bf9632c1b82b20921a2e08b"),
 ("A2UI-AUTHORED14.json",14,"818268e6f1db7757d9e0bfb5329bf89894be8245f910901c145951d3cca237a4"),
 ("SDK-CURRENT44.json",44,"e8917a48f7abba35b5e25c5210b64563f14873a8f2c4126a50e6070e9c132bae")):
 raw=(E/"Membership"/name).read_bytes();j=json.loads(raw)
 assert hashlib.sha256(raw).hexdigest()==sha
 paths=[r["path"] for r in j["files"]]
 assert len(paths)==count and len(set(paths))==count and target not in paths
 membership.append({"path":"Membership/"+name,"sha256":sha,"rowCount":count,"targetPresent":False})
repo=mf["worktree"];base=mf["base"];env=os.environ.copy();env["GIT_OPTIONAL_LOCKS"]="0";calls=[]
def git(args,input=None):
 p=subprocess.run(["git","-C",repo]+args,input=input,stdout=subprocess.PIPE,stderr=subprocess.PIPE,env=env,timeout=10)
 calls.append({"argv":["git","-C",repo]+args,"returncode":p.returncode,"stdoutSHA256":hashlib.sha256(p.stdout).hexdigest(),"stdoutBytes":len(p.stdout),"stderr":p.stderr.decode(errors="replace")})
 assert p.returncode==0,calls[-1]
 return p.stdout
assert git(["rev-parse","HEAD"]).decode().strip()==base
branch=git(["symbolic-ref","--short","HEAD"]).decode().strip();assert branch==mf["branch"]
gitPaths=[target]+[r["path"][len("Readset/"):] for r in declared if r["path"].startswith("Readset/")]
assert len(gitPaths)==6
entries={}
for rec in git(["ls-tree","-z",base,"--"]+gitPaths).split(b"\0"):
 if not rec:continue
 meta,path=rec.split(b"\t",1);mode,kind,oid=meta.decode().split();entries[path.decode()]={"mode":mode,"kind":kind,"blob":oid}
assert set(entries)==set(gitPaths)
batch=git(["cat-file","--batch"],("".join(base+":"+p+"\n" for p in gitPaths)).encode())
pos=0;gitRows=[]
for path in gitPaths:
 end=batch.index(b"\n",pos);oid,kind,sz=batch[pos:end].decode().split();n=int(sz);b=batch[end+1:end+1+n]
 assert kind=="blob" and batch[end+1+n:end+2+n]==b"\n"
 pos=end+2+n
 expected=(E/("Original" if path==target else "Readset")/path).read_bytes()
 assert b==expected and entries[path]=={"mode":"100644","kind":"blob","blob":oid}
 gitRows.append({"path":path,"gitMode":"100644","gitBlob":oid,"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest(),"fullGitBytesExact":True})
assert pos==len(batch)
live=Path(repo)/target;ls=live.lstat();assert live.read_bytes()==new and stat.S_ISREG(ls.st_mode)
diff=git(["diff","--no-ext-diff","--binary","--",target]);assert diff==(E/"PRODUCT.patch").read_bytes()
changed=git(["diff","--name-only","HEAD","--"]).decode().splitlines();assert changed==[target]
staged=git(["diff","--cached","--name-only","--"]).decode().splitlines();assert staged==[]
others=git(["ls-files","--others","--exclude-standard","--"]).decode().splitlines();assert others==[]
foot=json.loads((E/"RESOURCE-FOOTPRINT.json").read_bytes());act=foot["actualSetup"]
assert act["childrenMaxRSSBytes"]==76890112 and foot["initialMetadataForecast"]["transientRAMBytes"]==67108864
assert foot["actualChildOverForecastBytes"]==act["childrenMaxRSSBytes"]-67108864==9781248
checks={"schema":"INDEPENDENT_READER_CANCELLATION_STATIC_CHECKS_1","utc":datetime.datetime.now(datetime.timezone.utc).isoformat(),"scope":"Byte/Git/text checks only; no Swift parser/compiler/test/helper/native execution","authorManifestSHA256":hashlib.sha256(mfraw).hexdigest(),"verifiedRows":verified,"payloadCount":len(verified),"payloadBytes":sum(r["bytes"] for r in verified),"wholeFileReverse":{"oldBytes":len(old),"candidateBytes":len(new),"insertionBytes":len(ins),"insertionSHA256":hashlib.sha256(ins).hexdigest(),"occurrences":1,"restoredSHA256":hashlib.sha256(old).hexdigest(),"allOriginalBytesAndOrderPreserved":True},"functionNames":{"old":[x.decode() for x in oldNames],"current":[x.decode() for x in newNames],"originalTestMethods":7,"newTestMethods":1,"currentTestMethods":8,"originalHelpers":3,"originalExpandedCases":14,"currentExpandedCases":15,"countsAreAuthoredNotExecuted":True},"membership":membership,"base":base,"branch":branch,"sixOriginalGitRows":gitRows,"liveCandidate":{"path":str(live),"bytes":ls.st_size,"sha256":hashlib.sha256(new).hexdigest(),"physicalMode":stat.S_IMODE(ls.st_mode),"gitMode":"100644","uid":ls.st_uid,"nlink":ls.st_nlink},"changedPaths":changed,"stagedPaths":staged,"untrackedPaths":others,"livePatchExact":True,"observedAuthorMetadataOverage":{"initialForecastRAMBytes":67108864,"observedGitChildMaxRSSBytes":76890112,"overageBytes":9781248,"retainedWithoutRelabeling":True,"nativeOrHeavyGateRun":False},"reviewerOperations":calls,"reviewerMaxRSSBytes":resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024,"reviewerChildrenMaxRSSBytes":resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss*1024,"Swift":"NOT_RUN","native":"NOT_RUN"}
out.mkdir(parents=True,exist_ok=False)
b=(json.dumps(checks,ensure_ascii=False,indent=2)+"\n").encode()
p=out/"INDEPENDENT-CHECKS.json"
with p.open("xb") as f:f.write(b)
os.chmod(p,0o644);assert p.read_bytes()==b
print(json.dumps({"path":str(p),"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest(),"payloadsVerified":30,"bytesVerified":720192,"wholeOriginal11525Exact":True,"sixGitBodiesExact":True,"liveOnePathDiffExact":True,"memberships":[False,False,False],"authorOverageBytes":9781248,"reviewerMaxRSSBytes":checks["reviewerMaxRSSBytes"],"reviewerChildrenMaxRSSBytes":checks["reviewerChildrenMaxRSSBytes"]}))
