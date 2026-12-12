import os,sys,json,stat,hashlib,time,datetime,signal,resource,socket
from pathlib import Path
started=time.monotonic()
signal.signal(signal.SIGALRM,lambda *_: (_ for _ in ()).throw(TimeoutError("bounded read-only custody deadline")))
signal.alarm(30)
resource.setrlimit(resource.RLIMIT_AS,(128*1024*1024,128*1024*1024))
ROOT=Path("/dev/shm/shortcuts-live-activity-types-3be487f3-01")
assert os.getuid()==999 and str(ROOT.resolve())==str(ROOT)
rst=ROOT.lstat();assert stat.S_ISDIR(rst.st_mode) and rst.st_uid==999 and stat.S_IMODE(rst.st_mode)==0o700
inputs=json.loads(sys.argv[1])
assert inputs["rootBasename"]==ROOT.name and inputs["fixedBase"]=="a2244476f5633f3972fe569c6705160839985d19"
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def identity(s):
 return dict(device=s.st_dev,inode=s.st_ino,uid=s.st_uid,gid=s.st_gid,mode=stat.S_IMODE(s.st_mode),nlink=s.st_nlink,bytes=s.st_size,mtimeNS=str(s.st_mtime_ns),ctimeNS=str(s.st_ctime_ns))
def read_exact(path,size,sha):
 p=Path(path);assert p.is_relative_to(ROOT) and str(p.resolve())==str(p)
 pre=p.lstat();assert stat.S_ISREG(pre.st_mode) and pre.st_uid==999 and pre.st_nlink==1 and pre.st_size==size and size<=1048576
 fd=os.open(p,os.O_RDONLY|os.O_NOFOLLOW)
 try:
  assert identity(os.fstat(fd))==identity(pre)
  with os.fdopen(fd,"rb",closefd=False) as stream:raw=stream.read(size+1)
  mid=os.fstat(fd)
 finally:os.close(fd)
 post=p.lstat()
 assert identity(pre)==identity(mid)==identity(post)
 assert len(raw)==size and hashlib.sha256(raw).hexdigest()==sha
 return raw,{"path":str(p),**identity(post),"sha256":sha,"gitBlob":hashlib.sha1(("blob "+str(size)+"\0").encode()+raw).hexdigest()}
raw,receipt_id=read_exact(ROOT/"RESULT.json",89749,"1904291c80b7bef68c67141e2f9b972c5eac4c203dc1fe383dfbc36838c2db59")
receipt=json.loads(raw)
assert receipt["status"]=="THREE_ORIGINAL_COMMANDS_COMPLETED_RAW_AND_GENERATED_REVIEW_REQUIRED"
assert receipt["pid"]==1554346 and receipt["pgid"]==1554346 and receipt["root"]==str(ROOT)
assert [r["returncode"] for r in receipt["runs"]]==[1,0,0]
known=[1554346,1554347,1554348,1554357,1554358,1554359,1554486,1554487,1554488,1554548]
assert [op["pid"] for op in receipt["operations"]]==known[1:]
assert all(op["pgid"]==op["pid"] for op in receipt["operations"])
def processes():
 found=[];unreadable_own=[];other_unreadable=0;count=0
 for item in os.scandir("/proc"):
  if not item.name.isdigit():continue
  count+=1;assert count<=32768
  pid=int(item.name)
  try:
   text=Path(item.path,"stat").read_text();parts=text[text.rfind(")")+2:].split();pg=int(parts[2])
   if pid in known or pg in known:found.append({"pid":pid,"pgid":pg,"state":parts[0]})
  except FileNotFoundError:continue
  except PermissionError:
   try:uid=os.stat(item.path).st_uid
   except FileNotFoundError:continue
   if uid==999:unreadable_own.append(pid)
   else:other_unreadable+=1
 return {"atUTC":now(),"knownPIDs":known,"knownPGIDs":known,"found":found,"unreadableOwnUID":unreadable_own,"otherUIDUnreadableCount":other_unreadable,"knownScopeAbsent":not found and not unreadable_own,"arbitraryDescendantsClaim":False}
first=processes();assert first["knownScopeAbsent"]
time.sleep(.25)
second=processes();assert second["knownScopeAbsent"]
logs=[]
for op in receipt["operations"]:
 for key in ("stdout","stderr"):
  row=op[key];buf,ident=read_exact(row["path"],row["bytes"],row["sha256"])
  assert row["textIsComplete"] and buf.decode("utf-8")==row["text"]
  logs.append(ident)
assert len(logs)==18 and len({r["path"] for r in logs})==18
generated={r["path"]:r for r in receipt["candidateGeneratedOutputs"]}
assert set(generated)==set(inputs["outputs"]) and len(generated)==10
arms={}
for role in ("baseline","candidate"):
 work=ROOT/role;expected={}
 for row in inputs["rows"]:
  value=row[role]
  if role=="candidate" and row["path"] in generated:value=generated[row["path"]]
  expected[row["path"]]=value
 assert len(expected)==29
 observed=[];directories=[]
 for base,dirs,files in os.walk(work,followlinks=False):
  assert str(Path(base).resolve())==str(Path(base))
  for name in dirs:
   q=Path(base,name);ss=q.lstat();assert stat.S_ISDIR(ss.st_mode) and ss.st_uid==999
   directories.append(str(q.relative_to(work)))
  for name in files:
   q=Path(base,name);rel=str(q.relative_to(work));assert rel in expected
   spec=expected[rel];buf,ident=read_exact(q,spec["bytes"],spec["sha256"])
   assert ident["gitBlob"]==spec["gitBlob"] and ident["mode"]==0o644
   if role=="candidate" and rel in generated:assert buf.decode("utf-8")==generated[rel]["content"]
   observed.append(ident)
 assert len(observed)==29 and {str(Path(x["path"]).relative_to(work)) for x in observed}==set(expected)
 allowed_dirs=set()
 for rel in expected:
  q=Path(rel).parent
  while str(q)!=".":allowed_dirs.add(str(q));q=q.parent
 assert set(directories)==allowed_dirs
 arms[role]={"files":len(observed),"bytes":sum(x["bytes"] for x in observed),"noExtraFilesOrDirectories":True,"identities":observed}
event_raw,event_id=read_exact(ROOT/"EVENTS.jsonl",4228,"778b9dbfa4e9ba163f85ea64e7bf339e3490c10e05aa843bcc335b1a16db6394")
assert len(event_raw.splitlines())==19
changed=sum(1 for row in inputs["rows"] if row["path"] in generated and generated[row["path"]]["gitBlob"]!=row["candidate"]["gitBlob"])
assert changed==9
assert set(os.listdir(ROOT))=={"baseline","candidate","logs","tmp","RESULT.json","EVENTS.jsonl"}
assert set(os.listdir(ROOT/"logs"))=={Path(x["path"]).name for x in logs}
assert set(os.listdir(ROOT/"tmp"))=={"baseline","candidate"}
assert not os.listdir(ROOT/"tmp"/"baseline") and not os.listdir(ROOT/"tmp"/"candidate")
again,receipt_after=read_exact(ROOT/"RESULT.json",89749,receipt_id["sha256"]);assert again==raw and receipt_after==receipt_id
closure={"schemaVersion":1,"kind":"ORIGINAL_NATIVESCRIPT_ACTUAL_READ_ONLY_KNOWN_SCOPE_CLOSURE","status":"KNOWN_SCOPE_CLOSED_AND_ACTUAL_FILES_VERIFIED","sourceCommit":inputs["fixedBase"],"jobID":"job_2ef49f51ff5f","observerPID":os.getpid(),"observerUID":os.getuid(),"hostname":socket.gethostname(),"resultIdentity":receipt_id,"knownPIDAndPGObservations":[first,second],"knownScopeClosed":True,"logFiles":logs,"originalEventsIdentity":event_id,"originalEventsLines":19,"sourceArms":arms,"generatedOutputFiles":10,"generatedChangedFiles":9,"unchangedGeneratedPackage":inputs["unchangedGeneratedPackage"],"generatedContentsMatchedEmbeddedReceipt":True,"tmpDirectoriesEmpty":True,"resultStableBeforeAfter":True,"testExecutionRepeated":False,"nativeAcceptance":False,"writesPerformed":0,"signalsSent":0,"arbitraryDescendantsClaim":False,"observerOwnIndependentClosureClaim":False,"elapsedSeconds":time.monotonic()-started,"finishedAtUTC":now()}
print(json.dumps({"closure":closure,"rawResultUTF8":raw.decode("utf-8")},ensure_ascii=False,separators=(",",":")))
