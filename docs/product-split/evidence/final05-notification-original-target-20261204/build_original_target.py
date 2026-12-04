from pathlib import Path
import subprocess,json,datetime,fcntl,hashlib
root=Path(__file__).parent
lock=(root/'evidence/component.lock').open('w');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
scratch='/Users/m1/caches/managed/derived/87d840fa0a4b34d4d03ee8c8/notification-original'
common=['--package-path',str(root),'--cache-path',str(root/'cache'),'--scratch-path',scratch,'--skip-update']
results={'scope':'ORIGINAL_NOTIFICATION_TARGET_WITH_ORIGINAL_PLATFORM_GRAPH_NOT_IOS_APPEX','started_at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'runs':{}}
def execute(name,cmd,seconds):
 with (root/('evidence/'+name+'.log')).open('w') as log:
  try: r=subprocess.run(cmd,cwd=root,stdout=log,stderr=subprocess.STDOUT,timeout=seconds);code=r.returncode
  except subprocess.TimeoutExpired:code='TIMEOUT'
 results['runs'][name]={'command':cmd,'returncode':code};(root/'evidence/results.json').write_text(json.dumps(results,indent=2)+'\n');return code
if execute('resolve',['swift','package']+common+['resolve'],120)==0:
 actual=json.loads((root/'Package.resolved').read_text())['pins'];expected=json.loads((root/'source/Packages/HanlinPlatform/Package.resolved').read_text())['pins']
 normalize=lambda pins:sorted((p['identity'],p['state']['revision'],p['state'].get('version')) for p in pins)
 results['pins_unchanged']=normalize(actual)==normalize(expected)
 if not results['pins_unchanged']:raise RuntimeError('Original pinned dependencies changed; no compile started')
 execute('build',['swift','build']+common+['--disable-automatic-resolution','--jobs','2','--target','HanlinNotificationExtension'],600)
results['finished_at']=datetime.datetime.now(datetime.timezone.utc).isoformat();(root/'evidence/results.json').write_text(json.dumps(results,indent=2)+'\n');print(json.dumps(results))
