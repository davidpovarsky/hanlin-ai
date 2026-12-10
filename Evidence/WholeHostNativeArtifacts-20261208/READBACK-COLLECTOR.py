from pathlib import Path
import os,json,hashlib,stat,base64,gzip,datetime,errno
root=Path("/Users/m1/builds/hanlin-response-wholehost-47b3-3be487f3");phase=root/"execution-artifacts01";control=root/"controller-artifacts01"
states=[]
for kind in ["PID","PGID"]:
 try:
  (os.kill if kind=="PID" else os.killpg)(8528,0);state="PRESENT"
 except OSError as e:state="ABSENT_ESRCH" if e.errno==errno.ESRCH else "INDETERMINATE_"+str(e.errno)
 states.append({"kind":kind,"id":8528,"state":state})
assert all(x["state"]=="ABSENT_ESRCH" for x in states)
files=[];omitted=[]
def take(p,rel):
 assert p.is_file() and not p.is_symlink(),str(p)
 b=p.read_bytes();s=p.stat()
 row={"path":rel,"sourcePath":str(p),"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest(),"mode":stat.S_IMODE(s.st_mode)}
 files.append({**row,"base64":base64.b64encode(b).decode()})
def omit(p):
 b=p.read_bytes();s=p.stat();omitted.append({"path":str(p),"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest(),"mode":stat.S_IMODE(s.st_mode),"reason":"Raw NUL-delimited full index retained on Mac; exact before/after hashes and original full source verification are in immutable custody. No claim of GCP transfer."})
for p in sorted(phase.iterdir()):
 assert p.name!="private-phase-spec.json","private environment must be absent"
 if p.name in {"03-before-index.stdout","08-after-index.stdout"}:omit(p)
 else:take(p,"Native/"+p.name)
for name in ["install_artifacts.py","run_artifacts.py","phase_guard.py","resource_probe.py","RUN_CONFIG.json","SOURCE-UPDATE02-ACCEPTANCE.json"]:
 take(control/name,"Control/"+name)
for name in ["MATERIALIZATION.json","MATERIALIZATION-INDEPENDENT-CLOSURE.json"]:
 take(control/name,"Stage/"+name)
for name in ["RESULT.json","RUN_CONFIG.previous.json"]:
 take(control/"activation-install01"/name,"Activation/"+name)
take(root/"source/.hanlin-sdk/native-artifacts-installed.json","Installed/native-artifacts-installed.json")
selection={"schema":1,"atUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"owner":"/root/shortcuts_source","sourceCommit":"85f65dcc13da3810dc8bd59d1b9fc8ecc9afd005","selectionObserverPID":os.getpid(),"selectionObserverPGID":os.getpgid(0),"priorClosureObserver":states,"files":[{k:v for k,v in x.items() if k!="base64"} for x in files],"omitted":omitted,"noInstallerOrVerifierRerun":True,"noSourceMutation":True,"noCrossAccountTransferRetry":True}
payload={"files":files,"selection":selection};raw=json.dumps(payload,separators=(",",":")).encode();compressed=gzip.compress(raw,mtime=0)
print(json.dumps({"payloadFiles":len(files),"payloadBytes":sum(x["bytes"] for x in files),"omitted":omitted,"gzipBytes":len(compressed),"gzipSHA256":hashlib.sha256(compressed).hexdigest(),"base64":base64.b64encode(compressed).decode(),"observerPID":os.getpid(),"observerPGID":os.getpgid(0)}))
