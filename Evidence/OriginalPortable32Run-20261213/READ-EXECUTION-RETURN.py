import os,sys,json,pathlib,hashlib,stat,datetime,time,fcntl,resource,base64
# Finite actual-execution field binding of the original b4ef/01e76 reader; no product/test command.
if sys.flags.optimize!=0:raise RuntimeError("normal nonoptimized Python required")
INPUTS_GIT="71b3c75f081e4fa37eb92d11c806fa162408b4e1"
INPUTS_TEXT=r'''{
  "schema": "hanlin-portable32-actual-execution-return-reader-inputs.v1",
  "root": "/mnt/development/projects/worktrees/hanlin-portable32-uid999-3be487f3-01",
  "receipt": "evidence/original-portable32-01.json",
  "output": "evidence/original-portable32-independent-return-01.json",
  "wholeSeconds": 45,
  "providerSeconds": 60,
  "hardAddressSpaceBytes": 268435456,
  "receiptCapBytes": 8388608,
  "expectedReceipt": {
    "git": "8fcabcc50a9d52af48320382991d232626088bb1",
    "bytes": 146710,
    "sha256": "aba8cf1d71bc708835a7fc7a6a7b5dc95f8dff2a9f046ea0622162df036af3ba"
  },
  "materialization": {
    "path": "evidence/materialization.json"
  },
  "expectedMaterialization": {
    "git": "d3f272bbedd4c69835dfe7d402e50459d374fd77",
    "bytes": 78666,
    "sha256": "84ec6be76ee60d7d544d2c1ddcf205da99ae09b07d0e2360047cefb36f30874d"
  },
  "stageReturn": {
    "path": "evidence/materialization-independent-return-01.json",
    "git": "dadfa8c69965abed5e2e3d28bd36ec3fe201acfc",
    "bytes": 69070,
    "sha256": "35e80466e4aee712be47aa9badf0cb9e4ba2fb2e3073054bafd4471edf0aa772",
    "status": "QUALIFIED_EXACT12_STAGE_CUSTODY_AND_KNOWN_RETURN_PORTABLE32_NOT_RUN"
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
  "boundExecutionGit": "6fcb8a274f2768bf04332d506ecb6b327cccbd0f",
  "reviewedExecutionGit": "64bf07c3c5084fe0f601c7c0d5a3dc982b4dc7f5",
  "expectedController": {
    "pid": 1298298,
    "startTicks": 8581940,
    "pgid": 1298298,
    "sid": 1298298
  },
  "expectedTrackedChildren": 10,
  "expectedHistoricalProcesses": 16,
  "expectedKnownUnion": 27,
  "expectedKnownGroups": 19,
  "expectedKnownSessions": 19,
  "expectedSourceFiles": 12,
  "expectedSourceBytes": 652696,
  "expectedSourceEntries": 24,
  "expectedModuleLogs": 2,
  "expectedCaseEntries": 52,
  "expectedCaseFiles": 42,
  "expectedCaseDirectories": 10,
  "expectedCaseLogicalBytes": 35651,
  "expectedPhase": "original-portable32-01",
  "expectedStatus": "ORIGINAL_MODULE_COMMANDS_AND_CUSTODY_COMPLETE_UNITTEST_LOG_REVIEW_PENDING",
  "sourceCommit": "940c6d3116b6f6fb1a335d32f705a45976969d8d",
  "sourceTree": "92e26ea70d5d1b57e19f3b3488314f7cee82d351",
  "modules": [
    {
      "label": "paired-command-tests",
      "argv": [
        "/usr/bin/python3",
        "-B",
        "Scripts/ProductSplit/test_run_paired_acceptance.py",
        "-v"
      ],
      "logPath": "/mnt/development/projects/worktrees/hanlin-portable32-uid999-3be487f3-01/evidence/original-portable32-01-paired-command-tests.log",
      "logIdentity": {
        "git": "6eea6da3ba0569be93a97e30ef9421f8fb0ebcc6",
        "bytes": 6036,
        "sha256": "950088bda2509458c20926d7f970eadd869587b085aa9f9ec865fb4941231100"
      },
      "reportedReturncode": 0,
      "declaredMethods": 10
    },
    {
      "label": "observer-control-tests",
      "argv": [
        "/usr/bin/python3",
        "-B",
        "Scripts/ProductSplit/Tests/test_shortcut_surface_observer.py",
        "-v"
      ],
      "logPath": "/mnt/development/projects/worktrees/hanlin-portable32-uid999-3be487f3-01/evidence/original-portable32-01-observer-control-tests.log",
      "logIdentity": {
        "git": "e62bfef9f9e7cb414b79da067b620b6960033270",
        "bytes": 3735,
        "sha256": "2eaa551fcd6c265d5899e2e3383398cd51ad5e2709fe85011bf8dd00c9284802"
      },
      "reportedReturncode": 0,
      "declaredMethods": 22
    }
  ],
  "wholeNamespaceBytes": 67108864,
  "receiptReserveBytes": 8388608,
  "lockRelativePaths": [
    "evidence/materialization.lock",
    "evidence/original-portable32-01.lock"
  ],
  "firstCurrentPhysicalBoundaries": [
    "actual execution raw result file",
    "actual stage independent-return receipt file",
    "original-portable32-01.lock"
  ],
  "limits": "Same finite original reader: no child/Git/tool invocation. Both exact full module logs are retained for separate artifact-only method/oracle review. Actual provider/publisher return and this reader's own return remain separate Root observations. One exclusive observer receipt only; no automatic admission or native result."
}
'''
resource.setrlimit(resource.RLIMIT_AS,(268435456,268435456))
D=json.loads(INPUTS_TEXT);assert os.getuid()==os.geteuid()==999
ROOT=pathlib.Path(D['root']);SRC=ROOT/'source';EVID=ROOT/'evidence';OUT=ROOT/D['output'];CASE_ROOT=EVID/'paired-command-cases'
CASE_FILE_LIMIT=4194304;CASE_TOTAL_LIMIT=16777216;CASE_ENTRY_CAP=256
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

def case_evidence_capture():
 assert directory_identity(CASE_ROOT)==auxiliary_before["evidence/paired-command-cases"]
 rows=[];total=0
 for parent,dirs,files in os.walk(CASE_ROOT,followlinks=False):
  for name in sorted(dirs+files):
   assert len(rows)<CASE_ENTRY_CAP,"retained original case entry cap exceeded"
   p=pathlib.Path(parent)/name;rel=p.relative_to(CASE_ROOT).as_posix();s=p.lstat()
   assert rel.split("/")[0] in inputs["caseDirectories"],"unexpected original case evidence namespace"
   assert s.st_uid==999 and not stat.S_ISLNK(s.st_mode),"unsafe retained original case evidence"
   if stat.S_ISDIR(s.st_mode):
    rows.append({"path":rel,"kind":"directory","identity":directory_identity(p)})
   else:
    assert stat.S_ISREG(s.st_mode) and s.st_nlink==1 and s.st_size<=CASE_FILE_LIMIT,"nonregular or oversized original case evidence"
    total+=s.st_size;assert total<=CASE_TOTAL_LIMIT,"retained original case bytes exceed16MiB"
    actual=bounded_identity(p,CASE_FILE_LIMIT);assert "capture" not in actual,"original case bounded read incomplete"
    rows.append({"path":rel,"kind":"file","identity":actual})
 assert directory_identity(ROOT/"tmp")==auxiliary_before["tmp"]
 temporary=[]
 for p in sorted((ROOT/"tmp").iterdir(),key=lambda x:x.name):
  assert len(temporary)<CASE_ENTRY_CAP,"bounded original temporary residue entry cap exceeded"
  s=p.lstat();assert s.st_uid==999
  temporary.append({"name":p.name,"kind":"symlink" if stat.S_ISLNK(s.st_mode) else "directory" if stat.S_ISDIR(s.st_mode) else "file" if stat.S_ISREG(s.st_mode) else "other","bytes":s.st_size,"target":os.readlink(p) if stat.S_ISLNK(s.st_mode) else None})
 return {"entries":sorted(rows,key=lambda x:x["path"]),"logicalBytes":total,"originalCaseDirectories":sorted(p.name for p in CASE_ROOT.iterdir()),"temporaryResidue":temporary,"temporaryResidueDeleted":False,"temporaryLinksFollowed":False}

assert digest(INPUTS_TEXT.encode())['git']==INPUTS_GIT
r={'schema':'hanlin-portable32-execution-independent-return.v1','status':'READING','started':datetime.datetime.now(datetime.timezone.utc).isoformat(),'errors':[],'sourceWrites':0,'gitCommands':0,'productCommands':0,'testsExecutedByObserver':False,'sourceCommit':D['sourceCommit'],'sourceTree':D['sourceTree'],'originalExecutionStatusUnchanged':True,'readerInput':digest(INPUTS_TEXT.encode()),'providerAndPublisherReturnSeparate':True,'observerOwnReturnQualified':False,'completeUnittestLogReviewStillRequired':True,'nativeAcceptance':False}
try:
 assert directory_identity(ROOT)==D['expectedRoot'] and directory_identity(EVID)==D['expectedEvidence']
 r['root']=directory_identity(ROOT);r['evidence']=directory_identity(EVID);phase_identity=r['evidence'];phase_qualified=True
 assert not os.path.lexists(OUT)
 receipt=ROOT/D['receipt'];ident=bounded_identity(receipt,8388608)
 assert {k:ident[k] for k in ('bytes','git','sha256')}==D['expectedReceipt'] and ident['uid']==999 and ident['mode']=='0o600' and receipt.lstat().st_nlink==1
 raw=receipt.read_bytes();assert digest(raw)==D['expectedReceipt'] and bounded_identity(receipt,8388608)==ident
 x=json.loads(raw);assert x['status']==D['expectedStatus'] and x['phase']==D['expectedPhase']
 assert x['rootIdentity']==D['expectedRoot'] and x['evidenceIdentity']==D['expectedEvidence']
 assert x['sourceRoot']==str(SRC) and x['baseSourceCommit']==D['sourceCommit'] and x['baseSourceTree']==D['sourceTree'] and x['sourceOverlays']==[]
 assert x['materialization']==D['expectedMaterialization'] and x['inputRecord']==D['input'] and x['sourceClosure']=={k:D['sourceClosure'][k] for k in ('bytes','git','sha256')}
 assert not x['errors'] and not x['aborted'] and not x['remainingOwnedDescendants'] and x['wholeFamilyCurrentlyAbsent'] and len(x['finalDescendantReturnSamples'])==2 and all(not v['members'] for v in x['finalDescendantReturnSamples'])
 assert x['ownLockReleased'] and x['lockDescriptorClosed'] and x['all12OriginalInputsPreserved'] and x['all24SourceEntriesPreserved'] and x['bothModuleResultsRetained']
 assert x['controlFilesPreserved'] and x['inertControllerAndDependenciesPreserved'] and x['selectedPythonPreserved'] and x['originalCommandsPreservedAll12Identities']
 assert not x['nativeExecution'] and not x['testAssertionsOrSelectorsModified'] and not x['automaticRetry'] and not x['retainedSourceRootsAccessedByExecution'] and x['HOMEUnmodified']
 assert x['testOutcome']=='PENDING_FULL_RAW_UNITTEST_LOG_REVIEW' and x['controllerReturn']=='REQUIRES_INDEPENDENT_POSTFLIGHT' and x['finalOutputs']=={} and not x['fixtureResidueDeletedByController']
 assert all(x['controller'][k]==v for k,v in D['expectedController'].items()) and x['controller']['subreaper'] and x['controller']['pythonOptimize']==0
 assert len(x['knownProcessIdentities'])==D['expectedTrackedChildren']==10 and len(x['commands'])==2
 r['execution']={'identity':ident,'physicalAuthority':'FIRST_CURRENT_OBSERVER_TUPLE_AFTER_EXACT_ROOT_SUPPLIED_WHOLE_BODY_MATCH','status':x['status'],'boundControllerGitReportedByRoot':D['boundExecutionGit'],'providerFullAttributionStillSeparate':True}
 mpath=ROOT/D['materialization']['path'];mi=bounded_identity(mpath,8388608)
 assert mi==x['controlFilesAfter']['materialization.json'] and {k:mi[k] for k in ('bytes','git','sha256')}==D['expectedMaterialization']
 mraw=mpath.read_bytes();assert digest(mraw)==D['expectedMaterialization'] and bounded_identity(mpath,8388608)==mi;m=json.loads(mraw)
 assert m['status']=='MATERIALIZED_EXACT12_PORTABLE32_NOT_RUN' and m['rootIdentity']==D['expectedRoot'] and m['evidenceIdentity']==D['expectedEvidence'] and not m['errors']
 qpath=ROOT/D['stageReturn']['path'];qi=bounded_identity(qpath,8388608)
 assert {k:qi[k] for k in ('bytes','git','sha256')}=={k:D['stageReturn'][k] for k in ('bytes','git','sha256')} and qi['uid']==999 and qi['mode']=='0o600' and qpath.lstat().st_nlink==1
 qraw=qpath.read_bytes();assert digest(qraw)=={k:D['stageReturn'][k] for k in ('bytes','git','sha256')} and bounded_identity(qpath,8388608)==qi;q=json.loads(qraw)
 assert q['status']==D['stageReturn']['status'] and not q['errors'] and q['locksReleased'] and q['root']==D['expectedRoot'] and q['evidence']==D['expectedEvidence']
 assert q['full12SourceTuplesAnd24EntriesExact'] and q['all28ClosedStreamsAnd14PayloadBodiesExact'] and q['controlsPreserved'] and q['selectedPythonAndGHExact']
 assert q['sourceCommit']==D['sourceCommit'] and q['sourceTree']==D['sourceTree'] and q['materialization']['identity']==mi
 assert len(q['knownProcessIdentities'])==15 and len(q['samples'])==2 and len(q['entryReturnSamples'])==2 and all(not v['matches'] for v in q['samples']+q['entryReturnSamples'])
 r['stageReturn']={'identity':qi,'physicalAuthority':'FIRST_CURRENT_OBSERVER_TUPLE_AFTER_EXACT_ROOT_SUPPLIED_WHOLE_BODY_MATCH','status':q['status'],'historicalObserverOwnReturnNowIncludedInKnownScope':q['observer']}
 known=list(q['knownProcessIdentities'])+[{'pid':q['observer']['pid'],'startTicks':q['observer']['startTicks'],'last':q['observer']}]+list(x['knownProcessIdentities'])+[{'pid':x['controller']['pid'],'startTicks':x['controller']['startTicks'],'last':x['controller']}]
 assert len({(v['pid'],v['startTicks']) for v in known})==len(known)==D['expectedKnownUnion']==27
 r['knownProcessIdentities']=known
 ids={(v['pid'],v['startTicks']) for v in known};groups={v['last']['pgid'] for v in known};sessions={v['last']['sid'] for v in known}
 assert len(groups)==D['expectedKnownGroups']==19 and len(sessions)==D['expectedKnownSessions']==19
 r['entryReturnSamples']=[]
 for _ in range(2):
  rows=procrows();found=[v for v in rows.values() if (v['pid'],v['startTicks']) in ids or v['pgid'] in groups or v['sid'] in sessions]
  r['entryReturnSamples'].append({'at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'matches':found});assert not found,'known prior owner remains'
  time.sleep(.25)
 r['locks']=[]
 assert len(q['locks'])==1
 for lock_relative in D['lockRelativePaths']:
  p=ROOT/lock_relative;s=p.lstat()
  assert stat.S_ISREG(s.st_mode) and not p.is_symlink() and s.st_nlink==1 and s.st_size==0 and s.st_uid==999 and stat.S_IMODE(s.st_mode)==0o600
  actual={'dev':s.st_dev,'inode':s.st_ino,'uid':s.st_uid,'gid':s.st_gid,'mode':oct(stat.S_IMODE(s.st_mode))}
  authority='FIRST_CURRENT_OBSERVER_TUPLE'
  if lock_relative=='evidence/materialization.lock':
   assert q['locks'][0]['path']==str(p) and actual=={k:q['locks'][0][k] for k in actual};authority='EXACT_PRIOR_STAGE_RETURN_TUPLE'
  fd=os.open(p,os.O_RDWR|os.O_NOFOLLOW);z=os.fstat(fd);assert (z.st_dev,z.st_ino,z.st_uid,z.st_gid,z.st_mode,z.st_size)==(s.st_dev,s.st_ino,s.st_uid,s.st_gid,s.st_mode,s.st_size)
  try:fcntl.flock(fd,fcntl.LOCK_EX|fcntl.LOCK_NB)
  except BaseException:os.close(fd);raise
  held.append((str(p),fd));r['locks'].append({'path':str(p),**actual,'noncreatingAvailable':True,'physicalAuthority':authority})
 tick();input_path=EVID/'EXECUTION-INPUTS.json';input_identity=bounded_identity(input_path,D['input']['bytes'])
 assert input_identity==x['controlFilesAfter']['EXECUTION-INPUTS.json']==q['inputAfter'] and {k:input_identity[k] for k in ('bytes','git','sha256')}==D['input'] and input_path.lstat().st_nlink==1
 iraw=input_path.read_bytes();assert digest(iraw)==D['input'] and bounded_identity(input_path,D['input']['bytes'])==input_identity;inputs=json.loads(iraw)
 assert inputs['root']==str(ROOT) and inputs['sourceBasis']['baseCommit']==D['sourceCommit'] and inputs['sourceBasis']['baseTree']==D['sourceTree'] and inputs['sourceBasis']['overlays']==[]
 assert len(inputs['sourceFiles'])==12 and sum(v['bytes'] for v in inputs['sourceFiles'])==652696 and x['expectedOriginalModules']==inputs['modules']
 assert x['explicitEnvironment']=={'TMPDIR':str(ROOT/'tmp'),'PYTHONDONTWRITEBYTECODE':'1','PYTHONNOUSERSITE':'1','PYTHONUTF8':'1','PAIRED_TEST_SCOPE':'cross_product','PAIRED_COMMAND_TEST_EVIDENCE':str(CASE_ROOT),'SPLIT_EVIDENCE':str(CASE_ROOT)}
 r['sourceAfter']={}
 assert x['before']==x['after']==m['after']==q['sourceAfter']
 for path,want in x['after'].items():
  tick();rel=pathlib.PurePosixPath(path);assert not rel.is_absolute() and '..' not in rel.parts
  actual=bounded_identity(SRC/path,want['bytes']);assert actual==want and (SRC/path).lstat().st_nlink==1,'source tuple changed: '+path
  r['sourceAfter'][path]=actual
 assert {v['path']:{k:v[k] for k in ('bytes','git','sha256')} for v in inputs['sourceFiles']}=={p:{k:v[k] for k in ('bytes','git','sha256')} for p,v in r['sourceAfter'].items()}
 r['sourceInventoryAfter']=source_inventory();assert r['sourceInventoryAfter']==x['sourceInventoryAfter']==q['sourceInventoryAfter']==m['sourceInventory'] and len(r['sourceInventoryAfter'])==24
 for parent in [SRC,*SRC.parents]:assert not os.path.lexists(parent/'.git')
 r['dependenciesAfter']={}
 assert x['inertControllerAndDependenciesBefore']==x['inertControllerAndDependenciesAfter']==q['dependenciesAfter'] and len(q['dependenciesAfter'])==2
 for path,want in x['inertControllerAndDependenciesAfter'].items():
  tick();actual=bounded_identity(ROOT/path,want['bytes']);assert actual==want and (ROOT/path).lstat().st_nlink==1
  r['dependenciesAfter'][path]=actual
 r['controlFilesAfter']={}
 for path,want in x['controlFilesAfter'].items():
  tick();actual=bounded_identity(EVID/path,want['bytes']);assert actual==want and (EVID/path).lstat().st_nlink==1
  r['controlFilesAfter'][path]=actual
 assert set(r['controlFilesAfter'])=={'EXECUTION-INPUTS.json','SOURCE-CLOSURE.json','materialization.json','PYTHON-OBSERVATION.json'}
 py_path=EVID/'PYTHON-OBSERVATION.json';praw=py_path.read_bytes();assert praw==inputs['pythonTool']['rawObservation'].encode() and digest(praw)==inputs['pythonTool']['originalObservation']==x['pythonObservationRecord']
 python_expected=json.loads(praw);r['pythonAfter']=selected_python_observation()
 assert r['pythonAfter']==x['pythonBefore']==x['pythonAfter']==q['pythonAfter']==m['pythonAfter']
 gh=inputs['gitDelivery'];r['ghAfter']=executable_observation(gh['path'],gh['resolved'],gh['sha256'],gh['bytes']);assert r['ghAfter']==q['ghAfter']==m['ghAfter']
 r['moduleStreams']=[];r['allocationObservations']=[]
 for i,command in enumerate(x['commands']):
  expected=D['modules'][i];module=inputs['modules'][i]
  assert command['label']==expected['label']==module['label'] and command['argv']==expected['argv']==module['argv'] and command['cwd']==str(SRC)
  assert command['returncode']==expected['reportedReturncode']==0 and not command['ordinaryModuleNonzero'] and command['outerSeconds']==180 and command['elapsedSeconds']<180
  assert command['custodyClosedBeforeNextModule'] and len(command['returnSamples'])==2 and all(not v['members'] for v in command['returnSamples'])
  assert command['sourceAfter']==x['after'] and command['pythonAfter']==x['pythonAfter'] and command['caseEvidenceAfter']==x['caseEvidenceAfter']
  assert command['log']==command['finalLog'] and command['finalLog']['capture']=='COMPLETE_STABLE' and command['logPath']==expected['logPath']
  assert any(v['pid']==command['directPID'] for v in x['knownProcessIdentities'])
  tick();path=pathlib.Path(command['logPath']);assert path.parent==EVID
  actual=bounded_identity(path,4194304);want={k:v for k,v in command['finalLog'].items() if k!='capture'}
  assert stable(actual)==stable(want) and {k:actual[k] for k in ('bytes','git','sha256')}==expected['logIdentity'] and path.lstat().st_nlink==1
  r['moduleStreams'].append({'label':command['label'],'argv':command['argv'],'returncode':command['returncode'],'path':str(path),'identity':actual,'declaredMethodCount':module['declaredMethods'],'fullUnittestLogReviewRequired':True})
  r['allocationObservations'].append({'path':str(path),'before':want['allocatedBytes'],'after':actual['allocatedBytes']})
 assert len(r['moduleStreams'])==2 and [v['declaredMethodCount'] for v in r['moduleStreams']]==[10,22]
 auxiliary_before={'tmp':q['namespaceBeforeObserverReceipt']['directories']['tmp'],'evidence/paired-command-cases':q['namespaceBeforeObserverReceipt']['directories']['evidence/paired-command-cases']}
 tick();r['caseEvidenceAfter']=case_evidence_capture();assert r['caseEvidenceAfter']==x['caseEvidenceAfter']
 assert len(r['caseEvidenceAfter']['entries'])==D['expectedCaseEntries']==52 and r['caseEvidenceAfter']['logicalBytes']==D['expectedCaseLogicalBytes']==35651
 assert sum(v['kind']=='file' for v in r['caseEvidenceAfter']['entries'])==D['expectedCaseFiles']==42 and sum(v['kind']=='directory' for v in r['caseEvidenceAfter']['entries'])==D['expectedCaseDirectories']==10
 assert r['caseEvidenceAfter']['originalCaseDirectories']==inputs['caseDirectories'] and r['caseEvidenceAfter']['temporaryResidue']==[]
 r['originalExecutionLimits']=x['limits'];r['originalExecutionUsage']={k:x[k] for k in ('maxSampledFamilyRSSBytes','maxSampledControllerRSSBytes','maximumObservedAllocatedBytes','allocatedBytesBeforeReceipt','controllerMaximumRSSKiB','childrenMaximumRSSKiB','elapsedSeconds')}
 assert x['limits']['observedFamilyRSSAbortBytes']==536870912 and x['limits']['observedControllerRSSAbortBytes']==134217728 and x['limits']['observedWholeNamespaceAbortBytes']==67108864 and x['limits']['receiptReserveBytes']==8388608 and x['limits']['prospectiveWholeSeconds']==400 and x['limits']['providerSeconds']==450
 assert x['maxSampledFamilyRSSBytes']<=536870912 and x['maxSampledControllerRSSBytes']<=134217728 and x['controllerMaximumRSSKiB']*1024<=134217728 and x['elapsedSeconds']<400
 assert x['allocatedBytesBeforeReceipt']+8388608<=67108864 and x['maximumObservedAllocatedBytes']+8388608<=67108864 and x['receiptAllocationReserveBytes']==8388608
 tick();r['namespaceBeforeObserverReceipt']=snapshot_tree(ROOT)
 prior=q['namespaceBeforeObserverReceipt'];current=r['namespaceBeforeObserverReceipt']
 assert len(prior['files'])==46 and len(prior['directories'])==21
 r['preservedStageStreams']=[]
 for path,want in prior['files'].items():
  assert path in current['files']
  actual=current['files'][path]
  if path.startswith('evidence/fetch/'):
   assert stable(actual)==stable(want),'historical stage stream changed:'+path
   r['preservedStageStreams'].append({'path':path,'identity':actual})
   r['allocationObservations'].append({'path':path,'before':want['allocatedBytes'],'after':actual['allocatedBytes']})
  else:assert actual==want,'historical stage body changed:'+path
 for path,want in prior['directories'].items():assert current['directories'][path]==want
 assert len(r['preservedStageStreams'])==28
 new_files={D['receipt'],D['stageReturn']['path'],'evidence/original-portable32-01.lock'}|{pathlib.Path(v['path']).relative_to(ROOT).as_posix() for v in r['moduleStreams']}|{'evidence/paired-command-cases/'+v['path'] for v in r['caseEvidenceAfter']['entries'] if v['kind']=='file'}
 new_dirs={'evidence/paired-command-cases/'+v['path'] for v in r['caseEvidenceAfter']['entries'] if v['kind']=='directory'}
 assert len(new_files)==47 and len(new_dirs)==10 and set(current['files'])==set(prior['files'])|new_files and set(current['directories'])==set(prior['directories'])|new_dirs
 assert len(current['files'])==93 and len(current['directories'])==31
 assert current['files'][D['receipt']]==ident and current['files'][D['stageReturn']['path']]==qi
 for path,want in r['sourceAfter'].items():assert current['files']['source/'+path]==want
 for path,want in r['dependenciesAfter'].items():assert current['files'][path]==want
 for path,want in r['controlFilesAfter'].items():assert current['files']['evidence/'+path]==want
 for stream in r['moduleStreams']:assert stable(current['files'][pathlib.Path(stream['path']).relative_to(ROOT).as_posix()])==stable(stream['identity'])
 for case in r['caseEvidenceAfter']['entries']:
  path='evidence/paired-command-cases/'+case['path'];assert current['files' if case['kind']=='file' else 'directories'][path]==case['identity']
 for lock in r['locks']:
  row=current['files'][pathlib.Path(lock['path']).relative_to(ROOT).as_posix()]
  assert {k:row[k] for k in ('dev','inode','uid','gid','mode')}=={k:lock[k] for k in ('dev','inode','uid','gid','mode')} and row['bytes']==0
 assert bounded_identity(receipt,8388608)==ident and bounded_identity(qpath,8388608)==qi and bounded_identity(mpath,8388608)==mi
 r['samples']=[]
 for _ in range(2):
  tick();rows=procrows();found=[v for v in rows.values() if (v['pid'],v['startTicks']) in ids or v['pgid'] in groups or v['sid'] in sessions]
  r['samples'].append({'at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'matches':found});assert not found,'known prior owner remains'
  time.sleep(.25)
 r['knownProcessCount']=len(known);r['knownGroupCount']=len(groups);r['knownSessionCount']=len(sessions)
 r['allocatedBytesBeforeObserverReceipt']=allocated(ROOT);assert r['allocatedBytesBeforeObserverReceipt']+D['receiptReserveBytes']<=D['wholeNamespaceBytes']
 r['full12SourceTuplesAnd24EntriesExact']=True;r['allTwoModuleLogsAnd52CaseEntriesExact']=True;r['allHistorical46StageBodiesPreserved']=True;r['controlsPreserved']=True;r['selectedPythonAndGHExact']=True
 tick();r['status']='QUALIFIED_EXACT12_EXECUTION_CUSTODY_AND_KNOWN_RETURN_FULL_UNITTEST_LOG_REVIEW_PENDING'
except BaseException as exc:
 r['status']='FAILED_PORTABLE32_EXECUTION_RETURN_READER';r['errors'].append(type(exc).__name__+': '+str(exc))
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
 r['locksReleased']=len(held)==2 and all(v['released'] and v['descriptorClosed'] for v in r['lockReleaseRecords'])
 if not r['locksReleased'] and phase_qualified:r['errors'].append('both original stage/execution locks were not acquired and released')
 if r['errors']:r['status']='FAILED_PORTABLE32_EXECUTION_RETURN_READER'
 r['finished']=datetime.datetime.now(datetime.timezone.utc).isoformat();r['elapsedSeconds']=time.monotonic()-start
 if r['elapsedSeconds']>=D['wholeSeconds']:r['errors'].append('bounded reader deadline exceeded');r['status']='FAILED_PORTABLE32_EXECUTION_RETURN_READER'
 me=procrows().get(os.getpid());r['observer']=me;r['observationsArePointInTime']=True;r['sampledKnownScopeOnlyNoGlobalIdleClaim']=True
 r['maximumRSSKiB']=resource.getrusage(resource.RUSAGE_SELF).ru_maxrss
 b=(json.dumps(r,ensure_ascii=False,indent=2,sort_keys=True)+'\n').encode()
 if not phase_qualified or len(b)>8388608 or os.path.lexists(OUT) or directory_identity(EVID)!=phase_identity or directory_identity(ROOT)!=D['expectedRoot']:
  print(json.dumps({'status':'FAILED_COMPLETE_READER_RECEIPT_NOT_WRITTEN','computedRecordIdentity':digest(b),'errors':r['errors'],'observer':me,'locksReleased':r['locksReleased'],'noTestAdmissionOrObserverReturn':True}),flush=True)
  raise SystemExit(1)
 fd=os.open(OUT,os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
 with os.fdopen(fd,'wb') as f:f.write(b);f.flush();os.fsync(f.fileno())
 print(json.dumps({'path':str(OUT),'identity':digest(b),'status':r['status'],'executionIdentity':D['expectedReceipt'],'errors':r['errors'],'elapsedSeconds':r['elapsedSeconds'],'knownProcesses':r.get('knownProcessCount'),'knownGroups':r.get('knownGroupCount'),'knownSessions':r.get('knownSessionCount'),'locksReleased':r['locksReleased'],'sourceFiles':len(r.get('sourceAfter',{})),'moduleStreams':len(r.get('moduleStreams',[])),'caseEntries':len(r.get('caseEvidenceAfter',{}).get('entries',[])),'observer':me,'observerOwnReturnQualified':False,'completeProviderIdentityMustBeCapturedSeparately':True,'testsExecutedByObserver':False,'fullUnittestLogReviewRequired':True,'nativeAcceptance':False,'futureEntryGranted':False},ensure_ascii=False),flush=True)
if r['errors']:raise SystemExit(1)
