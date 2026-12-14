from pathlib import Path
import json,sys,hashlib,datetime,subprocess,shlex,shutil
items=json.loads(sys.argv[1]);results=[]
def sha(p):
 h=hashlib.sha256()
 with p.open('rb') as f:
  for b in iter(lambda:f.read(8*1024*1024),b''):h.update(b)
 return h.hexdigest()
for x in items:
 p=Path(x['path']); assert p.is_file() and not p.is_symlink()
 got={'bytes':p.stat().st_size,'sha256':sha(p)}
 results.append({**x,'observed':got,'verified':got=={'bytes':x['bytes'],'sha256':x['sha256']}})
 assert results[-1]['verified'],x['name']
processes=[]
for line in subprocess.check_output(['ps','-axo','pid=,ppid=,command='],text=True).splitlines():
 parts=line.strip().split(None,2)
 if len(parts)<3:continue
 try:argv=shlex.split(parts[2])
 except ValueError:continue
 helper='/Users/m1/.local/bin/archive-object.py' in argv
 rclone=bool(argv) and Path(argv[0]).name=='rclone' and any('hanlin-linux/conv-ff770f81/' in a for a in argv[1:])
 if helper or rclone:processes.append({'pid':int(parts[0]),'ppid':int(parts[1]),'command':parts[2]})
receipt={'schemaVersion':1,'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'status':'CLOSED_WITH_PARTIAL_REMOTE_RETENTION','objects':results,'archiveProcessesObserved':processes,'hostFreeBytes':shutil.disk_usage('/System/Volumes/Data').free,'archiveOperationPerformed':False,'sourceDeletionPerformed':False,'inspectorOffloadExplicitRestoreVerified':True,'fiveObjectBatch':'STOPPED_FIRST_PUT_403_ZERO_ACCEPTED_UPLOADS_OR_RESTORES','vmmOffload':'NOT_ATTEMPTED_AFTER_403'}
assert not processes,'Owned archive process still observed'
out=Path('/Users/m1/builds/hanlin-linux-archive-recovery-ff770f81/recovery-closeout.json')
with out.open('x') as f:f.write(json.dumps(receipt,indent=2)+'\n')
print(json.dumps(receipt,indent=2))
