from pathlib import Path
from owned_workers import read_rows,owned_output
import os,sys,json,subprocess,datetime,re,hashlib,uuid
root=Path(sys.argv[1]).resolve()
group=int(sys.argv[2]) if len(sys.argv)>2 and sys.argv[2]!="none" else None
assert str(root)=="/Users/m1/builds/hanlin-rich-state-7e906-3be487f3/native-reuse-attempt01"
allocated=0;files=0;disappeared=0
def traversal_error(error):
 global disappeared
 if isinstance(error,FileNotFoundError):disappeared+=1
 else:raise error
for current,dirs,names in os.walk(root,followlinks=False,onerror=traversal_error):
 for name in dirs+names:
  try:s=(Path(current)/name).lstat()
  except FileNotFoundError:disappeared+=1;continue
  allocated+=s.st_blocks*512;files+=1

device_allocated=0
if len(sys.argv)>3:
 device_id=sys.argv[3]
 assert len(sys.argv)==5 and str(uuid.UUID(device_id)).upper()==device_id
 ownership=root/"dedicated-device-bootstrap01/CREATED-DEVICE.json"
 assert ownership.is_file() and not ownership.is_symlink() and ownership.stat().st_size<16384
 raw=ownership.read_bytes();assert hashlib.sha256(raw).hexdigest()==sys.argv[4]
 record=json.loads(raw)
 assert record["owner"]=="/root/presentation_sdk" and record["sourceCommit"]=="7e906e280cf60ff4ddb4121aca8b480706fa3727"
 assert record["udid"]==device_id and record["name"]=="Hanlin-Lower19-7e906-3be487f3-20261208-01"
 assert record["runtime"]=="com.apple.CoreSimulator.SimRuntime.iOS-27-2" and record["deviceType"]=="com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro"
 assert record["createGroupState"]=="ABSENT_ESRCH" and record["oldDeviceAcceptanceInherited"] is False
 device_root=Path("/Users/m1/Library/Developer/CoreSimulator/Devices")/device_id
 assert device_root.is_dir() and not device_root.is_symlink()
 device_allocated=0
 for current,dirs,names in os.walk(device_root,followlinks=False,onerror=traversal_error):
  for name in dirs+names:
   try:s=(Path(current)/name).lstat()
   except FileNotFoundError:disappeared+=1;continue
   device_allocated+=s.st_blocks*512

def get(argv):
 p=subprocess.run(argv,text=True,capture_output=True,timeout=1)
 if p.returncode:raise RuntimeError(str(argv)+":"+p.stderr)
 return p.stdout
stat=os.statvfs(root)
pressure=int(get(["/usr/sbin/sysctl","-n","kern.memorystatus_vm_pressure_level"]).strip())
swap=get(["/usr/sbin/sysctl","-n","vm.swapusage"]).strip()
vm=get(["/usr/bin/vm_stat"])
out={"utc":datetime.datetime.now(datetime.timezone.utc).isoformat(),"ownAllocatedBytes":allocated,"deviceAllocatedBytes":device_allocated,"ownFiles":files,"concurrentDisappearedEntries":disappeared,"freeBytes":stat.f_bavail*stat.f_frsize,"pressure":pressure,"swap":swap,"swapouts":int(re.search(r"Swapouts:\s+(\d+)",vm).group(1)),"pageSize":int(re.search(r"page size of (\d+)",vm).group(1)),"vmStat":vm}
uid=os.getuid()
limit=int(get(["/usr/sbin/sysctl","-n","kern.maxprocperuid"]).strip())
process_rows=read_rows()
global_limit=int(get(["/usr/sbin/sysctl","-n","kern.maxproc"]).strip())
owned_uid=0;group_rss=0;group_pids=[];compiler_pids=[];union_rss=0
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
def pages(label):
 match=re.search(re.escape(label)+r":\s+(\d+)",vm)
 if not match:raise RuntimeError("Missing vm_stat field: "+label)
 return int(match.group(1))
out.update({"uid":uid,"uidProcesses":owned_uid,"uidProcessLimit":limit,"uidProcessHeadroom":limit-owned_uid,"ownGroupID":group,"ownGroupRSSBytes":group_rss,"ownGroupPIDs":group_pids,"availablePagesEstimateBytes":(pages("Pages free")+pages("Pages inactive"))*out["pageSize"],"globalProcesses":len(process_rows),"globalProcessLimit":global_limit,"globalProcessHeadroom":global_limit-len(process_rows),"observedOwnCompilerPIDs":compiler_pids,"observedOwnCompilerAndGroupRSSBytes":union_rss,"groupRSSScope":"Own process group plus exact compiler executable/UID/own-output matches, counted once. Shared build services excluded; global memory/swap guards retained."})
print(json.dumps(out),flush=True)
