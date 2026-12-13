import os,sys,json,pathlib,hashlib,stat,datetime,time,fcntl,resource,base64
# Finite actual-stage field binding of the original01e76 reader; no product/test command.
if sys.flags.optimize!=0:raise RuntimeError("normal nonoptimized Python required")
INPUTS_GIT="01e83ba0dbfaebcf6915825a3d13363562b435e4"
INPUTS_TEXT=r'''{
  "schema": "hanlin-portable32-actual-materialization-return-reader-inputs.v1",
  "root": "/mnt/development/projects/worktrees/hanlin-portable32-uid999-3be487f3-01",
  "receipt": "evidence/materialization.json",
  "output": "evidence/materialization-independent-return-01.json",
  "wholeSeconds": 45,
  "providerSeconds": 60,
  "hardAddressSpaceBytes": 268435456,
  "receiptCapBytes": 8388608,
  "expectedReceipt": {
    "git": "d3f272bbedd4c69835dfe7d402e50459d374fd77",
    "bytes": 78666,
    "sha256": "84ec6be76ee60d7d544d2c1ddcf205da99ae09b07d0e2360047cefb36f30874d"
  },
  "expectedRoot": {
    "dev": 2049,
    "gid": 1003,
    "inode": 1332391,
    "mode": "0o2700",
    "uid": 999
  },
  "expectedEvidence": {
    "dev": 2049,
    "gid": 1003,
    "inode": 1332393,
    "mode": "0o2700",
    "uid": 999
  },
  "input": {
    "git": "2cc937e8c67bcda3f609d8289a6d16d81d125dbc",
    "bytes": 26752,
    "sha256": "2623e20931903b6ca54b8c28d5ceb16c4862d0daec9423d1f8a73492d74c3b6c"
  },
  "sourceClosure": {
    "path": "evidence/SOURCE-CLOSURE.json",
    "git": "181d02dad1b2b5171816ddae7209b4e330a7ab99",
    "bytes": 25387,
    "sha256": "3a41ca5eb76e90285e920c3f59292431ebd8fb6d1be8507024802ee21b17f40d"
  },
  "boundMaterializerGit": "33b02490685d54cc1b96a0628a57ef4670a1ca00",
  "reviewedMaterializerGit": "23f4fd94c81ee4f9a77d8f80ebe81de384e65dcb",
  "expectedController": {
    "pid": 1289239,
    "startTicks": 8505838,
    "pgid": 1289239,
    "sid": 1289239
  },
  "expectedTrackedChildren": 14,
  "expectedSourceFiles": 12,
  "expectedSourceBytes": 652696,
  "expectedSourceEntries": 24,
  "expectedFetches": 14,
  "expectedPhase": "portable32-materialization-01",
  "expectedStatus": "MATERIALIZED_EXACT12_PORTABLE32_NOT_RUN",
  "sourceCommit": "940c6d3116b6f6fb1a335d32f705a45976969d8d",
  "sourceTree": "92e26ea70d5d1b57e19f3b3488314f7cee82d351",
  "wholeNamespaceBytes": 67108864,
  "receiptReserveBytes": 8388608,
  "lockRelativePath": "evidence/materialization.lock",
  "firstCurrentPhysicalBoundaries": [
    "actual raw result file",
    "EXECUTION-INPUTS.json (old result recorded its hash but no complete physical tuple)",
    "materialization.lock"
  ],
  "limits": "Original finite reader, no child/Git/tool invocation. Actual provider/publisher and this reader's own return remain separate Root observations. Only one new exclusive observer receipt may be written."
}
'''
resource.setrlimit(resource.RLIMIT_AS,(268435456,268435456))
D=json.loads(INPUTS_TEXT);assert os.getuid()==os.geteuid()==999
ROOT=pathlib.Path(D['root']);SRC=ROOT/'source';EVID=ROOT/'evidence';OUT=ROOT/D['output']
start=time.monotonic();held=[];phase_qualified=False;phase_identity=None;ident=None
def digest(b):return {'bytes':len(b),'git':hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest(),'sha256':hashlib.sha256(b).hexdigest()}

def stable(v):return {k:x for k,x in v.items() if k!='allocatedBytes'}

def tick():assert time.monotonic()-start<D['wholeSeconds'],'bounded reader deadline'

def bounded_identity(p,maximum_bytes):
 try:
  s=p.lstat()
  if not stat.S_ISREG(s.st_mode) or p.is_symlink() or s.st_size>maximum_bytes:
   return {"capture":"NONREGULAR_SYMLINK_OR_OVERSIZED_RETAINED","bytes":s.st_size,"mode":oct(stat.S_IMODE(s.st_mode)),"uid":s.st_uid,"mtime_ns":str(s.st_mtime_ns),"ctime_ns":str(s.st_ctime_ns)}
  def stable_tuple(x):return (x.st_dev,x.st_ino,x.st_uid,x.st_gid,x.st_mode,x.st_size,x.st_mtime_ns,x.st_ctime_ns,x.st_blocks)
  fd=os.open(p,os.O_RDONLY|os.O_NOFOLLOW)
  with os.fdopen(fd,"rb") as f:
   opened=os.fstat(f.fileno())
   if stable_tuple(opened)!=stable_tuple(s):return {"capture":"CHANGED_BEFORE_OPEN_RETAINED"}
   b=f.read(maximum_bytes+1);after_fd=os.fstat(f.fileno())
  after_path=p.lstat()
  if len(b)>maximum_bytes or len(b)!=s.st_size or stable_tuple(s)!=stable_tuple(after_fd) or stable_tuple(s)!=stable_tuple(after_path):
   return {"capture":"CHANGED_DURING_BOUNDED_READ_OR_OVERSIZED_RETAINED","beforeBytes":s.st_size,"afterBytes":after_path.st_size,"capturedBytes":len(b)}
  return {"dev":s.st_dev,"inode":s.st_ino,"uid":s.st_uid,"gid":s.st_gid,"mode":oct(stat.S_IMODE(s.st_mode)),"mtime_ns":str(s.st_mtime_ns),"ctime_ns":str(s.st_ctime_ns),"allocatedBytes":s.st_blocks*512,**digest(b)}
 except (OSError,AssertionError) as exc:return {"capture":"UNAVAILABLE","error":type(exc).__name__+": "+str(exc)}

def procrows():
 out={}
 for p in pathlib.Path("/proc").iterdir():
  if not p.name.isdigit():continue
  try:
   if p.stat().st_uid!=999:continue
   text=(p/"stat").read_text();right=text.rfind(")");a=text[right+2:].split()
   pid=int(p.name);out[pid]={"pid":pid,"state":a[0],"ppid":int(a[1]),"pgid":int(a[2]),"sid":int(a[3]),"startTicks":int(a[19]),"rssBytes":int(a[21])*os.sysconf("SC_PAGE_SIZE")}
  except (FileNotFoundError,ProcessLookupError,PermissionError,ValueError,IndexError):continue
 return out

def directory_identity(path):
 s=path.lstat();assert stat.S_ISDIR(s.st_mode) and not path.is_symlink() and path.resolve()==path and s.st_uid==999
 return {"dev":s.st_dev,"inode":s.st_ino,"uid":s.st_uid,"gid":s.st_gid,"mode":oct(stat.S_IMODE(s.st_mode))}

def snapshot_tree(root,exclude=None):
 files={};directories={}
 for parent,dirs,names in os.walk(root,followlinks=False):
  parent=pathlib.Path(parent)
  if exclude is not None:dirs[:]=[x for x in dirs if parent/x!=exclude]
  directories[parent.relative_to(root).as_posix()]=directory_identity(parent)
  for name in dirs:
   directory_identity(parent/name)
  for name in sorted(names):
   assert len(files)<20000,"bounded owned snapshot exceeded"
   path=parent/name;rel=path.relative_to(root).as_posix()
   value=bounded_identity(path,134217728)
   assert "capture" not in value and value["uid"]==999 and path.lstat().st_nlink==1,"nonregular/foreign/unstable existing file: "+str(path)
   files[rel]=value
 return {"files":files,"directories":directories}

def filehash(p):
 h=hashlib.sha256()
 with p.open("rb") as f:
  for chunk in iter(lambda:f.read(1048576),b""):h.update(chunk)
 return h.hexdigest()

def allocated(root):
 total=0;seen=set()
 for parent,dirs,files in os.walk(root,followlinks=False):
  for name in [".",*dirs,*files]:
   p=pathlib.Path(parent) if name=="." else pathlib.Path(parent)/name
   try:s=p.lstat()
   except FileNotFoundError:continue
   key=(s.st_dev,s.st_ino)
   if key not in seen:total+=s.st_blocks*512;seen.add(key)
 return total

def executable_observation(path,expected_resolved,expected_sha,expected_bytes=None):
 p=pathlib.Path(path);rp=p.resolve();assert str(rp)==expected_resolved
 s=rp.stat();assert stat.S_ISREG(s.st_mode) and (expected_bytes is None or s.st_size==expected_bytes)
 sha=filehash(rp);e=rp.stat()
 first=(s.st_dev,s.st_ino,s.st_uid,s.st_gid,s.st_mode,s.st_size,s.st_mtime_ns,s.st_ctime_ns)
 second=(e.st_dev,e.st_ino,e.st_uid,e.st_gid,e.st_mode,e.st_size,e.st_mtime_ns,e.st_ctime_ns)
 assert first==second and str(p.resolve())==str(rp) and sha==expected_sha
 return {"path":str(p),"resolved":str(rp),"dev":s.st_dev,"inode":s.st_ino,"uid":s.st_uid,"gid":s.st_gid,"mode":oct(stat.S_IMODE(s.st_mode)),"bytes":s.st_size,"mtime_ns":str(s.st_mtime_ns),"ctime_ns":str(s.st_ctime_ns),"sha256":sha}

def selected_python_observation():
 expected=python_expected;p=pathlib.Path(expected["requested"])
 assert sys.version==expected["version"] and tuple(sys.version_info[:3])==(3,12,3) and sys.flags.optimize==0
 assert pathlib.Path(sys.executable).resolve(strict=True)==pathlib.Path(expected["resolved"]) and os.access(p,os.X_OK)
 link=p.lstat();physical=p.resolve(strict=True).stat()
 for name,value in expected["link"].items():assert getattr(link,name)==value,"selected Python link tuple changed:"+name
 for name,value in expected["physical"].items():assert getattr(physical,name)==value,"selected Python binary tuple changed:"+name
 observation=executable_observation(expected["requested"],expected["resolved"],expected["sha256"],expected["bytes"])
 for name,value in expected["link"].items():assert getattr(p.lstat(),name)==value,"selected Python link changed during observation:"+name
 return {"binary":observation,"link":{k:str(getattr(link,k)) if k.endswith("_ns") else getattr(link,k) for k in expected["link"]},"version":sys.version}

def source_inventory():
 rows=[]
 for parent,dirs,files in os.walk(SRC,followlinks=False):
  for name in sorted(dirs+files):
   assert len(rows)<512,"selected source membership cap512"
   p=pathlib.Path(parent)/name;s=p.lstat()
   rows.append({"path":p.relative_to(SRC).as_posix(),"kind":"directory" if stat.S_ISDIR(s.st_mode) else "file" if stat.S_ISREG(s.st_mode) else "other","uid":s.st_uid,"nlink":s.st_nlink,"symlink":stat.S_ISLNK(s.st_mode)})
 return sorted(rows,key=lambda x:x["path"])

assert digest(INPUTS_TEXT.encode())['git']==INPUTS_GIT
r={'schema':'hanlin-portable32-materialization-independent-return.v1','status':'READING','started':datetime.datetime.now(datetime.timezone.utc).isoformat(),'errors':[],'sourceWrites':0,'gitCommands':0,'productCommands':0,'testsExecuted':False,'sourceCommit':D['sourceCommit'],'sourceTree':D['sourceTree'],'originalMaterializationStatusUnchanged':True,'readerInput':digest(INPUTS_TEXT.encode()),'providerAndPublisherReturnSeparate':True,'observerOwnReturnQualified':False}
try:
 assert directory_identity(ROOT)==D['expectedRoot'] and directory_identity(EVID)==D['expectedEvidence']
 r['root']=directory_identity(ROOT);r['evidence']=directory_identity(EVID);phase_identity=r['evidence'];phase_qualified=True
 assert not os.path.lexists(OUT)
 receipt=ROOT/D['receipt'];ident=bounded_identity(receipt,8388608)
 assert {k:ident[k] for k in ('bytes','git','sha256')}==D['expectedReceipt'] and ident['uid']==999 and ident['mode']=='0o600' and receipt.lstat().st_nlink==1
 raw=receipt.read_bytes();assert digest(raw)==D['expectedReceipt'] and bounded_identity(receipt,8388608)==ident
 x=json.loads(raw);assert x['status']==D['expectedStatus'] and x['phase']==D['expectedPhase']
 assert x['rootIdentity']==D['expectedRoot'] and x['evidenceIdentity']==D['expectedEvidence'] and x['rootIdentityAfter']==D['expectedRoot']
 assert x['root']==str(ROOT) and x['sourceRoot']==str(SRC) and x['baseSourceCommit']==D['sourceCommit'] and x['baseSourceTree']==D['sourceTree']
 assert x['inputsGit']==D['input']['git'] and x['sourceClosureGit']==D['sourceClosure']['git']
 assert x['sourceFiles']==12 and x['sourceBytes']==652696 and len(x['files'])==len(x['after'])==12 and len(x['fetches'])==14 and len(x['sourceInventory'])==24
 assert not x['errors'] and not x['remainingOwnedDescendants'] and x['wholeFamilyCurrentlyAbsent'] and all(not v['members'] for v in x['finalDescendantReturnSamples'])
 assert x['ownLockAcquired'] and x['ownLockReleased'] and x['lockDescriptorClosed'] and x['all12BytesExact'] and x['allWrittenSourceTuplesUnchanged'] and x['sourceMembership12Exact']
 assert x['dependenciesExact'] and x['inputExact'] and x['pythonRecordExact'] and x['toolsPreserved'] and x['auxiliaryDirectoriesEmpty'] and x['terminalBudgetWithReceiptReservePassed']
 assert not x['testsExecuted'] and not x['productProducerExecuted'] and not x['compilerExecuted'] and not x['HOMEReassigned']
 assert all(x['controller'][k]==v for k,v in D['expectedController'].items()) and x['controller']['subreaper'] and x['controller']['pythonOptimize']==0
 assert len(x['knownProcessIdentities'])==14
 r['materialization']={'identity':ident,'physicalAuthority':'FIRST_CURRENT_OBSERVER_TUPLE_AFTER_EXACT_ROOT_SUPPLIED_WHOLE_BODY_MATCH','status':x['status'],'boundControllerGitReportedByRoot':D['boundMaterializerGit'],'providerFullAttributionStillSeparate':True}
 known=list(x['knownProcessIdentities'])+[{'pid':x['controller']['pid'],'startTicks':x['controller']['startTicks'],'last':x['controller']}]
 assert len({(v['pid'],v['startTicks']) for v in known})==len(known)==15
 r['knownProcessIdentities']=known
 ids={(v['pid'],v['startTicks']) for v in known};groups={v['last']['pgid'] for v in known};sessions={v['last']['sid'] for v in known}
 r['entryReturnSamples']=[]
 for _ in range(2):
  rows=procrows();found=[v for v in rows.values() if (v['pid'],v['startTicks']) in ids or v['pgid'] in groups or v['sid'] in sessions]
  r['entryReturnSamples'].append({'at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'matches':found});assert not found,'known prior owner remains'
  time.sleep(.25)
 r['locks']=[]
 p=ROOT/D['lockRelativePath'];s=p.lstat()
 assert stat.S_ISREG(s.st_mode) and not p.is_symlink() and s.st_nlink==1 and s.st_size==0 and s.st_uid==999 and stat.S_IMODE(s.st_mode)==0o600
 actual={'dev':s.st_dev,'inode':s.st_ino,'uid':s.st_uid,'gid':s.st_gid,'mode':oct(stat.S_IMODE(s.st_mode))}
 fd=os.open(p,os.O_RDWR|os.O_NOFOLLOW);z=os.fstat(fd);assert (z.st_dev,z.st_ino,z.st_uid,z.st_gid,z.st_mode,z.st_size)==(s.st_dev,s.st_ino,s.st_uid,s.st_gid,s.st_mode,s.st_size)
 try:fcntl.flock(fd,fcntl.LOCK_EX|fcntl.LOCK_NB)
 except BaseException:os.close(fd);raise
 held.append((str(p),fd));r['locks'].append({'path':str(p),**actual,'noncreatingAvailable':True,'physicalAuthority':'FIRST_CURRENT_OBSERVER_TUPLE'})
 tick();input_path=EVID/'EXECUTION-INPUTS.json';input_identity=bounded_identity(input_path,D['input']['bytes'])
 assert {k:input_identity[k] for k in ('bytes','git','sha256')}==D['input'] and input_identity['uid']==999 and input_identity['mode']=='0o600' and input_path.lstat().st_nlink==1
 iraw=input_path.read_bytes();assert digest(iraw)==D['input'] and bounded_identity(input_path,D['input']['bytes'])==input_identity;inputs=json.loads(iraw)
 assert inputs['root']==str(ROOT) and inputs['sourceBasis']['baseCommit']==D['sourceCommit'] and inputs['sourceBasis']['baseTree']==D['sourceTree'] and inputs['sourceBasis']['overlays']==[]
 assert len(inputs['sourceFiles'])==12 and sum(v['bytes'] for v in inputs['sourceFiles'])==652696
 r['sourceAfter']={}
 for path,want in x['after'].items():
  tick();rel=pathlib.PurePosixPath(path);assert not rel.is_absolute() and '..' not in rel.parts
  actual=bounded_identity(SRC/path,want['bytes']);assert actual==want and (SRC/path).lstat().st_nlink==1,'source tuple changed: '+path
  r['sourceAfter'][path]=actual
 assert {v['path']:{k:v[k] for k in ('bytes','git','sha256')} for v in inputs['sourceFiles']}=={p:{k:v[k] for k in ('bytes','git','sha256')} for p,v in r['sourceAfter'].items()}
 r['sourceInventoryAfter']=source_inventory();assert r['sourceInventoryAfter']==x['sourceInventory'] and len(r['sourceInventoryAfter'])==24
 for parent in [SRC,*SRC.parents]:assert not os.path.lexists(parent/'.git')
 r['dependenciesAfter']={}
 assert {v['path'] for v in x['dependencies']}=={'evidence/SOURCE-CLOSURE.json','controllers/run_original_portable32.py'}
 for item in x['dependencies']:
  tick();path=item['path'];want=item['actual'];actual=bounded_identity(ROOT/path,want['bytes'])
  assert actual==want==x['dependenciesAfter'][path] and (ROOT/path).lstat().st_nlink==1
  r['dependenciesAfter'][path]=actual
 r['inputAfter']=input_identity
 py_path=EVID/'PYTHON-OBSERVATION.json';py_identity=bounded_identity(py_path,16384)
 assert py_identity==x['pythonRecordAfter'] and py_path.lstat().st_nlink==1
 praw=py_path.read_bytes();assert praw==inputs['pythonTool']['rawObservation'].encode() and digest(praw)==inputs['pythonTool']['originalObservation']
 python_expected=json.loads(praw)
 r['pythonAfter']=selected_python_observation();assert r['pythonAfter']==x['pythonBefore']==x['pythonAfter']
 r['pythonRecordAfter']=py_identity
 gh=inputs['gitDelivery'];r['ghAfter']=executable_observation(gh['path'],gh['resolved'],gh['sha256'],gh['bytes']);assert r['ghAfter']==x['ghBefore']==x['ghAfter']
 r['streams']=[];r['allocationObservations']=[]
 expected_fetches={v['git']:{k:v[k] for k in ('bytes','git','sha256')} for v in inputs['sourceFiles']}
 expected_fetches.update({v['actual']['git']:{k:v['actual'][k] for k in ('bytes','git','sha256')} for v in x['dependencies']})
 assert len(expected_fetches)==14 and {v['git'] for v in x['fetches']}==set(expected_fetches)
 for cmd in x['fetches']:
  assert cmd['returncode']==0 and cmd['status']=='EXACT_BLOB_READ_AND_FAMILY_RETURNED' and cmd['payloadIdentity']==expected_fetches[cmd['git']]
  assert cmd['argv']==[gh['path'],'api','repos/davidpovarsky/hanlin-ai/git/blobs/'+cmd['git']]
  assert len(cmd['descendantReturnSamples'])==2 and all(not v['members'] for v in cmd['descendantReturnSamples'])
  for kind,suffix,limit in (('stdout','.json',8388608),('stderr','.stderr',1048576)):
   tick();original=cmd[kind];path=EVID/'fetch'/(cmd['git']+suffix);assert original['path']==str(path) and original['capture']=='COMPLETE_STABLE'
   actual=bounded_identity(path,limit);assert stable(actual)==stable({k:v for k,v in original.items() if k not in ('capture','path')}) and path.lstat().st_nlink==1
   r['streams'].append({'git':cmd['git'],'kind':kind,'path':str(path),'identity':actual})
   r['allocationObservations'].append({'path':str(path),'before':original['allocatedBytes'],'after':actual['allocatedBytes']})
   if kind=='stdout':
    response_raw=path.read_bytes();assert digest(response_raw)=={k:actual[k] for k in ('bytes','git','sha256')}
    response=json.loads(response_raw);assert response['sha']==cmd['git'] and response['encoding']=='base64' and response['size']==expected_fetches[cmd['git']]['bytes']
    payload=base64.b64decode(response['content'].encode('ascii').replace(b'\n',b''),validate=True);assert digest(payload)==expected_fetches[cmd['git']]
    assert bounded_identity(path,limit)==actual
 assert len(r['streams'])==28
 assert not any((ROOT/'tmp').iterdir()) and not any((EVID/'paired-command-cases').iterdir())
 tick();r['namespaceBeforeObserverReceipt']=snapshot_tree(ROOT)
 required={str(pathlib.PurePosixPath('source')/p) for p in x['after']}|{v['path'] for v in x['dependencies']}|{'evidence/EXECUTION-INPUTS.json','evidence/PYTHON-OBSERVATION.json','evidence/materialization.json','evidence/materialization.lock'}|{pathlib.Path(v['path']).relative_to(ROOT).as_posix() for v in r['streams']}
 assert len(required)==46 and required<=set(r['namespaceBeforeObserverReceipt']['files'])
 extra=set(r['namespaceBeforeObserverReceipt']['files'])-required
 assert all(v.startswith(('delivery-cache/','delivery-tmp/')) for v in extra),'unexpected selected stage namespace file'
 allowed_dirs={'.','source','evidence','controllers','tmp','delivery-tmp','delivery-cache','evidence/paired-command-cases','evidence/fetch'}|{'source/'+p for p in inputs['sourceDirectories'] if p}
 assert allowed_dirs<=set(r['namespaceBeforeObserverReceipt']['directories'])
 assert all(v in allowed_dirs or v.startswith(('delivery-cache/','delivery-tmp/')) for v in r['namespaceBeforeObserverReceipt']['directories']),'unexpected selected stage namespace directory'
 r['deliveryAuxiliaryFiles']=sorted(extra)
 for path,want in r['sourceAfter'].items():assert r['namespaceBeforeObserverReceipt']['files']['source/'+path]==want
 for path,want in r['dependenciesAfter'].items():assert r['namespaceBeforeObserverReceipt']['files'][path]==want
 assert r['namespaceBeforeObserverReceipt']['files']['evidence/materialization.json']==ident and r['namespaceBeforeObserverReceipt']['files']['evidence/EXECUTION-INPUTS.json']==input_identity and r['namespaceBeforeObserverReceipt']['files']['evidence/PYTHON-OBSERVATION.json']==py_identity
 for stream in r['streams']:
  rel=pathlib.Path(stream['path']).relative_to(ROOT).as_posix();assert stable(r['namespaceBeforeObserverReceipt']['files'][rel])==stable(stream['identity'])
 assert bounded_identity(receipt,8388608)==ident and bounded_identity(input_path,D['input']['bytes'])==input_identity and bounded_identity(py_path,16384)==py_identity
 r['samples']=[]
 for _ in range(2):
  tick();rows=procrows();found=[v for v in rows.values() if (v['pid'],v['startTicks']) in ids or v['pgid'] in groups or v['sid'] in sessions]
  r['samples'].append({'at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'matches':found});assert not found,'known prior owner remains'
  time.sleep(.25)
 r['knownProcessCount']=len(known);r['knownGroupCount']=len(groups);r['knownSessionCount']=len(sessions)
 r['allocatedBytesBeforeObserverReceipt']=allocated(ROOT)
 assert r['allocatedBytesBeforeObserverReceipt']+D['receiptReserveBytes']<=D['wholeNamespaceBytes']
 r['full12SourceTuplesAnd24EntriesExact']=True;r['all28ClosedStreamsAnd14PayloadBodiesExact']=True;r['controlsPreserved']=True;r['selectedPythonAndGHExact']=True
 tick();r['status']='QUALIFIED_EXACT12_STAGE_CUSTODY_AND_KNOWN_RETURN_PORTABLE32_NOT_RUN'
except BaseException as exc:
 r['status']='FAILED_PORTABLE32_STAGE_RETURN_READER';r['errors'].append(type(exc).__name__+': '+str(exc))
finally:
 r['lockReleaseRecords']=[]
 for path,fd in reversed(held):
  released=False;closed=False
  try:fcntl.flock(fd,fcntl.LOCK_UN);released=True
  except BaseException as exc:r['errors'].append('unlock '+path+': '+str(exc))
  finally:
   try:os.close(fd);closed=True
   except BaseException as exc:r['errors'].append('close '+path+': '+str(exc))
  r['lockReleaseRecords'].append({'path':path,'released':released,'descriptorClosed':closed})
 r['locksReleased']=len(held)==1 and all(v['released'] and v['descriptorClosed'] for v in r['lockReleaseRecords'])
 if not r['locksReleased'] and phase_qualified:r['errors'].append('original stage lock was not acquired and released')
 if r['errors']:r['status']='FAILED_PORTABLE32_STAGE_RETURN_READER'
 r['finished']=datetime.datetime.now(datetime.timezone.utc).isoformat();r['elapsedSeconds']=time.monotonic()-start
 if r['elapsedSeconds']>=D['wholeSeconds']:r['errors'].append('bounded reader deadline exceeded');r['status']='FAILED_PORTABLE32_STAGE_RETURN_READER'
 me=procrows().get(os.getpid());r['observer']=me;r['observationsArePointInTime']=True;r['sampledKnownScopeOnlyNoGlobalIdleClaim']=True
 r['maximumRSSKiB']=resource.getrusage(resource.RUSAGE_SELF).ru_maxrss
 b=(json.dumps(r,ensure_ascii=False,indent=2,sort_keys=True)+'\n').encode()
 if not phase_qualified or len(b)>8388608 or os.path.lexists(OUT) or directory_identity(EVID)!=phase_identity or directory_identity(ROOT)!=D['expectedRoot']:
  print(json.dumps({'status':'FAILED_COMPLETE_READER_RECEIPT_NOT_WRITTEN','computedRecordIdentity':digest(b),'errors':r['errors'],'observer':me,'locksReleased':r['locksReleased'],'noTestAdmissionOrObserverReturn':True}),flush=True)
  raise SystemExit(1)
 fd=os.open(OUT,os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
 with os.fdopen(fd,'wb') as f:f.write(b);f.flush();os.fsync(f.fileno())
 print(json.dumps({'path':str(OUT),'identity':digest(b),'status':r['status'],'materializationIdentity':D['expectedReceipt'],'errors':r['errors'],'elapsedSeconds':r['elapsedSeconds'],'knownProcesses':r.get('knownProcessCount'),'knownGroups':r.get('knownGroupCount'),'knownSessions':r.get('knownSessionCount'),'locksReleased':r['locksReleased'],'sourceFiles':len(r.get('sourceAfter',{})),'streams':len(r.get('streams',[])),'observer':me,'observerOwnReturnQualified':False,'completeProviderIdentityMustBeCapturedSeparately':True,'portable32Executed':False,'futureEntryGranted':False},ensure_ascii=False),flush=True)
if r['errors']:raise SystemExit(1)
