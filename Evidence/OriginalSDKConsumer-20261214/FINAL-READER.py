import os,sys,json,pathlib,hashlib,stat,datetime,time,fcntl,resource,base64,re
# Original finite return-reader adaptation for retained consumer custody; the producer resource failure remains unchanged.
if sys.flags.optimize!=0:raise RuntimeError("normal nonoptimized Python required")
INPUTS_GIT="88db28cd1f98bdbb7ba63f332e0a396fa7367a40"
INPUTS_TEXT=r'''{
  "schema": "hanlin-consumer-retained-failed-execution-return-reader-inputs.v1",
  "root": "/mnt/development/projects/worktrees/hanlin-sdk-consumer-first-insertion-uid999-3be487f3-01",
  "receipt": "evidence/original-consumer-first-insertion-01.json",
  "output": "evidence/original-consumer-first-insertion-independent-return-01.json",
  "wholeSeconds": 45,
  "providerSeconds": 60,
  "hardAddressSpaceBytes": 268435456,
  "receiptCapBytes": 8388608,
  "expectedReceipt": {
    "git": "e82c81a20ee7cbc7f7a5a6845d0f628db17865d8",
    "bytes": 152923,
    "sha256": "e8bb94f7620c88a95846cf568baac9d3521656d4c95d72fd792aa38fc47e2bc1"
  },
  "materialization": {
    "path": "evidence/materialization.json"
  },
  "expectedMaterialization": {
    "git": "eb173ed1769610f55cbafa1d6e8b40fe2399b3e7",
    "bytes": 134463,
    "sha256": "20d3849e470850796d213b3802bd08366a72386cc4b33e72425db3e86a52acf7"
  },
  "stageReturn": {
    "path": "evidence/materialization-independent-return-01.json",
    "git": "f4557d04ac0b094225a0390bd4a82d04e48d6cd8",
    "bytes": 114919,
    "sha256": "0727454253e290388d68f2d824a8342a952746476a43a54143266c920bf30931",
    "status": "QUALIFIED_EXACT21_STAGE_CUSTODY_AND_KNOWN_RETURN_ORIGINAL_CONSUMER_NOT_RUN"
  },
  "expectedRoot": {
    "dev": 2049,
    "gid": 1003,
    "inode": 1335346,
    "mode": "0o2700",
    "uid": 999
  },
  "expectedEvidence": {
    "dev": 2049,
    "gid": 1003,
    "inode": 1335424,
    "mode": "0o2700",
    "uid": 999
  },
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
  "wireTemplate": {
    "path": "controllers/APPLY-FIRST-INSERTION-TEMPLATE.py",
    "git": "a757473fbf253c96fe8e6be87b3fa88285ca2ed1",
    "bytes": 12667,
    "sha256": "1cfe96df047c8ebb3c9e575221897ce035470c8c726936deb8284c68a5ce0fb0"
  },
  "boundExecutionGit": "68c87c86efb6ae0666338295b91b9702dff5b764",
  "reviewedExecutionGit": "37a270910f5e619ee65b6eee617ac2aed218efc7",
  "expectedController": {
    "pid": 1653388,
    "startTicks": 12560533,
    "pgid": 1653388,
    "sid": 1653388
  },
  "expectedTrackedChildren": 3,
  "expectedHistoricalProcesses": 26,
  "expectedKnownUnion": 31,
  "expectedKnownGroups": 31,
  "expectedKnownSessions": 30,
  "expectedInitialFiles": 21,
  "expectedInitialBytes": 559268,
  "expectedSourceFiles": 27,
  "expectedPostInstallerBytes": 609585,
  "expectedProducedBytes": 610674,
  "expectedSourceEntries": 34,
  "expectedSDKEntries": 8,
  "expectedInitialNamespaceFiles": 76,
  "expectedInitialNamespaceDirectories": 24,
  "expectedNamespaceFiles": 92,
  "expectedNamespaceDirectories": 25,
  "expectedStageStreams": 48,
  "expectedStagePayloads": 24,
  "expectedPhase": "original-consumer-first-insertion-01",
  "expectedStatus": "ORIGINAL_CONSUMER_EXECUTION_OR_CUSTODY_INCOMPLETE_FAILURE_RETAINED",
  "expectedProducerErrors": [
    "controller high-water RSS exceeds64MiB allowance"
  ],
  "expectedControllerHighWaterKiB": 72924,
  "sourceCommit": "85d524c2ac297c19f0abe03bec764d4ec928e12a",
  "sourceTree": "3395dd9c409d37594d7eafeb2cb72075ca43d952",
  "sdkCommit": "6f3f6cd0a4ce92a7694e714c9dc8045354a1880d",
  "sourceKind": "ISOLATED_SOURCE_COMPOSITION_ON_RECEIVING_COMMIT",
  "pbxRelativePath": "source/AI_HLY.xcodeproj/project.pbxproj",
  "expectedPBX": {
    "git": "855b00bd8e49a92cb74afaa86a1171ccb4851c0c",
    "bytes": 293815,
    "sha256": "d7c48f02c03042886b30f1b12d0aa15e7fef928c07454c332dc9806ffe89f822"
  },
  "expectedOriginalPBX": {
    "git": "f8b85a27b995bd8aebd2560f95725a25cd4195bc",
    "bytes": 292726,
    "sha256": "9df8ddf4419df71b8eef31e29fa399b907324c025cfdb5c8ec6791187c9687d8"
  },
  "createdControls": {
    "BASELINE.json": {
      "git": "223709242006af875f46961903f46c7d96689c7c",
      "bytes": 12437,
      "sha256": "6fe04d9fe54f38342a337c54fbf8ebfbed714e8caef614e23ea32e2aafaec4c5"
    },
    "generation01/APPLY-FIRST-INSERTION.py": {
      "git": "e69dfb64f36aff3d1afc9b0dc2d14cd016f3ccdc",
      "bytes": 12897,
      "sha256": "7b5e7fc4a39e9c2ac8473b43c7146424b2e401aca89cc519d40493250254b883"
    },
    "generation01/OPERATOR-BINDING.json": {
      "git": "2c2430789854eb8b519b2453e43e11459f626d0f",
      "bytes": 1330,
      "sha256": "9a54719c2fa4529b54eddaea77a4ca413934bb5b6a6825b1f88807766ef91599"
    },
    "generation01/RECEIPT.json": {
      "git": "1488318c63474e8ca19e800f2756082d772e933d",
      "bytes": 70090,
      "sha256": "564cc034ed3cafe7514a8aee15967a31d9076f792abafb9d92a435040ee55402"
    }
  },
  "commands": [
    {
      "label": "installer01",
      "argv": [
        "/usr/bin/python3",
        "-B",
        "/mnt/development/projects/worktrees/hanlin-sdk-consumer-first-insertion-uid999-3be487f3-01/sdk/HostIntegration/install.py",
        "/mnt/development/projects/worktrees/hanlin-sdk-consumer-first-insertion-uid999-3be487f3-01/source/HanlinMiniAppsApp/ShortcutsSDK",
        "--modules",
        "bridge",
        "pickers",
        "data",
        "devices",
        "spotlight",
        "diagnostics"
      ],
      "outerSeconds": 20,
      "logPath": "/mnt/development/projects/worktrees/hanlin-sdk-consumer-first-insertion-uid999-3be487f3-01/evidence/original-consumer-first-insertion-01-installer01.log",
      "logIdentity": {
        "git": "39d0fea74c0de800bc6a438c5c7f1b8aa44ae9f7",
        "bytes": 872,
        "sha256": "d2e98ae30fccee7b3547de7a87f10b951e27c6409ad811ce5997ea61ee5a23f4"
      },
      "reportedReturncode": 0,
      "declaredMethods": 0
    },
    {
      "label": "generation01",
      "argv": [
        "/usr/bin/python3",
        "-B",
        "/mnt/development/projects/worktrees/hanlin-sdk-consumer-first-insertion-uid999-3be487f3-01/evidence/generation01/APPLY-FIRST-INSERTION.py"
      ],
      "outerSeconds": 60,
      "logPath": "/mnt/development/projects/worktrees/hanlin-sdk-consumer-first-insertion-uid999-3be487f3-01/evidence/original-consumer-first-insertion-01-generation01.log",
      "logIdentity": {
        "git": "5fcf1e7aa86436affd50d0ca0b7db98b8e114fbd",
        "bytes": 64534,
        "sha256": "4c640550e565d7505ca69a5e3c2c09dffa4c91961d1d9ff225e97388d0855768"
      },
      "reportedReturncode": 0,
      "declaredMethods": 0
    },
    {
      "label": "tests01",
      "argv": [
        "/usr/bin/python3",
        "-B",
        "Scripts/SDK/tests/test_shortcuts_sdk_host.py",
        "-v"
      ],
      "outerSeconds": 60,
      "logPath": "/mnt/development/projects/worktrees/hanlin-sdk-consumer-first-insertion-uid999-3be487f3-01/evidence/original-consumer-first-insertion-01-tests01.log",
      "logIdentity": {
        "git": "d2e76d264c7b2de39733bdffbe3092867d7892c5",
        "bytes": 1176,
        "sha256": "e0d13b048b30839d432fba7a528e1bc3bd437dab4fe77bb210c8faaa7a7cd28a"
      },
      "reportedReturncode": 0,
      "declaredMethods": 8
    }
  ],
  "wholeNamespaceBytes": 16777216,
  "receiptReserveBytes": 8388608,
  "lockRelativePaths": [
    "evidence/materialization.lock",
    "evidence/original-consumer-first-insertion-01.lock"
  ],
  "firstCurrentPhysicalBoundaries": [
    "actual execution raw result file",
    "original-consumer-first-insertion-01.lock",
    "new generated directory and retained output files"
  ],
  "originalProducerVerdict": "FAILED_RETAINED_UNCHANGED",
  "independentScope": "Read/hash the complete retained27 source/product files, original stage evidence, baseline/bound-operator/generation/PBX inverse and all3 logs. Original high-water64MiB predicate is evaluated and remains false; independently qualified retained custody is not producer acceptance.",
  "nativeAcceptance": "NOT_RUN",
  "noNewExecution": true,
  "limits": "Same finite original reader: no child/Git/tool invocation, original45s checked/60s provider/AS256MiB, consumer16MiB whole namespace with8MiB receipt reserve. One exclusive observer receipt only; provider and observer-own return remain separate. No test/producer rerun or automatic next entry."
}
'''
resource.setrlimit(resource.RLIMIT_AS,(268435456,268435456))
D=json.loads(INPUTS_TEXT);assert os.getuid()==os.geteuid()==999
ROOT=pathlib.Path(D['root']);SRC=ROOT/'source';SDK=ROOT/'sdk';EVID=ROOT/'evidence';OUT=ROOT/D['output']
CASE_ENTRY_CAP=256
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

def temporary_capture():
 assert directory_identity(ROOT/"tmp")==auxiliary_before["tmp"]
 temporary=[]
 for path in sorted((ROOT/"tmp").iterdir(),key=lambda item:item.name):
  assert len(temporary)<CASE_ENTRY_CAP,"bounded original temporary residue entry cap exceeded"
  value=path.lstat();assert value.st_uid==999
  temporary.append({"name":path.name,"kind":"symlink" if stat.S_ISLNK(value.st_mode) else "directory" if stat.S_ISDIR(value.st_mode) else "file" if stat.S_ISREG(value.st_mode) else "other","bytes":value.st_size,"target":os.readlink(path) if stat.S_ISLNK(value.st_mode) else None})
 return {"entries":temporary,"deletedByController":False,"linksFollowed":False}

assert digest(INPUTS_TEXT.encode())['git']==INPUTS_GIT
r={'schema':'hanlin-consumer-retained-failed-execution-independent-return.v1','status':'READING','started':datetime.datetime.now(datetime.timezone.utc).isoformat(),'errors':[],'sourceWrites':0,'gitCommands':0,'productCommands':0,'testsExecutedByObserver':False,'sourceCommit':D['sourceCommit'],'sourceTree':D['sourceTree'],'sdkCommit':D['sdkCommit'],'sourceKind':D['sourceKind'],'checkoutOrIndexClaim':False,'originalExecutionStatusUnchanged':True,'originalProducerAccepted':False,'originalResourceGatePassed':False,'readerInput':digest(INPUTS_TEXT.encode()),'providerAndPublisherReturnSeparate':True,'observerOwnReturnQualified':False,'nativeAcceptance':False,'providerWideValidateGraph':'EXCLUDED_UNKNOWN'}
try:
 assert directory_identity(ROOT)==D['expectedRoot'] and directory_identity(EVID)==D['expectedEvidence']
 r['root']=directory_identity(ROOT);r['evidence']=directory_identity(EVID);phase_identity=r['evidence'];phase_qualified=True
 assert not os.path.lexists(OUT)
 receipt=ROOT/D['receipt'];ident=bounded_identity(receipt,8388608)
 assert {k:ident[k] for k in ('bytes','git','sha256')}==D['expectedReceipt'] and ident['uid']==999 and ident['mode']=='0o600' and receipt.lstat().st_nlink==1
 raw=receipt.read_bytes();assert digest(raw)==D['expectedReceipt'] and bounded_identity(receipt,8388608)==ident
 x=json.loads(raw);assert x['status']==D['expectedStatus']=='ORIGINAL_CONSUMER_EXECUTION_OR_CUSTODY_INCOMPLETE_FAILURE_RETAINED' and x['phase']==D['expectedPhase']
 assert x['errors']==D['expectedProducerErrors']==['controller high-water RSS exceeds64MiB allowance'] and not x['aborted']
 assert x['rootIdentity']==D['expectedRoot'] and x['evidenceIdentity']==D['expectedEvidence']
 assert x['sourceRoot']==str(SRC) and x['sdkRoot']==str(SDK) and x['baseSourceCommit']==D['sourceCommit'] and x['baseSourceTree']==D['sourceTree'] and x['sdkCommit']==D['sdkCommit'] and x['sourceKind']==D['sourceKind']
 assert x['materialization']==D['expectedMaterialization'] and x['inputRecord']==D['input'] and x['consumerInput']=={k:D['consumerInput'][k] for k in ('bytes','git','sha256')}
 assert not x['remainingOwnedDescendants'] and x['wholeFamilyCurrentlyAbsent'] and len(x['finalDescendantReturnSamples'])==2 and all(not v['members'] for v in x['finalDescendantReturnSamples'])
 assert x['ownLockReleased'] and x['lockDescriptorClosed'] and x['all27PostGenerationFilesExact'] and x['allSevenSDKInputsPreserved'] and x['allThreeOriginalResultsRetained']
 assert x['controlFilesPreserved'] and x['inertControllerAndDependenciesPreserved'] and x['stageFetchLogsPreserved'] and x['createdControlsPreserved'] and x['generationDirectoryIdentityPreserved'] and x['selectedPythonPreserved'] and x['sourceNamespacesExact'] and x['originalThreePhaseCustodyComplete']
 assert not x['nativeExecution'] and not x['testAssertionsOrSelectorsModified'] and not x['automaticRetry'] and not x['automaticRollback'] and not x['foreignRootsAccessedByExecution'] and x['HOMEUnmodified']
 assert not x['wholeUpdaterCLI'] and not x['providerWideValidateGraph'] and x['providerWideValidateGraphOwner']=='UNKNOWN' and not x['checkoutOrIndexClaim']
 assert x['testOutcome']=='ORIGINAL_EIGHT_COMMAND_RETURNED_RAW_LOG_REVIEW_PENDING' and x['controllerReturn']=='REQUIRES_INDEPENDENT_POSTFLIGHT' and not x['fixtureResidueDeletedByController']
 assert all(x['controller'][k]==v for k,v in D['expectedController'].items()) and x['controller']['subreaper'] and x['controller']['pythonOptimize']==0
 assert len(x['knownProcessIdentities'])==D['expectedTrackedChildren']==3 and len(x['commands'])==3
 r['execution']={'identity':ident,'physicalAuthority':'FIRST_CURRENT_OBSERVER_TUPLE_AFTER_EXACT_ROOT_SUPPLIED_WHOLE_BODY_MATCH','status':x['status'],'errors':x['errors'],'boundControllerGitReportedByRoot':D['boundExecutionGit'],'providerFullAttributionStillSeparate':True}
 r['originalProducerFailureRetained']={'status':x['status'],'errors':x['errors'],'accepted':False}
 mpath=ROOT/D['materialization']['path'];mi=bounded_identity(mpath,8388608)
 assert mi==x['controlFilesAfter']['materialization.json'] and {k:mi[k] for k in ('bytes','git','sha256')}==D['expectedMaterialization']
 mraw=mpath.read_bytes();assert digest(mraw)==D['expectedMaterialization'] and bounded_identity(mpath,8388608)==mi;m=json.loads(mraw)
 assert m['status']=='MATERIALIZED_EXACT21_CONSUMER_ORIGINAL_PRODUCERS_NOT_RUN' and m['rootIdentity']==D['expectedRoot'] and m['evidenceIdentity']==D['expectedEvidence'] and not m['errors']
 qpath=ROOT/D['stageReturn']['path'];qi=bounded_identity(qpath,8388608)
 assert {k:qi[k] for k in ('bytes','git','sha256')}=={k:D['stageReturn'][k] for k in ('bytes','git','sha256')} and qi['uid']==999 and qi['mode']=='0o600' and qpath.lstat().st_nlink==1
 qraw=qpath.read_bytes();assert digest(qraw)=={k:D['stageReturn'][k] for k in ('bytes','git','sha256')} and bounded_identity(qpath,8388608)==qi;q=json.loads(qraw)
 assert q['status']==D['stageReturn']['status'] and not q['errors'] and q['locksReleased'] and q['root']==D['expectedRoot'] and q['evidence']==D['expectedEvidence']
 assert q['full21SourceTuplesAnd35EntriesExact'] and q['all48ClosedStreamsAnd24PayloadBodiesExact'] and q['controlsPreserved'] and q['selectedPythonAndGHExact']
 assert q['sourceCommit']==D['sourceCommit'] and q['sourceTree']==D['sourceTree'] and q['sdkCommit']==D['sdkCommit'] and q['materialization']['identity']==mi
 assert len(q['knownProcessIdentities'])==D['expectedHistoricalProcesses']==26 and len(q['samples'])==2 and len(q['entryReturnSamples'])==2 and all(not v['matches'] for v in q['samples']+q['entryReturnSamples'])
 r['stageReturn']={'identity':qi,'physicalAuthority':'FIRST_CURRENT_OBSERVER_TUPLE_AFTER_EXACT_ROOT_SUPPLIED_WHOLE_BODY_MATCH','status':q['status'],'historicalObserverOwnReturnNowIncludedInKnownScope':q['observer']}
 known=list(q['knownProcessIdentities'])+[{'pid':q['observer']['pid'],'startTicks':q['observer']['startTicks'],'last':q['observer']}]+list(x['knownProcessIdentities'])+[{'pid':x['controller']['pid'],'startTicks':x['controller']['startTicks'],'last':x['controller']}]
 assert len({(v['pid'],v['startTicks']) for v in known})==len(known)==D['expectedKnownUnion']==31
 r['knownProcessIdentities']=known
 ids={(v['pid'],v['startTicks']) for v in known};groups={v['last']['pgid'] for v in known};sessions={v['last']['sid'] for v in known}
 assert len(groups)==D['expectedKnownGroups']==31 and len(sessions)==D['expectedKnownSessions']==30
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
 assert inputs['root']==str(ROOT) and inputs['sourceBasis']['baseCommit']==D['sourceCommit'] and inputs['sourceBasis']['baseTree']==D['sourceTree'] and inputs['sourceBasis']['sdkCommit']==D['sdkCommit'] and inputs['sourceBasis']['sourceKind']==D['sourceKind'] and inputs['sourceBasis']['noCheckoutOrIndexClaim']
 assert len(inputs['sourceFiles'])==D['expectedInitialFiles']==21 and sum(v['bytes'] for v in inputs['sourceFiles'])==D['expectedInitialBytes']==559268
 assert len(inputs['postInstallerFiles'])==D['expectedSourceFiles']==27 and sum(v['bytes'] for v in inputs['postInstallerFiles'])==D['expectedPostInstallerBytes']==609585
 assert x['expectedOriginalCommands']==inputs['commands'] and x['explicitEnvironment']=={'TMPDIR':str(ROOT/'tmp'),'PYTHONDONTWRITEBYTECODE':'1','PYTHONNOUSERSITE':'1','PYTHONUTF8':'1'}
 assert inputs['explicitEnvironment']=={'TMPDIR':'ROOT/tmp','PYTHONDONTWRITEBYTECODE':'1','PYTHONNOUSERSITE':'1','PYTHONUTF8':'1','HOME':'UNCHANGED'}
 expected_all={v['path']:v for v in inputs['postInstallerFiles']};initial={v['path']:v for v in inputs['sourceFiles']}
 assert len(expected_all)==27 and len(initial)==21 and len(inputs['installerOutputs'])==6 and set(expected_all)-set(initial)=={v['path'] for v in inputs['installerOutputs']}
 assert x['before']==m['after']==q['sourceAfter'] and set(x['before'])==set(initial)
 installed=x['commands'][0]['after'];produced=x['commands'][1]['after']
 assert set(installed)==set(produced)==set(x['after'])==set(expected_all) and x['commands'][2]['after']==produced==x['after']
 assert all(installed[path]==x['before'][path] for path in initial)
 assert all({k:installed[path][k] for k in ('bytes','git','sha256')}=={k:expected_all[path][k] for k in ('bytes','git','sha256')} for path in expected_all)
 assert all(produced[path]==installed[path] for path in expected_all if path!=D['pbxRelativePath'])
 assert {k:produced[D['pbxRelativePath']][k] for k in ('bytes','git','sha256')}==D['expectedPBX'] and {k:installed[D['pbxRelativePath']][k] for k in ('bytes','git','sha256')}==D['expectedOriginalPBX']
 r['sourceAfter']={}
 for path,want in x['after'].items():
  tick();rel=pathlib.PurePosixPath(path);assert not rel.is_absolute() and '..' not in rel.parts
  actual=bounded_identity(ROOT/path,want['bytes']);assert actual==want and (ROOT/path).lstat().st_nlink==1,'retained source/product tuple changed: '+path
  r['sourceAfter'][path]=actual
 assert sum(v['bytes'] for v in r['sourceAfter'].values())==D['expectedProducedBytes']==610674
 for target in inputs['installerOutputs']:
  template=next(v for v in inputs['sourceFiles'] if v['group']=='sdk' and v['git']==target['git'])
  assert (ROOT/target['path']).read_bytes()==(ROOT/template['path']).read_bytes()
 r['sourceInventoryAfter']=source_inventory();r['sdkInventoryAfter']=source_inventory(SDK)
 assert r['sourceInventoryAfter']==x['sourceInventoryAfter'] and len(r['sourceInventoryAfter'])==D['expectedSourceEntries']==34
 assert r['sdkInventoryAfter']==x['sdkInventoryAfter'] and len(r['sdkInventoryAfter'])==D['expectedSDKEntries']==8
 expected_source_members={**{v:'directory' for v in inputs['postInstallerSourceDirectories'] if v},**{v['originalPath']:'file' for v in inputs['postInstallerFiles'] if v['group']=='source'}}
 assert {v['path']:v['kind'] for v in r['sourceInventoryAfter']}==expected_source_members
 assert all(v['uid']==999 and not v['symlink'] and (v['kind']!='file' or v['nlink']==1) for v in r['sourceInventoryAfter']+r['sdkInventoryAfter'])
 assert all(x['after'][path]==x['before'][path] for path in initial if path.startswith('sdk/'))
 for base in (SRC,SDK):
  for parent in [base,*base.parents]:assert not os.path.lexists(parent/'.git')
 r['dependenciesAfter']={}
 assert x['inertControllerAndDependenciesBefore']==x['inertControllerAndDependenciesAfter']==q['dependenciesAfter'] and len(q['dependenciesAfter'])==3
 for path,want in x['inertControllerAndDependenciesAfter'].items():
  tick();actual=bounded_identity(ROOT/path,want['bytes']);assert actual==want and (ROOT/path).lstat().st_nlink==1
  r['dependenciesAfter'][path]=actual
 r['controlFilesAfter']={}
 for path,want in x['controlFilesAfter'].items():
  tick();actual=bounded_identity(EVID/path,want['bytes']);assert actual==want and (EVID/path).lstat().st_nlink==1
  r['controlFilesAfter'][path]=actual
 assert set(r['controlFilesAfter'])=={'EXECUTION-INPUTS.json','FIRST-INSERTION-INPUTS.json','materialization.json','PYTHON-OBSERVATION.json'}
 cpath=ROOT/D['consumerInput']['path'];craw=cpath.read_bytes()
 assert digest(craw)=={k:D['consumerInput'][k] for k in ('bytes','git','sha256')} and bounded_identity(cpath,len(craw))==r['controlFilesAfter']['FIRST-INSERTION-INPUTS.json'];consumer=json.loads(craw)
 assert consumer['receiving']['commit']==D['sourceCommit'] and consumer['receiving']['tree']==D['sourceTree'] and consumer['product']['commit']==D['sdkCommit'] and len(consumer['sourceRows'])==20
 r['createdControlsAfter']={}
 for path,want in x['createdControlsAfter'].items():
  tick();rel=pathlib.PurePosixPath(path);assert not rel.is_absolute() and '..' not in rel.parts
  actual=bounded_identity(EVID/path,want['bytes']);assert actual==want and (EVID/path).lstat().st_nlink==1 and {k:actual[k] for k in ('bytes','git','sha256')}==D['createdControls'][path]
  r['createdControlsAfter'][path]=actual
 assert set(r['createdControlsAfter'])==set(D['createdControls'])=={'BASELINE.json','generation01/APPLY-FIRST-INSERTION.py','generation01/OPERATOR-BINDING.json','generation01/RECEIPT.json'}
 assert r['createdControlsAfter']['BASELINE.json']==x['actualPostInstallerBaseline'] and r['createdControlsAfter']['generation01/APPLY-FIRST-INSERTION.py']==x['actualBoundWireOperator'] and r['createdControlsAfter']['generation01/RECEIPT.json']==x['actualGenerationReceipt']
 baseline_raw=(EVID/'BASELINE.json').read_bytes();assert digest(baseline_raw)==D['createdControls']['BASELINE.json'];baseline=json.loads(baseline_raw)
 assert baseline['schema']=='hanlin-sdk-first-insertion-baseline.v1' and baseline['sourceCommit']==D['sourceCommit'] and baseline['sourceTree']==D['sourceTree'] and baseline['sdkCommit']==D['sdkCommit']
 for path,key in ((SRC,'rootTuple'),(EVID,'evidenceTuple')):
  value=directory_identity(path);assert baseline[key]=={'path':str(path),'device':value['dev'],'inode':value['inode'],'uid':value['uid'],'gid':value['gid'],'mode':int(value['mode'],8)}
 baseline_rows={v['path']:v['actual'] for v in baseline['rows']}
 assert len(baseline['rows'])==len(baseline_rows)==20 and set(baseline_rows)=={v['path'] for v in consumer['sourceRows']}
 binding_raw=(EVID/'generation01/OPERATOR-BINDING.json').read_bytes();assert digest(binding_raw)==D['createdControls']['generation01/OPERATOR-BINDING.json'];binding=json.loads(binding_raw)
 template_raw=(ROOT/D['wireTemplate']['path']).read_bytes();assert digest(template_raw)=={k:D['wireTemplate'][k] for k in ('bytes','git','sha256')}
 bound_raw=(EVID/'generation01/APPLY-FIRST-INSERTION.py').read_bytes();assert digest(bound_raw)==D['createdControls']['generation01/APPLY-FIRST-INSERTION.py']
 expected_bindings=[("W_PATH = None\n","W_PATH = "+repr(str(SRC))+"\n"),("E_PATH = None\n","E_PATH = "+repr(str(EVID))+"\n"),("BASELINE_GIT = None\n","BASELINE_GIT = "+repr(D['createdControls']['BASELINE.json']['git'])+"\n")]
 assert binding['schema']=='hanlin-sdk-first-insertion-three-actual-bindings.v1' and binding['before']==digest(template_raw) and binding['after']==digest(bound_raw) and binding['bindings']==[{'before':a,'after':b} for a,b in expected_bindings] and binding['wholeInverseExact']
 reverse=bound_raw.decode('utf-8')
 for old,new in reversed(expected_bindings):
  assert reverse.count(new)==1;reverse=reverse.replace(new,old,1)
 assert reverse.encode('utf-8')==template_raw and binding['baseline']==x['actualPostInstallerBaseline']
 generation_raw=(EVID/'generation01/RECEIPT.json').read_bytes();assert digest(generation_raw)==D['createdControls']['generation01/RECEIPT.json'];generation=json.loads(generation_raw)
 assert generation['schema']=='HANLIN_ORIGINAL_SHORTCUTS_FIRST_INSERTION01' and generation['status']=='PASS'
 assert generation['inputGit']==D['consumerInput']['git'] and generation['baselineGit']==D['createdControls']['BASELINE.json']['git'] and generation['sourceCommit']==D['sourceCommit'] and generation['sourceTree']==D['sourceTree'] and generation['sdkCommit']==D['sdkCommit']
 assert generation['generatorInvocationAttempts']==generation['generatorInvocationsWithRealOutput']==generation['idempotencyInvocations']==1 and generation['pbxWriteAttempted'] and generation['pbxWriteCompleted']
 assert generation['allOther19SourceFilesExact'] and generation['allOtherExistingRawObjectSpansExact'] and generation['allTopLevelGraphFieldsExact'] and generation['allOtherGraphObjectsExact'] and generation['fullPBXFirstInsertionReverseExact'] and generation['idempotencyExact'] and generation['sixBindingsExact'] and generation['configUnchanged']
 assert not generation['wholeUpdaterCLI'] and not generation['providerWideValidateGraph'] and not generation['automaticRollback'] and generation['nativeAcceptance']=='NOT_RUN' and generation['singleActualProductWrite']=='AI_HLY.xcodeproj/project.pbxproj' and generation['manifestChangedFields']==[]
 assert generation['originalPBX']==D['expectedOriginalPBX'] and generation['producedPBX']==D['expectedPBX']
 assert set(generation['before'])==set(generation['after'])==set(baseline_rows) and all(stable(generation['before'][path])==stable(baseline_rows[path]) for path in baseline_rows)
 physical_pairs=[('baseline:'+path,row,installed['source/'+path]) for path,row in baseline_rows.items()]+[('generated:'+path,row,x['after']['source/'+path]) for path,row in generation['after'].items()]
 physical_pairs += [('consumer-input',generation['originalInputsAfter'],r['controlFilesAfter']['FIRST-INSERTION-INPUTS.json']),('baseline-control',generation['originalBaselineAfter'],r['createdControlsAfter']['BASELINE.json'])]
 for label,wrapped,flat in physical_pairs:
  assert {k:wrapped[k] for k in ('bytes','git','sha256')}=={k:flat[k] for k in ('bytes','git','sha256')},label
  physical=wrapped['physical'];assert physical['nlink']==1 and physical['size']==flat['bytes']
  assert {'dev':physical['device'],'inode':physical['inode'],'uid':physical['uid'],'gid':physical['gid'],'mode':oct(physical['mode']),'mtime_ns':str(physical['mtime_ns']),'ctime_ns':str(physical['ctime_ns'])}=={k:flat[k] for k in ('dev','inode','uid','gid','mode','mtime_ns','ctime_ns')},label
 pbx_raw=(ROOT/D['pbxRelativePath']).read_bytes();assert digest(pbx_raw)==D['expectedPBX'] and bounded_identity(ROOT/D['pbxRelativePath'],len(pbx_raw))==x['actualPBX']==x['after'][D['pbxRelativePath']]
 pbx_text=pbx_raw.decode('utf-8');reverse=pbx_text
 assert len(generation['inverseGroups'])==10 and set(generation['addedGraphObjects'])=={v['id'] for v in consumer['graph']['newObjects']} and set(generation['changedGraphObjects'])=={v['id'] for v in consumer['graph']['modifiedExistingObjects']}
 assert {v['object'] for v in generation['inverseGroups']}==set(generation['addedGraphObjects'])|set(generation['changedGraphObjects'])
 for group in sorted(generation['inverseGroups'],key=lambda item:item['afterOffsetCharacters'],reverse=True):
  offset=group['afterOffsetCharacters'];current=group['after']
  assert len(pbx_text[:offset].encode('utf-8'))==group['afterOffsetUTF8'] and reverse[offset:offset+len(current)]==current
  reverse=reverse[:offset]+group['before']+reverse[offset+len(current):]
 assert digest(reverse.encode('utf-8'))==D['expectedOriginalPBX']
 r['retainedPBX']={'identity':x['actualPBX'],'original':D['expectedOriginalPBX'],'fullTenGroupInverseExact':True,'originalGeneratorNotReexecuted':True}
 r['retainedGeneration']={'identity':x['actualGenerationReceipt'],'reportedStatus':generation['status'],'originalProducerAccepted':False}
 py_path=EVID/'PYTHON-OBSERVATION.json';praw=py_path.read_bytes();assert praw==inputs['pythonTool']['rawObservation'].encode() and digest(praw)==inputs['pythonTool']['originalObservation']==x['pythonObservationRecord']
 python_expected=json.loads(praw);r['pythonAfter']=selected_python_observation()
 assert r['pythonAfter']==x['pythonBefore']==x['pythonAfter']==q['pythonAfter']==m['pythonAfter']
 gh=inputs['gitDelivery'];r['ghAfter']=executable_observation(gh['path'],gh['resolved'],gh['sha256'],gh['bytes']);assert r['ghAfter']==q['ghAfter']==m['ghAfter']
 r['commandStreams']=[];r['allocationObservations']=[]
 for i,command in enumerate(x['commands']):
  expected=D['commands'][i];original=inputs['commands'][i]
  assert command['label']==expected['label']==original['label'] and command['argv']==expected['argv']==original['argv'] and command['cwd']==str(SRC)
  assert command['returncode']==expected['reportedReturncode']==0 and not command['ordinaryModuleNonzero'] and command['outerSeconds']==expected['outerSeconds']==original['outerSeconds'] and command['elapsedSeconds']<original['outerSeconds']
  assert command['custodyClosedBeforeNextPhase'] and len(command['returnSamples'])==2 and all(not v['members'] for v in command['returnSamples']) and command['pythonAfter']==x['pythonAfter']
  assert command['log']==command['finalLog'] and command['finalLog']['capture']=='COMPLETE_STABLE' and command['logPath']==expected['logPath']
  assert any(v['pid']==command['directPID'] for v in x['knownProcessIdentities'])
  tick();path=pathlib.Path(command['logPath']);assert path.parent==EVID
  actual=bounded_identity(path,4194304);want={k:v for k,v in command['finalLog'].items() if k!='capture'}
  assert stable(actual)==stable(want) and {k:actual[k] for k in ('bytes','git','sha256')}==expected['logIdentity'] and path.lstat().st_nlink==1
  log_raw=path.read_bytes();assert digest(log_raw)==expected['logIdentity'] and bounded_identity(path,4194304)==actual
  if i==0:
   assert command['sixGenuineOutputsExact'] and command['all21InitialInputsExact']
   assert log_raw.decode('utf-8').splitlines()==[str(SRC/'HanlinMiniAppsApp/ShortcutsSDK'/name) for name in ('HostBindings.swift','Pickers.swift','NativeData.swift','Devices.swift','Spotlight.swift','Diagnostics.swift')]
  elif i==1:
   assert command['allOther26InputsExact'] and json.loads(log_raw)==generation
  else:
   text=log_raw.decode('utf-8')
   seen=re.findall(r"^(test_\w+) \([^\n]+\) \.\.\. ok$",text,re.M)
   assert sorted(seen)==inputs['originalMethodNames']==consumer['execution']['expectedSortedMethods'] and len(seen)==len(set(seen))==8
   assert len(re.findall(r"^Ran 8 tests in [0-9.]+s$",text,re.M))==1 and len(re.findall(r"^OK$",text,re.M))==1
   assert x['actualEightTests']['actualMethodNames']==seen and x['actualEightTests']['count']==8 and x['actualEightTests']['allExactOkLines'] and x['actualEightTests']['skips']==x['actualEightTests']['errors']==x['actualEightTests']['failures']==0
   assert stable(x['actualEightTests']['log'])==stable(actual) and command['temporaryEvidence']==x['temporaryEvidenceAfter']
   r['retainedEightMethodLog']={'identity':actual,'actualMethodNames':seen,'count':8,'exactOkLines':True,'originalAssertionSites':inputs['originalAssertionSites'],'originalProducerAccepted':False,'resourceFailureUnchanged':True}
  r['commandStreams'].append({'label':command['label'],'argv':command['argv'],'returncode':command['returncode'],'path':str(path),'identity':actual,'declaredMethodCount':expected['declaredMethods']})
  r['allocationObservations'].append({'path':str(path),'before':want['allocatedBytes'],'after':actual['allocatedBytes']})
 assert len(r['commandStreams'])==3 and inputs['originalMethodCount']==8 and inputs['originalAssertionSites']==26
 auxiliary_before={'tmp':q['namespaceBeforeObserverReceipt']['directories']['tmp']}
 r['temporaryEvidenceAfter']=temporary_capture();assert r['temporaryEvidenceAfter']==x['temporaryEvidenceAfter'] and r['temporaryEvidenceAfter']['entries']==[]
 assert directory_identity(EVID/'generation01')==q['namespaceBeforeObserverReceipt']['directories']['evidence/generation01']
 r['originalExecutionLimits']=x['limits'];r['originalExecutionUsage']={k:x[k] for k in ('maxSampledFamilyRSSBytes','maxSampledControllerRSSBytes','maximumObservedAllocatedBytes','allocatedBytesBeforeReceipt','controllerMaximumRSSKiB','childrenMaximumRSSKiB','elapsedSeconds')}
 assert x['limits']['observedFamilyRSSAbortBytes']==201326592 and x['limits']['observedControllerRSSAbortBytes']==67108864 and x['limits']['observedWholeNamespaceAbortBytes']==16777216 and x['limits']['receiptReserveBytes']==8388608 and x['limits']['prospectiveWholeSeconds']==165 and x['limits']['providerSeconds']==240 and x['limits']['originalOuterPhaseSeconds']==[20,60,60] and x['limits']['mergedLogBytes']==4194304
 assert x['controllerMaximumRSSKiB']==D['expectedControllerHighWaterKiB']==72924 and x['receiptAllocationReserveBytes']==8388608
 resource_checks={'sampledFamilyRSS':x['maxSampledFamilyRSSBytes']<=201326592,'sampledControllerRSS':x['maxSampledControllerRSSBytes']<=67108864,'controllerHighWaterRSS':x['controllerMaximumRSSKiB']*1024<=67108864,'wholeElapsed':x['elapsedSeconds']<165,'initialRAM':x['entry']['memoryAvailableBytes']>=x['forecast']['requiredRAMBytes'],'initialDisk':x['entry']['freeBytes']>=x['forecast']['requiredDiskBytes'],'initialNamespace':x['entry']['allocatedBytes']+8388608<=16777216,'terminalNamespace':x['allocatedBytesBeforeReceipt']+8388608<=16777216,'maximumObservedNamespace':x['maximumObservedAllocatedBytes']+8388608<=16777216}
 assert [key for key,value in resource_checks.items() if not value]==['controllerHighWaterRSS']
 r['originalResourcePredicateResults']=resource_checks
 r['originalResourceFailure']={'predicate':'controllerMaximumRSSKiB * 1024 <= 67108864','observedKiB':x['controllerMaximumRSSKiB'],'observedBytes':x['controllerMaximumRSSKiB']*1024,'limitBytes':67108864,'passed':False,'producerFailureUnchanged':True}
 r['originalAdmission']=x['admission'];r['originalAdmissionGrantsFutureEntry']=False
 tick();r['namespaceBeforeObserverReceipt']=snapshot_tree(ROOT)
 prior=q['namespaceBeforeObserverReceipt'];current=r['namespaceBeforeObserverReceipt']
 assert len(prior['files'])==D['expectedInitialNamespaceFiles']==76 and len(prior['directories'])==D['expectedInitialNamespaceDirectories']==24
 r['preservedStageStreams']=[]
 assert x['stageFetchLogsBefore']==x['stageFetchLogsAfter'] and len(x['stageFetchLogsAfter'])==D['expectedStageStreams']==48
 for path,want in prior['files'].items():
  assert path in current['files']
  actual=current['files'][path]
  if path==D['pbxRelativePath']:
   assert actual==x['actualPBX'] and want==x['before'][path]
  elif path.startswith('evidence/fetch/'):
   assert stable(actual)==stable(want) and stable(actual)==stable(x['stageFetchLogsAfter'][str(ROOT/path)]),'historical stage stream changed:'+path
   r['preservedStageStreams'].append({'path':path,'identity':actual})
   r['allocationObservations'].append({'path':path,'before':want['allocatedBytes'],'after':actual['allocatedBytes']})
  else:assert actual==want,'historical stage body changed:'+path
 for path,want in prior['directories'].items():assert current['directories'][path]==want
 assert len(r['preservedStageStreams'])==48
 new_files={D['receipt'],D['stageReturn']['path'],'evidence/original-consumer-first-insertion-01.lock'}|{pathlib.Path(v['path']).relative_to(ROOT).as_posix() for v in r['commandStreams']}|{'evidence/'+name for name in D['createdControls']}|{v['path'] for v in inputs['installerOutputs']}
 new_dirs={'source/'+name for name in inputs['postInstallerSourceDirectories'] if name}-set(prior['directories'])
 assert len(new_files)==16 and len(new_dirs)==1 and set(current['files'])==set(prior['files'])|new_files and set(current['directories'])==set(prior['directories'])|new_dirs
 assert len(current['files'])==D['expectedNamespaceFiles']==92 and len(current['directories'])==D['expectedNamespaceDirectories']==25
 assert current['files'][D['receipt']]==ident and current['files'][D['stageReturn']['path']]==qi
 for path,want in r['sourceAfter'].items():assert current['files'][path]==want
 for path,want in r['dependenciesAfter'].items():assert current['files'][path]==want
 for path,want in r['controlFilesAfter'].items():assert current['files']['evidence/'+path]==want
 for path,want in r['createdControlsAfter'].items():assert current['files']['evidence/'+path]==want
 for stream in r['commandStreams']:assert stable(current['files'][pathlib.Path(stream['path']).relative_to(ROOT).as_posix()])==stable(stream['identity'])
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
 r['full27RetainedSourceProductTuplesExact']=True;r['allThreeLogsAndOriginalEightOutcomesRetained']=True;r['allHistoricalStageBodiesPreservedExceptQualifiedPBX']=True;r['controlsPreserved']=True;r['selectedPythonAndGHExact']=True
 tick();r['status']='QUALIFIED_RETAINED_CONSUMER_CUSTODY_AND_KNOWN_RETURN_ORIGINAL_PRODUCER_FAILED'
except BaseException as exc:
 r['status']='FAILED_RETAINED_CONSUMER_RETURN_READER';r['errors'].append(type(exc).__name__+': '+str(exc))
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
 if r['errors']:r['status']='FAILED_RETAINED_CONSUMER_RETURN_READER'
 r['finished']=datetime.datetime.now(datetime.timezone.utc).isoformat();r['elapsedSeconds']=time.monotonic()-start
 if r['elapsedSeconds']>=D['wholeSeconds']:r['errors'].append('bounded reader deadline exceeded');r['status']='FAILED_RETAINED_CONSUMER_RETURN_READER'
 me=procrows().get(os.getpid());r['observer']=me;r['observationsArePointInTime']=True;r['sampledKnownScopeOnlyNoGlobalIdleClaim']=True
 r['maximumRSSKiB']=resource.getrusage(resource.RUSAGE_SELF).ru_maxrss
 b=(json.dumps(r,ensure_ascii=False,indent=2,sort_keys=True)+'\n').encode()
 if not phase_qualified or len(b)>8388608 or os.path.lexists(OUT) or directory_identity(EVID)!=phase_identity or directory_identity(ROOT)!=D['expectedRoot']:
  print(json.dumps({'status':'FAILED_COMPLETE_READER_RECEIPT_NOT_WRITTEN','computedRecordIdentity':digest(b),'errors':r['errors'],'observer':me,'locksReleased':r['locksReleased'],'noTestAdmissionOrObserverReturn':True}),flush=True)
  raise SystemExit(1)
 fd=os.open(OUT,os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
 with os.fdopen(fd,'wb') as f:f.write(b);f.flush();os.fsync(f.fileno())
 print(json.dumps({'path':str(OUT),'identity':digest(b),'status':r['status'],'executionIdentity':D['expectedReceipt'],'errors':r['errors'],'elapsedSeconds':r['elapsedSeconds'],'knownProcesses':r.get('knownProcessCount'),'knownGroups':r.get('knownGroupCount'),'knownSessions':r.get('knownSessionCount'),'locksReleased':r['locksReleased'],'sourceFiles':len(r.get('sourceAfter',{})),'commandStreams':len(r.get('commandStreams',[])),'originalProducerAccepted':False,'originalResourceGatePassed':False,'observer':me,'observerOwnReturnQualified':False,'completeProviderIdentityMustBeCapturedSeparately':True,'testsExecutedByObserver':False,'fullUnittestLogReviewRequired':True,'nativeAcceptance':False,'futureEntryGranted':False},ensure_ascii=False),flush=True)
if r['errors']:raise SystemExit(1)
