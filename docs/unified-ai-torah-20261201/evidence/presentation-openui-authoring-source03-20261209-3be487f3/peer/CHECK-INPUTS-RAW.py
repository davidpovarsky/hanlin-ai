from pathlib import Path
import json,hashlib,stat,subprocess,re
E=Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/presentation-openui-authoring-source01');D=E/'immutable03';W=Path('/mnt/development/projects/worktrees/hanlin-openui-authoring-contract-3be487f3')
base='c45647429f16ad77da8a307c3bd3cd4af4678040'
sha=lambda b:hashlib.sha256(b).hexdigest()
git=lambda *a:subprocess.run(['git','--no-optional-locks','-C',str(W),*a],capture_output=True,check=True,timeout=10).stdout
assert git('rev-parse','HEAD').decode().strip()==base
assert not git('diff','--cached','--name-only')
old=json.loads((D/'TEST-INPUT-CLOSURE.json').read_bytes());curraw=(D/'SUCCESSOR03-POST-PORTABLE-CUSTODY.json').read_bytes();cur=json.loads(curraw)
orig={r['path']:r for r in old['files']};now={r['path']:r for r in cur['files']};assert orig.keys()==now.keys() and len(now)==304
tree={}
for raw in git('ls-tree','-r','-z',base,'--','AI_HLY/Downstream/RuntimeCore/Node/Host','Scripts/MiniApps').split(b'\0'):
 if not raw:continue
 meta,path=raw.split(b'\t',1);mode,kind,oid=meta.split(b' ');assert kind==b'blob';tree[path.decode()]={'gitMode':mode.decode(),'originalGitBlob':oid.decode()}
assert tree.keys()==now.keys()
changed=[];unchanged=[];modecounts={}
for path,row in now.items():
 p=W/path;s=p.lstat();assert stat.S_ISREG(s.st_mode) and not p.is_symlink()
 b=p.read_bytes();m=stat.S_IMODE(s.st_mode)
 oid=hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()
 assert len(b)==row['bytes'] and sha(b)==row['sha256'] and m==row['physicalMode'] and oid==row['currentGitBlob'],path
 assert tree[path]['gitMode']==row['gitMode']==orig[path]['gitMode'] and tree[path]['originalGitBlob']==row['originalGitBlob']==orig[path]['originalGitBlob']
 modecounts[oct(m)]=modecounts.get(oct(m),0)+1
 if row['currentGitBlob']!=row['originalGitBlob']:changed.append(path)
 else:
  assert row==orig[path],path
  unchanged.append(path)
assert sorted(changed)==sorted(cur['changedPaths'])==sorted(git('diff','--name-only').decode().splitlines()) and len(changed)==2
assert len(unchanged)==302
ledger=json.loads((D/'SUCCESSOR03-TEST-LEDGER.json').read_bytes())
method_count=0;run_checks=[]
for entry in ledger['currentRuns']:
 rd=D/entry['directory'];rb=(rd/'RESULT.json').read_bytes();res=json.loads(rb);stdout=(rd/'stdout.log').read_bytes();stderr=(rd/'stderr.log').read_bytes()
 assert sha(rb)==entry['resultSHA256'] and sha(stdout)==entry['stdoutSHA256']
 for log in res['logs']:
  b=(rd/log['path']).read_bytes();assert len(b)==log['bytes'] and sha(b)==log['sha256']
 assert res['returncode']==0 and res['timedOut'] is False and res['timeoutSeconds']==120
 assert res['productSHA256']==cur['sourceSHA256'] and res['testSHA256']==cur['testSHA256']
 assert not res['signals'] and not res['fixtureResidue'] and stderr==b''
 assert res['knownScopeObservations']==[{'pid':'ESRCH','pgid':'ESRCH'}]*2
 st=stdout.decode();passes=int(re.search(r'^ℹ pass (\d+)$',st,re.M).group(1));tests=int(re.search(r'^ℹ tests (\d+)$',st,re.M).group(1))
 assert passes==tests==entry['reportedMethods'] and re.search(r'^ℹ fail 0$',st,re.M) and re.search(r'^ℹ cancelled 0$',st,re.M)
 method_count+=tests
 run_checks.append({'directory':entry['directory'],'resultSHA256':sha(rb),'stdoutSHA256':sha(stdout),'methods':tests,'sameSourceTestBytes':True,'naturalZero':True,'knownPairAbsentTwiceRecorded':True,'stderrEmpty':True})
assert method_count==5
out={'scope':'Independent current304 physical and immutable raw-run join; no tests or observer executed','base':base,'headExact':True,'indexEmpty':True,'fullKnownInputGitMembershipExact':True,'inputRows':304,'unchangedOriginalRows':302,'changedPaths':sorted(changed),'physicalModeCounts':modecounts,'currentCustodySHA256':sha(curraw),'everyPhysicalByteModeAndGitBlobExact':True,'originalInputsManifestSHA256':sha((D/'TEST-INPUT-CLOSURE.json').read_bytes()),'currentReportedMethods':method_count,'rawRuns':run_checks,'knownClosureIsRecordedAuthorEvidence':True,'candidateOrNativeExecuted':False}
print(json.dumps(out,ensure_ascii=False))
