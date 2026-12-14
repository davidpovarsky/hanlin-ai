import os,sys,json,pathlib,hashlib,stat,datetime,time,fcntl,resource,base64
# Finite consumer-stage derivative of the original b4ef reader; no installer/producer/test command.
if sys.flags.optimize!=0:raise RuntimeError("normal nonoptimized Python required")
INPUTS_GIT="44d6474321c7c58583fb8b144ad8a2f1d8f11f47"
INPUTS_TEXT=r'''{
  "schema": "hanlin-sdk-consumer-actual-materialization-return-reader-inputs.v1",
  "root": "/mnt/development/projects/worktrees/hanlin-sdk-consumer-first-insertion-uid999-3be487f3-01",
  "receipt": "evidence/materialization.json",
  "output": "evidence/materialization-independent-return-01.json",
  "wholeSeconds": 45,
  "providerSeconds": 60,
  "hardAddressSpaceBytes": 268435456,
  "receiptCapBytes": 8388608,
  "expectedReceipt": {"git":"eb173ed1769610f55cbafa1d6e8b40fe2399b3e7","bytes":134463,"sha256":"20d3849e470850796d213b3802bd08366a72386cc4b33e72425db3e86a52acf7"},
  "expectedRoot": {"dev":2049,"gid":1003,"inode":1335346,"mode":"0o2700","uid":999},
  "expectedEvidence": {"dev":2049,"gid":1003,"inode":1335424,"mode":"0o2700","uid":999},
  "input": {
    "git": "3d2fd1e79f27c40e711c735f91f2fdc007431502",
    "bytes": 38592,
    "sha256": "7050e4c1cf682c89a4c58dff54327eca745c357a529632f1d58da2c12dee3640"
  },
  "consumerInput": {
    "path": "evidence/FIRST-INSERTION-INPUTS.json",
    "git": "4a2a600a6d010bf4a961c0de7c16524f245f8f25",
    "bytes": 23524,
    "sha256": "4ff7b37a1237ada2fa63c0d8eb0d238c3c831057dd656d38e727843883782a14"
  },
  "dependencies": [
    {
      "path": "evidence/FIRST-INSERTION-INPUTS.json",
      "git": "4a2a600a6d010bf4a961c0de7c16524f245f8f25",
      "bytes": 23524,
      "sha256": "4ff7b37a1237ada2fa63c0d8eb0d238c3c831057dd656d38e727843883782a14"
    },
    {
      "path": "controllers/APPLY-FIRST-INSERTION-TEMPLATE.py",
      "git": "a757473fbf253c96fe8e6be87b3fa88285ca2ed1",
      "bytes": 12667,
      "sha256": "1cfe96df047c8ebb3c9e575221897ce035470c8c726936deb8284c68a5ce0fb0"
    },
    {
      "path": "controllers/run_original_consumer.py",
      "git": "37a270910f5e619ee65b6eee617ac2aed218efc7",
      "bytes": 42960,
      "sha256": "1b64a0dc15b5efc9e4f16c069dbdbbd1ef0746c922af6768d10fa8ef03ad043c"
    }
  ],
  "boundMaterializerGit": "24aa5aac65c8c1bb368f3272132c0b81d7c610ea",
  "reviewedMaterializerGit": "dfdc259314f31c9491488007916ec74971ebfffe",
  "expectedController": {"pid":1645933,"startTicks":12428386,"pgid":1645933,"sid":1645933},
  "expectedTrackedChildren": 25,
  "expectedStageAdmission": {"authority":"Root agent-d14b8a6f85cc47e1a22c53d1d47477a3 completed named review b7c65d4600e3199209ce5678e021327dcba3bcce; fresh original39f4 readiness raw 66d90ae23f56ce88590120f84f81c89fb4cd6b62. Fleet and EXTRA allowances are retained Root conservative assumptions, not peer acknowledgment or guaranteed peaks. Main0/0 is authenticated msg-0ff01f1cabe6419f840a1f86a2161e41. No allocation release.","inputsGit":"3d2fd1e79f27c40e711c735f91f2fdc007431502","namedPeerReviewComplete":true,"observedAtUTC":"2026-12-14T07:54:33.094408+00:00","ordinaryDiskMarginBytes":134217728,"ordinaryRAMMarginBytes":536870912,"osDiskReserveBytes":2147483648,"osRAMReserveBytes":2147483648,"ownNEWBytes":16777216,"ownRAMBytes":268435456,"peers":[{"authority":"Authenticated original inbox msg-0ff01f1cabe6419f840a1f86a2161e41 from agent-2ce29d90badc4a2c8c90b62fdf24379f, created1797233463; explicit standing allocations0/0, not global idle. Transient metadata stays in ordinary margins.","name":"Hanlin Main A, Root, B and C standing GCP allocations","newBytes":0,"ramBytes":0},{"authority":"Root retained conservative planning assumption, NOT a Fleet-authenticated forecast or upper bound. Original Fleet task1221440469347633/story1221457892337412 reports active work. Old allowance remains; no release or zeroing. Current owner clarification requested in story1221457843931601.","name":"Fleet active task-9518 / Wave5B and unresolved migration planning allowance","newBytes":3221225472,"ramBytes":3221225472},{"authority":"Additional Root conservative planning allowance beyond Fleet, OS and ordinary margins. No assertion these workloads are absent, no owner-declared upper bound, no prior reserve released.","name":"Additional shared GCP activity including historically observed SQC or unattributed workloads","newBytes":2147483648,"ramBytes":2147483648},{"authority":"Root coordination of real agents14daa35a/ba2fd4f1/9c293c1c: current work is connector/source review only; no persistent GCP process or stage assigned. Root is sole host executor. Completed07:45 Expo observer provider0 and three own child groups returned; it is not an active worker.","name":"Current internal Source, Presentation and Share lanes","newBytes":0,"ramBytes":0}],"phase":"consumer-materialization-01","root":"/mnt/development/projects/worktrees/hanlin-sdk-consumer-first-insertion-uid999-3be487f3-01","sourceCommit":"85d524c2ac297c19f0abe03bec764d4ec928e12a"},
  "expectedSourceFiles": 21,
  "expectedHanlinFiles": 14,
  "expectedSDKFiles": 7,
  "expectedSourceBytes": 559268,
  "expectedSourceEntries": 35,
  "expectedInstallerOutputs": 6,
  "expectedPostInstallerFiles": 27,
  "expectedPostInstallerBytes": 609585,
  "expectedFetches": 24,
  "expectedStreams": 48,
  "expectedRequiredFiles": 76,
  "expectedPhase": "consumer-materialization-01",
  "expectedStatus": "MATERIALIZED_EXACT21_CONSUMER_ORIGINAL_PRODUCERS_NOT_RUN",
  "sourceCommit": "85d524c2ac297c19f0abe03bec764d4ec928e12a",
  "sourceTree": "3395dd9c409d37594d7eafeb2cb72075ca43d952",
  "sourceKind": "ISOLATED_SOURCE_COMPOSITION_ON_RECEIVING_COMMIT",
  "sdkCommit": "6f3f6cd0a4ce92a7694e714c9dc8045354a1880d",
  "repositories": [
    "davidpovarsky/hanlin-ai",
    "davidpovarsky/iTorahShortcutsKit"
  ],
  "wholeNamespaceBytes": 16777216,
  "receiptReserveBytes": 8388608,
  "lockRelativePath": "evidence/materialization.lock",
  "firstCurrentPhysicalBoundaries": [
    "actual raw materialization result file",
    "EXECUTION-INPUTS.json (stage records its hash without a complete physical tuple)",
    "materialization.lock"
  ],
  "limits": "Original45s reader/provider60, hard address-space256MiB, no child/Git/tool invocation; existing whole namespace16MiB includes8MiB receipt reserve. Root must freshly admit this separate bounded read. Stage admission is a past exact input, not a new grant. Actual provider identity and this reader's own PID/birth/group/session return require later external Root observation.",
  "actualOutputsRemainUnobserved": {
    "installer": false,
    "pbx": false,
    "eightTests": false,
    "providerWideValidateGraph": "EXCLUDED_UNKNOWN",
    "native": false
  },
  "futureBindingFields": [
    "expectedReceipt",
    "expectedRoot",
    "expectedEvidence",
    "boundMaterializerGit",
    "expectedController",
    "expectedTrackedChildren",
    "expectedStageAdmission"
  ]
}
'''
resource.setrlimit(resource.RLIMIT_AS,(268435456,268435456))
D=json.loads(INPUTS_TEXT)
if any(D.get(key) is None for key in D['futureBindingFields']):raise RuntimeError("Root must bind the complete actual materialization identity, root/evidence tuples, controller birth/count, bound source and original stage admission")
assert os.getuid()==os.geteuid()==999
assert type(D['expectedTrackedChildren']) is int and D['expectedTrackedChildren']>=D['expectedFetches']
assert len(D['boundMaterializerGit'])==40 and all(c in "0123456789abcdef" for c in D['boundMaterializerGit'])
assert set(D['expectedController'])=={'pid','startTicks','pgid','sid'} and all(type(v) is int and v>0 for v in D['expectedController'].values())
ROOT=pathlib.Path(D['root']);SRC=ROOT/'source';SDK=ROOT/'sdk';EVID=ROOT/'evidence';OUT=ROOT/D['output']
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

def source_inventory(base=SRC):
 rows=[]
 for parent,dirs,files in os.walk(base,followlinks=False):
  for name in sorted(dirs+files):
   assert len(rows)<512,"selected source membership cap512"
   p=pathlib.Path(parent)/name;s=p.lstat()
   rows.append({"path":p.relative_to(base).as_posix(),"kind":"directory" if stat.S_ISDIR(s.st_mode) else "file" if stat.S_ISREG(s.st_mode) else "other","uid":s.st_uid,"nlink":s.st_nlink,"symlink":stat.S_ISLNK(s.st_mode)})
 return sorted(rows,key=lambda x:x["path"])

assert digest(INPUTS_TEXT.encode())['git']==INPUTS_GIT
r={'schema':'hanlin-sdk-consumer-materialization-independent-return.v1','status':'READING','started':datetime.datetime.now(datetime.timezone.utc).isoformat(),'errors':[],'sourceWrites':0,'gitCommands':0,'productCommands':0,'testsExecuted':False,'sourceCommit':D['sourceCommit'],'sourceTree':D['sourceTree'],'sourceKind':D['sourceKind'],'sdkCommit':D['sdkCommit'],'checkoutOrIndexClaim':False,'originalMaterializationStatusUnchanged':True,'readerInput':digest(INPUTS_TEXT.encode()),'providerAndPublisherReturnSeparate':True,'observerOwnReturnQualified':False,'originalInstallerExecuted':False,'wireProducerExecuted':False,'originalEightTestsExecuted':False,'providerWideValidateGraph':'EXCLUDED_UNKNOWN'}
try:
 assert directory_identity(ROOT)==D['expectedRoot'] and directory_identity(EVID)==D['expectedEvidence']
 r['root']=directory_identity(ROOT);r['evidence']=directory_identity(EVID);phase_identity=r['evidence'];phase_qualified=True
 assert not os.path.lexists(OUT)
 receipt=ROOT/D['receipt'];ident=bounded_identity(receipt,8388608)
 assert {k:ident[k] for k in ('bytes','git','sha256')}==D['expectedReceipt'] and ident['uid']==999 and ident['mode']=='0o600' and receipt.lstat().st_nlink==1
 raw=receipt.read_bytes();assert digest(raw)==D['expectedReceipt'] and bounded_identity(receipt,8388608)==ident
 x=json.loads(raw);assert x['status']==D['expectedStatus'] and x['phase']==D['expectedPhase']
 assert x['rootIdentity']==D['expectedRoot'] and x['evidenceIdentity']==D['expectedEvidence'] and x['rootIdentityAfter']==D['expectedRoot']
 assert x['root']==str(ROOT) and x['sourceRoot']==str(SRC) and x['sdkRoot']==str(SDK) and x['baseSourceCommit']==D['sourceCommit'] and x['baseSourceTree']==D['sourceTree']
 assert x['sourceKind']==D['sourceKind'] and x['sdkCommit']==D['sdkCommit'] and not x['checkoutOrIndexClaim']
 assert x['inputsGit']==D['input']['git'] and x['consumerInputGit']==D['consumerInput']['git']
 assert x['sourceFiles']==D['expectedSourceFiles'] and x['sourceBytes']==D['expectedSourceBytes'] and len(x['files'])==len(x['after'])==D['expectedSourceFiles'] and len(x['fetches'])==D['expectedFetches'] and len(x['sourceInventory'])==D['expectedSourceEntries']
 assert x['logicalInputAuthorities']==D['expectedPostInstallerFiles'] and x['initialPhysicalFilesExpected']==D['expectedSourceFiles']
 assert x['actualInstallerOutputs'] is None and x['actualPBX'] is None and x['actualEightTests'] is None
 assert not x['errors'] and not x['remainingOwnedDescendants'] and x['wholeFamilyCurrentlyAbsent'] and all(not v['members'] for v in x['finalDescendantReturnSamples'])
 assert x['ownLockAcquired'] and x['ownLockReleased'] and x['lockDescriptorClosed'] and x['all21BytesExact'] and x['allWrittenSourceTuplesUnchanged'] and x['sourceMembership21Exact'] and x['sixGeneratedDestinationsAbsent']
 assert x['dependenciesExact'] and x['inputExact'] and x['pythonRecordExact'] and x['toolsPreserved'] and x['auxiliaryDirectoriesEmpty'] and x['terminalBudgetWithReceiptReservePassed']
 assert not x['testsExecuted'] and not x['productProducerExecuted'] and not x['compilerExecuted'] and not x['HOMEReassigned']
 assert all(x['controller'][k]==v for k,v in D['expectedController'].items()) and x['controller']['subreaper'] and x['controller']['pythonOptimize']==0
 assert x['admission']==D['expectedStageAdmission'] and x['admission']['phase']==D['expectedPhase'] and x['admission']['root']==str(ROOT) and x['admission']['sourceCommit']==D['sourceCommit'] and x['admission']['inputsGit']==D['input']['git']
 assert x['limits']['proposedCombinedRAMBytes']==268435456 and x['limits']['proposedWholeNamespaceBytes']==D['wholeNamespaceBytes'] and x['limits']['receiptReserveBytes']==D['receiptReserveBytes']
 assert len(x['knownProcessIdentities'])==D['expectedTrackedChildren']
 r['stageAdmissionPreserved']=True;r['stageAdmissionGrantsFutureEntry']=False
 r['materialization']={'identity':ident,'physicalAuthority':'FIRST_CURRENT_OBSERVER_TUPLE_AFTER_EXACT_ROOT_SUPPLIED_WHOLE_BODY_MATCH','status':x['status'],'boundControllerGitReportedByRoot':D['boundMaterializerGit'],'providerFullAttributionStillSeparate':True}
 known=list(x['knownProcessIdentities'])+[{'pid':x['controller']['pid'],'startTicks':x['controller']['startTicks'],'last':x['controller']}]
 assert len({(v['pid'],v['startTicks']) for v in known})==len(known)==D['expectedTrackedChildren']+1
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
 assert inputs['root']==str(ROOT) and inputs['sourceBasis']['baseCommit']==D['sourceCommit'] and inputs['sourceBasis']['baseTree']==D['sourceTree'] and inputs['sourceBasis']['sourceKind']==D['sourceKind'] and inputs['sourceBasis']['sdkCommit']==D['sdkCommit'] and inputs['sourceBasis']['noCheckoutOrIndexClaim']
 assert len(inputs['sourceFiles'])==D['expectedSourceFiles'] and sum(v['bytes'] for v in inputs['sourceFiles'])==D['expectedSourceBytes']
 assert len([v for v in inputs['sourceFiles'] if v['group']=='source'])==D['expectedHanlinFiles'] and len([v for v in inputs['sourceFiles'] if v['group']=='sdk'])==D['expectedSDKFiles']
 for item in inputs['sourceFiles']:
  rel=pathlib.PurePosixPath(item['path']);assert not rel.is_absolute() and '..' not in rel.parts and item['path']==item['group']+'/'+item['originalPath']
  assert item['repository']==(D['repositories'][0] if item['group']=='source' else D['repositories'][1]) and item['gitMode']=='100644'
 assert len(inputs['postInstallerFiles'])==D['expectedPostInstallerFiles'] and sum(v['bytes'] for v in inputs['postInstallerFiles'])==D['expectedPostInstallerBytes']
 assert len(inputs['installerOutputs'])==D['expectedInstallerOutputs'] and x['expectedInstallerOutputIdentities']==inputs['installerOutputs']
 assert not os.path.lexists(SRC/'HanlinMiniAppsApp/ShortcutsSDK') and all(not os.path.lexists(ROOT/v['path']) for v in inputs['installerOutputs'])
 assert {v['path'] for v in inputs['postInstallerFiles']}=={v['path'] for v in inputs['sourceFiles']}|{v['path'] for v in inputs['installerOutputs']}
 r['sixGeneratedDestinationsAbsent']=True;r['expectedInstallerOutputIdentities']=inputs['installerOutputs']
 r['sourceAfter']={}
 for path,want in x['after'].items():
  tick();rel=pathlib.PurePosixPath(path);assert not rel.is_absolute() and '..' not in rel.parts
  actual=bounded_identity(ROOT/path,want['bytes']);assert actual==want and (ROOT/path).lstat().st_nlink==1,'source tuple changed: '+path
  r['sourceAfter'][path]=actual
 assert {v['path']:{k:v[k] for k in ('bytes','git','sha256')} for v in inputs['sourceFiles']}=={p:{k:v[k] for k in ('bytes','git','sha256')} for p,v in r['sourceAfter'].items()}
 r['sourceInventoryAfter']=[{**row,'path':'source/'+row['path']} for row in source_inventory()]+[{**row,'path':'sdk/'+row['path']} for row in source_inventory(SDK)]
 assert r['sourceInventoryAfter']==x['sourceInventory'] and len(r['sourceInventoryAfter'])==D['expectedSourceEntries']
 for base in (SRC,SDK):
  for parent in [base,*base.parents]:assert not os.path.lexists(parent/'.git')
 r['dependenciesAfter']={}
 assert {v['path'] for v in x['dependencies']}=={v['path'] for v in D['dependencies']} and len(x['dependencies'])==3
 for item in x['dependencies']:
  tick();path=item['path'];want=item['actual'];actual=bounded_identity(ROOT/path,want['bytes']);expected=next(v for v in D['dependencies'] if v['path']==path)
  assert {k:actual[k] for k in ('bytes','git','sha256')}=={k:expected[k] for k in ('bytes','git','sha256')}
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
 expected_repositories={v['git']:v['repository'] for v in inputs['sourceFiles']}
 expected_repositories.update({v['git']:D['repositories'][0] for v in D['dependencies']})
 assert len(expected_fetches)==D['expectedFetches'] and {v['git'] for v in x['fetches']}==set(expected_fetches) and len(x['fetches'])==len(expected_fetches)
 assert set(expected_repositories)==set(expected_fetches) and set(expected_repositories.values())==set(D['repositories'])
 for cmd in x['fetches']:
  assert cmd['returncode']==0 and cmd['status']=='EXACT_BLOB_READ_AND_FAMILY_RETURNED' and cmd['payloadIdentity']==expected_fetches[cmd['git']]
  assert cmd['argv']==[gh['path'],'api','repos/'+expected_repositories[cmd['git']]+'/git/blobs/'+cmd['git']]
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
 assert len(r['streams'])==D['expectedStreams']
 assert not any((ROOT/'tmp').iterdir()) and not any((EVID/'generation01').iterdir())
 assert not os.path.lexists(SRC/'HanlinMiniAppsApp/ShortcutsSDK') and all(not os.path.lexists(ROOT/v['path']) for v in inputs['installerOutputs'])
 tick();r['namespaceBeforeObserverReceipt']=snapshot_tree(ROOT)
 required=set(x['after'])|{v['path'] for v in x['dependencies']}|{'evidence/EXECUTION-INPUTS.json','evidence/PYTHON-OBSERVATION.json','evidence/materialization.json','evidence/materialization.lock'}|{pathlib.Path(v['path']).relative_to(ROOT).as_posix() for v in r['streams']}
 assert len(required)==D['expectedRequiredFiles'] and required<=set(r['namespaceBeforeObserverReceipt']['files'])
 extra=set(r['namespaceBeforeObserverReceipt']['files'])-required
 assert all(v.startswith(('delivery-cache/','delivery-tmp/')) for v in extra),'unexpected selected stage namespace file'
 allowed_dirs={'.','source','sdk','evidence','controllers','tmp','delivery-tmp','delivery-cache','evidence/generation01','evidence/fetch'}|{'source/'+p for p in inputs['sourceDirectories'] if p}|{'sdk/'+p for p in inputs['sdkDirectories'] if p}
 assert allowed_dirs<=set(r['namespaceBeforeObserverReceipt']['directories'])
 assert all(v in allowed_dirs or v.startswith(('delivery-cache/','delivery-tmp/')) for v in r['namespaceBeforeObserverReceipt']['directories']),'unexpected selected stage namespace directory'
 r['deliveryAuxiliaryFiles']=sorted(extra)
 for path,want in r['sourceAfter'].items():assert r['namespaceBeforeObserverReceipt']['files'][path]==want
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
 r['full21SourceTuplesAnd35EntriesExact']=True;r['all48ClosedStreamsAnd24PayloadBodiesExact']=True;r['controlsPreserved']=True;r['selectedPythonAndGHExact']=True
 r['initialHanlinFiles']=D['expectedHanlinFiles'];r['initialSDKFiles']=D['expectedSDKFiles'];r['logicalPostInstallerAuthorities']=D['expectedPostInstallerFiles']
 tick();r['status']='QUALIFIED_EXACT21_STAGE_CUSTODY_AND_KNOWN_RETURN_ORIGINAL_CONSUMER_NOT_RUN'
except BaseException as exc:
 r['status']='FAILED_CONSUMER_STAGE_RETURN_READER';r['errors'].append(type(exc).__name__+': '+str(exc))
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
 if r['errors']:r['status']='FAILED_CONSUMER_STAGE_RETURN_READER'
 r['finished']=datetime.datetime.now(datetime.timezone.utc).isoformat();r['elapsedSeconds']=time.monotonic()-start
 if r['elapsedSeconds']>=D['wholeSeconds']:r['errors'].append('bounded reader deadline exceeded');r['status']='FAILED_CONSUMER_STAGE_RETURN_READER'
 me=procrows().get(os.getpid());r['observer']=me;r['observationsArePointInTime']=True;r['sampledKnownScopeOnlyNoGlobalIdleClaim']=True
 r['maximumRSSKiB']=resource.getrusage(resource.RUSAGE_SELF).ru_maxrss
 b=(json.dumps(r,ensure_ascii=False,indent=2,sort_keys=True)+'\n').encode()
 if not phase_qualified or len(b)>8388608 or os.path.lexists(OUT) or directory_identity(EVID)!=phase_identity or directory_identity(ROOT)!=D['expectedRoot']:
  print(json.dumps({'status':'FAILED_COMPLETE_READER_RECEIPT_NOT_WRITTEN','computedRecordIdentity':digest(b),'errors':r['errors'],'observer':me,'locksReleased':r['locksReleased'],'noTestAdmissionOrObserverReturn':True}),flush=True)
  raise SystemExit(1)
 fd=os.open(OUT,os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
 with os.fdopen(fd,'wb') as f:f.write(b);f.flush();os.fsync(f.fileno())
 print(json.dumps({'path':str(OUT),'identity':digest(b),'status':r['status'],'materializationIdentity':D['expectedReceipt'],'errors':r['errors'],'elapsedSeconds':r['elapsedSeconds'],'knownProcesses':r.get('knownProcessCount'),'knownGroups':r.get('knownGroupCount'),'knownSessions':r.get('knownSessionCount'),'locksReleased':r['locksReleased'],'sourceFiles':len(r.get('sourceAfter',{})),'streams':len(r.get('streams',[])),'observer':me,'observerOwnReturnQualified':False,'completeProviderIdentityMustBeCapturedSeparately':True,'originalConsumerCommandsExecuted':False,'futureEntryGranted':False},ensure_ascii=False),flush=True)
if r['errors']:raise SystemExit(1)
