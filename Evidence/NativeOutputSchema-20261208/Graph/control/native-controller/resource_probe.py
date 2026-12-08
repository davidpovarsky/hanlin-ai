from pathlib import Path
import os,sys,json,subprocess,datetime,re
root=Path(sys.argv[1]).resolve()
assert str(root)=="/Users/m1/builds/shortcuts-schema-manifests-61d240f8-3be487f3"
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
def get(argv):
 p=subprocess.run(argv,text=True,capture_output=True,timeout=1)
 if p.returncode:raise RuntimeError(str(argv)+":"+p.stderr)
 return p.stdout
stat=os.statvfs(root)
pressure=int(get(["/usr/sbin/sysctl","-n","kern.memorystatus_vm_pressure_level"]).strip())
swap=get(["/usr/sbin/sysctl","-n","vm.swapusage"]).strip()
vm=get(["/usr/bin/vm_stat"])
out={"utc":datetime.datetime.now(datetime.timezone.utc).isoformat(),"ownAllocatedBytes":allocated,"ownFiles":files,"concurrentDisappearedEntries":disappeared,"freeBytes":stat.f_bavail*stat.f_frsize,"pressure":pressure,"swap":swap,"swapouts":int(re.search(r"Swapouts:\s+(\d+)",vm).group(1)),"pageSize":int(re.search(r"page size of (\d+)",vm).group(1)),"vmStat":vm}
out["availablePageEstimateBytes"]=sum(int(re.search(re.escape(k)+r":\s+(\d+)",vm).group(1)) for k in ["Pages free","Pages inactive","Pages speculative"])*out["pageSize"]
print(json.dumps(out),flush=True)
