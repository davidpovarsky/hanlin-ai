"""One finite synthetic ownership check; never loads or executes an engine."""
import ast
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import time

source = Path(__file__).with_name('execute-local-ci3.py')
tree = ast.parse(source.read_text())
names = {'process_snapshot', 'owned_processes', 'terminate_owned'}
functions = [node for node in tree.body if isinstance(node, ast.FunctionDef) and node.name in names]
scope = dict(os=os, Path=Path, signal=signal, subprocess=subprocess, time=time)
exec(compile(ast.Module(body=functions, type_ignores=[]), str(source), 'exec'), scope)
parent_code = '''import os,signal,subprocess,sys,time
child=subprocess.Popen([sys.executable,'-c','import time; time.sleep(30)'],start_new_session=True)
def close(*unused):
 child.terminate()
 try: child.wait(timeout=3)
 except subprocess.TimeoutExpired: child.kill();child.wait()
 raise SystemExit(0)
signal.signal(signal.SIGTERM,close)
print(child.pid,flush=True)
time.sleep(30)
'''
unrelated = subprocess.Popen([sys.executable, '-c', 'import time; time.sleep(30)'], start_new_session=True)
parent = subprocess.Popen([sys.executable, '-c', parent_code], stdout=subprocess.PIPE, text=True, start_new_session=True)
receipt = {'startedAt': datetime.now(timezone.utc).isoformat(), 'status': 'FAILED',
           'scope': 'synthetic nested-session process ownership only; no native build or engine',
           'launcherSHA256': hashlib.sha256(source.read_bytes()).hexdigest()}
child_pid = None
try:
    child_pid = int(parent.stdout.readline().strip())
    identities = {}
    observed = scope['owned_processes'](parent, identities)
    assert {parent.pid, child_pid} <= {row['pid'] for row in observed}
    assert unrelated.pid not in identities
    assert any(row['pid'] == child_pid and row['pgid'] == child_pid for row in observed)
    signals = scope['terminate_owned'](parent, identities)
    assert parent.poll() is not None
    assert not scope['owned_processes'](parent, identities)
    assert unrelated.poll() is None
    receipt.update(status='PASS', parentPID=parent.pid, nestedSessionPID=child_pid,
                   unrelatedOwnFixturePID=unrelated.pid, unrelatedFixtureSurvived=True,
                   observations=observed, cleanupSignals=signals)
finally:
    for process in (parent, unrelated):
        if process.poll() is None:
            process.kill()
        process.wait(timeout=5)
    if child_pid is not None:
        try:
            os.kill(child_pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
    receipt['completedAt'] = datetime.now(timezone.utc).isoformat()
    Path(__file__).with_name('launcher-ownership-check.json').write_text(json.dumps(receipt, indent=2) + '\n')
print(json.dumps(receipt))
