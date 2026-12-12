from pathlib import Path
import os,sys,json,hashlib,stat,fcntl,subprocess,time,datetime
assert os.getuid()==501 and os.uname().nodename=="109bcd84-6a7a-475f-9c53-0cf427912d04"
E=Path("/Users/m1/builds/notebook-miniapp-close-010da439/nativekit16-known-inputs-qualification-01")
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def meta(p):
 try:s=p.lstat()
 except FileNotFoundError:return {"path":str(p),"exists":False}
 return {"path":str(p),"exists":True,"mode":stat.S_IMODE(s.st_mode),"uid":s.st_uid,"gid":s.st_gid,"dev":s.st_dev,"ino":s.st_ino,"bytes":s.st_size,"allocatedBytes":s.st_blocks*512,"symlink":stat.S_ISLNK(s.st_mode),"directory":stat.S_ISDIR(s.st_mode)}
raw={n:(E/n).read_bytes() for n in ("ENTRY.json","RESULT.json","PHYSICAL-CLOSURE.json")}
entry=json.loads(raw["ENTRY.json"]);result=json.loads(raw["RESULT.json"])
assert entry["pid"]==entry["pgid"]==result["pid"]==result["pgid"]==48921
assert entry["scriptSHA256"]=="b8388550cdd2a91dc4474752c487b37d5068ea703aa079223eed9607dba8838d"
assert result["commands"]==[] and result["normalLocksReleased"] is True and result["allStartedChildrenReaped"] is True
assert "capacity" not in result
deadline=time.monotonic()+10
record={"startedAt":now(),"supplementPID":os.getpid(),"supplementPGID":os.getpgrp(),"status":"PHYSICAL_RETURN_NOT_PROVEN","qualificationStatus":result["status"],"qualificationSucceeded":False,"sourceCacheProductsCapacityRead":"NOT_ENTERED","samples":[],"resultSHA256":hashlib.sha256(raw["RESULT.json"]).hexdigest(),"originalFailedCloserSHA256":hashlib.sha256(raw["PHYSICAL-CLOSURE.json"]).hexdigest(),"locks":[]}
held=[]
try:
 for old in entry["lockMetadata"]:
  p=Path(old["path"]);current=meta(p);assert current==old,(old,current)
  record["locks"].append(current)
  if current["exists"]:
   assert p.is_file() and not p.is_symlink()
   f=p.open("rb")
   try:fcntl.flock(f,fcntl.LOCK_EX|fcntl.LOCK_NB)
   except BaseException:f.close();raise
   held.append(f)
 for i in range(2):
  assert deadline-time.monotonic()>3
  ps=subprocess.run(["/bin/ps","-axo","pid=,pgid=,command="],capture_output=True,text=True,timeout=2)
  assert ps.returncode==0
  matched=[]
  for line in ps.stdout.splitlines():
   parts=line.strip().split(None,2)
   if len(parts)<3:continue
   pid,pgid=int(parts[0]),int(parts[1]);command=parts[2]
   if pid==48921 or pgid==48921 or str(E/"qualify_original_inputs.py") in command:
    matched.append({"pid":pid,"pgid":pgid,"command":command})
  record["samples"].append({"at":now(),"matched":matched})
  assert not matched
  if i==0:time.sleep(1)
 record["existingLocksAvailable"]=True
 record["allOriginalLocksPresent"]=False
 record["absentLocks"]=[x["path"] for x in record["locks"] if not x["exists"]]
 assert len(record["absentLocks"])==2
 record["status"]="OWNED_READ_PHYSICALLY_CLOSED_AFTER_PRE_READ_REFUSAL"
finally:
 for f in reversed(held):f.close()
 record["normalLocksReleased"]=True
 record["endedAt"]=now()
 assert not (E/"PHYSICAL-REFUSAL-SUPPLEMENT.json").exists()
 (E/"PHYSICAL-REFUSAL-SUPPLEMENT.json").write_text(json.dumps(record,indent=2)+"\n")
print(json.dumps({"record":record,"nativeRaw":{n:b.decode() for n,b in raw.items()},"supplementSHA256":hashlib.sha256((E/"PHYSICAL-REFUSAL-SUPPLEMENT.json").read_bytes()).hexdigest()}),flush=True)
