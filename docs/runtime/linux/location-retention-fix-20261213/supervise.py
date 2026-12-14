"""One finite local synthetic RED or GREEN; no remote execution or network."""
from pathlib import Path
import datetime
import hashlib
import json
import os
import platform
import resource
import shutil
import signal
import stat
import subprocess
import sys
import time

SOURCE = Path(__file__).resolve().parent
RUN = Path('/tmp/hanlin-guy-source-retention-37f1ec24-r1')
stage = sys.argv[1]
assert stage in ('red', 'green')
expected_manifest = sys.argv[2]
sha = lambda b: hashlib.sha256(b).hexdigest()
manifest_bytes = (SOURCE / 'test-inputs.json').read_bytes()
assert sha(manifest_bytes) == expected_manifest
manifest = json.loads(manifest_bytes)
assert sha(Path(__file__).read_bytes()) == manifest['supervisor_sha256']
assert RUN.is_dir() and not RUN.is_symlink() and RUN.stat().st_uid == os.getuid()
assert stat.S_IMODE(RUN.stat().st_mode) == 0o700
runtime = RUN / 'evidence' / stage
mirror = SOURCE / 'evidence' / stage
assert not runtime.exists() and not mirror.exists()

def hashes_match(root):
    return all(sha((root / item['path']).read_bytes()) == item['sha256']
               for item in manifest['files'])

def allocated(root):
    total = root.lstat().st_blocks * 512
    for current, dirs, files in os.walk(root, onerror=lambda exc: (_ for _ in ()).throw(exc)):
        for name in dirs + files:
            p = Path(current) / name
            s = p.lstat()
            if stat.S_ISLNK(s.st_mode):
                raise RuntimeError('unbound symlink in own accounting scope')
            total += s.st_blocks * 512
    return total

assert hashes_match(SOURCE) and hashes_match(RUN)
memory = {line.split(':')[0]: int(line.split()[1]) * 1024
          for line in Path('/proc/meminfo').read_text().splitlines()
          if line.startswith(('MemTotal:', 'MemAvailable:'))}
run_disk = shutil.disk_usage(RUN)
mirror_disk = shutil.disk_usage(SOURCE)
owned_before = allocated(RUN) + allocated(SOURCE)
capacity = {
    'at': datetime.datetime.now(datetime.timezone.utc).isoformat(),
    'host': platform.node(), 'platform': platform.platform(), 'memory': memory,
    'runtime_filesystem_device': RUN.stat().st_dev,
    'runtime_free_bytes': run_disk.free,
    'source_mirror_filesystem_device': SOURCE.stat().st_dev,
    'source_mirror_free_bytes': mirror_disk.free,
    'own_combined_allocated_bytes_before': owned_before,
    'maximum_combined_owned_allocated_bytes': 33554432,
    'execution_minimum_free_disk_bytes': 1073741824 + 33554432,
    'entry_minimum_available_memory_bytes': 1073741824 + 536870912,
    'runner_address_space_cap_bytes': 536870912,
    'maximum_observed_parent_plus_child_peak_RSS_bytes': 536870912,
    'scope': 'new isolated local source controls on a distinct /tmp filesystem; no GCP/Mac/CI allocation',
    'mirror_scope': 'bounded retained source/evidence copy; 32MiB includes both filesystems',
}
assert run_disk.free >= capacity['execution_minimum_free_disk_bytes']
assert memory['MemAvailable'] >= capacity['entry_minimum_available_memory_bytes']
assert mirror_disk.free >= 33554432
assert owned_before < 33554432
runtime.mkdir(parents=True)
tmp = runtime / 'tmp'
tmp.mkdir(mode=0o700)
environment = {'PATH': '/usr/bin:/bin', 'LC_ALL': 'C.UTF-8', 'TMPDIR': str(tmp)}
command = [sys.executable, '-I', '-B', str(RUN / 'runner.py'), '--stage', stage]
entry = {'stage': stage, 'source_manifest_sha256': sha((RUN / 'source-manifest.json').read_bytes()),
         'test_inputs_sha256': expected_manifest, 'supervisor_sha256': sha(Path(__file__).read_bytes()),
         'runner_sha256': sha((RUN / 'runner.py').read_bytes()), 'command': command,
         'environment': environment, 'interpreter_sha256': sha(Path(sys.executable).resolve().read_bytes()),
         'python': sys.version, 'platform': platform.platform(),
         'whole_seconds': 20, 'work_seconds': 15, 'cleanup_and_closure_seconds': 5,
         'expected_tests': 9, 'expected_failures': 5 if stage == 'red' else 0,
         'expected_test_returncode': 1 if stage == 'red' else 0,
         'capacity_before': capacity}
for path, value in [(runtime / 'capacity-before.json', capacity), (runtime / 'entry-binding.json', entry)]:
    with path.open('x') as out:
        json.dump(value, out, indent=2)
        out.write('\n')

start = time.monotonic()
deadline = start + 20
started_at = datetime.datetime.now(datetime.timezone.utc).isoformat()
child = None
signals = []
failure = None
timed_out = False
record = {'stage': stage, 'started_at': started_at, 'entry': entry,
          'signals': signals, 'supervisor_ownership_scope': 'one actually launched Python child/private session; no descendant claim'}
try:
    with (runtime / 'stdout.txt').open('xb') as stdout, (runtime / 'stderr.txt').open('xb') as stderr:
        child = subprocess.Popen(command, cwd=RUN, env=environment, stdout=stdout, stderr=stderr,
                                 start_new_session=True)
        record['launched_pid'] = child.pid
        record['observed_pgid'] = os.getpgid(child.pid)
        assert record['observed_pgid'] == child.pid
        try:
            child.wait(timeout=max(0.001, start + 15 - time.monotonic()))
        except subprocess.TimeoutExpired:
            timed_out = True
            try:
                os.killpg(child.pid, signal.SIGKILL)
                signals.append({'pid': child.pid, 'pgid': child.pid, 'signal': int(signal.SIGKILL)})
            except ProcessLookupError:
                pass
            child.wait(timeout=max(0.001, deadline - time.monotonic() - 1))
    record['returncode'] = child.returncode
    record['child_reaped'] = True
    record['timed_out'] = timed_out
    record['input_hashes_unchanged'] = hashes_match(SOURCE) and hashes_match(RUN)
    result = json.loads((runtime / 'result.json').read_bytes())
    record['result_sha256'] = sha((runtime / 'result.json').read_bytes())
    record['stdout_sha256'] = sha((runtime / 'stdout.txt').read_bytes())
    record['stderr_sha256'] = sha((runtime / 'stderr.txt').read_bytes())
    record['observed_parent_peak_RSS_bytes'] = resource.getrusage(resource.RUSAGE_SELF).ru_maxrss * 1024
    record['observed_child_peak_RSS_bytes'] = resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss * 1024
    record['conservative_peak_RSS_sum_bytes'] = record['observed_parent_peak_RSS_bytes'] + record['observed_child_peak_RSS_bytes']
    assert child.returncode == entry['expected_test_returncode']
    assert not timed_out and record['input_hashes_unchanged']
    assert result['tests_run'] == 9 and result['failures'] == entry['expected_failures']
    assert result['errors'] == result['skips'] == 0
    assert result['actual_network_attempts'] == result['actual_process_attempts'] == []
    assert record['conservative_peak_RSS_sum_bytes'] <= 536870912
    assert allocated(SOURCE) + allocated(RUN) < 33554432
    mirror.parent.mkdir(exist_ok=True)
    shutil.copytree(runtime, mirror)
    record['all_runtime_evidence_mirrored_before_final_measurement'] = True
    record['combined_owned_allocated_bytes_after_mirror'] = allocated(SOURCE) + allocated(RUN)
    record['finished_at'] = datetime.datetime.now(datetime.timezone.utc).isoformat()
    record['elapsed_seconds_after_process_hash_disk_and_mirror_closure'] = time.monotonic() - start
    assert record['combined_owned_allocated_bytes_after_mirror'] < 33554432
    assert record['elapsed_seconds_after_process_hash_disk_and_mirror_closure'] <= 20
    record['status'] = 'EXPECTED_RED_REPRODUCED' if stage == 'red' else 'SYNTHETIC_SOURCE_PASS'
except BaseException as exc:
    failure = {'type': type(exc).__name__, 'message': str(exc)}
    record['failure'] = failure
    record['status'] = 'SUPERVISOR_FAILED'
finally:
    if child is not None and child.returncode is None:
        try:
            os.killpg(child.pid, signal.SIGKILL)
            signals.append({'pid': child.pid, 'pgid': child.pid, 'signal': int(signal.SIGKILL), 'fallback': True})
        except ProcessLookupError:
            pass
        try:
            child.wait(timeout=max(0.001, deadline - time.monotonic()))
            record['child_reaped'] = True
            record['returncode'] = child.returncode
        except subprocess.TimeoutExpired:
            record['child_reaped'] = False
    record['elapsed_seconds_at_terminal_record'] = time.monotonic() - start
    record['uninterruptible_OS_calls_have_no_universal_hard_deadline_guarantee'] = True
    for directory in [runtime] + ([mirror] if mirror.exists() else []):
        with (directory / 'execution.json').open('x') as out:
            json.dump(record, out, indent=2)
            out.write('\n')
    print(json.dumps({k:v for k,v in record.items() if k != 'entry'}))
sys.exit(0 if failure is None else 1)
