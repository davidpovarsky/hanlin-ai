from pathlib import Path
from owned_workers import read_rows,owned_output
import os,sys,json,subprocess,datetime,re,time
root=Path(sys.argv[1]).resolve()
group=int(sys.argv[2]) if len(sys.argv)>2 else None
assert str(root)=="/Users/m1/builds/hanlin-rich-state-7e906-3be487f3/native-reuse-attempt01"
# Fixed-size, nonblocking diagnostic events only; measurement errors and deadlines are unchanged.
probe_started=time.clock_gettime(time.CLOCK_MONOTONIC)
diagnostic_events=0;diagnostic_dropped=0;diagnostic_sink_error=None
try:os.set_blocking(2,False)
except OSError as error:diagnostic_sink_error=type(error).__name__+":"+str(error.errno)
def progress(component,event):
 global diagnostic_events,diagnostic_dropped,diagnostic_sink_error
 diagnostic_events+=1
 record={"component":component,"event":event,"elapsedSeconds":round(time.clock_gettime(time.CLOCK_MONOTONIC)-probe_started,6)}
 data=(json.dumps(record,separators=(",",":"))+"\n").encode()
 if diagnostic_events>24 or len(data)>256 or diagnostic_sink_error is not None:
  diagnostic_dropped+=1;return
 try:
  if os.write(2,data)!=len(data):diagnostic_dropped+=1
 except BlockingIOError:diagnostic_dropped+=1
 except OSError as error:
  diagnostic_dropped+=1;diagnostic_sink_error=type(error).__name__+":"+str(error.errno)
allocated=0;files=0;disappeared=0
progress("own_allocation","start")
def traversal_error(error):
 global disappeared
 if isinstance(error,FileNotFoundError):disappeared+=1
 else:raise error
for current,dirs,names in os.walk(root,followlinks=False,onerror=traversal_error):
 for name in dirs+names:
  try:s=(Path(current)/name).lstat()
  except FileNotFoundError:disappeared+=1;continue
  allocated+=s.st_blocks*512;files+=1
progress("own_allocation","returned")
def get(argv,label):
 progress(label,"start")
 p=subprocess.run(argv,text=True,capture_output=True,timeout=1)
 if p.returncode:raise RuntimeError(str(argv)+":"+p.stderr)
 progress(label,"returned")
 return p.stdout
progress("statvfs","start")
stat=os.statvfs(root)
progress("statvfs","returned")
pressure=int(get(["/usr/sbin/sysctl","-n","kern.memorystatus_vm_pressure_level"],"memory_pressure").strip())
swap=get(["/usr/sbin/sysctl","-n","vm.swapusage"],"swap_usage").strip()
vm=get(["/usr/bin/vm_stat"],"vm_stat")
out={"utc":datetime.datetime.now(datetime.timezone.utc).isoformat(),"ownAllocatedBytes":allocated,"ownFiles":files,"concurrentDisappearedEntries":disappeared,"freeBytes":stat.f_bavail*stat.f_frsize,"pressure":pressure,"swap":swap,"swapouts":int(re.search(r"Swapouts:\s+(\d+)",vm).group(1)),"pageSize":int(re.search(r"page size of (\d+)",vm).group(1)),"vmStat":vm}
uid=os.getuid()
limit=int(get(["/usr/sbin/sysctl","-n","kern.maxprocperuid"],"uid_process_limit").strip())
progress("process_identity_snapshot","start")
process_rows=read_rows()
progress("process_identity_snapshot","returned")
global_limit=int(get(["/usr/sbin/sysctl","-n","kern.maxproc"],"global_process_limit").strip())
owned_uid=0;group_rss=0;group_pids=[];compiler_pids=[];union_rss=0
progress("owned_process_classification","start")
for row in process_rows:
 pid,pgid,puid,rss=row["pid"],row["pgid"],row["uid"],row["rssBytes"]
 if puid==uid:owned_uid+=1
 in_group=group is not None and pgid==group
 compiler=owned_output(row,root)
 if in_group:
  if puid!=uid:raise RuntimeError("Owned group UID mismatch")
  group_rss+=rss;group_pids.append(pid)
 if compiler:compiler_pids.append(pid)
 if in_group or compiler:union_rss+=rss
progress("owned_process_classification","returned")
def pages(label):
 match=re.search(re.escape(label)+r":\s+(\d+)",vm)
 if not match:raise RuntimeError("Missing vm_stat field: "+label)
 return int(match.group(1))
out.update({"uid":uid,"uidProcesses":owned_uid,"uidProcessLimit":limit,"uidProcessHeadroom":limit-owned_uid,"ownGroupID":group,"ownGroupRSSBytes":group_rss,"ownGroupPIDs":group_pids,"availablePagesEstimateBytes":(pages("Pages free")+pages("Pages inactive"))*out["pageSize"],"globalProcesses":len(process_rows),"globalProcessLimit":global_limit,"globalProcessHeadroom":global_limit-len(process_rows),"observedOwnCompilerPIDs":compiler_pids,"observedOwnCompilerAndGroupRSSBytes":union_rss,"groupRSSScope":"Own process group plus exact compiler executable/UID/own-output matches, counted once. Shared build services excluded; global memory/swap guards retained."})
progress("complete","returned")
out.update({"probeDiagnosticEvents":diagnostic_events,"probeDiagnosticDroppedEvents":diagnostic_dropped,"probeDiagnosticSinkError":diagnostic_sink_error,"processCountsPolicy":"Diagnostic observations only; no count/headroom admission predicates."})
print(json.dumps(out),flush=True)
