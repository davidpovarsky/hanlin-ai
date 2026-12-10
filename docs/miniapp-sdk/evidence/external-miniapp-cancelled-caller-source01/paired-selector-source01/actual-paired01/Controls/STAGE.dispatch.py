import os,sys,pathlib,hashlib,json,datetime,shutil
E=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/share-caller-paired-selector-qualification02")
def write_new(p,b):
 assert p.is_absolute() and E in p.parents
 p.parent.mkdir(parents=True,exist_ok=True)
 fd=os.open(p,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o644)
 with os.fdopen(fd,'wb') as f:f.write(b)
 assert p.read_bytes()==b
assert len(sys.argv)==1
assert E.resolve()==E and E.is_dir()
assert not os.environ.get('PYTHONPATH') and not os.environ.get('PYTHONHOME')
assert os.environ.get('PYTHONDONTWRITEBYTECODE')=='1'
assert hashlib.sha256((E/'STAGE.py').read_bytes()).hexdigest()=="190a57bc48eaad3492d4b2b5294168c6056b3270ea3180501b5077918f9ca129"
assert hashlib.sha256((E/'ROOT-STAGE-AUTHORITY.json').read_bytes()).hexdigest()=="452de611939d01bc0d7a2c20d59ea8a2f9ca7b237e6748bb6ac07a19c4bb771c"
assert hashlib.sha256((E/'RUNTIME-NOTICE.json').read_bytes()).hexdigest()=="f9bee880770d0aef492ece753fa1414cd0abd00cdbe987f7c6b16169a4440c2f"
assert datetime.datetime.now(datetime.timezone.utc)<datetime.datetime.fromisoformat('2026-12-10T18:40:00+00:00')
mem=int(next(l.split()[1] for l in pathlib.Path('/proc/meminfo').read_text().splitlines() if l.startswith('MemAvailable:')))*1024
free=shutil.disk_usage(E).free
assert free>=7660476826 and mem>=6710886400,(free,mem)
assert free>=5368709120 and mem>=1073741824
record={'schemaVersion':1,'kind':'ORIGINAL_SAME_PID_STAGE_LAUNCH_CUSTODY','pid':os.getpid(),'pgid':os.getpgrp(),'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'stageSHA256':"190a57bc48eaad3492d4b2b5294168c6056b3270ea3180501b5077918f9ca129",'authoritySHA256':"452de611939d01bc0d7a2c20d59ea8a2f9ca7b237e6748bb6ac07a19c4bb771c",'runtimeNotice':"msg-bf16c51ce23144e59c3e69d208cc44ae",'freeBytes':free,'memAvailableBytes':mem,'stageOuterSeconds':180,'twoOriginalFetchSeconds':20,'testsExecuted':False,'noNewInheritedGoAddressSpaceCap':True}
write_new(E/'STAGE-LAUNCH.json',(json.dumps(record,indent=2)+'\n').encode())
os.execv('/usr/bin/python3',['/usr/bin/python3','-B',str(E/'STAGE.py'),'stage',str(E/'ROOT-STAGE-AUTHORITY.json'),str(E/'RUNTIME-NOTICE.json')])
