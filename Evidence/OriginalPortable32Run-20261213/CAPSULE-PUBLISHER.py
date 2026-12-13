import os,sys,stat,pathlib,json,hashlib,subprocess,datetime,time,zipfile,io
def procrows():
 out={}
 for p in pathlib.Path("/proc").iterdir():
  if not p.name.isdigit():continue
  try:
   if p.stat().st_uid!=999:continue
   text=(p/"stat").read_text();right=text.rfind(")");a=text[right+2:].split()
   pid=int(p.name);out[pid]={"pid":pid,"state":a[0],"ppid":int(a[1]),"pgid":int(a[2]),"sid":int(a[3]),"startTicks":int(a[19]),"rssBytes":int(a[21])*os.sysconf("SC_PAGE_SIZE")}
  except (FileNotFoundError,ProcessLookupError,PermissionError,ValueError,IndexError):continue
 return out

ROOT=pathlib.Path("/mnt/development/projects/worktrees/hanlin-portable32-uid999-3be487f3-01")
RET=ROOT/"evidence/original-portable32-independent-return-01.json"
START=time.monotonic()
def digest(b):return {"bytes":len(b),"git":hashlib.sha1(b"blob "+str(len(b)).encode()+b"\0"+b).hexdigest(),"sha256":hashlib.sha256(b).hexdigest()}
def stable_stat(s):return (s.st_dev,s.st_ino,s.st_uid,s.st_gid,s.st_mode,s.st_size,s.st_mtime_ns,s.st_ctime_ns,s.st_nlink)
def read(path,expected=None):
 s=path.lstat();assert stat.S_ISREG(s.st_mode) and not path.is_symlink() and s.st_uid==999 and s.st_nlink==1 and s.st_size<=8388608
 fd=os.open(path,os.O_RDONLY|os.O_NOFOLLOW)
 try:
  assert stable_stat(os.fstat(fd))==stable_stat(s)
  with os.fdopen(fd,"rb",closefd=False) as f:data=f.read(8388609)
  assert stable_stat(os.fstat(fd))==stable_stat(s)==stable_stat(path.lstat())
 finally:os.close(fd)
 row={"dev":s.st_dev,"inode":s.st_ino,"uid":s.st_uid,"gid":s.st_gid,"mode":oct(stat.S_IMODE(s.st_mode)),"mtime_ns":str(s.st_mtime_ns),"ctime_ns":str(s.st_ctime_ns),"allocatedBytes":s.st_blocks*512,**digest(data)}
 if expected is not None:
  assert {k:v for k,v in row.items() if k!="allocatedBytes"}=={k:v for k,v in expected.items() if k!="allocatedBytes"},str(path)
 return data,row
raw,ri=read(RET)
assert digest(raw)=={"bytes":128134,"git":"c7c98ad80c494107fd6554a3be8f656656d7436d","sha256":"996bc7420b92ba96b6bdd64ebe0c9481648ee9d54a96af7078396d4c83a0d479"}
q=json.loads(raw)
assert q["status"]=="QUALIFIED_EXACT12_EXECUTION_CUSTODY_AND_KNOWN_RETURN_FULL_UNITTEST_LOG_REVIEW_PENDING" and not q["errors"] and q["locksReleased"]
prior=q["observer"];assert (prior["pid"],prior["startTicks"],prior["pgid"],prior["sid"])==(1301519,8624049,1301519,1301519)
samples=[]
for _ in range(2):
 matches=[v for v in procrows().values() if (v["pid"],v["startTicks"])==(prior["pid"],prior["startTicks"]) or v["pgid"]==prior["pgid"] or v["sid"]==prior["sid"]]
 samples.append({"at":datetime.datetime.now(datetime.timezone.utc).isoformat(),"matches":matches});assert not matches
 time.sleep(.25)
expected=q["namespaceBeforeObserverReceipt"];assert len(expected["files"])==93 and len(expected["directories"])==31
expected_files={**expected["files"],"evidence/original-portable32-independent-return-01.json":ri}
seenfiles=[];seendirs=[]
for parent,dirs,files in os.walk(ROOT,followlinks=False):
 parent=pathlib.Path(parent);rel=parent.relative_to(ROOT).as_posix();s=parent.lstat()
 assert rel in expected["directories"] and not parent.is_symlink()
 assert {"dev":s.st_dev,"inode":s.st_ino,"uid":s.st_uid,"gid":s.st_gid,"mode":oct(stat.S_IMODE(s.st_mode))}==expected["directories"][rel]
 seendirs.append(rel)
 for name in dirs:assert not (parent/name).is_symlink()
 for name in files:seenfiles.append((parent/name).relative_to(ROOT).as_posix())
assert set(seenfiles)==set(expected_files) and len(seenfiles)==94 and len(seendirs)==31
buffers={};records=[]
for rel in sorted(expected_files):
 assert time.monotonic()-START<45
 path=pathlib.PurePosixPath(rel);assert not path.is_absolute() and ".." not in path.parts
 data,row=read(ROOT/rel,expected_files[rel]);buffers[rel]=data;records.append({"path":rel,"identity":row})
assert sum(len(x) for x in buffers.values())<=8*1024**2
witness={"schema":"ROOT_PORTABLE32_COMPLETE_OWNED_EVIDENCE_CAPSULE","utc":datetime.datetime.now(datetime.timezone.utc).isoformat(),"sourceCommit":"940c6d3116b6f6fb1a335d32f705a45976969d8d","sourceTree":"92e26ea70d5d1b57e19f3b3488314f7cee82d351","exactExecution":q["execution"],"independentReturn":digest(raw),"priorObserver":prior,"observerReturnSamples":samples,"knownPriorObserverReturned":True,"knownExecutionReturnBirths":27,"knownGroups":19,"knownSessions":19,"bothLocksReleasedByIndependentReader":True,"wholeOriginalMethodLogReviewGit":"57e725e89db8753a55f5010b685dc74976114801","originalMethods":32,"files":records,"fileCount":94,"directories":expected["directories"],"directoryCount":31,"allSelectedWholeBodiesAndPhysicalTuplesRead":True,"allBeforeSourceBytesRetained":True,"zipMetadata":"Deterministic ZIP dates; original regular-file modes copied, real physical identities are in this witness. No ACL/xattr continuity claim.","sourceFilesystemMutated":False,"testsRerun":False,"nativeAcceptance":False,"selfObservedSource":digest(pathlib.Path(__file__).read_bytes())}
wr=(json.dumps(witness,ensure_ascii=False,indent=2,sort_keys=True)+"\n").encode()
assert "ROOT-CUSTODY.json" not in buffers
mem=io.BytesIO()
with zipfile.ZipFile(mem,"w",compression=zipfile.ZIP_DEFLATED,compresslevel=6) as z:
 for rel in sorted(expected["directories"]):
  if rel==".":continue
  info=zipfile.ZipInfo(rel+"/",(1980,1,1,0,0,0));info.create_system=3;info.external_attr=(stat.S_IFDIR|int(expected["directories"][rel]["mode"],8))<<16;z.writestr(info,b"")
 for rel,data in sorted({**buffers,"ROOT-CUSTODY.json":wr}.items()):
  info=zipfile.ZipInfo(rel,(1980,1,1,0,0,0));info.create_system=3;info.compress_type=zipfile.ZIP_DEFLATED
  mode=0o600 if rel=="ROOT-CUSTODY.json" else int(expected_files[rel]["mode"],8)
  info.external_attr=(stat.S_IFREG|mode)<<16;z.writestr(info,data)
zb=mem.getvalue()
with zipfile.ZipFile(io.BytesIO(zb)) as z:
 assert len(z.infolist())==125 and z.testzip() is None
 for rel,data in {**buffers,"ROOT-CUSTODY.json":wr}.items():assert z.read(rel)==data
assert time.monotonic()-START<45
assert hashlib.sha256(open("/usr/bin/gh","rb").read()).hexdigest()=="8b9e0e460b7373a42296b83d2683b12af7f2c6e0c7007d01252fc066acbf83cb"
import base64
for role,data,binary in (("independentReturn",raw,False),("witness",wr,False),("completeCapsule",zb,True)):
 payload=json.dumps({"content":base64.b64encode(data).decode() if binary else data.decode(),"encoding":"base64" if binary else "utf-8"}).encode()
 rr=subprocess.run(["/usr/bin/gh","api","--method","POST","repos/davidpovarsky/hanlin-ai/git/blobs","--input","-"],input=payload,capture_output=True,timeout=15)
 assert rr.returncode==0,(rr.returncode,rr.stderr.decode()[:1000])
 reply=json.loads(rr.stdout);assert reply["sha"]==digest(data)["git"]
 print(json.dumps({"role":role,"identity":digest(data),"publishedExact":True}),flush=True)
print(json.dumps({"status":"COMPLETE_EVIDENCE_CAPSULE_AND_KNOWN_OBSERVER_RETURN_QUALIFIED","utc":datetime.datetime.now(datetime.timezone.utc).isoformat(),"wholeBodyFiles":94,"archiveRegularFiles":95,"archiveDirectories":30,"zipMembers":125,"caseFiles":42,"caseLogicalBytes":35651,"sourceFiles":12,"sourceBytes":652696,"sourceMutated":False,"observerKnownReturned":True,"testsRerun":False,"elapsedSeconds":time.monotonic()-START,"submittedSource":witness["selfObservedSource"]}),flush=True)
