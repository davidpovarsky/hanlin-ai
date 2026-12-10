import os,json,hashlib,stat,pathlib,datetime,time,ast
E=pathlib.Path('/dev/shm/hanlin-sdk-canonical-test-selection-installer-3be487f3');D=E/'candidate01'
driver=os.environ['TASK_DRIVER'];vectorRaw=os.environ['TASK_VECTOR']
assert (E/'RUN.py').read_text()==driver and (E/'INPUTS.json').read_text()==vectorRaw
tree=ast.parse(driver); wanted={'utc','digest','snap','allocated','group_sample'}
functions=[n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name in wanted];assert len(functions)==5
exec(compile(ast.Module(body=functions,type_ignores=[]),'original-read-only-functions','exec'),globals())
sha=lambda b:hashlib.sha256(b).hexdigest()
exec(compile(os.environ['TASK_ORIGINAL_WRITER'],'original-absent-only-writer','exec'),globals())
V=json.loads(vectorRaw);stage=json.loads((D/'STAGED-INPUTS.json').read_text());result=json.loads((D/'RESULT.json').read_text());launch=json.loads((D/'LAUNCH.json').read_text());post=json.loads((D/'POSTRUN.json').read_text())
required={'RESULT.json':'e09d12f034373a16514efaecae3c47436ed3254e8bb7727c8b6a0ec34dc64022','PROVIDER-TERMINAL.json':'b726ed383b183b6927e3f2335bee0b0b4db8f2d4f57e8ccfd9ecbbe880b05850','CONTROLLER-LAUNCH.json':'b77e68b9243322997d09cf01763bec7279184000616f36026e0147eeb9a66e54','stderr.log':'d773cf2b9c70ec0b0ec71a188f5d74939de8895226ee35a0b605b602a69fd912','POSTRUN.json':'6cfffe6ba70e2c6f5ab54e73d53fb62c35e62b87c5b95bb9ed24eac9c63babc3','STAGE.json':'34e6dc4b9be3fa68438b6316ad5b26b59e899bb27a2b5f5928396ad8b4503f9b','STAGED-INPUTS.json':'e393410181df7f4324d5154dafd6a8455cd2c2297708dc49fbe0f6c4471bbf94'}
assert digest(E/'baseline01'/'ROOT-CLOSURE.json')=='350b1f28ce3779ff1dc1bbc1025ca76629750e5030e6d55925cc8e8de3e86f9b'
for name,h in required.items():assert digest(D/name)==h,name
provider=json.loads((D/'PROVIDER-TERMINAL.json').read_text());controller=json.loads((D/'CONTROLLER-LAUNCH.json').read_text())
for row in stage['rows']:
 assert snap(pathlib.Path(row['physical']))==row['physicalIdentity']
for row in V['tools']+V['protected']:assert snap(pathlib.Path(row['path']))==row
for row in V['toolLinks']:
 p=pathlib.Path(row['path']);s=p.lstat()
 assert p.is_symlink() and os.readlink(p)==row['linkTarget'] and str(p.resolve(strict=True))==row['resolvedPath']
 assert {k:v for k,v in row.items() if k not in ['isSymlink','linkTarget','resolvedPath']}=={'path':str(p),'bytes':s.st_size,'mode':stat.S_IMODE(s.st_mode),'uid':s.st_uid,'gid':s.st_gid,'nlink':s.st_nlink,'device':s.st_dev,'inode':s.st_ino,'mtimeNs':s.st_mtime_ns}
assert launch['pid']==launch['observedPGID']==result['pid']==result['pgid']==162923
assert result['returncode']==0 and result['terminationReason'] is None and result['timedOut'] is False and result['signals']==[]
assert result['selectedMethods']==18 and result['phase']=='candidate01' and result['testLogicUnchanged']
assert all(post[k] for k in ['all9SourceFilesExact','allProtected16RowsExact','all6ToolIdentitiesExact','allSourcePhysicalIdentitiesExact','sourceAndAuthorityControlsExact']) and post['remainingObservedGroupMembers']==[]
import re
err=(D/'stderr.log').read_text()
cases=re.findall(r'^(test_[A-Za-z0-9_]+) \\(test_install\\.(SDKInstallTests\\.test_[A-Za-z0-9_]+)\\) \\.\\.\\. ok$',err,re.M)
assert len(cases)==18 and len({x[1] for x in cases})==18
assert sorted(x[1] for x in cases)==sorted(V['expectedCandidateMethodNames'])
assert all(x[1]=='SDKInstallTests.'+x[0] for x in cases)
assert 'Ran 18 tests in 14.677s' in err and err.endswith('\\nOK\\n') and not re.search(r'\\b(FAIL|ERROR|SKIP|skipped|expected failure|unexpected success)\\b',err)
assert (D/'stdout.log').read_bytes()==b''
pids=sorted({162699,162698,162918,162917,162923}|{r['pid'] for r in result['observedProcesses']});pgids=[162698,162917,162923]
def state(kind,n):
 try:(os.killpg if kind=='pgid' else os.kill)(n,0);return 'PRESENT'
 except ProcessLookupError:return 'ESRCH'
 except PermissionError:return 'EPERM'
def probe():
 rows=[{'kind':kind,'id':n,'state':state(kind,n)} for kind,ids in [('pid',pids),('pgid',pgids)] for n in ids]
 ns=[]
 for p in pathlib.Path('/proc').iterdir():
  if not p.name.isdecimal() or int(p.name)==os.getpid():continue
  try:
   cmd=(p/'cmdline').read_bytes().replace(b'\0',b' ').decode(errors='replace')
   try:cwd=os.readlink(p/'cwd')
   except (FileNotFoundError,PermissionError,ProcessLookupError):cwd=''
   if str(E) in cmd or cwd.startswith(str(E)):ns.append({'pid':int(p.name),'cwd':cwd,'command':cmd[:2000]})
  except (FileNotFoundError,PermissionError,ProcessLookupError):continue
 return {'atUTC':utc(),'known':rows,'namespaceProcesses':ns,'childGroupRows':group_sample(162923)}
observations=[probe()];time.sleep(.3);observations.append(probe())
assert all(x['state']=='ESRCH' for o in observations for x in o['known']) and all(not o['namespaceProcesses'] and not o['childGroupRows'] for o in observations)
allocation=allocated(E);assert allocation['bytes']<64*1024**2
tmpRows=[{'path':str(p.relative_to(D/'tmp')),'directory':p.is_dir(),'bytes':p.lstat().st_size} for p in (D/'tmp').rglob('*')]
record={'schemaVersion':1,'kind':'ROOT_INDEPENDENT_INSTALLER_CANDIDATE_ACCEPTANCE','observedUTC':utc(),'reviewer':'agent-d14b8a6f85cc47e1a22c53d1d47477a3','resourceNotice':'msg-6fb747241d904e699000589649b939d4','providerJob':'job_3ee89b778640','rawOutcome':'Ran 18 tests in 14.677s; OK','classification':'PASS_EXACT_ORIGINAL_FULL_INSTALLER_18','classificationMeaning':'All18 original module methods passed against fixed f271 candidate under unchanged controls. This qualifies the portable installer cohort, not native or full Hanlin system acceptance.','methods':18,'failureAssertionsOrSubtests':0,'acceptedMethodNames':[x[1] for x in cases],'rawHashes':required,'providerTerminal':{'path':str(D/'PROVIDER-TERMINAL.json'),'sha256':required['PROVIDER-TERMINAL.json']},'controllerRecord':controller,'sourceNinePhysicalIdentitiesExact':True,'protectedSixteenPhysicalIdentitiesExact':True,'toolsSixAndLinksThreeExact':True,'observations':observations,'allKnownPIDAndGroupsAbsentTwice':True,'allocationBeforeClosure':allocation,'fixtureRootEmpty':not any((D/'fixture-tmp').iterdir()),'tmpRootEmpty':not any((D/'tmp').iterdir()),'retainedTmpRows':tmpRows,'retainedBaselineNoCleanup':True,'baselineClassification':'EXPECTED_FEATURE_ABSENCE','baselineRawOutcome':'FAILED (failures=17)','baselineRootClosureSHA256':'350b1f28ce3779ff1dc1bbc1025ca76629750e5030e6d55925cc8e8de3e86f9b','nativeAcceptance':False,'get19':'NOT_RUN','resourceLimitChanged':False}

raw=json.dumps(record,ensure_ascii=False,indent=2)+'\n';receipt=put(D/'ROOT-CLOSURE.json',raw,0o600)
assert allocated(E)['bytes']<64*1024**2
print(json.dumps({'closure':receipt,'classification':record['classification'],'rawOutcome':record['rawOutcome'],'allKnownPIDAndGroupsAbsentTwice':True,'observations':observations,'controller':controller,'allocationAfterClosure':allocated(E),'fixtureRootEmpty':record['fixtureRootEmpty'],'tmpRootEmpty':record['tmpRootEmpty'],'tmpRows':tmpRows,'noAdditionalRun':True},ensure_ascii=False))
