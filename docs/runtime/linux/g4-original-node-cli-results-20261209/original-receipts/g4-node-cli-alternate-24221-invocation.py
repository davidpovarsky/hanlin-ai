from pathlib import Path
import os,sys,json,hashlib,subprocess,datetime,time,signal,shutil,re,traceback
staging=Path('/Users/m1/builds/hanlin-linux-g4-node-host-ff770f81-r1');work=Path('/Users/m1/builds/hanlin-linux-g4-node-cli-ff770f81-r1');receipts=work/'receipts';profile=json.loads(sys.argv[1]);stem=profile['stem']
assert not work.exists()
work.mkdir();receipts.mkdir();(work/'tmp').mkdir();(work/'home').mkdir();(work/'npm-cache').mkdir()
(work/'.storage-pin').write_text('conv-ff770f81be75451e8b0afb40f1d7e7da: original CLI alternate-version evidence; root-owned\n')
for name in ['npm-user.config','npm-global.config']:(work/'home'/name).write_text('')
assert stem=='g4-node-cli-alternate-24221'
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def sha(p):
 h=hashlib.sha256()
 with p.open('rb') as f:
  for b in iter(lambda:f.read(1024*1024),b''):h.update(b)
 return h.hexdigest()
def write(name,value):
 with (receipts/name).open('x') as f:f.write(json.dumps(value,indent=2,sort_keys=True)+'\n')
assert not (receipts/(stem+'-operation.json')).exists() and not (receipts/(stem+'-intent.json')).exists()
manifest=staging/'receipts/source-manifest.json';assert sha(manifest)=='237859874da49ceec0197cb6063077ea9a003ed52cca4b8c5077f79727c475a0';m=json.loads(manifest.read_text())
install=staging/'receipts/g4-npm-install-r2-operation.json';assert sha(install)=='dddfb6147e624f4a56d39122510299b49db5ae2cf39a1c74d6454e11841ae095';installed=json.loads(install.read_text());assert installed['status']=='ORIGINAL_NPM_LOCKED_STAGING_PASS'
reconciliation=Path('/Users/m1/builds/hanlin-linux-g4-host-reconciliation-ff770f81-82b6/reconciliation.json');assert sha(reconciliation)=='f43b0c49869de5a6a2e02bf664639067bc7cef72934618ad2c441375c75f12c7'
def bind_source():
 for row in m['files']:
  p=staging/row['stagedPath'];assert p.is_file() and not p.is_symlink() and p.stat().st_size==row['bytes'] and sha(p)==row['sha256'],row['stagedPath']
 return len(m['files'])
assert bind_source()==162
assert sha(staging/'Host/node_modules/.package-lock.json')=='b3b2fd4a4582353d26a8afbbff4e7ca83186c20171032dabad51a82c2ec5bcd2'
tests=[]
for row in profile['files']:
 test=staging/'Host'/row['path'];assert str(test.resolve()).startswith(str((staging/'Host').resolve())+'/') and sha(test)==row['sha256'];tests.append(test)
assert len(tests)==2
review=Path(profile['sourceReviewPath']);assert sha(review)==profile['sourceReviewSHA256'] and review.stat().st_size==profile['sourceReviewBytes']
assert sha(staging/'Host/cli-preload.mjs')=='f1443f786a3fe2e80c735c819242c311399f666cbaf80c6d89813e2903e5a833'
node=Path('/Users/m1/builds/hanlin-linux-upstream-ff770f81/build/upstream-tooling/node-v24.22.1-darwin-arm64/bin/node');assert sha(node)=='6f32069480ec14d52b6d7b1f3c7124cfbbc46203abf5ddf5c65b127435f3f329'
env=dict(installed['environment']);env.update({'HOME':str(work/'home'),'TMPDIR':str(work/'tmp'),'NPM_CONFIG_USERCONFIG':str(work/'home/npm-user.config'),'NPM_CONFIG_GLOBALCONFIG':str(work/'home/npm-global.config'),'NPM_CONFIG_CACHE':str(work/'npm-cache')})
assert 'HANLIN_RUN_LONG_JOBS' not in env
if profile['mcpEvidence']:
 target=work/'mcp-evidence';assert not target.exists();env['HANLIN_MCP_ORDERING_EVIDENCE']=str(target)
state={'cancel':False};signal.signal(signal.SIGTERM,lambda s,f:state.__setitem__('cancel',True));signal.signal(signal.SIGINT,lambda s,f:state.__setitem__('cancel',True))
clock=time.monotonic();deadline=clock+200
def pending():
 if state['cancel']:return 'SIGTERM'
 if time.monotonic()>=deadline:return 'campaign_deadline'
 return None
memory=subprocess.run(['/usr/bin/memory_pressure','-Q'],capture_output=True,timeout=5);(receipts/(stem+'-memory.stdout')).write_bytes(memory.stdout);(receipts/(stem+'-memory.stderr')).write_bytes(memory.stderr);match=re.search(rb'System-wide memory free percentage:\s*(\d+)%',memory.stdout);assert memory.returncode==0 and match and int(match.group(1))>=40
free=shutil.disk_usage(work).free;assert free>=8*1024**3 and not pending()
command=['/usr/bin/nice','-n','19',str(node),'--test','--test-concurrency=1','--test-reporter=tap']
if profile.get('pattern'):command.append('--test-name-pattern='+profile['pattern'])
command.extend(str(test) for test in tests)
record={'schema':1,'operation':'ORIGINAL_NODE_HOST_CLI_ALTERNATE_DESKTOP_VERSION_FIXTURE','profile':profile,'startedUTC':now(),'materializedHostRevision':m['hostRevision'],'currentQualifiedHostRevision':'82b6bdcf6409d5d0fe02392e15fc3fe54c810959','hostTree':m['hostTree'],'latestSourceReconciliationSHA256':sha(reconciliation),'sourceManifestSHA256':sha(manifest),'sourceReviewSHA256':sha(review),'explicitAlternateDesktopVersionScope':True,'declared2450Acceptance':False,'freshOwnedWorkDirectory':str(work),'reusedReadOnlyStaging':str(staging),'actualDesktopNodeVersion':'24.22.1','declaredHostNodeVersion':'24.5.0','nodeSHA256':sha(node),'npmInstallOperationSHA256':sha(install),'command':command,'environment':env,'timeoutSeconds':180,'callerCancellationDeadlineSeconds':200,'initialFreeDiskBytes':free,'initialMemoryFreePercent':int(match.group(1)),'automaticRetry':False,'sourceTestsModified':False,'newTestHarness':False,'embeddedNodeMobileOrBrokerOrPhysicalOrProductAcceptance':False,'performanceComparisonAcceptance':False,'status':'STARTED'}
write(stem+'-intent.json',record);(receipts/(stem+'-invocation.py')).write_bytes(Path(__file__).read_bytes())
sys.dont_write_bytecode=True;sys.path.insert(0,str(staging/'original-poc'));import vmm_driver
try:
 record['execution']=vmm_driver.guarded_invoke(command,work,env,180,stem,cancellation_requested=pending)
 raw=(receipts/(stem+'.stdout.log')).read_text();summary={}
 for field in ['tests','suites','pass','fail','cancelled','skipped','todo']:
  values=re.findall(r'^# '+field+r' (\d+)\s*$',raw,re.M);assert len(values)==1,'missing or ambiguous TAP summary '+field;summary[field]=int(values[0])
 record['tapSummary']=summary;assert summary['pass']==profile['expectedPass'] and summary['fail']==summary['cancelled']==0
 for name in profile['names']:assert re.search(r'^ok \d+ - '+re.escape(name)+r'\s*$',raw,re.M),name
 record['sourceFilesAfterUnchanged']=bind_source();assert record['sourceFilesAfterUnchanged']==162
 assert sha(staging/'Host/node_modules/.package-lock.json')=='b3b2fd4a4582353d26a8afbbff4e7ca83186c20171032dabad51a82c2ec5bcd2'
 record['status']='ORIGINAL_SELECTED_HOST_FIXTURE_PASS'
except BaseException as error:
 record['status']='ORIGINAL_SELECTED_HOST_FIXTURE_FAILED';record['errorType']=type(error).__name__;record['error']=str(error);traceback.print_exc()
finally:
 record['finishedUTC']=now();record['totalSeconds']=time.monotonic()-clock
 for filename in [stem+'.json',stem+'-resource-summary.json',stem+'-resources.jsonl',stem+'.stdout.log',stem+'.stderr.log']:
  p=receipts/filename
  if p.is_file():record[filename]={'bytes':p.stat().st_size,'sha256':sha(p)}
 write(stem+'-operation.json',record);print(json.dumps({k:v for k,v in record.items() if k not in ('environment',)}))
if record['status']!='ORIGINAL_SELECTED_HOST_FIXTURE_PASS':raise SystemExit(1)
