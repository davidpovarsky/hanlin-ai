# Existing 21656231 SSH/SCP transport with unchanged 9370 run_owned on Mac.
# Root binds one fresh peer document; this source-only diagnostic is not dispatched here.
from pathlib import Path
import subprocess,os,signal,time,json,hashlib,datetime,sys
BASE=Path(__file__).resolve().parent
SOURCE_BINDING=json.loads((BASE/'SOURCE-BINDING.json').read_text())
assert len(sys.argv)==2
peer_path=Path(sys.argv[1]);peer_bytes=peer_path.read_bytes();peer=json.loads(peer_bytes)
assert peer['bound'] is True and peer['owner']=='agent-0e80c0871bea4a80bdf397acc3a9c03c'
assert peer['createdAtUnix']<=time.time()<=peer['startByUnix']<=peer['createdAtUnix']+120
assert peer['RAMGiB']>=0 and peer['NEWBytes']>=0 and peer['ownerDispositionReferences']
EV=BASE/'actual-dispatch-01';EV.mkdir(exist_ok=False)
started=time.monotonic();deadline=started+120
HOST='scaleway-mac'
R='/Users/m1/builds/hanlin-reviewed-mediab318-5d1c1ec6'
INPUT=R+'/original59-debug-metadata-diagnostic-01-inputs'
OUT=R+'/original59-debug-metadata-diagnostic-01'
def sha(p):return hashlib.sha256(Path(p).read_bytes()).hexdigest()
def utc():return datetime.datetime.now(datetime.timezone.utc).isoformat()
result={'status':'FAILED','startedAt':utc(),'commands':[],'remoteInput':INPUT,'remoteOutput':OUT,
 'MacWholeUpperSeconds':120,'originalMacActiveSeconds':90,'MacCurrentAllocationReturned':False}
def call(args,label,budget,data=None):
 remaining=min(budget,deadline-time.monotonic()-5);assert remaining>0,'Original finite transport window exhausted'
 p=subprocess.Popen(args,stdin=subprocess.PIPE if data is not None else subprocess.DEVNULL,stdout=subprocess.PIPE,stderr=subprocess.PIPE,start_new_session=True)
 item={'label':label,'pid':p.pid,'pgid':os.getpgid(p.pid),'timeout':remaining};assert item['pgid']==p.pid
 try:out,err=p.communicate(data,timeout=remaining)
 except subprocess.TimeoutExpired:
  if p.poll() is None and os.getpgid(p.pid)==p.pid:os.killpg(p.pid,signal.SIGTERM)
  try:out,err=p.communicate(timeout=2)
  except subprocess.TimeoutExpired:
   if p.poll() is None and os.getpgid(p.pid)==p.pid:os.killpg(p.pid,signal.SIGKILL)
   out,err=p.communicate(timeout=2)
  item['timedOut']=True
 (EV/(label+'.stdout')).write_bytes(out);(EV/(label+'.stderr')).write_bytes(err)
 item['returncode']=p.returncode;item['reaped']=p.poll() is not None
 try:os.killpg(p.pid,0);item['groupAbsent']=False
 except ProcessLookupError:item['groupAbsent']=True
 result['commands'].append(item)
 assert p.returncode==0 and not item.get('timedOut') and item['groupAbsent'],item
 return out.decode()
def ssh(code,label,budget):
 return call(['sudo','-n','-u','d_povarsky','--','ssh','-oBatchMode=yes','-oConnectTimeout=5',HOST,'/opt/homebrew/bin/python3.12','-'],label,budget,code.encode())
try:
 for name in ['CAPTURE-DEBUG-TEMPLATE.py','PHYSICAL-CLOSURE-TEMPLATE.py','INPUTS.json']:
  assert sha(BASE/name)==SOURCE_BINDING['files'][name]['sha256'],name
 controller=(BASE/'CAPTURE-DEBUG-TEMPLATE.py').read_text()
 token="PEER_EXPECTED_SHA='BIND_ACTUAL_CURRENT_PEER_SHA256'"
 assert controller.count(token)==1
 controller=controller.replace(token,"PEER_EXPECTED_SHA="+repr(hashlib.sha256(peer_bytes).hexdigest()))
 (EV/'CAPTURE-DEBUG.py').write_text(controller)
 (EV/'PHYSICAL-CLOSURE.py').write_bytes((BASE/'PHYSICAL-CLOSURE-TEMPLATE.py').read_bytes())
 (EV/'CURRENT-PEER-BINDING.json').write_bytes(peer_bytes)
 im=json.loads((BASE/'INPUTS.json').read_text())
 files=[BASE/'INPUTS.json',EV/'CAPTURE-DEBUG.py',EV/'PHYSICAL-CLOSURE.py',EV/'CURRENT-PEER-BINDING.json']
 for name,row in im['files'].items():
  p=BASE/'inputs'/name;assert sha(p)==row['sha256'] and p.stat().st_size==row['bytes'];files.append(p)
 for proof in SOURCE_BINDING['priorFailureReceipts']:
  p=Path(proof['path']);assert p.is_file() and sha(p)==proof['sha256']
 hashes={p.name:{'sha256':sha(p),'bytes':p.stat().st_size} for p in files}
 result['stagedFiles']=hashes;result['peerSHA256']=hashlib.sha256(peer_bytes).hexdigest()
 # Only a fresh, owner-held control directory is staged. No product/source path is overwritten.
 bootstrap="from pathlib import Path\nimport os,fcntl\nr=Path("+repr(R)+");p=Path("+repr(INPUT)+")\nassert os.getuid()==501 and os.uname().nodename=='109bcd84-6a7a-475f-9c53-0cf427912d04'\nassert r.is_dir() and not r.is_symlink() and r.stat().st_uid==501\nassert not p.exists() and not Path("+repr(OUT)+").exists()\nwith (r/'operation.lock').open('r+') as f:\n fcntl.flock(f,fcntl.LOCK_EX|fcntl.LOCK_NB)\n p.mkdir()\n"
 ssh(bootstrap,'stage-owner-directory',10)
 call(['sudo','-n','-u','d_povarsky','--','scp','-oBatchMode=yes','-oConnectTimeout=5']+[str(p) for p in files]+[HOST+':'+INPUT+'/'],'copy-exact-small-controls',20)
 # One SSH call runs the real controller, reaps it, binds its ACTUAL result hash,
 # and immediately invokes the independent closer even after operation failure.
 # No human/model turn or separate re-dispatch occurs between those phases.
 sequence="INPUT="+repr(INPUT)+"\nOUT="+repr(OUT)+"\nHASHES="+repr(hashes)+"\nDEADLINE="+repr(time.time()+max(0,deadline-time.monotonic()-5))+"\n"+r'''
from pathlib import Path
import os,json,time,hashlib,importlib.util,sys
sys.dont_write_bytecode=True
i=Path(INPUT);e=Path(OUT)
def sha(p):return hashlib.sha256(Path(p).read_bytes()).hexdigest()
assert os.getuid()==501 and os.uname().nodename=='109bcd84-6a7a-475f-9c53-0cf427912d04'
for name,row in HASHES.items():
 p=i/name;assert p.is_file() and not p.is_symlink() and p.parent==i
 assert p.stat().st_size==row['bytes'] and sha(p)==row['sha256'],name
helper=i/'original-9370-native-helper.py'
assert sha(helper)=='9370af21f7bbac148251b9bc305e36c9846ea3e0ba1a201e56e4f061cf6167fa'
spec=importlib.util.spec_from_file_location('original_sequential_custody',helper)
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
ce=i/'sequential-custody';ce.mkdir()
m.EV=ce;m.PHASE='original-debug-metadata-controller'
env=dict(m.ENV,ORIGINAL_METADATA_WHOLE_DEADLINE=str(DEADLINE))
sequence={'status':'FAILED','controllerSHA256':sha(i/'CAPTURE-DEBUG.py'),'closerSHA256':sha(i/'PHYSICAL-CLOSURE.py'),'wholeDeadlineEpoch':DEADLINE,'physicalReturnQualified':False}
try:
 remaining=DEADLINE-time.time();assert remaining>90,'Actual post-staging time must cover source work, original cleanup and a usable closer interval'
 controller_upper=min(60,remaining-60)
 sequence['actualRemainingAtControllerEntrySeconds']=remaining
 sequence['controllerUpperSeconds']=controller_upper
 sequence['closerReservedSeconds']=60
 rc,closed=m.run_owned(['/opt/homebrew/bin/python3.12',str(i/'CAPTURE-DEBUG.py')],i.parent,env,timeout=controller_upper,phase='debug-metadata-controller')
 sequence['controllerReturnCode']=rc;sequence['controllerClosure']=closed
except BaseException as error:
 sequence['controllerError']=repr(error)
# Resource return may be qualified after a failed operation, but never invented
# when the real RESULT or independent close proof is missing.
if (e/'RESULT.json').is_file() and DEADLINE>time.time():
 try:
  actual_sha=sha(e/'RESULT.json');sequence['resultSHA256']=actual_sha
  rc,closed=m.run_owned(['/opt/homebrew/bin/python3.12',str(i/'PHYSICAL-CLOSURE.py'),actual_sha],i.parent,env,timeout=min(60,DEADLINE-time.time()),phase='independent-physical-closure')
  sequence['physicalReturnCode']=rc;sequence['physicalChildClosure']=closed
  assert rc==0 and closed['ownedGroupClosed']
  full=json.loads((e/'PHYSICAL-CLOSURE.json').read_text())
  assert full['closed'] and full['resultSHA256']==actual_sha
  sequence.update(status='PHYSICAL_RETURN_VERIFIED',physicalReturnQualified=True,physicalSHA256=sha(e/'PHYSICAL-CLOSURE.json'),physicalPath=str(e/'PHYSICAL-CLOSURE.json'),captureSucceeded=full['captureSucceeded'],freeDiskBytes=full['freeDiskBytes'])
 except BaseException as error:sequence['physicalError']=repr(error)
(ce/'SEQUENCE-RESULT.json').write_text(json.dumps(sequence,indent=2)+'\n')
print(json.dumps(sequence),flush=True)
raise SystemExit(0 if sequence['physicalReturnQualified'] else 1)
'''
 output=ssh(sequence,'capture-and-immediate-independent-closure',115)
 actual=json.loads(output.splitlines()[-1]);result['remoteSequence']=actual
 assert actual['physicalReturnQualified']
 result['status']='PHYSICAL_RETURN_VERIFIED'
 result['MacCurrentAllocationReturned']=True
 result['captureSucceeded']=actual['captureSucceeded']
except BaseException as error:result['error']=repr(error)
finally:
 result.update(finishedAt=utc(),seconds=time.monotonic()-started,
  transportChildrenAllReaped=all(x['reaped'] and x['groupAbsent'] for x in result['commands']))
 (EV/'DISPATCH-RESULT.json').write_text(json.dumps(result,indent=2)+'\n')
 print(json.dumps(result),flush=True)
raise SystemExit(0 if result['MacCurrentAllocationReturned'] else 1)
