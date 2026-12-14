import os,json,subprocess,signal,datetime,time,hashlib,sys
from pathlib import Path
root=Path.cwd();src=root/'source';poc=src/'Scripts/Runtime/linux-poc/run_poc.py';workspace=root/'native'
assert not workspace.exists()
assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=src,text=True).strip()=='7d3fe2d8068a13476256ff5cb82277572e157d56'
launch=root/'launch-rehearsal.py';assert not launch.exists();launch.write_bytes(Path(__file__).read_bytes())
command=['/usr/bin/python3',str(poc),'--workspace',str(workspace),'--rootfs-archive','/Users/m1/builds/hanlin-linux-sim-poc-ff770f81/Tests/SwiptermSimulatorTests/Resources/alpine-minirootfs-3.25.0-aarch64.tar.gz','--rehearsal-spec',str(src/'docs/runtime/linux/rollback-20261208/rehearsal-spec-0804.json')]
env={'HOME':os.environ['HOME'],'PATH':'/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin','LANG':'en_US.UTF-8','LC_ALL':'en_US.UTF-8','GIT_CONFIG_NOSYSTEM':'1','GIT_CONFIG_GLOBAL':'/dev/null','GIT_TERMINAL_PROMPT':'0'}
started=datetime.datetime.now(datetime.timezone.utc).isoformat();clock=time.monotonic();process=None;error=None
signal.signal(signal.SIGTERM,lambda n,f:(_ for _ in ()).throw(KeyboardInterrupt('owned outer launcher terminated')))
try:
 with (root/'launch.stdout.log').open('xb') as out,(root/'launch.stderr.log').open('xb') as err:
  process=subprocess.Popen(command,cwd=root,env=env,stdout=out,stderr=err,start_new_session=True)
  (root/'launch-running.json').write_text(json.dumps({'started_at':started,'pid':process.pid,'process_group':process.pid,'command':command,'timeout_seconds':900,'environment_keys':sorted(env),'launcher_sha256':hashlib.sha256(launch.read_bytes()).hexdigest()},indent=2)+'\n')
  process.wait(timeout=900)
except BaseException as exc:
 error=type(exc).__name__+': '+str(exc)
finally:
 if process is not None and process.poll() is None:
  process.send_signal(signal.SIGTERM)
  try:process.wait(timeout=10)
  except subprocess.TimeoutExpired:
   os.killpg(process.pid,signal.SIGKILL);process.wait(timeout=5)
 result={'started_at':started,'finished_at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'seconds':time.monotonic()-clock,'exit':None if process is None else process.returncode,'error':error,'command':command,'source_commit':'7d3fe2d8068a13476256ff5cb82277572e157d56','launcher_sha256':hashlib.sha256(launch.read_bytes()).hexdigest()}
 for stem in ('stdout','stderr'):
  p=root/('launch.'+stem+'.log');result[stem+'_sha256']=hashlib.sha256(p.read_bytes()).hexdigest()
 (root/'launch-result.json').write_text(json.dumps(result,indent=2)+'\n')
 print(json.dumps(result,indent=2))
 summary=workspace/'receipts/rehearsal-summary.json'
 if summary.exists():
  s=json.loads(summary.read_text());print(json.dumps({k:s.get(k) for k in ('status','failed_phase','error','source_commit','runtime_boots','canonical_candidate_boots','offline_restore_boots','total_runtime_boots')},indent=2))
if error or process is None or process.returncode!=0:sys.exit(1)