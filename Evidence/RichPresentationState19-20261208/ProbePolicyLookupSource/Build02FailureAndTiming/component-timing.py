from pathlib import Path
import os,sys,subprocess,time,signal,json,hashlib,datetime,importlib.util
root=Path("/Users/m1/builds/hanlin-rich-state-7e906-3be487f3/native-reuse-attempt01")
source=root/"controller-build02"/"owned_workers.py"
assert hashlib.sha256(source.read_bytes()).hexdigest()=="a76808abb1c4b418d4aef4336b28239a49e46b7633e1c1d090c98a503e76212d"
spec=importlib.util.spec_from_file_location("timed_original_owned_workers",source)
workers=importlib.util.module_from_spec(spec);spec.loader.exec_module(workers)
clock=lambda:time.clock_gettime(time.CLOCK_MONOTONIC)
class StageDeadline(Exception): pass
def deadline(signum,frame): raise StageDeadline("bounded component exceeded its observation budget")
signal.signal(signal.SIGALRM,deadline)
records=[]
def observe(name,fn,budget=2):
 start=clock();signal.setitimer(signal.ITIMER_REAL,budget)
 try: value=fn();r={"name":name,"elapsedSeconds":clock()-start,"status":"RETURNED","value":value}
 except Exception as e:r={"name":name,"elapsedSeconds":clock()-start,"status":"ERROR","errorType":type(e).__name__,"error":str(e)}
 finally:signal.setitimer(signal.ITIMER_REAL,0)
 records.append(r);print(json.dumps(r),flush=True);return r
print(json.dumps({"observation":"READ_ONLY_COMPONENT_TIMING_NOT_BUILD_ADMISSION","utc":datetime.datetime.now(datetime.timezone.utc).isoformat(),"pid":os.getpid(),"sourceSHA256":hashlib.sha256(source.read_bytes()).hexdigest(),"root":str(root)}),flush=True)
def allocation():
 allocated=files=disappeared=0
 def traversal_error(error):
  nonlocal disappeared
  if isinstance(error,FileNotFoundError):disappeared+=1
  else:raise error
 for current,dirs,names in os.walk(root,followlinks=False,onerror=traversal_error):
  for name in dirs+names:
   try:s=(Path(current)/name).lstat()
   except FileNotFoundError:disappeared+=1;continue
   allocated+=s.st_blocks*512;files+=1
 return {"allocatedBytes":allocated,"entries":files,"disappeared":disappeared}
observe("exact_own_allocation_traversal",allocation,4)
observe("statvfs",lambda:{"freeBytes":os.statvfs(root).f_bavail*os.statvfs(root).f_frsize},1)
def command(argv):
 p=subprocess.run(argv,text=True,capture_output=True,timeout=1)
 if p.returncode:raise RuntimeError(str(argv)+":"+p.stderr)
 return {"stdoutBytes":len(p.stdout.encode()),"stdout":p.stdout.strip() if argv[0].endswith("sysctl") else "vm_stat retained in original probe; timing only"}
for name,argv in [
 ("sysctl_pressure",["/usr/sbin/sysctl","-n","kern.memorystatus_vm_pressure_level"]),
 ("sysctl_swap",["/usr/sbin/sysctl","-n","vm.swapusage"]),
 ("vm_stat",["/usr/bin/vm_stat"]),
 ("sysctl_maxprocperuid",["/usr/sbin/sysctl","-n","kern.maxprocperuid"]),
 ("sysctl_maxproc",["/usr/sbin/sysctl","-n","kern.maxproc"])]:
 observe(name,lambda argv=argv:command(argv),2)
rows=[]
def exact_rows():
 rows.extend(workers.read_rows())
 return {"processRows":len(rows),"sameUIDRows":sum(r["uid"]==os.getuid() for r in rows),"allArgvBytes":sum(len(r["command"].encode()) for r in rows),"sameUIDArgvBytes":sum(len(r["command"].encode()) for r in rows if r["uid"]==os.getuid())}
rr=observe("exact_ps_and_identity_parse",exact_rows,2)
processed=0
def ownership():
 global processed
 matches=[]
 for row in rows:
  if workers.owned_output(row,root):matches.append({"pid":row["pid"],"pgid":row["pgid"],"rssBytes":row["rssBytes"]})
  processed+=1
 return {"processedRows":processed,"ownMatches":matches}
if rr["status"]=="RETURNED":
 observe("exact_owned_output_full_snapshot",ownership,4)
 print(json.dumps({"ownershipRowsProcessed":processed,"snapshotRows":len(rows)}),flush=True)
print(json.dumps({"complete":True,"nativeChildrenLaunched":0,"testsExecuted":0}),flush=True)
