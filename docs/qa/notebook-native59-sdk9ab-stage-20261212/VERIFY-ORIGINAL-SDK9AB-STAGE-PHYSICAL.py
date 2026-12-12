REMOTE_SOURCE="from pathlib import Path\nimport os,hashlib,json,fcntl,importlib.util,time,datetime,shutil,stat\nroot=Path('/Users/m1/builds/notebook-hanlin-app9ab-5d1c1ec6')\nassert os.getuid()==501 and os.uname().nodename=='b9c3396a-d75c-4700-870e-9cb7387c97ae'\nassert stat.S_ISDIR(root.lstat().st_mode),'Source-stage root is not a real directory'\nhelper=Path('/Users/m1/builds/hanlin-reviewed-mediab318-5d1c1ec6/retire-closed-native11-7d8-mac2-ui12ad-01-control/run_uikit4.py')\nassert hashlib.sha256(helper.read_bytes()).hexdigest()=='6fd1f74ed5a78111368e8f1d8d15ebb58bf5f98a951faf5f4e1142b55c8a85ff'\nspec=importlib.util.spec_from_file_location('original_stage_physical_identity',helper);m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)\nassert stage['state']=='PASS_EXACT_ORIGINAL_SDK9AB_STAGING'\nassert stage['remoteInput']==str(root)\nassert all(x['returncode']==0 and x['reaped'] and x['groupAbsent'] and not x.get('timedOut') for x in stage['commands'])\nassert len(stage['commands'])==3\nentry=json.loads((root/'SOURCE-STAGE-ENTRY.json').read_text())\nverified=json.loads((root/'SOURCE-STAGING.json').read_text())\nassert entry==stage['admission'] and verified==stage['verification']\nassert verified['state']=='PASS_ORIGINAL_SOURCE_STAGING' and verified['originalInstallNotStarted'] is True\nidentities=[entry['stageIdentity'],verified['verifyIdentity']]\nassert all(i['pid']==i['pgid'] and i['pid']>1 for i in identities)\nassert len({i['pid'] for i in identities})==2\nsamples=[]\nfor index in range(2):\n remaining=[]\n for identity in identities:\n  current=m.process_identity(identity['pid'])\n  group=m.group_exists(identity['pgid'])\n  if current is not None or group:remaining.append({'expected':identity,'current':current,'privateGroupExists':group})\n samples.append({'at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'remaining':remaining})\n if index==0:time.sleep(1.0)\nassert all(not x['remaining'] for x in samples),samples\nlock_path=root/'operation.lock'\nassert stat.S_ISREG(lock_path.lstat().st_mode),'Source-stage operation lock is not a real file'\nwith lock_path.open('r+') as lock:\n fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)\n manifest_path=root/'INTAKE-MEMBERS.json'\n assert hashlib.sha256(manifest_path.read_bytes()).hexdigest()=='4b91d7a18e2964581a0a4e4b670db7f12364926a964be48c3e7e34442d16bb10'\n manifest=json.loads(manifest_path.read_text())\n assert manifest['packetSHA256']=='c4d6c80e6c6dfafdc8cd58c4bea56a990e15d0fdd8c694349cac49fe0155acd2'\n for name,mode in manifest['directories'].items():\n  details=(root/name).lstat()\n  assert stat.S_ISDIR(details.st_mode) and stat.S_IMODE(details.st_mode)==mode,name\n for name,item in manifest['files'].items():\n  path=root/name;details=path.lstat()\n  assert stat.S_ISREG(details.st_mode) and stat.S_IMODE(details.st_mode)==item['mode'],name\n  assert details.st_size==item['bytes'] and hashlib.sha256(path.read_bytes()).hexdigest()==item['sha256'],name\n assert not (root/'Vendor/HanlinSDK').exists()\n assert hashlib.sha256((root/'ORIGINAL-INSTALL-CONTROLLER9AB.py').read_bytes()).hexdigest()=='1d2f12c98ef569679682b0779bec0f775bd119ebd97a39e7b59d968280fb2cf2'\n assert hashlib.sha256((root/'ORIGINAL-SDK9AB-SOURCE.tar.gz').read_bytes()).hexdigest()==manifest['packetSHA256']\n fcntl.flock(lock,fcntl.LOCK_UN)\nphysical={'at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'state':'PHYSICAL_FULL_ORIGINAL_SOURCE_STAGE','sourceRevision':manifest['sourceRevision'],'stageResultSHA256':stage_sha,'samples':samples,'recordedPIDs':[x['pid'] for x in identities],'recordedPrivatePGIDs':[x['pgid'] for x in identities],'threeOriginalGCPTransportChildrenClosed':True,'normalOwnLockFree':True,'sourceFilesPreserved':len(manifest['files']),'directoriesPreserved':len(manifest['directories']),'originalInstallerNotStarted':True,'returnedRAMGiB':.25,'returnedNEWReservationGiB':.25,'retainedSourceAllocationBytes':verified['newAllocatedBytes'],'freeBytes':shutil.disk_usage('/System/Volumes/Data').free,'noSignals':True,'noAutomaticSuccessor':True,'nativeAcceptance':False}\np=root/'SOURCE-STAGE-PHYSICAL-FULL.json';assert not p.exists();p.write_text(json.dumps(physical,indent=2)+'\\n')\nprint(json.dumps({'physical':physical,'physicalSHA256':hashlib.sha256(p.read_bytes()).hexdigest(),'path':str(p)}))\n"
from pathlib import Path
import json,hashlib,subprocess,os,time,signal
BASE=Path('/mnt/development/projects/evidence/notebook-hanlin58a-union10-host-5d1c1ec6/native59-original-sdk9ab-install-01')
EV=BASE/'original-stage9ab-01'
result={'commands':[]};deadline=time.monotonic()+40
def call(args,label,budget,data=None):
    remaining=min(budget,deadline-time.monotonic()-15)
    assert remaining>0,"Original staging whole budget exhausted"
    p=subprocess.Popen(args,stdin=subprocess.PIPE if data is not None else subprocess.DEVNULL,stdout=subprocess.PIPE,stderr=subprocess.PIPE,start_new_session=True)
    item={"label":label,"pid":p.pid,"pgid":os.getpgid(p.pid),"timeout":remaining}
    assert item["pgid"]==p.pid
    try:
        out,err=p.communicate(data,timeout=remaining)
    except subprocess.TimeoutExpired:
        if p.poll() is None and os.getpgid(p.pid)==p.pid:
            os.killpg(p.pid,signal.SIGTERM)
        try: out,err=p.communicate(timeout=5)
        except subprocess.TimeoutExpired:
            if p.poll() is None and os.getpgid(p.pid)==p.pid:os.killpg(p.pid,signal.SIGKILL)
            out,err=p.communicate(timeout=5)
        item["timedOut"]=True
    (EV/(label+".stdout")).write_bytes(out);(EV/(label+".stderr")).write_bytes(err)
    item["returncode"]=p.returncode;item["reaped"]=p.poll() is not None
    try:os.killpg(p.pid,0);item["groupAbsent"]=False
    except ProcessLookupError:item["groupAbsent"]=True
    result["commands"].append(item)
    assert p.returncode==0 and not item.get("timedOut") and item["groupAbsent"],item
    return out.decode()
p=EV/'RESULT.json';raw=p.read_bytes();stage=json.loads(raw)
assert stage['state']=='PASS_EXACT_ORIGINAL_SDK9AB_STAGING'
assert hashlib.sha256((BASE/'RUN-ORIGINAL-SDK9AB-STAGE.py').read_bytes()).hexdigest()=='7f74beca80cef26a4327a0cff816b46a8a8c73b63cb623fa08ff017bc50cbf05'
for index in range(2):
 for item in stage['commands']:
  try:os.kill(item['pid'],0);alive=True
  except ProcessLookupError:alive=False
  try:os.killpg(item['pgid'],0);group=True
  except ProcessLookupError:group=False
  assert not alive and not group,item
 if index==0:time.sleep(1.0)
code='stage=json.loads('+repr(json.dumps(stage))+')\nstage_sha='+repr(hashlib.sha256(raw).hexdigest())+'\n'+REMOTE_SOURCE
out=call(['sudo','-n','-u','ubuntu','--','ssh','-oBatchMode=yes','-oConnectTimeout=5','scaleway-mac-2','/opt/homebrew/bin/python3.12','-'],'stage-physical-reader',25,('import json\n'+code).encode())
v=json.loads(out);(EV/'PHYSICAL-RETURN.json').write_text(json.dumps(v,indent=2)+'\n')
print(json.dumps({'readerTransport':result['commands'][0],**v}))
