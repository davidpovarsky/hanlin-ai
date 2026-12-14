from pathlib import Path
import os,sys,json,hashlib,subprocess,datetime,time,signal,shutil,re,traceback
work=Path('/Users/m1/builds/hanlin-linux-g4-node-host-ff770f81-r1');receipts=work/'receipts';stem='g4-npm-install-r2'
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def sha(p):
 h=hashlib.sha256()
 with p.open('rb') as f:
  for b in iter(lambda:f.read(1024*1024),b''):h.update(b)
 return h.hexdigest()
def write(name,value):
 p=receipts/name
 with p.open('x') as f:f.write(json.dumps(value,indent=2,sort_keys=True)+'\n')
assert not (receipts/(stem+'-operation.json')).exists()
manifest=receipts/'source-manifest.json';assert sha(manifest)=='237859874da49ceec0197cb6063077ea9a003ed52cca4b8c5077f79727c475a0'
m=json.loads(manifest.read_text());assert m['fileCount']==162 and m['hostRevision']=='7b71827eaf285d8550cf5459d013105256fe314c'
def bind_source():
 result=[]
 for row in m['files']:
  p=work/row['stagedPath'];assert p.is_file() and not p.is_symlink() and p.stat().st_size==row['bytes'] and sha(p)==row['sha256'],row['stagedPath']
  result.append({'path':row['stagedPath'],'sha256':row['sha256'],'bytes':row['bytes']})
 return result
before=bind_source();assert not (work/'Host/node_modules').exists() and not list((work/'npm-cache').iterdir())
node=Path('/Users/m1/builds/hanlin-linux-upstream-ff770f81/build/upstream-tooling/node-v24.22.1-darwin-arm64/bin/node')
npm=node.parent.parent/'lib/node_modules/npm/bin/npm-cli.js';npmp=node.parent.parent/'lib/node_modules/npm/package.json'
assert node.is_file() and not node.is_symlink() and node.stat().st_size==122545856
assert sha(npmp)=='f6478d5600180a23f73e4217610c7709a71cedb4ae13f6c3e15ecb457f5d4fd6'
env={'PATH':str(node.parent)+':/usr/bin:/bin:/usr/sbin:/sbin','LANG':'en_US.UTF-8','LC_ALL':'C','TMPDIR':str(work/'tmp'),'PYTHONDONTWRITEBYTECODE':'1','PYTHONNOUSERSITE':'1','GIT_CONFIG_NOSYSTEM':'1','GIT_CONFIG_GLOBAL':'/dev/null','GIT_TERMINAL_PROMPT':'0'}
assert 'HANLIN_RUN_LONG_JOBS' not in env
signal_state={'requested':False}
def request_cancel(signum,frame):signal_state['requested']=True
signal.signal(signal.SIGTERM,request_cancel);signal.signal(signal.SIGINT,request_cancel)
started=time.monotonic();deadline=started+200
def pending():
 if signal_state['requested']:return 'SIGTERM'
 if time.monotonic()>=deadline:return 'campaign_deadline'
 return None
tool=subprocess.run([str(node),'-p','JSON.stringify({version:process.version,arch:process.arch,platform:process.platform,versions:process.versions})'],cwd=str(work),env=env,capture_output=True,timeout=10)
(receipts/(stem+'-toolchain.stdout')).write_bytes(tool.stdout);(receipts/(stem+'-toolchain.stderr')).write_bytes(tool.stderr);assert tool.returncode==0
identity=json.loads(tool.stdout);assert identity['version']=='v24.22.1' and identity['arch']=='arm64' and identity['platform']=='darwin'
memory=subprocess.run(['/usr/bin/memory_pressure','-Q'],capture_output=True,timeout=5);(receipts/(stem+'-memory.stdout')).write_bytes(memory.stdout);(receipts/(stem+'-memory.stderr')).write_bytes(memory.stderr);assert memory.returncode==0
match=re.search(rb'System-wide memory free percentage:\s*(\d+)%',memory.stdout);assert match and int(match.group(1))>=40
free=shutil.disk_usage(work).free;assert free>=8*1024**3
assert not pending()
for configName in ['npm-user.config','npm-global.config']:
 with (work/'home'/configName).open('x') as config:config.write('')
write(stem+'-correction-decision.json',{'schema':1,'atUTC':now(),'previousOperation':'g4-npm-install','actualPreviousFailure':'npm double-loading the same /dev/null config as global and user before config resolution','previousExit':1,'original162SourcesUnchanged':True,'nodeModulesAbsentAndCacheEmpty':True,'correction':'Two distinct empty owned config files; same original npm/lock/source/guard/limits; no credential values or package substitutions.','automaticRetry':False,'explicitAttempt':2})
command=['/usr/bin/nice','-n','19',str(node),str(npm),'--prefix',str(work/'Host'),'--cache',str(work/'npm-cache'),'--userconfig='+str(work/'home/npm-user.config'),'--globalconfig='+str(work/'home/npm-global.config'),'ci','--ignore-scripts','--no-audit','--no-fund','--fetch-retries=0','--fetch-timeout=20000','--maxsockets=2']
record={'schema':1,'operation':'ORIGINAL_NPM_LOCKED_DEPENDENCY_STAGING','startedUTC':now(),'hostRevision':m['hostRevision'],'hostTree':m['hostTree'],'sourceManifestSHA256':sha(manifest),'sourceFilesBefore':len(before),'declaredHostNodeVersion':'24.5.0','actualDesktopNode':identity,'nodeSHA256':sha(node),'npmVersion':json.loads(npmp.read_text())['version'],'npmPackageSHA256':sha(npmp),'command':command,'environment':env,'initialFreeDiskBytes':free,'initialMemoryFreePercent':int(match.group(1)),'originalGuardSHA256':'69c32d2871d39ba9d1397d8da4ae8bfcf1d9cdde52eb7bb2623556a6059787b4','originalLauncherSHA256':'aa218760f02ca270c516123f373e2ec737c13bc6c00895db7574593c274b0578','commandTimeoutSeconds':180,'callerCancellationDeadlineSeconds':200,'retryCount':0,'explicitAttempt':2,'previousFailureRetained':True,'dependencyInstallScriptsAllowed':False,'testsExecuted':0,'embeddedOrProductOrDistributionAcceptance':False,'status':'STARTED'}
write(stem+'-intent.json',record);(receipts/(stem+'-invocation.py')).write_bytes(Path(__file__).read_bytes())
sys.dont_write_bytecode=True;sys.path.insert(0,str(work/'original-poc'))
import vmm_driver
try:
 record['execution']=vmm_driver.guarded_invoke(command,work,env,180,stem,cancellation_requested=pending)
 after=bind_source();assert after==before
 installed=work/'Host/node_modules/.package-lock.json';assert installed.is_file();installed_lock=json.loads(installed.read_text())
 record['installedLock']={'bytes':installed.stat().st_size,'sha256':sha(installed),'packageRows':len(installed_lock.get('packages',{}))}
 record['installedVersions']={name:json.loads((work/'Host/node_modules'/name/'package.json').read_text())['version'] for name in ['typescript','@types/node']}
 assert record['installedVersions']=={'typescript':'6.0.3','@types/node':'24.5.2'}
 record['sourceFilesAfterUnchanged']=len(after);record['originalHostLockSHA256After']=sha(work/'Host/package-lock.json');assert record['originalHostLockSHA256After']=='4a1f2ecaae83c3f68cb02b605c03323260bc4bbb32923865d5c654be5736c7b4'
 record['status']='ORIGINAL_NPM_LOCKED_STAGING_PASS'
except BaseException as error:
 record['status']='ORIGINAL_NPM_LOCKED_STAGING_FAILED';record['errorType']=type(error).__name__;record['error']=str(error);traceback.print_exc()
finally:
 record['finishedUTC']=now();record['totalSeconds']=time.monotonic()-started
 for filename in [stem+'.json',stem+'-resource-summary.json',stem+'-resources.jsonl',stem+'.stdout.log',stem+'.stderr.log']:
  p=receipts/filename
  if p.is_file():record[filename]={'bytes':p.stat().st_size,'sha256':sha(p)}
 write(stem+'-operation.json',record)
 print(json.dumps({k:v for k,v in record.items() if k not in ('environment','actualDesktopNode')}))
if record['status']!='ORIGINAL_NPM_LOCKED_STAGING_PASS':raise SystemExit(1)
