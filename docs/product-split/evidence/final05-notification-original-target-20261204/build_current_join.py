from pathlib import Path
import subprocess,json,datetime,fcntl
root=Path(__file__).parent
lock=(root/'evidence/component.lock').open('w');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
command=['swift', 'build', '--package-path', '/Users/m1/builds/hanlin-final05-bridge-20261204/notification-original-target', '--cache-path', '/Users/m1/builds/hanlin-final05-bridge-20261204/notification-original-target/cache', '--scratch-path', '/Users/m1/caches/managed/derived/87d840fa0a4b34d4d03ee8c8/notification-original', '--skip-update', '--disable-automatic-resolution', '--jobs', '2', '--target', 'HanlinNotificationExtension']
result={'scope':'CURRENT_NOTIFICATION_TARGET_JOIN_NOT_IOS_APPEX','started_at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'command':command}
with (root/'evidence/build-current-join.log').open('w') as log:
 try:r=subprocess.run(command,cwd=root,stdout=log,stderr=subprocess.STDOUT,timeout=600);result['returncode']=r.returncode
 except subprocess.TimeoutExpired:result['returncode']='TIMEOUT'
result['finished_at']=datetime.datetime.now(datetime.timezone.utc).isoformat();(root/'evidence/results-current-join.json').write_text(json.dumps(result,indent=2)+'\n');print(json.dumps(result))
