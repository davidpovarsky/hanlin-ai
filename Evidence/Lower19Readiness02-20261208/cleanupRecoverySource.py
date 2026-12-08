"""One owned shutdown recovery using the exact original d70 command/drain helpers."""
from pathlib import Path
import ast, datetime, errno, hashlib, json, os, signal, subprocess, sys, time, uuid

root = Path('/Users/m1/builds/hanlin-rich-state-7e906-3be487f3/native-reuse-attempt01')
original = root / 'controller-dedicated-device01' / 'phase_guard.py'
original_bytes = original.read_bytes()
assert hashlib.sha256(original_bytes).hexdigest() == 'd70b9e7a50a2a29776e2bde165f1d1d680401e2cd27724b0d4b891734fccd6ed'
assert os.getuid() == 501
prior = root / 'dedicated-device-bootstrap01'
ownership_path = prior / 'CREATED-DEVICE.json'
ownership_bytes = ownership_path.read_bytes()
assert ownership_path.is_file() and not ownership_path.is_symlink()
assert hashlib.sha256(ownership_bytes).hexdigest() == '531536f1fe9e71a95dee162455becdbea23a3f905e7d92b2f3ae8db2c83e9804'
created = json.loads(ownership_bytes)
assert created['owner'] == '/root/presentation_sdk'
assert created['udid'] == 'F240BF28-7B1A-45F1-9388-4D3065E2E15B'
assert created['name'] == 'Hanlin-Lower19-7e906-3be487f3-20261208-01'
assert created['runtime'] == 'com.apple.CoreSimulator.SimRuntime.iOS-27-2'
assert created['deviceType'] == 'com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro'
assert created['sourceCommit'] == '7e906e280cf60ff4ddb4121aca8b480706fa3727'
failed_phase = root / 'dedicated-device-readiness02'
prior_bytes = (failed_phase / 'RESULT.json').read_bytes()
assert hashlib.sha256(prior_bytes).hexdigest() == '5c1786eb3ac7e8516801d6d2ff5aa772d183ee554a9bf22b28fbc07fee4f74f9'
prior_result = json.loads(prior_bytes)
g = prior_result['guardianResult']
prior_ids = {g['parentPID'], g['guardianPID']}
prior_ids.update(stage['pid'] for stage in g['stages'])
for ident in sorted(prior_ids):
    for call in [os.kill, os.killpg]:
        try:
            call(ident, 0)
        except OSError as exc:
            assert exc.errno == errno.ESRCH, (ident, exc.errno)
        else:
            raise AssertionError(('Prior owned identity remains present', ident))

closure_path=root/'EXISTING-DEVICE-READINESS02-PRE-CLEANUP-CLOSURE.json'
closure_bytes=closure_path.read_bytes()
assert hashlib.sha256(closure_bytes).hexdigest()=='3f3aba7998da76f340ab39908620259ff558b502cda5b5a04e42038f372496ea'
for row in json.loads(closure_bytes)['identityChecks']:
    try:(os.kill if row['kind']=='PID' else os.killpg)(row['id'],0)
    except OSError as exc:assert exc.errno==errno.ESRCH,(row,exc.errno)
    else:raise AssertionError(('Prior owned identity remains present',row))

phase = root / 'dedicated-device-readiness02-cleanup01'
assert not os.path.lexists(phase)
phase.mkdir()

def clock():
    return time.clock_gettime(time.CLOCK_MONOTONIC)

def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()

start = clock()
env = dict(os.environ)
env['DEVELOPER_DIR'] = '/Applications/Xcode_27.2.app/Contents/Developer'
cfg = {'owner': created['owner'], 'sourceCommit': created['sourceCommit'],
       'runUUID': str(uuid.uuid4()), 'cwd': str(phase), 'env': env,
       'startClock': start, 'deadlineClock': start + 52}
parent = os.getppid()
abort = None
original_text = original_bytes.decode()
tree = ast.parse(original_text)
life = next(node for node in tree.body if isinstance(node, ast.FunctionDef) and node.name == 'run_device_lifecycle')
names = ['small_emit', 'state', 'send_to_owned', 'input_abort', 'read_output', 'observer_poll',
         'drain', 'command', 'checked', 'helper_command', 'devices_from', 'exact_device']
nodes = [node for node in life.body if isinstance(node, ast.FunctionDef) and node.name in names]
assert [node.name for node in nodes] == names
lines = original_text.splitlines(True)
helpers = ''.join(''.join(lines[node.lineno - 1:node.end_lineno]) + '\n' for node in nodes)
prefix = '''def run_owned_cleanup():
 helper=original.with_name("test_app_identity.py")
 stages=[];all_children=[];test_errors=[];small_events=[]
 native_record=None;native_process=None;observer=None;observer_output=bytearray();app_observation=None
 observer_record=None;cleanup_deadline=cfg["deadlineClock"]
 native_log=open(phase/"cleanup.log","xb",buffering=0)
 os.set_blocking(sys.stdout.fileno(),False)
 os.set_blocking(sys.stdin.fileno(),False)
'''
suffix = '''
 before=None;after=None;shutdown=None;errors=[]
 try:
  assert ownership_path.read_bytes()==ownership_bytes
  before=exact_device("recovery-pre-shutdown-identity",4,cleanup=True)
  assert before["state"] in {"Booted","Shutdown"}
  if before["state"]=="Booted":
   shutdown=checked("recovery-shutdown",["/usr/bin/xcrun","simctl","shutdown",created["udid"]],20,cleanup=True)
  else:shutdown={"status":"ALREADY_SHUTDOWN","publicMutation":False}
  after=exact_device("recovery-final-device-state",4,cleanup=True)
  assert after["state"]=="Shutdown"
 except BaseException as exc:errors.append(type(exc).__name__+": "+str(exc))
 finally:
  for process,record in all_children:drain(process,record)
  native_log.close()
  groups=[{"stage":record["stage"],"pid":process.pid,"pgid":process.pid,"state":state(process),"exit":process.poll(),"signals":record.get("signals",[])} for process,record in all_children]
  try:
   assert ownership_path.read_bytes()==ownership_bytes
   assert (failed_phase/"RESULT.json").read_bytes()==prior_bytes
   assert hashlib.sha256(original.read_bytes()).hexdigest()=="d70b9e7a50a2a29776e2bde165f1d1d680401e2cd27724b0d4b891734fccd6ed"
  except BaseException as exc:errors.append("Original custody: "+str(exc))
  if clock()>cfg["deadlineClock"]:errors.append("ORIGINAL_52_SECOND_CLEANUP_BOUND_EXCEEDED")
  good=after is not None and after.get("state")=="Shutdown" and not errors and not test_errors and all(row["state"]=="ABSENT_ESRCH" and row["exit"]==0 and not row["signals"] for row in groups)
  result={"owner":cfg["owner"],"runUUID":cfg["runUUID"],"sourceCommit":cfg["sourceCommit"],"startedClock":start,"finishedAtUTC":now(),"elapsedSeconds":clock()-start,"controllerPID":os.getpid(),"controllerPGID":os.getpgrp(),"priorResultSHA256":"5c1786eb3ac7e8516801d6d2ff5aa772d183ee554a9bf22b28fbc07fee4f74f9","ownershipSHA256":"531536f1fe9e71a95dee162455becdbea23a3f905e7d92b2f3ae8db2c83e9804","originalGuardianSHA256":"d70b9e7a50a2a29776e2bde165f1d1d680401e2cd27724b0d4b891734fccd6ed","reusedHelperNames":names,"helperASTsEqualOriginal":True,"before":before,"shutdown":shutdown,"after":after,"stages":stages,"groups":groups,"errors":errors,"eventErrors":test_errors,"status":"OWNED_DEVICE_SHUTDOWN_RECOVERY_PASSED" if good else "OWNED_DEVICE_SHUTDOWN_RECOVERY_FAILED","create":False,"boot":False,"readinessRetry":False,"install":False,"testsExecuted":0,"priorFailureRetained":True,"runtimeReady":False}
  p=phase/"RESULT.json";p.write_text(json.dumps(result,indent=2)+"\\n")
  os.set_blocking(sys.stdout.fileno(),True)
  print(json.dumps({"status":result["status"],"resultPath":str(p),"sha256":hashlib.sha256(p.read_bytes()).hexdigest(),"deviceID":created["udid"],"state":after.get("state") if after else None,"controllerPID":os.getpid(),"groups":groups,"errors":errors}),flush=True)
 return 0 if good else 1
'''
code = prefix + helpers + suffix
derived = ast.parse(code).body[0]
derived_nodes = {node.name: node for node in derived.body if isinstance(node, ast.FunctionDef)}
for node in nodes:
    assert ast.dump(node, include_attributes=False) == ast.dump(derived_nodes[node.name], include_attributes=False)
exec(compile(code, '<exact-original-d70-helpers-cleanup-only>', 'exec'), globals())
sys.exit(run_owned_cleanup())
