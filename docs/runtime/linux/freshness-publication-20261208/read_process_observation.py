from datetime import datetime,timezone
from pathlib import Path
import json,subprocess,hashlib,socket
argv=["/bin/ps","-axww","-o","pid=,ppid=,lstart=,comm="]
p=subprocess.run(argv,capture_output=True,text=True,timeout=10);assert p.returncode==0 and len(p.stdout)<2*1024**2
names={"codex","agy","opencode","cezar","xcodebuild","swift-build","swift-test","swift-frontend","clang","clang++"}
rows=[]; all_pids=set()
for line in p.stdout.splitlines():
 parts=line.split(None,7)
 if len(parts)!=8:continue
 pid,ppid=int(parts[0]),int(parts[1]);all_pids.add(pid);comm=parts[7]
 if Path(comm).name in names or pid in (92631,92633):
  rows.append({"pid":pid,"ppid":ppid,"start":" ".join(parts[2:7]),"comm":comm,"rawRow":line})
primary=[r for r in rows if Path(r["comm"]).name in {"codex","agy","opencode","cezar","xcodebuild","swift-build","swift-test"} or r["pid"] in (92631,92633)]
cwd=[]
for row in primary[:8]:
 args=["/usr/sbin/lsof","-a","-p",str(row["pid"]),"-d","cwd","-Fn"]
 q=subprocess.run(args,capture_output=True,text=True,timeout=3)
 cwd.append({"pid":row["pid"],"argv":args,"exitCode":q.returncode,"stdout":q.stdout,"stderr":q.stderr})
counts={}
for row in rows:counts[Path(row["comm"]).name]=counts.get(Path(row["comm"]).name,0)+1
out={"observedUTC":datetime.now(timezone.utc).isoformat(),"hostname":socket.gethostname(),"argv":argv,"exitCode":p.returncode,"rawTableBytes":len(p.stdout.encode()),"rawTableSHA256":hashlib.sha256(p.stdout.encode()).hexdigest(),"selection":"Exact executable basename allowlist plus previously reported92631/92633; command arguments and environment not collected","matchingCounts":counts,"selectedPrimaryRows":primary[:8],"omittedPrimaryCount":max(0,len(primary)-8),"cwdObservations":cwd,"previousReportedReleasePIDsPresent":{str(pid):pid in all_pids for pid in (92631,92633)},"scope":"Point-in-time process-name/cwd observation only; no signal, device probe, build/test, lease change or global inactivity assertion"}
print(json.dumps(out,sort_keys=True))
