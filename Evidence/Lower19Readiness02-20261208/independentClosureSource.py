from pathlib import Path
import json,hashlib,os,errno,datetime,subprocess,base64
root=Path('/Users/m1/builds/hanlin-rich-state-7e906-3be487f3/native-reuse-attempt01')
p=root/'EXISTING-DEVICE-READINESS02-PRE-CLEANUP-CLOSURE.json';b=p.read_bytes();assert hashlib.sha256(b).hexdigest()=='3f3aba7998da76f340ab39908620259ff558b502cda5b5a04e42038f372496ea';before=json.loads(b)
p=root/'dedicated-device-readiness02-cleanup01/RESULT.json';rb=p.read_bytes();assert hashlib.sha256(rb).hexdigest()=='be756c93bed023c796cb59afacef3e69663c31e144c8c65a797c45f2edc5ecd9';r=json.loads(rb)
assert r['status']=='OWNED_DEVICE_SHUTDOWN_RECOVERY_PASSED' and r['runUUID']=='6315731f-8b89-4922-a05a-96f2b001f898'
checks={(x['kind'],x['id']) for x in before['identityChecks']};checks.add(('PID',r['controllerPID']));checks.add(('PGID',r['controllerPGID']))
for row in r['groups']:checks.add(('PID',row['pid']));checks.add(('PGID',row['pgid']))
observed=[]
for kind,ident in sorted(checks):
 try:(os.kill if kind=='PID' else os.killpg)(ident,0);state='PRESENT'
 except OSError as e:state='ABSENT_ESRCH' if e.errno==errno.ESRCH else 'INDETERMINATE_EPERM' if e.errno==errno.EPERM else 'ERROR_'+str(e.errno)
 observed.append({'kind':kind,'id':ident,'state':state})
ob=(root/'dedicated-device-bootstrap01/CREATED-DEVICE.json').read_bytes();assert hashlib.sha256(ob).hexdigest()=='531536f1fe9e71a95dee162455becdbea23a3f905e7d92b2f3ae8db2c83e9804';owned=json.loads(ob)
failed=(root/'dedicated-device-readiness02/RESULT.json').read_bytes();assert hashlib.sha256(failed).hexdigest()=='5c1786eb3ac7e8516801d6d2ff5aa772d183ee554a9bf22b28fbc07fee4f74f9'
record={'utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'owner':'/root/presentation_sdk','scope':'Independent closure after original cleanup recovery; not readiness acceptance','phaseResultSHA256':hashlib.sha256(failed).hexdigest(),'preCleanupClosureSHA256':hashlib.sha256(b).hexdigest(),'preCleanupUTC':before['utc'],'cleanupResultSHA256':hashlib.sha256(rb).hexdigest(),'ownershipSHA256':hashlib.sha256(ob).hexdigest(),'identityChecks':observed,'knownPIDCount':sum(x['kind']=='PID' for x in observed),'knownGroupCount':sum(x['kind']=='PGID' for x in observed),'signalsSent':0,'resourceProbeReplay':False,'runtimeReady':False,'testsExecuted':0,'appInstalls':0,'failedReadinessPreserved':True}
env=dict(os.environ);env['DEVELOPER_DIR']='/Applications/Xcode_27.2.app/Contents/Developer';a=['/usr/bin/xcrun','simctl','list','-j','devices',owned['udid']]
try:
 q=subprocess.run(a,env=env,text=True,capture_output=True,timeout=4);record['publicQuery']={'argv':a,'exit':q.returncode,'stdout':q.stdout,'stderr':q.stderr};assert q.returncode==0
 rows=[dict(x,runtime=rt) for rt,items in json.loads(q.stdout)['devices'].items() for x in items if x['udid']==owned['udid']];assert len(rows)==1;v=rows[0]
 assert v['state']=='Shutdown' and v['name']==owned['name'] and v['runtime']==owned['runtime'] and v['deviceTypeIdentifier']==owned['deviceType'] and v['dataPath']=='/Users/m1/Library/Developer/CoreSimulator/Devices/'+owned['udid']+'/data';record['exactDevice']=v
except BaseException as exc:
 record['readbackError']=type(exc).__name__+': '+str(exc)
 if isinstance(exc,subprocess.TimeoutExpired):
  for k,val in [('stdout',exc.stdout),('stderr',exc.stderr)]:record['partial_'+k]={'base64':base64.b64encode(val).decode(),'type':'bytes'} if isinstance(val,bytes) else {'value':val,'type':type(val).__name__}
record['status']='ALL_KNOWN_OWNED_GROUPS_CLOSED_EXACT_DEVICE_SHUTDOWN' if all(x['state']=='ABSENT_ESRCH' for x in observed) and 'exactDevice' in record and 'readbackError' not in record else 'CLOSURE_OR_DEVICE_STATE_UNPROVEN'
out=root/'EXISTING-DEVICE-READINESS02-INDEPENDENT-CLOSURE.json'
with out.open('x') as f:json.dump(record,f,indent=2);f.write('\n')
out.chmod(0o644);data=out.read_bytes()
print(json.dumps({'path':str(out),'bytes':len(data),'sha256':hashlib.sha256(data).hexdigest(),'record':record},ensure_ascii=False))