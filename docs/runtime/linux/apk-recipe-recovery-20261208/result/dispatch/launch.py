from pathlib import Path
import os,sys,hashlib,json,datetime,shutil
s=Path('/Users/m1/builds/hanlin-linux-compatibility-source-ff770f81');p=s/'docs/runtime/linux/apk-recipe-recovery-20261208';out=Path('/Users/m1/builds/hanlin-linux-apk-recipes-ff770f81');dispatch=Path('/Users/m1/builds/hanlin-linux-apk-recipes-dispatch-ff770f81')
assert not out.exists() and not dispatch.exists()
checks={'source/collect_recipes.py':'e6fe318eed7f86d8aacb52ae70175fa0d2184ccb30b605505e6939d770c04406','source/specification.json':'ce799b2f248404b1609cde8771d5c9fe0871d96e8f3365410b0fd416e12d31b8','source-review/closed/apk-recipe-unit1-source-review.json':'4d21b144ac6ef638a5ebd8857e808cd0071b3377e94034d29784ff592c885ca0'}
for rel,h in checks.items():assert hashlib.sha256((p/rel).read_bytes()).hexdigest()==h
free=shutil.disk_usage(out.parent).free;assert free>=536870912
dispatch.mkdir()
argv=[sys.executable,str(p/'source/collect_recipes.py'),'--repository',str(s),'--spec',str(p/'source/specification.json'),'--expected-spec-sha256',checks['source/specification.json']]
env={k:v for k,v in os.environ.items() if k in ('PATH','HOME','TMPDIR')};env.update({'LANG':'C.UTF-8','LC_ALL':'C.UTF-8','TZ':'UTC','PYTHONDONTWRITEBYTECODE':'1'})
nice_before=os.getpriority(os.PRIO_PROCESS,0)
if nice_before<19:os.nice(19-nice_before)
receipt={'schema':1,'sourceCommit':'dfd99be7194045e9860fd141df7d7475a39597da','docsHead':'7b2af3687dbf76a7d50e46bdd67d95164bc41ec3','launchTimeUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'argv':argv,'guardedInputSHA256':checks,'outputRootAbsentBeforeLaunch':True,'hostFreeBytesAtDispatch':free,'hostPID':os.getpid(),'niceBefore':nice_before,'niceAtExec':os.getpriority(os.PRIO_PROCESS,0),'environmentNames':sorted(env),'credentialVariablesPassed':False,'outerSupervisorTimeoutSeconds':650,'campaignLimitSeconds':600,'parentAuthorizedSingleOperation':True,'automaticRetry':False}
(dispatch/'launch.json').write_text(json.dumps(receipt,indent=2,sort_keys=True)+'\n');(dispatch/'launch.py').write_bytes(Path(__file__).read_bytes())
print(json.dumps({'event':'dispatch','launchTimeUTC':receipt['launchTimeUTC'],'sourceCommit':receipt['sourceCommit'],'hostFreeBytes':free}),flush=True)
os.execve(sys.executable,argv,env)
