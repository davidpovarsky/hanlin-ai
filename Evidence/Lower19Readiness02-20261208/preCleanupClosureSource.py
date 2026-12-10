from pathlib import Path
import json,hashlib,os,errno,datetime,subprocess,base64
root=Path('/Users/m1/builds/hanlin-rich-state-7e906-3be487f3/native-reuse-attempt01');phase=root/'dedicated-device-readiness02'
p=phase/'RESULT.json';raw=p.read_bytes();assert hashlib.sha256(raw).hexdigest()=='5c1786eb3ac7e8516801d6d2ff5aa772d183ee554a9bf22b28fbc07fee4f74f9'
d=json.loads(raw);g=d['guardianResult'];assert d['runUUID']=='e90ba73a-b516-42d5-97df-b6b6ea9ab3a7' and d['guardianTerminalObserved'] is True and d['privateSpecRetained'] is False
pids={g['parentPID'],g['guardianPID']};groups=set(pids);probe_records=[]
for s in g['stages']:pids.add(s['pid']);groups.add(s['pgid'])
for f in sorted(phase.glob('PROBE-DIAGNOSTIC-*.json')):
 q=json.loads(f.read_bytes());v=q['stderr'];t=base64.b64decode(v['base64']).decode('utf-8','replace') if v['type']=='bytes' else v.get('text','')
 starts=[]
 for line in t.splitlines():
  try:v=json.loads(line)
  except ValueError:continue
  if v.get('diagnostic')=='START':starts.append(v)
 assert len(starts)==1,(f.name,starts)
 v=starts[0];pids.add(v['pid']);groups.add(v['pgid']);probe_records.append({'path':f.name,'sha256':hashlib.sha256(f.read_bytes()).hexdigest(),'pid':v['pid'],'pgid':v['pgid'],'status':q['status'],'seconds':q['elapsedSeconds']})
checks=[]
for kind,ids,call in [('PID',pids,os.kill),('PGID',groups,os.killpg)]:
 for ident in sorted(ids):
  try:call(ident,0);state='PRESENT'
  except OSError as e:state='ABSENT_ESRCH' if e.errno==errno.ESRCH else 'INDETERMINATE_EPERM' if e.errno==errno.EPERM else 'ERROR_'+str(e.errno)
  checks.append({'kind':kind,'id':ident,'state':state})
ob=(root/'dedicated-device-bootstrap01/CREATED-DEVICE.json').read_bytes();assert hashlib.sha256(ob).hexdigest()=='531536f1fe9e71a95dee162455becdbea23a3f905e7d92b2f3ae8db2c83e9804';owned=json.loads(ob)
record={'utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'owner':'/root/presentation_sdk','phaseResultSHA256':hashlib.sha256(raw).hexdigest(),'runUUID':d['runUUID'],'ownershipSHA256':hashlib.sha256(ob).hexdigest(),'knownPIDCount':len(pids),'knownGroupCount':len(groups),'identityChecks':checks,'probeIdentities':probe_records,'signalsSent':0,'resourceProbeReplay':False,'runtimeReady':False,'runtimeTests':0,'appInstalls':0,'originalPhaseStatus':d['status'],'originalCleanupShutdown':g['deviceShutdown'],'originalFinalDevice':g['actualDeviceFinal'],'stageSummary':[{k:v for k,v in s.items() if k not in ['stdout','stderr','observations']} for s in g['stages']]}
env=dict(os.environ);env['DEVELOPER_DIR']='/Applications/Xcode_27.2.app/Contents/Developer';a=['/usr/bin/xcrun','simctl','list','-j','devices',owned['udid']]
try:
 q=subprocess.run(a,env=env,text=True,capture_output=True,timeout=4);record['publicQuery']={'argv':a,'exit':q.returncode,'stdout':q.stdout,'stderr':q.stderr};assert q.returncode==0
 rows=[dict(x,runtime=rt) for rt,items in json.loads(q.stdout)['devices'].items() for x in items if x['udid']==owned['udid']];assert len(rows)==1;v=rows[0]
 assert v['name']==owned['name'] and v['runtime']==owned['runtime'] and v['deviceTypeIdentifier']==owned['deviceType'] and v['dataPath']=='/Users/m1/Library/Developer/CoreSimulator/Devices/'+owned['udid']+'/data';record['exactDevice']=v
except BaseException as exc:
 record['readbackError']=type(exc).__name__+': '+str(exc)
 if isinstance(exc,subprocess.TimeoutExpired):
  for k,val in [('stdout',exc.stdout),('stderr',exc.stderr)]:record['partial_'+k]={'base64':base64.b64encode(val).decode(),'type':'bytes'} if isinstance(val,bytes) else {'value':val,'type':type(val).__name__}
record['status']='KNOWN_OWNED_GROUPS_CLOSED_EXACT_DEVICE_STATE_RECORDED' if all(x['state']=='ABSENT_ESRCH' for x in checks) and 'exactDevice' in record and 'readbackError' not in record else 'CLOSURE_OR_DEVICE_STATE_UNPROVEN'
out=root/'EXISTING-DEVICE-READINESS02-PRE-CLEANUP-CLOSURE.json'
with out.open('x') as f:json.dump(record,f,indent=2);f.write('\n')
out.chmod(0o644);b=out.read_bytes()
print(json.dumps({'path':str(out),'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest(),'status':record['status'],'identities':checks,'probeIdentities':probe_records,'device':record.get('exactDevice'),'readbackError':record.get('readbackError'),'guardianSummary':{k:g[k] for k in ['status','deviceShutdown','actualDeviceFinal','errors','elapsedSeconds']},'stageSummary':record['stageSummary']},ensure_ascii=False))