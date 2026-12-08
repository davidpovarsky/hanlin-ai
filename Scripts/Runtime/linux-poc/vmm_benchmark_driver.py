"""A finite exact-0804 route adapter for the existing POC and benchmark intake.

It reuses the original paired experiment's clone/conditions/time helpers and
the existing guarded launcher, statistics and collector. It is not a product
executor, package manager, routing policy, or resumable benchmark service.
"""
import argparse
import base64
import datetime
import hashlib
import importlib.util
import json
import math
import os
from pathlib import Path
import platform
import re
import shutil
import signal
import stat
import subprocess
import sys
import time

import candidate_identity as identity
import rehearsal_driver as retained
import run_poc as poc
import vmm_driver as vmm

SOURCE = Path(__file__).resolve().parent
REPO = SOURCE.parents[2]
PURPOSE = 'internal-original-0804-paired-host-comparison'
OWNER = 'conv-ff770f81be75451e8b0afb40f1d7e7da'
PACKAGE = '12384d711b95fce50da5ec43acba78e3be45c0b6'
PRODUCER = '3e36254af48c34214e739f5b5a0c09ae220a49ca'
LEGACY = '3ddefa0506f162e45c7191497f959726c9530334'
SCRIPT_SHA = 'fc1681f5034b253cfcaf5003542ef1cb631637a956dfb3ad6cc4b59f3fb35aa2'
OUTPUT_SHA = '49243f242cd150e49d7da8faa9adf1037810079151dfb30e15ec164047de4d0e'
OUTPUT = b'HANLIN_SHARED_SHELL_SUM=50005000\n'
CORE_SHA = 'b441bd1141d684cc90005e92b0bd112ef51896102307af96ce704e6965a1c1fe'
NATIVE_KERNEL_SHA = '6ec3818bddc8e692ba7e4264375b3eea301c3fcabbe9cec1173f8538bd142eb1'
VMM_KERNEL_SHA = 'd2d937d4a37ba0684f91a39432440c29e750eff4057fafe17985388820a114ea'
NATIVE_BINARY_SHA = '31a00e9df8a1fee8b842acebdd2709930d4d3d0b10420211f7b750560470f75b'
NATIVE_MAIN_SHA = 'e7a7c5f3e4dde5f08cc8457ba9ac617ffd5ca4a36156a3c9700fc575cdc0128c'
NATIVE_CONSUMED_SHA = '0c7d20c2cac34d16fa187b3a151260ec68b2d55f93427b0a2fe640db464108a2'
NATIVE_FILES = {
    'Package.swift': ('795a6e57886b36efb8aa522d646560c03ed67657cbcf488d96dddc9b55e425c0', 563),
    'Package.resolved': ('ab35c9530ae29dee6ab4def3261f846e79456ab851d67d5c1d0cde9ad7b2799b', 371),
    'candidate-spec.json': ('c12b9974f6ab706321b3c56d3888067dfb9f84664643f9cbe2870d8d697a19c6', 1342),
    'Sources/HanlinLinuxUpstreamPOC/main.swift': (NATIVE_MAIN_SHA, 43368),
    'receipts/candidate-consumed-identity.json': (NATIVE_CONSUMED_SHA, None),
    'build/out/Products/Release/HanlinLinuxUpstreamPOC': (NATIVE_BINARY_SHA, 35142200),
}
PAIRED_HELPER = 'docs/runtime/linux/benchmark-host-paired/commands/resume-same-host-benchmark.py'
PAIRED_HELPER_SHA = '78bc087ee8385018ec982b69b1cce8701581cb83d64e552632536b0cf6075eeb'
VMM_SPEC_SHA = 'bd33c175faba43747111d60185ffae398a9192c7447d0aaf9e97a536b8bdadf9'
CAMPAIGN_SECONDS = 600
INVOCATION_SECONDS = 45
PHASE_FIELDS = ('boot_seconds', 'terminal_setup_seconds', 'process_seconds', 'output_drain_seconds',
                'shutdown_seconds', 'total_runtime_seconds')


class CampaignDeadline(RuntimeError):
    pass


class CampaignWindow:
    """Defer deadline exceptions only across the existing owned-call cleanup."""
    def __init__(self, end, clock=time.monotonic):
        self.end = end
        self.clock = clock
        self.expired = False
        self.termination_requested = False
        self.inside_owned_call = False

    def alarm(self, number=None, frame=None):
        self.expired = True
        if not self.inside_owned_call:
            raise CampaignDeadline('600-second campaign deadline reached')

    def terminate(self, number=None, frame=None):
        self.termination_requested = True
        if not self.inside_owned_call:
            raise KeyboardInterrupt('comparison termination requested')

    def cancellation_requested(self):
        if self.termination_requested:
            return 'SIGTERM'
        if self.expired:
            return 'campaign_deadline'
        return None

    def invoke(self, call, command, work, environment, timeout, stem):
        if self.termination_requested:
            raise KeyboardInterrupt('comparison termination prevents a new invocation')
        remaining = self.end - self.clock()
        if self.expired or remaining <= 0:
            raise CampaignDeadline('campaign deadline prevents a new invocation')
        self.inside_owned_call = True
        try:
            # The original launcher enforces the remaining execution budget.
            # Its existing finite cleanup must not be interrupted by SIGALRM.
            result = call(command, work, environment, min(timeout, remaining), stem,
                          cancellation_requested=self.cancellation_requested)
        except BaseException as error:
            if self.termination_requested:
                raise KeyboardInterrupt('comparison terminated; owned cleanup completed') from error
            if self.expired:
                raise CampaignDeadline('campaign deadline reached; owned cleanup completed') from error
            raise
        finally:
            self.inside_owned_call = False
        if self.termination_requested:
            raise KeyboardInterrupt('comparison terminated; owned cleanup completed')
        if self.expired or self.clock() >= self.end:
            raise CampaignDeadline('campaign deadline reached; owned cleanup completed')
        return result


def require(condition, message):
    if not condition:
        raise RuntimeError('0804 comparison: ' + message)


def put(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open('x') as file:
        json.dump(value, file, indent=2, sort_keys=True, ensure_ascii=False, allow_nan=False)
        file.write('\n')
        file.flush()
        os.fsync(file.fileno())


def artifact(work, path):
    require(path.is_file() and not path.is_symlink() and path.resolve().is_relative_to(work.resolve()), 'artifact escapes campaign')
    return {'path': str(path.relative_to(work)), 'bytes': path.stat().st_size, 'sha256': identity.digest(path)}


def load_module(name, path, expected=None):
    if expected:
        require(identity.digest(path) == expected, 'existing helper changed: ' + str(path))
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


def validate_native_documents(documents, main_bytes):
    """Raw historical labels never substitute for the actual consumed identity."""
    require(hashlib.sha256(main_bytes).hexdigest() == NATIVE_MAIN_SHA, 'native main source changed')
    text = main_bytes.decode()
    occurrences = [{'line': i + 1, 'text': line} for i, line in enumerate(text.splitlines()) if LEGACY in line]
    require([item['line'] for item in occurrences] == [201, 273, 377], 'unexpected historical label use')
    consumed, spec, resolved = documents['consumed'], documents['spec'], documents['resolved']
    require(consumed.get('verified') is True and consumed.get('revision') == PACKAGE and
            consumed.get('binary_sha256') == NATIVE_BINARY_SHA and
            consumed.get('checkout_head', {}).get('stdout', '').strip() == PACKAGE and
            consumed.get('checkout_status', {}).get('stdout') == '' and
            consumed.get('consumed_manifest_sha256') == vmm.PACKAGE_SHA and
            consumed.get('resolved_sha256') == NATIVE_FILES['Package.resolved'][0], 'native consumed identity mismatch')
    require(spec.get('revision') == PACKAGE and spec.get('producer_revision') == PRODUCER and
            spec.get('release_tag') == '0.2.2026120804' and spec.get('binary_tag') == 'binary.b5c4478e10b3' and
            spec.get('upstream_manifest_sha256') == vmm.PACKAGE_SHA and spec.get('canonical_main_sha256') == NATIVE_MAIN_SHA,
            'native candidate specification mismatch')
    require(len(resolved.get('pins', [])) == 1 and resolved['pins'][0].get('state', {}).get('revision') == PACKAGE,
            'native resolved revision mismatch')
    require(set(spec.get('assets', {})) == set(vmm.EXPECTED_ASSETS), 'native asset set changed')
    for name, (size, sha) in vmm.EXPECTED_ASSETS.items():
        asset = spec['assets'][name]
        require(asset.get('sha256') == sha and asset.get('bytes') == size and asset.get('url') ==
                'https://github.com/swipt-automation/SwiptermKit/releases/download/binary.b5c4478e10b3/' + name + '.xcframework.zip',
                'native asset identity mismatch')
    return {'schema': 1, 'status': 'EXTERNALLY_AUTHENTICATED_0804_WITH_RETAINED_HISTORICAL_LABEL',
            'rawLabelsRewritten': False, 'historicalHarnessRevisionLiteral': LEGACY,
            'literalOccurrences': occurrences, 'literalDataflow': ['prepare origin metadata only',
                'benchmark result metadata only', 'separate soak result metadata; mode not invoked'],
            'behavioralUseOfRevisionLiteral': False, 'actualPackageRevision': PACKAGE,
            'actualProducerRevision': PRODUCER, 'actualRelease': '0.2.2026120804',
            'binarySHA256': NATIVE_BINARY_SHA, 'mainSHA256': NATIVE_MAIN_SHA,
            'consumedReceiptSHA256': NATIVE_CONSUMED_SHA,
            'selection': 'original .native(.swipterm); exact linked bytes, not the historical metadata label',
            'singleUseRootGuardPreserved': True, 'rootfsGuardPreserved': True}


def native_binding(native_root, destination=None):
    documents = {}
    for name, (sha, size) in NATIVE_FILES.items():
        path = native_root / name
        require(path.is_file() and not path.is_symlink() and identity.digest(path) == sha and
                (size is None or path.stat().st_size == size), 'retained native file changed: ' + name)
        if destination is not None:
            target = destination / name
            target.parent.mkdir(parents=True, exist_ok=True)
            retained.copy_exact(path, target, sha, size or 1024 * 1024)
    documents['spec'] = vmm.read_json(native_root / 'candidate-spec.json')
    documents['resolved'] = vmm.read_json(native_root / 'Package.resolved')
    documents['consumed'] = vmm.read_json(native_root / 'receipts/candidate-consumed-identity.json')
    return validate_native_documents(documents, (native_root / 'Sources/HanlinLinuxUpstreamPOC/main.swift').read_bytes())


def parse_benchmark(raw, route, binding):
    require(len(raw) <= 256 * 1024, 'oversized benchmark output')
    # Reuse the existing evidence parser's rejection of duplicate/nonfinite JSON.
    collector = load_module('hanlin_route_raw_parser', REPO / 'Scripts/Runtime/runtime_benchmark_evidence.py')
    value = collector._json(raw.decode('utf-8'), route + ' original benchmark stdout')
    require(isinstance(value, dict) and value.get('check') == 'benchmark' and value.get('status') == 'passed', 'missing benchmark success')
    require(value.get('kernel_mode') == route and value.get('device_kind') == 'macOS_host_not_iOS', 'wrong route/platform')
    require(type(value.get('guest_exit_status')) is int and value['guest_exit_status'] == 0 and
            value.get('termination') == 'exited(0)', 'guest nonzero/missing exit')
    require(value.get('jit_enabled') is False and value.get('jit_prepared') is False, 'JIT invariant changed')
    require(value.get('rootfs_sha256') == poc.ROOTFS_SHA256 and value.get('script_sha256') == SCRIPT_SHA and
            value.get('expected_output_sha256') == OUTPUT_SHA, 'fixture identity differs')
    expected_label = LEGACY if route == 'native' else PACKAGE
    require(value.get('upstream_revision') == expected_label, 'raw upstream label differs from frozen source')
    require(binding.get('rawLabelsRewritten') is False and binding.get('actualPackageRevision') == PACKAGE and
            binding.get('binarySHA256') == NATIVE_BINARY_SHA and binding.get('mainSHA256') == NATIVE_MAIN_SHA and
            binding.get('consumedReceiptSHA256') == NATIVE_CONSUMED_SHA and binding.get('historicalHarnessRevisionLiteral') == LEGACY,
            'external native identity binding is incomplete')
    if route == 'vmm':
        require(value.get('kernel_release') == '7.3.8-0-virt' and value.get('kernel_apk_sha256') == vmm.KERNEL_SHA and
                value.get('blocks_device_pairing') is False and value.get('network_confinement_proven') is False,
                'VMM route/configuration changed')
    output = base64.b64decode(value['output_raw_base64'], validate=True)
    require(len(output) <= 256 * 1024 and hashlib.sha256(output).hexdigest() == value.get('output_raw_sha256') and
            output.replace(b'\r\n', b'\n') == OUTPUT and value.get('output_normalized_lf') == OUTPUT.decode() and
            value.get('output_normalized_sha256') == OUTPUT_SHA, 'complete output/hash differs')
    require(value.get('unique_writable_root_claimed') is True and value.get('fixed_drain_delay_seconds') == 0 and
            value.get('drain_poll_interval_seconds') == 0.001 and value.get('drain_limit_seconds') == 2, 'benchmark lifecycle changed')
    for key in PHASE_FIELDS:
        number = value.get(key)
        require(type(number) in (int, float) and math.isfinite(number) and number >= 0, 'invalid measured phase ' + key)
    return value, output


def verify_complete(rows):
    require(len(rows) == 70, 'campaign must contain exactly70 original invocations')
    ids = set()
    for round_number in range(35):
        order = ('native', 'vmm') if round_number % 2 == 0 else ('vmm', 'native')
        for order_index, route in enumerate(order):
            row = rows[round_number * 2 + order_index]
            require(row['engine'] == route and row['roundID'] == 'round-%02d' % round_number and
                    row['sequence'] == round_number * 2 + order_index and row['orderInPair'] == order_index and
                    row['phase'] == ('warmup' if round_number < 5 else 'timed') and row['status'] == 'passed' and
                    row['outputSHA256'] == OUTPUT_SHA, 'partial, reordered, failed or replaced invocation')
            require(row['sampleID'] == row['invocationID'] and row['sampleID'] not in ids, 'duplicate invocation')
            ids.add(row['sampleID'])


def storage(root):
    result = {'logicalBytes': 0, 'allocatedBytes': 0, 'regularFiles': 0}
    for parent, directories, files in os.walk(root, followlinks=False):
        for name in directories + files:
            require(not (Path(parent) / name).is_symlink(), 'unexpected template/root symlink')
        for name in files:
            info = (Path(parent) / name).lstat()
            require(stat.S_ISREG(info.st_mode), 'nonregular root file')
            result['logicalBytes'] += info.st_size
            result['allocatedBytes'] += info.st_blocks * 512
            result['regularFiles'] += 1
    require(result['regularFiles'] < 128, 'unexpected host-side root layout')
    return result


def root_fingerprint(root):
    # Large sparse image contents are not read or falsely assigned a content hash.
    return [{'path': str(p.relative_to(root)), 'inode': p.stat().st_ino, 'logicalBytes': p.stat().st_size,
             'allocatedBytes': p.stat().st_blocks * 512, 'mtimeNs': p.stat().st_mtime_ns,
             'mode': stat.S_IMODE(p.stat().st_mode)} for p in sorted(root.rglob('*')) if p.is_file()]


def freeze_template(root, route):
    require(not root.is_symlink() and not (root / '.hanlin-benchmark-used').exists() and
            not (root / '.preboot_snapshot').exists(), 'template has been used')
    origin = vmm.read_json(root / '.hanlin-benchmark-origin.json')
    require(origin.get('rootfs_sha256') == poc.ROOTFS_SHA256 and
            origin.get('upstream_revision') == (LEGACY if route == 'native' else PACKAGE), 'template origin label/rootfs differs')
    if route == 'vmm':
        require(origin.get('kernel_apk_sha256') == vmm.KERNEL_SHA and origin.get('kernel_release') == '7.3.8-0-virt',
                'template kernel differs')
    measured = storage(root)
    for path in root.rglob('*'):
        path.chmod(0o555 if path.is_dir() else 0o444)
    root.chmod(0o555)
    return {'storage': measured, 'origin': origin, 'originSHA256': identity.digest(root / '.hanlin-benchmark-origin.json'),
            'SDKMetadataSHA256': identity.digest(root / 'swipterm.json'), 'fileMetadata': root_fingerprint(root),
            'imageContentHash': 'NOT_COMPUTED; authenticated original archive/import and metadata are retained', 'runtimeStarted': False}


def retire(work, root, identifier, inode, owner_text, receipt):
    active = work / 'active-roots'
    marker = root / '.hanlin-comparison-owner'
    require(root.parent == active and root.name == identifier and root.resolve().parent == active.resolve() and
            not root.is_symlink() and (root.stat().st_dev, root.stat().st_ino) == inode and
            marker.is_file() and not marker.is_symlink() and marker.read_text() == owner_text and
            receipt == work / 'receipts' / (identifier + '.sample.json') and receipt.is_file() and
            not receipt.is_symlink(), 'ambiguous clone retirement')
    row = vmm.read_json(receipt, 256 * 1024)
    require(row.get('status') == 'passed' and row.get('sampleID') == identifier and row.get('invocationID') == identifier,
            'failed or unrelated clone receipt cannot authorize retirement')
    collector = load_module('hanlin_route_retirement_artifacts', REPO / 'Scripts/Runtime/runtime_benchmark_evidence.py')
    for label in ('stdout', 'stderr', 'nativeTime'):
        reference = row.get(label, {})
        require(reference.get('path', '').startswith('receipts/' + identifier + '.'), 'retirement raw receipt belongs elsewhere')
        collector._artifact(work, reference, 'retirement.' + label)
    shutil.rmtree(root)
    return {'root': str(root), 'recordedDeviceAndInode': list(inode), 'owner': OWNER,
            'successfulRawReceiptRetained': True, 'rootRemoved': not root.exists(), 'insideTimedRegion': False}


def capture_environment(work, helpers):
    raw = {name: helpers.capture(command) for name, command in {
        'os': ['/usr/bin/sw_vers'], 'hardware': ['/usr/sbin/sysctl', '-n', 'hw.model'],
        'hostname': ['/bin/hostname'], 'xcode': ['/usr/bin/xcodebuild', '-version'],
        'swift': ['/usr/bin/xcrun', 'swift', '--version']}.items()}
    require(all(row.get('exitCode') == 0 and row.get('stdout', '').strip() for row in raw.values()), 'host identity/toolchain unavailable')
    put(work / 'receipts/host-environment.json', raw)
    return {'kind': 'host', 'platform': 'macOS', 'osVersion': raw['os']['stdout'].strip(),
            'hardwareModel': raw['hardware']['stdout'].strip(), 'architecture': platform.machine(),
            'toolchain': raw['xcode']['stdout'].strip() + '\n' + raw['swift']['stdout'].strip(),
            'deviceIdentitySHA256': hashlib.sha256(raw['hostname']['stdout'].encode()).hexdigest()}


def execute(route, round_number, order_index, context):
    work, helpers = context['work'], context['helpers']
    identifier = 'mac1-0804-%s-%02d-%s' % ('warmup' if round_number < 5 else 'timed', round_number, route)
    root = work / 'active-roots' / identifier
    require(not root.exists() and not root.is_symlink(), 'invocation root already exists')
    template = work / 'templates' / route
    require(root_fingerprint(template) == context['templates'][route]['fileMetadata'], 'template changed')
    started_clone = time.monotonic()
    shutil.copytree(template, root, copy_function=helpers.clone_file, symlinks=True)
    root.chmod(0o755)
    for path in root.rglob('*'):
        require(not path.is_symlink(), 'cloned root symlink')
        path.chmod(0o755 if path.is_dir() else 0o644)
    require(not (root / '.hanlin-benchmark-used').exists() and not (root / '.preboot_snapshot').exists(), 'used clone')
    owner_text = OWNER + '\n' + identifier + '\n'
    (root / '.hanlin-comparison-owner').write_text(owner_text)
    inode = (root.stat().st_dev, root.stat().st_ino)
    before_storage = storage(root)
    put(work / 'receipts' / (identifier + '.clone.json'), {'root': str(root), 'template': str(template),
        'method': 'existing Darwin clonefile(2); no full-copy fallback; clone-only write permission restored',
        'seconds': time.monotonic() - started_clone, 'insideTimedRegion': False, 'freshRootIdentity': list(inode),
        'storageBefore': before_storage, 'inheritedPrebootSnapshot': False})
    binary = context['binaries'][route]
    require(identity.digest(binary) == context['binary_hashes'][route], 'measured binary changed')
    time_path = work / 'receipts' / (identifier + '.time.log')
    command = ['/usr/bin/nice', '-n', '19', '/usr/bin/time', '-l', '-o', str(time_path), str(binary),
               'benchmark', str(root), str(work / 'workload.sh'), str(work / 'expected.txt')]
    execution_error = None
    try:
        execution = context['campaign_window'].invoke(vmm.guarded_invoke, command, work,
            context['environment'], INVOCATION_SECONDS, identifier)
    except BaseException as error:
        execution_error = error
        receipt = work / 'receipts' / (identifier + '.json')
        execution = vmm.read_json(receipt) if receipt.exists() else {'exit': None, 'duration_seconds': None}
    stdout_path = work / 'receipts' / (identifier + '.stdout.log')
    stderr_path = work / 'receipts' / (identifier + '.stderr.log')
    raw = stdout_path.read_bytes() if stdout_path.exists() else b''
    parsed, output, parse_error = None, b'', None
    try:
        parsed, output = parse_benchmark(raw, route, context['binding'])
        require((root / '.hanlin-benchmark-used').is_file(), 'original single-use marker missing')
    except (ValueError, TypeError, KeyError, RuntimeError) as error:
        parse_error = str(error)
    metrics = helpers.time_metrics(time_path.read_bytes() if time_path.exists() else b'')
    metric_error = any(type(metrics.get(k)) not in (int, float) or not math.isfinite(metrics[k]) or metrics[k] < 0
                       for k in ('cpuMs', 'peakRSSBytes', 'physicalFootprintBytes'))
    after_storage = storage(root)
    duration = execution.get('duration_seconds')
    valid_duration = type(duration) in (int, float) and math.isfinite(duration) and duration > 0
    passed = execution_error is None and parse_error is None and execution.get('exit') == 0 and not metric_error and valid_duration
    row = {'rowID': route + '-0804-host-shell-sum10000', 'sampleID': identifier, 'invocationID': identifier,
           'sequence': round_number * 2 + order_index, 'roundID': 'round-%02d' % round_number,
           'engine': route, 'orderInPair': order_index, 'phase': 'warmup' if round_number < 5 else 'timed', 'concurrency': 1,
           'status': 'passed' if passed else 'timed-out' if execution.get('timed_out') else 'failed',
           'startedAt': execution.get('started_at'), 'wallMs': duration * 1000 if valid_duration else None,
           'clock': 'monotonic', 'clockImplementation': 'original run_poc.invoke time.monotonic around Popen/wait; post-launcher watchdog reconciliation excluded',
           'argv': command, 'hostExitCode': execution.get('exit'), 'originalReceipt': parsed,
           'rawOriginalLabelRewritten': False, 'authenticatedPackageRevision': PACKAGE,
           'historicalLabelMatchesFrozenSource': parsed.get('upstream_revision') == LEGACY if parsed and route == 'native' else None,
           'nativeLabelBinding': artifact(work, work / 'receipts/native-harness-label-binding.json'),
           'outputSHA256': hashlib.sha256(output.replace(b'\r\n', b'\n')).hexdigest(), 'conditions': context['conditions'],
           'executionError': str(execution_error) if execution_error else None, 'parseError': parse_error,
           'requiredTimeMetricUnavailable': metric_error, 'storageBytes': after_storage['allocatedBytes'],
           'storageScope': 'post-invocation private root st_blocks*512; includes APFS shared extents, not exclusive disk usage',
           'rootfsBytes': poc.ROOTFS_BYTES, 'rootfsBytesScope': 'same authenticated compressed archive input',
           'rootStorageBefore': before_storage, 'rootStorageAfter': after_storage,
           'bootMs': parsed['boot_seconds'] * 1000 if parsed else None, **metrics}
    for label, path in (('stdout', stdout_path), ('stderr', stderr_path), ('nativeTime', time_path)):
        if path.exists(): row[label] = artifact(work, path)
    unavailable = {'energyJoules': 'No common energy measurement in the retained native benchmark CLI',
        'ipaBytes': 'Host standalone consumers; no IPA measured', 'installMs': 'Original preparation and clones outside timing',
        'cancelMs': 'Success arithmetic workload; no cancellation requested', 'networkMs': 'Arithmetic workload requests no network',
        'uiHitchMs': 'No product UI/physical device', 'bootMs': 'Original result missing after failed invocation'}
    row['unavailableMetrics'] = {key: unavailable.get(key, 'Native time output unavailable')
                                 for key in context['collector'].METRICS if row.get(key) is None}
    raw_row = work / 'receipts' / (identifier + '.sample.json')
    put(raw_row, row)
    with (work / 'receipts' / (route + '-samples.jsonl')).open('a') as file:
        file.write(json.dumps(row, ensure_ascii=False, allow_nan=False) + '\n'); file.flush(); os.fsync(file.fileno())
    context['rows'].append(row)
    if not passed:
        raise RuntimeError('first measurement failure retained; no replay: ' + identifier) from execution_error
    put(work / 'receipts' / (identifier + '.retirement.json'), retire(work, root, identifier, inode, owner_text, raw_row))
    print(json.dumps({'sample': identifier, 'status': row['status'], 'wallMs': row['wallMs'],
                      'cpuMs': row['cpuMs'], 'peakRSSBytes': row['peakRSSBytes']}), flush=True)


def create_intake(context, head):
    work = context['work']
    matrix, observations = [], []
    workload = {'id': 'shell-sum10000', 'version': 'existing-shared-contract-v1', 'inputSHA256': SCRIPT_SHA,
                'argumentsSHA256': identity.digest(work / 'guest-argument-contract.json'), 'expectedOutputSHA256': OUTPUT_SHA}
    for route in ('native', 'vmm'):
        name = route + '-0804-host-shell-sum10000'
        matrix.append({'id': name, 'consumer': 'swipterm-upstream', 'engineID': 'swipterm-' + route,
                       'workloadID': workload['id'], 'variant': 'upstream', 'cacheState': 'warm',
                       'concurrency': 1, 'measurementClass': 'short'})
        observations.append({'id': name, 'status': 'EXECUTED', 'environment': context['host_environment'],
            'build': {'product': 'swipterm-upstream', 'configuration': 'Release', 'buildID': 'published0804-' + route,
                      'sourceSHA': head if route == 'vmm' else '7d3fe2d8068a13476256ff5cb82277572e157d56',
                      'artifactSHA256': context['binary_hashes'][route], 'variant': 'upstream'},
            'engine': {'id': 'swipterm-' + route, 'version': '0.2.2026120804', 'sourceURL': identity.REPOSITORY,
                       'provenanceKind': 'upstream-git', 'sourceSHA': PACKAGE, 'binarySHA256': CORE_SHA,
                       'kernelSHA256': NATIVE_KERNEL_SHA if route == 'native' else VMM_KERNEL_SHA,
                       'kernelVersion': '6.12.120-swipterm' if route == 'native' else '7.3.8-0-virt',
                       'rootfsSHA256': poc.ROOTFS_SHA256, 'rootfsVersion': 'Alpine3.25.0-aarch64'},
            'workload': workload, 'collector': 'existing POC launcher + preserved paired helpers + time-l',
            'evidenceKind': 'raw-execution', 'independentInvocations': True, 'clock': 'monotonic',
            'rawSamples': artifact(work, work / 'receipts' / (route + '-samples.jsonl'))})
    manifest = {'schemaVersion': 1, 'campaignID': work.name, 'sourceSHA': head, 'matrix': matrix,
                'observations': observations, 'comparisons': []}
    put(work / 'benchmark-intake.json', manifest)
    command = [sys.executable, str(REPO / 'Scripts/Runtime/run_runtime_tooling_acceptance.py'),
               '--benchmark-evidence', str(work / 'benchmark-intake.json'), '--output-dir', str(work / 'intake'), '--commit', head]
    poc.invoke(command, work, context['environment'], 30, 'existing-benchmark-intake')
    result = vmm.read_json(work / 'intake/runtime-benchmark-evidence.json')
    require(result['status'] == 'MEASUREMENTS_COMPLETE' and result['eligibleToChangeRouting'] is False and
            result['comparisons'] == [] and all(row['warmupCount'] == 5 and row['timedCount'] == 30 and
                row['physicalDeviceEvidence'] is False for row in result['rows']), 'existing collector did not admit descriptive host rows')
    return artifact(work, work / 'intake/runtime-benchmark-evidence.json')


def run(args):
    spec = vmm.read_json(args.spec)
    require(spec.get('schema') == 1 and spec.get('purpose') == PURPOSE and spec.get('conversationID') == OWNER,
            'explicit comparison specification required')
    require(spec.get('rounds') == 35 and spec.get('warmupPairs') == 5 and spec.get('timedPairs') == 30 and
            spec.get('campaignSeconds') == CAMPAIGN_SECONDS and spec.get('invocationSeconds') == INVOCATION_SECONDS and
            spec.get('blocksDevicePairing') is False and spec.get('automaticReplay') is False, 'campaign bounds/config changed')
    input_spec = Path(spec['vmmInputSpec']['path'])
    require(spec['vmmInputSpec']['sha256'] == VMM_SPEC_SHA and identity.digest(input_spec) == VMM_SPEC_SHA, 'VMM input qualification changed')
    vmm_spec = vmm.validate_spec(input_spec)
    native_root = Path(spec['nativeRoot'])
    binding = native_binding(native_root)
    require(identity.digest(SOURCE / 'Fixtures/shell-sum.sh') == SCRIPT_SHA and
            identity.digest(SOURCE / 'Fixtures/shell-sum.expected.txt') == OUTPUT_SHA, 'shared workload changed')
    work = args.workspace.expanduser().absolute()
    require(platform.system() == 'Darwin' and platform.machine() == 'arm64', 'Apple Silicon macOS required')
    if args.dry_run:
        print(json.dumps({'status': 'SOURCE_AND_INPUT_PLAN_ONLY', 'nativeLabelDisposition': binding,
                          'spec': spec, 'workloadSHA256': SCRIPT_SHA, 'noNativeExecution': True}, indent=2)); return 0
    require(not work.exists() and work.resolve() == work, 'fresh owned campaign required')
    require(shutil.disk_usage(work.parent).free >= 8 * vmm.GiB, '2GiB own allocation plus6GiB reserve unavailable')
    pressure = vmm.memory_pressure(); require(pressure['free_percent'] >= 40, 'memory-pressure reserve unavailable')
    require(identity.command(['git', 'status', '--porcelain', '--untracked-files=no'], SOURCE)['stdout'].strip() == '', 'controller not frozen')
    head = identity.command(['git', 'rev-parse', 'HEAD'], SOURCE)['stdout'].strip()
    frozen_paths = [SOURCE / name for name in ('vmm_benchmark_driver.py', 'vmm_driver.py', 'run_poc.py', 'candidate_identity.py',
                    'rehearsal_driver.py', 'vmm/Package.swift', 'vmm/Sources/HanlinLinuxVMMPOC/main.swift',
                    'Fixtures/shell-sum.sh', 'Fixtures/shell-sum.expected.txt', 'benchmark-contract.json')]
    frozen_paths += [REPO / PAIRED_HELPER, REPO / 'Scripts/Runtime/runtime_benchmark_evidence.py',
                     REPO / 'Scripts/Runtime/run_runtime_tooling_acceptance.py', REPO / 'Scripts/CI/analyze_performance_results.py']
    frozen = {str(p.relative_to(REPO)): identity.digest(p) for p in frozen_paths}
    work.mkdir()
    for name in ('receipts', 'active-roots', 'templates', 'inputs', 'native-retained'):
        (work / name).mkdir()
    put(work / '.storage-pin', {'owner': '/root/mac2_inventory', 'conversationID': OWNER, 'purpose': PURPOSE})
    put(work / 'spec.json', spec); put(work / 'receipts/preflight-memory.json', pressure)
    put(work / 'receipts/native-harness-label-binding.json', native_binding(native_root, work / 'native-retained'))
    helpers = load_module('hanlin_original_paired_helpers', REPO / PAIRED_HELPER, PAIRED_HELPER_SHA)
    helpers.ROOT = work; helpers.EVIDENCE = work / 'receipts/conditions'; helpers.EVIDENCE.mkdir()
    collector = load_module('hanlin_existing_benchmark_collector', REPO / 'Scripts/Runtime/runtime_benchmark_evidence.py')
    statistics = load_module('hanlin_existing_performance_statistics', REPO / 'Scripts/CI/analyze_performance_results.py')
    env = retained.environment(work)
    context = {'work': work, 'helpers': helpers, 'collector': collector, 'environment': env, 'binding': binding, 'rows': [],
               'campaign_window': CampaignWindow(float('inf'))}
    state = {'schema': 1, 'status': 'FAILED', 'sourceCommit': head, 'sourceFilesSHA256': frozen,
             'startedAt': poc.utc_now(), 'automaticReplay': False, 'productAcceptance': False,
             'physicalDeviceAcceptance': False, 'eligibleToChangeRouting': False, 'licenseAccepted': False,
             'securityAccepted': False, 'distributionAllowed': False, 'newNativeLibraryOrKernelBuild': False}
    phase = 'build-and-prepare'
    old_term = signal.signal(signal.SIGTERM, context['campaign_window'].terminate)
    old_alarm = signal.getsignal(signal.SIGALRM)
    try:
        for name, sha in (('workload.sh', SCRIPT_SHA), ('expected.txt', OUTPUT_SHA)):
            origin = SOURCE / 'Fixtures' / ('shell-sum.sh' if name == 'workload.sh' else 'shell-sum.expected.txt')
            retained.copy_exact(origin, work / name, sha, 4096)
        rootfs = work / 'inputs' / poc.ROOTFS_NAME
        retained.copy_exact(Path(spec['rootfsArchive']), rootfs, poc.ROOTFS_SHA256, poc.ROOTFS_BYTES)
        kernel = work / 'inputs/linux-virt-7.3.8-r0.apk'
        retained.copy_exact(Path(vmm_spec['kernel']['source_path']), kernel, vmm.KERNEL_SHA, vmm.KERNEL_BYTES)
        put(work / 'guest-argument-contract.json', {'executable': '/bin/sh', 'arguments': ['-c', (work / 'workload.sh').read_text()],
            'workingDirectory': '/', 'environment': {'PATH': '/usr/sbin:/usr/bin:/sbin:/bin', 'HOME': '/root', 'LANG': 'C.UTF-8'},
            'terminal': {'columns': 100, 'rows': 24}, 'JIT': False, 'blocksDevicePairing': False,
            'fixtureTCPUDP38465Forwarding': False, 'externalNetworkRequestedByWorkload': False})
        consumer = work / 'vmm-consumer'
        for name in ('receipts', 'Sources/HanlinLinuxVMMPOC', 'verified-candidate-inputs'):
            (consumer / name).mkdir(parents=True)
        shutil.copyfile(SOURCE / 'vmm/Package.swift', consumer / 'Package.swift')
        shutil.copyfile(SOURCE / 'vmm/Sources/HanlinLinuxVMMPOC/main.swift', consumer / 'Sources/HanlinLinuxVMMPOC/main.swift')
        for name, asset in vmm_spec['upstream']['assets'].items():
            archive = consumer / 'verified-candidate-inputs' / (name + '.xcframework.zip')
            retained.copy_exact(Path(asset['source_path']), archive, asset['sha256'], asset['bytes'])
            cache = consumer / 'spm-cache/artifacts' / re.sub(r'[^A-Za-z0-9]', '_', asset['url'])
            cache.parent.mkdir(parents=True, exist_ok=True)
            retained.copy_exact(archive, cache, asset['sha256'], asset['bytes'])
        identity.remote_identity(consumer, vmm_spec['upstream'], 'before-build')
        build = ['/usr/bin/xcrun', 'swift', 'build', '--package-path', str(consumer), '--scratch-path', str(consumer / 'build'),
                 '--cache-path', str(consumer / 'spm-cache'), '--config-path', str(consumer / 'spm-config'),
                 '--security-path', str(consumer / 'spm-security'), '-c', 'release', '-j', '2',
                 '-Xlinker', '-map', '-Xlinker', str(consumer / 'receipts/vmm-link.map')]
        context['campaign_window'].invoke(vmm.guarded_invoke, ['/usr/bin/nice', '-n', '19'] + build,
            work, env, 180, 'vmm-consumer-build')
        discovery = subprocess.run(build + ['--show-bin-path'], capture_output=True, text=True, env=env, timeout=30)
        put(work / 'receipts/bin-discovery.json', {'argv': build + ['--show-bin-path'], 'exit': discovery.returncode,
                                                'stdout': discovery.stdout, 'stderr': discovery.stderr})
        require(discovery.returncode == 0, 'binary path discovery failed')
        binary = Path(discovery.stdout.strip().splitlines()[-1]) / 'HanlinLinuxVMMPOC'
        require(binary.resolve().is_relative_to(consumer), 'VMM binary outside owned consumer')
        projected = dict(vmm_spec['upstream'], assets={'LibSwipterm': vmm_spec['upstream']['assets']['LibSwipterm']})
        state['vmmConsumedIdentity'] = identity.verify_consumed(consumer, projected, binary)
        state['vmmLinkProof'] = vmm.link_proof(consumer, binary)
        native_binary = work / 'native-retained/build/out/Products/Release/HanlinLinuxUpstreamPOC'
        native_binary.chmod(0o755)
        context['binaries'] = {'native': native_binary, 'vmm': binary}
        context['binary_hashes'] = {route: identity.digest(path) for route, path in context['binaries'].items()}
        put(work / 'receipts/executed-binary-identities.json', {route: {'path': str(path), 'bytes': path.stat().st_size,
             'sha256': context['binary_hashes'][route]} for route, path in context['binaries'].items()})
        context['templates'] = {}
        for route in ('native', 'vmm'):
            command = [str(context['binaries'][route]), 'prepare', str(rootfs)]
            if route == 'vmm': command.append(str(kernel))
            command.append(str(work / 'templates' / route))
            # Prepare uses the original importer only and may exit before one
            # watcher sample. Retain kernel-reported peak RSS and check the
            # same allocation/reserve budgets; it starts no guest runtime.
            prepare_time = work / 'receipts' / (route + '-prepare-only.time.log')
            poc.invoke(['/usr/bin/nice', '-n', '19', '/usr/bin/time', '-l', '-o', str(prepare_time)] + command,
                       work, env, 45, route + '-prepare-only')
            prepare_metrics = helpers.time_metrics(prepare_time.read_bytes())
            require(type(prepare_metrics.get('peakRSSBytes')) is int and prepare_metrics['peakRSSBytes'] <= 4 * vmm.GiB and
                    vmm.allocated_bytes(work) <= 2 * vmm.GiB and shutil.disk_usage(work).free >= 6 * vmm.GiB,
                    'prepare-only RSS/allocation/reserve limit exceeded')
            put(work / 'receipts' / (route + '-prepare-only.resources.json'), {
                'metrics': prepare_metrics, 'peakScope': 'native time-l kernel-reported maximum; no live sampler for fast prepare-only importer',
                'ownedAllocatedBytes': vmm.allocated_bytes(work), 'freeDiskBytes': shutil.disk_usage(work).free})
            row = vmm.read_json(work / 'receipts' / (route + '-prepare-only.stdout.log'))
            require(row.get('check') == 'benchmark_prepare' and row.get('status') == 'passed' and
                    row.get('runtime_started') is False and row.get('rootfs_sha256') == poc.ROOTFS_SHA256, 'prepare-only result failed')
            context['templates'][route] = freeze_template(work / 'templates' / route, route)
        put(work / 'receipts/templates.json', context['templates'])
        require(vmm.allocated_bytes(work) <= 2 * vmm.GiB and shutil.disk_usage(work).free >= 6 * vmm.GiB, 'prepare allocation reserve exceeded')
        context['host_environment'] = capture_environment(work, helpers)
        phase = 'one-paired-campaign'
        began = time.monotonic()
        context['campaign_window'].end = began + CAMPAIGN_SECONDS
        signal.signal(signal.SIGALRM, context['campaign_window'].alarm)
        signal.setitimer(signal.ITIMER_REAL, CAMPAIGN_SECONDS)
        try:
            for round_number in range(35):
                require(time.monotonic() - began < CAMPAIGN_SECONDS, 'campaign deadline reached')
                context['conditions'] = helpers.conditions(round_number)
                require(type(context['conditions'].get('lowPowerMode')) is bool, 'actual low-power observation unavailable; stop before next pair')
                order = ('native', 'vmm') if round_number % 2 == 0 else ('vmm', 'native')
                for index, route in enumerate(order):
                    execute(route, round_number, index, context)
            require(time.monotonic() - began <= CAMPAIGN_SECONDS, 'campaign exceeded deadline')
            state['campaignSeconds'] = time.monotonic() - began
        finally:
            signal.setitimer(signal.ITIMER_REAL, 0)
        verify_complete(context['rows'])
        require(all(identity.digest(path) == sha for path, sha in ((REPO / name, value) for name, value in frozen.items())),
                'frozen source changed during campaign')
        require(all(identity.digest(path) == context['binary_hashes'][route] for route, path in context['binaries'].items()), 'binary changed during campaign')
        native_binding(native_root)
        require(all(root_fingerprint(work / 'templates' / route) == context['templates'][route]['fileMetadata'] for route in ('native', 'vmm')), 'template changed')
        phase = 'existing-statistics-and-intake'
        state['intake'] = create_intake(context, head)
        metrics = ('wallMs', 'cpuMs', 'peakRSSBytes', 'physicalFootprintBytes', 'storageBytes', 'bootMs')
        state['descriptiveHostStatistics'] = {route: {metric: statistics.compute_statistics([
            row[metric] for row in context['rows'] if row['engine'] == route and row['phase'] == 'timed']) for metric in metrics}
            for route in ('native', 'vmm')}
        ratios = []
        for number in range(5, 35):
            pair = {row['engine']: row['wallMs'] for row in context['rows'] if row['roundID'] == 'round-%02d' % number}
            ratios.append(pair['vmm'] / pair['native'])
        state['descriptiveVmmOverNativeExternalLifetimePairedRatio'] = statistics.compute_statistics(ratios)
        state.update(status='HOST_MEASUREMENTS_COMPLETE', independentInvocations=70, warmupsPerRoute=5, timedPerRoute=30,
                     alternatingPairOrder=True, sourceHashesUnchanged=True, energy='UNAVAILABLE', thermalTelemetry='SEE_RAW_NOT_ASSUMED',
                     scope='One shared shell workload; original0804 route/kernel stacks on one macOS host, not intrinsic-engine or physical-device ranking')
    except BaseException as error:
        state.update(failedPhase=phase, error=type(error).__name__ + ': ' + str(error))
        raise
    finally:
        signal.setitimer(signal.ITIMER_REAL, 0); signal.signal(signal.SIGALRM, old_alarm); signal.signal(signal.SIGTERM, old_term)
        state.update(finishedAt=poc.utc_now(), completedInvocations=len(context['rows']), ownedAllocatedBytes=vmm.allocated_bytes(work),
                     freeDiskBytes=shutil.disk_usage(work).free)
        if 'campaign_window' in context:
            state['campaignDeadlineExpired'] = context['campaign_window'].expired
            state['terminationRequested'] = context['campaign_window'].termination_requested
            state['campaignDeadlineCleanupScope'] = ('Original invocation timeout is capped by remaining campaign time; '
                'SIGALRM/SIGTERM exceptions are deferred only until the existing bounded owned-call cleanup finishes; '
                'no subsequent invocation is admitted')
        put(work / 'receipts/campaign-summary.json', state)
    print(json.dumps({'status': state['status'], 'invocations': 70, 'physicalDeviceAcceptance': False, 'eligibleToChangeRouting': False}))
    return 0


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--spec', required=True, type=Path)
    parser.add_argument('--workspace', required=True, type=Path)
    parser.add_argument('--dry-run', action='store_true')
    raise SystemExit(run(parser.parse_args()))
