"""Resume only unexecuted pairs after the recorded read-only telemetry timeout."""
import base64
import ctypes
import datetime
import hashlib
import importlib.util
import json
import os
import pathlib
import re
import shutil
import signal
import subprocess
import time

BASE = pathlib.Path('/Users/m1/builds/hanlin-linux-ish-comparator-ff770f81')
ROOT = BASE / 'host-paired-benchmark'
EVIDENCE = ROOT / 'evidence'
INVOCATIONS = EVIDENCE / 'invocations'
OWNER = 'conv-ff770f81be75451e8b0afb40f1d7e7da'
SCRIPT_SHA = 'fc1681f5034b253cfcaf5003542ef1cb631637a956dfb3ad6cc4b59f3fb35aa2'
OUTPUT_SHA = '49243f242cd150e49d7da8faa9adf1037810079151dfb30e15ec164047de4d0e'
ARCHIVE_SHA = 'd5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672'
SWIPTERM_SHA = '3ddefa0506f162e45c7191497f959726c9530334'
METRICS = ('cpuMs', 'peakRSSBytes', 'physicalFootprintBytes', 'energyJoules', 'storageBytes',
           'ipaBytes', 'rootfsBytes', 'bootMs', 'installMs', 'cancelMs', 'networkMs', 'uiHitchMs')
ROWS = []
SYSTEM = ctypes.CDLL('/usr/lib/libSystem.B.dylib', use_errno=True)
SYSTEM.clonefile.argtypes = [ctypes.c_char_p, ctypes.c_char_p, ctypes.c_int]
SYSTEM.clonefile.restype = ctypes.c_int


def hash_bytes(data):
    return hashlib.sha256(data).hexdigest()


def artifact(path):
    data = path.read_bytes()
    return {'path': str(path.relative_to(ROOT)), 'bytes': len(data), 'sha256': hash_bytes(data)}


def write_json(path, value):
    path.write_text(json.dumps(value, indent=2, ensure_ascii=False, allow_nan=False) + '\n')


def clone_file(source, destination):
    # Explicit clone syscall: never silently copy a 64 GiB logical sparse image.
    code = SYSTEM.clonefile(os.fsencode(source), os.fsencode(destination), 0)
    if code != 0:
        error = ctypes.get_errno()
        raise OSError(error, os.strerror(error), str(source))
    return destination


def capture(argv):
    try:
        result = subprocess.run(argv, capture_output=True, text=True, timeout=10)
        return {'argv': argv, 'exitCode': result.returncode, 'stdout': result.stdout, 'stderr': result.stderr}
    except subprocess.TimeoutExpired as exc:
        def text(value):
            return value.decode('utf-8', 'replace') if isinstance(value, bytes) else value or ''
        return {'argv': argv, 'exitCode': 124, 'timedOut': True, 'timeoutSeconds': 10,
                'stdout': text(exc.stdout), 'stderr': text(exc.stderr),
                'status': 'UNAVAILABLE: host telemetry command timed out'}


def conditions(round_index):
    snapshots = {
        'thermal': capture(['/usr/bin/pmset', '-g', 'therm']),
        'power': capture(['/usr/bin/pmset', '-g', 'batt']),
        'powerSettings': capture(['/usr/bin/pmset', '-g', 'custom']),
        'load': capture(['/usr/sbin/sysctl', '-n', 'vm.loadavg']),
    }
    processes = capture(['/bin/ps', '-A', '-o', 'comm='])
    names = ['xcodebuild', 'swift-frontend', 'clang', 'ninja', 'make']
    snapshots['concurrentNativeProcesses'] = {
        name: sum(pathlib.Path(line.strip()).name == name for line in processes['stdout'].splitlines())
        for name in names
    } if processes['exitCode'] == 0 else None
    snapshots['processSnapshotStatus'] = 'OBSERVED' if processes['exitCode'] == 0 else 'UNAVAILABLE'
    snapshots['processSnapshotExitCode'] = processes['exitCode']
    snapshots['recordedAt'] = datetime.datetime.now(datetime.timezone.utc).isoformat()
    snapshots['freeDataVolumeBytes'] = shutil.disk_usage('/System/Volumes/Data').free
    snapshots['allocatedBenchmarkBytes'] = int(subprocess.check_output(['/usr/bin/du', '-sk', str(ROOT)], text=True).split()[0]) * 1024
    path = EVIDENCE / ('conditions-%02d.json' % round_index)
    write_json(path, snapshots)
    mode = re.search(r'\blowpowermode\s+(\d+)\b', snapshots['powerSettings']['stdout'])
    return {
        'thermalState': 'UNAVAILABLE: pmset reports no recorded thermal telemetry' if 'No thermal warning level has been recorded' in snapshots['thermal']['stdout'] else 'See raw pmset thermal observation',
        'powerState': snapshots['power']['stdout'].strip() or 'UNAVAILABLE',
        'networkState': 'Offline arithmetic workload; network and egress policy not exercised',
        'cacheState': 'warm', 'lowPowerMode': bool(int(mode[1])) if mode else None,
        'batteryPercent': None, 'hostSnapshot': artifact(path),
    }


def time_metrics(stderr):
    text = stderr.decode('utf-8', 'replace')
    clock = re.search(r'^\s*([0-9.]+) real\s+([0-9.]+) user\s+([0-9.]+) sys\s*$', text, re.M)
    rss = re.search(r'^\s*(\d+)\s+maximum resident set size\s*$', text, re.M)
    footprint = re.search(r'^\s*(\d+)\s+peak memory footprint\s*$', text, re.M)
    return {
        'cpuMs': (float(clock[2]) + float(clock[3])) * 1000 if clock else None,
        'peakRSSBytes': int(rss[1]) if rss else None,
        'physicalFootprintBytes': int(footprint[1]) if footprint else None,
        'timeRealSeconds': float(clock[1]) if clock else None,
        'timeUserSeconds': float(clock[2]) if clock else None,
        'timeSystemSeconds': float(clock[3]) if clock else None,
    }


def execute(engine, round_index, order_index, pair_conditions, binary):
    phase = 'warmup' if round_index < 5 else 'timed'
    identifier = 'mac2-%s-%02d-%s' % (phase, round_index, engine)
    root = ROOT / 'active-roots' / identifier
    if root.exists():
        raise RuntimeError('Refusing previously used root ' + str(root))
    copy_start = time.perf_counter_ns()
    template = ROOT / 'templates' / engine
    shutil.copytree(template, root, copy_function=clone_file, symlinks=True)
    clone_ms = (time.perf_counter_ns() - copy_start) / 1_000_000
    write_json(INVOCATIONS / (identifier + '.clone.json'), {
        'method': 'Darwin clonefile(2), flags0, via ctypes; directory traversal by shutil.copytree; symlinks preserved',
        'source': str(template), 'destination': str(root), 'milliseconds': clone_ms,
        'fullCopyFallback': False, 'insideTimedRegion': False,
    })
    (root / '.hanlin-comparison-owner').write_text(OWNER + '\n' + identifier + '\n')
    if engine == 'ish':
        guest_argv = ['/bin/sh', '-c', (ROOT / 'workload.sh').read_text()]
        argv = [str(binary), '-f', str(root)] + guest_argv
    else:
        argv = [str(binary), 'benchmark', str(root), str(ROOT / 'workload.sh'), str(ROOT / 'expected.txt')]
    command = ['/usr/bin/time', '-l'] + argv
    begin = time.perf_counter_ns()
    stamp = datetime.datetime.now(datetime.timezone.utc).isoformat()
    child = subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                             stderr=subprocess.PIPE, cwd=ROOT, start_new_session=True)
    timed_out = False
    try:
        stdout, stderr = child.communicate(timeout=45)
    except subprocess.TimeoutExpired:
        timed_out = True
        os.killpg(child.pid, signal.SIGTERM)
        try:
            stdout, stderr = child.communicate(timeout=3)
        except subprocess.TimeoutExpired:
            os.killpg(child.pid, signal.SIGKILL)
            stdout, stderr = child.communicate()
    wall_ns = time.perf_counter_ns() - begin
    stdout_path = INVOCATIONS / (identifier + '.stdout.log')
    stderr_path = INVOCATIONS / (identifier + '.stderr.log')
    stdout_path.write_bytes(stdout)
    stderr_path.write_bytes(stderr)
    assertions = {'hostExitedZero': child.returncode == 0, 'completedBeforeTimeout': not timed_out}
    native = None
    guest_raw = stdout
    if engine == 'swipterm':
        try:
            native = json.loads(stdout)
            guest_raw = base64.b64decode(native['output_raw_base64'], validate=True)
            assertions.update({
                'canonicalBenchmarkRow': native.get('check') == 'benchmark',
                'upstreamReportedPassed': native.get('status') == 'passed',
                'guestExitedZero': type(native.get('guest_exit_status')) is int and native['guest_exit_status'] == 0,
                'jitDisabled': native.get('jit_enabled') is False,
                'jitUnprepared': native.get('jit_prepared') is False,
                'exactUpstreamRevision': native.get('upstream_revision') == SWIPTERM_SHA,
                'exactRootArchive': native.get('rootfs_sha256') == ARCHIVE_SHA,
                'exactScript': native.get('script_sha256') == SCRIPT_SHA,
                'rawOutputHashMatches': native.get('output_raw_sha256') == hash_bytes(guest_raw),
                'exactExpectedOutput': native.get('expected_output_sha256') == OUTPUT_SHA,
                'normalizedOutputHashMatches': native.get('output_normalized_sha256') == OUTPUT_SHA,
                'uniqueRootMarkerExists': (root / '.hanlin-benchmark-used').is_file(),
            })
        except (KeyError, ValueError, TypeError) as exc:
            assertions['validNativeReceipt'] = False
            native = {'parseError': str(exc)}
            guest_raw = b''
    normalized = guest_raw.replace(b'\r\n', b'\n')
    assertions['exactCompleteGuestOutput'] = normalized == (ROOT / 'expected.txt').read_bytes()
    guest_path = INVOCATIONS / (identifier + '.guest-output.bin')
    guest_path.write_bytes(guest_raw)
    metrics = time_metrics(stderr)
    row = {
        'rowID': engine + '-host-shell-sum10000', 'sampleID': identifier, 'invocationID': identifier,
        'sequence': round_index * 2 + order_index, 'phase': phase,
        'roundID': 'round-%02d' % round_index, 'engine': engine, 'orderInPair': order_index,
        'concurrency': 1, 'startedAt': stamp, 'argv': command,
        'wallMs': wall_ns / 1_000_000, 'externalDurationNs': wall_ns,
        'clock': 'monotonic', 'clockImplementation': 'Python perf_counter_ns around Popen+communicate',
        'status': 'passed' if all(assertions.values()) else 'timed-out' if timed_out else 'failed',
        'assertions': assertions, 'hostExitCode': child.returncode,
        'conditions': pair_conditions, 'outputSHA256': hash_bytes(normalized),
        'rawOutputSHA256': hash_bytes(guest_raw), 'stdout': artifact(stdout_path),
        'stderr': artifact(stderr_path), 'guestOutput': artifact(guest_path),
        'outputNormalization': 'CRLF to LF only', 'cloneMsExcludedFromTiming': clone_ms,
        'knownCapabilityFailure': 'Initial guest nonzero exit is lost by original standalone CLI' if engine == 'ish' else None,
        'nativeReceipt': native, **metrics,
    }
    if engine == 'swipterm' and native and type(native.get('boot_seconds')) in (int, float):
        row['bootMs'] = native['boot_seconds'] * 1000
    reasons = {
        'energyJoules': 'Not measured; host energy cannot establish device energy',
        'storageBytes': 'Template, binary, and workspace storage recorded separately, not sampled per invocation',
        'ipaBytes': 'No iOS application artifact in this host experiment',
        'rootfsBytes': 'Same verified archive input; prepared formats differ; storage recorded separately',
        'bootMs': 'Original iSH standalone CLI does not expose a separable boot interval',
        'installMs': 'Preparation and clones are outside the common timed region',
        'cancelMs': 'This success workload does not cancel execution',
        'networkMs': 'Offline arithmetic workload performs no network request',
        'uiHitchMs': 'No product UI or physical device in this experiment',
    }
    row['unavailableMetrics'] = {metric: reasons.get(metric, 'Native time output did not provide this metric')
                                 for metric in METRICS if row.get(metric) is None}
    write_json(INVOCATIONS / (identifier + '.json'), row)
    with (EVIDENCE / (engine + '-samples.jsonl')).open('a') as stream:
        stream.write(json.dumps(row, ensure_ascii=False, allow_nan=False) + '\n')
        stream.flush()
        os.fsync(stream.fileno())
    ROWS.append(row)
    if row['status'] == 'passed':
        owner = (root / '.hanlin-comparison-owner').read_text()
        if root.parent != ROOT / 'active-roots' or root.is_symlink() or owner != OWNER + '\n' + identifier + '\n':
            raise RuntimeError('Refusing ambiguous clone retirement')
        shutil.rmtree(root)
        write_json(INVOCATIONS / (identifier + '.retirement.json'), {
            'root': str(root), 'owner': OWNER, 'retiredAfterReceiptPersisted': True,
            'deletedPathExists': root.exists(), 'insideTimedRegion': False,
        })
    print(json.dumps({'sample': identifier, 'status': row['status'], 'wallMs': row['wallMs'],
                      'cpuMs': row.get('cpuMs'), 'peakRSSBytes': row.get('peakRSSBytes')}), flush=True)
    if row['status'] != 'passed':
        raise RuntimeError('Measurement failed; no retry, no fallback, failed root retained: ' + identifier)


def main():
    if (ROOT / '.owned-by').read_text().strip() != OWNER:
        raise RuntimeError('Workspace ownership mismatch')
    if hash_bytes((ROOT / 'workload.sh').read_bytes()) != SCRIPT_SHA or hash_bytes((ROOT / 'expected.txt').read_bytes()) != OUTPUT_SHA:
        raise RuntimeError('Shared fixture identity mismatch')
    completed = []
    for engine in ['ish', 'swipterm']:
        rows = [json.loads(line) for line in (EVIDENCE / (engine + '-samples.jsonl')).read_text().splitlines()]
        if len(rows) != 15 or any(row['status'] != 'passed' for row in rows):
            raise RuntimeError('Resume requires exactly15 verified successful prior invocations for each engine')
        for row in rows:
            for field in ['stdout', 'stderr', 'guestOutput']:
                reference = row[field]
                data = (ROOT / reference['path']).read_bytes()
                if len(data) != reference['bytes'] or hash_bytes(data) != reference['sha256']:
                    raise RuntimeError('Prior raw receipt identity mismatch')
            raw = (ROOT / row['guestOutput']['path']).read_bytes()
            if hash_bytes(raw.replace(b'\r\n', b'\n')) != OUTPUT_SHA:
                raise RuntimeError('Prior output verification mismatch')
        completed.extend(rows)
        if (ROOT / 'templates' / engine / '.hanlin-benchmark-used').exists():
            raise RuntimeError('Template has already been executed')
    completed.sort(key=lambda row: row['sequence'])
    if [row['sequence'] for row in completed] != list(range(30)):
        raise RuntimeError('Completed invocations are not exact complete pairs0through14')
    if len({row['invocationID'] for row in completed}) != 30 or len({row['sampleID'] for row in completed}) != 30:
        raise RuntimeError('Prior invocation identity duplicates')
    if list((ROOT / 'active-roots').iterdir()):
        raise RuntimeError('Unexpected remaining root; refuse ambiguous resumption')
    ROWS.extend(completed)
    immutable_prefixes = []
    for engine in ['ish', 'swipterm']:
        snapshot = EVIDENCE / ('pre-resume-' + engine + '-samples.jsonl')
        with snapshot.open('xb') as out:
            out.write((EVIDENCE / (engine + '-samples.jsonl')).read_bytes())
        immutable_prefixes.append(artifact(snapshot))
    write_json(EVIDENCE / 'resume-admission.json', {
        'verifiedCompletedInvocations': 30, 'firstUnexecutedRound': 15,
        'originalFailure': artifact(EVIDENCE / 'paired-host-failure.json'),
        'previousSamples': immutable_prefixes,
        'noDiscardedSamples': True, 'noRepeatedInvocations': True, 'noRepeatedWarmups': True,
        'change': 'Read-only telemetry timeout becomes explicit unavailable; engine execution/timing unchanged',
        'recordedAt': datetime.datetime.now(datetime.timezone.utc).isoformat(),
    })
    swift_build = json.loads((EVIDENCE / 'swipterm-build.json').read_text())
    binaries = {'ish': BASE / 'build/ish', 'swipterm': pathlib.Path(swift_build['binary']['path'])}
    expected_ish = 'da53beee44c9aee9d7de8ff7ccb7caa2da4d05f1644bef30bfbd7b16c3822fa0'
    if hash_bytes(binaries['ish'].read_bytes()) != expected_ish or hash_bytes(binaries['swipterm'].read_bytes()) != swift_build['binary']['sha256']:
        raise RuntimeError('Built artifact identity changed')
    began = time.monotonic()
    for round_index in range(15, 35):
        if time.monotonic() - began > 540:
            raise RuntimeError('Campaign duration budget exceeded')
        observed = conditions(round_index)
        if shutil.disk_usage('/System/Volumes/Data').free < 1024**3:
            raise RuntimeError('Insufficient observed free space')
        order = ['ish', 'swipterm'] if round_index % 2 == 0 else ['swipterm', 'ish']
        for order_index, engine in enumerate(order):
            execute(engine, round_index, order_index, observed, binaries[engine])
    stats_path = ROOT / 'statistics/analyze_performance_results.py'
    spec = importlib.util.spec_from_file_location('hanlin_original_statistics', stats_path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    summaries = {}
    for engine in ['ish', 'swipterm']:
        series = [row for row in ROWS if row['engine'] == engine and row['phase'] == 'timed']
        if len(series) != 30 or any(row['status'] != 'passed' for row in series):
            raise RuntimeError('Insufficient complete measured series')
        summaries[engine] = {metric: module.compute_statistics([row[metric] for row in series])
                             for metric in ['wallMs', 'cpuMs', 'peakRSSBytes', 'physicalFootprintBytes']
                             if all(row.get(metric) is not None for row in series)}
    ratios = []
    for round_index in range(5, 35):
        pair = {row['engine']: row['wallMs'] for row in ROWS if row['roundID'] == 'round-%02d' % round_index}
        ratios.append(pair['swipterm'] / pair['ish'])
    write_json(EVIDENCE / 'paired-host-summary.json', {
        'status': 'HOST_WORKLOAD_MEASUREMENTS_COMPLETE_WITH_RECORDED_INTERRUPTION', 'sourcePOCCommit': '2da28038875fd4941ac37b0c1799ea5f0f57e8de',
        'statisticsSource': artifact(stats_path), 'warmupsPerEngine': 5, 'timedPerEngine': 30,
        'independentInvocations': 70, 'sameHost': True, 'alternatingOrder': True,
        'continuousCampaign': False,
        'interruption': 'After30 invocations, ps telemetry timed out before round15; retained all samples and resumed only rounds15through34',
        'resumeAdmission': artifact(EVIDENCE / 'resume-admission.json'),
        'outlierRemoval': False,
        'cacheState': 'Fresh guest roots and processes; warmed host filesystem caches; no cache purge',
        'commonMetric': 'External process lifetime with identical time+communicate wrapper; includes consumer launch/boot/execution/drain/validation/shutdown/JSON overhead',
        'preparationAndCloningExcluded': True, 'engines': summaries,
        'swiptermOverIshExternalDurationPairedRatios': module.compute_statistics(ratios),
        'capabilityFailures': {'ishHostNonzeroExitPropagation': 'FAILED, independently reproduced; not repaired by successful output timing'},
        'physicalAcceptance': 'NOT_RUN', 'HanlinIntegration': 'NOT_RUN', 'engineRanking': 'NOT_ESTABLISHED',
        'eligibleToChangeRouting': False, 'energy': 'UNAVAILABLE', 'thermalTelemetry': 'UNAVAILABLE',
        'limitations': ['One BusyBox shell arithmetic workload', 'Original consumers have different startup, stream, validation and environment behavior',
                        'Concurrent host native work and load observed', 'Host times are not iOS or intrinsic engine performance'],
    })
    print('PAIRED_HOST_BENCHMARK_COMPLETE: 70 independent invocations; no device or routing acceptance', flush=True)


if __name__ == '__main__':
    try:
        main()
    except Exception as exc:
        write_json(EVIDENCE / 'paired-host-resume-failure.json', {
            'error': str(exc), 'completedInvocations': len(ROWS),
            'noAutomaticReplay': True, 'physicalAcceptance': 'NOT_RUN', 'eligibleToChangeRouting': False,
        })
        raise
