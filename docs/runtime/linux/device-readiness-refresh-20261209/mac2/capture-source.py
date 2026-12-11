HOST_LABEL="Mac2"
import collections
import datetime
import hashlib
import json
import os
import pathlib
import re
import subprocess
import time

ROOT = pathlib.Path('/Users/m1/builds/hanlin-linux-device-readiness-20261209T042800Z-ff770f81')
TOOL = '/Applications/Xcode.app/Contents/Developer/usr/bin/devicectl'
assert not ROOT.exists() and not ROOT.is_symlink()
os.umask(0o077)
ROOT.mkdir(mode=0o700)
(ROOT / '.storage-pin').write_text('conv-ff770f81be75451e8b0afb40f1d7e7da /root private physical-device observation; root owns retention\n')
(ROOT / 'observation-reader.py').write_bytes(pathlib.Path(__file__).read_bytes())


def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def identity(p):
    b = p.read_bytes()
    return {'path': p.name, 'bytes': len(b), 'sha256': hashlib.sha256(b).hexdigest()}


def json_write(p, data):
    with p.open('x', encoding='utf-8') as f:
        json.dump(data, f, sort_keys=True, indent=2)
        f.write('\n')


def public_value(value):
    if value is None or isinstance(value, (bool, int, float)):
        return json.dumps(value)
    allowed = {'physical', 'simulated', 'connected', 'disconnected', 'connecting', 'unavailable',
               'paired', 'unpaired', 'pairing', 'trusted', 'untrusted', 'locked', 'unlocked',
               'enabled', 'disabled', 'unknown', 'notConnected', 'notPaired', 'allowed', 'denied'}
    return value if isinstance(value, str) and value in allowed else 'OTHER_VALUE_RETAINED_PRIVATELY'


started = now()
argv = [TOOL, 'list', 'devices', '--timeout', '15', '--json-output', str(ROOT / 'device-list.json')]
stdout = stderr = b''
code = None
timed_out = False
launch_error = None
t0 = time.monotonic()
try:
    run = subprocess.run(argv, stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=20, check=False)
    stdout, stderr, code = run.stdout, run.stderr, run.returncode
except subprocess.TimeoutExpired as error:
    stdout, stderr = error.stdout or b'', error.stderr or b''
    timed_out = True
except OSError as error:
    launch_error = type(error).__name__
    stderr = str(error).encode('utf-8', errors='replace')
finished = now()
duration = time.monotonic() - t0
(ROOT / 'device-list.stdout').write_bytes(stdout)
(ROOT / 'device-list.stderr').write_bytes(stderr)

outcome = version = None
parse_error = None
devices = None
json_info_keys = []
if (ROOT / 'device-list.json').is_file():
    try:
        data = json.loads((ROOT / 'device-list.json').read_bytes())
        info = data.get('info', {})
        json_info_keys = sorted(info)
        raw_outcome = info.get('outcome')
        outcome = raw_outcome if raw_outcome in ('success', 'failure', 'failed', 'error') else 'UNKNOWN'
        v = info.get('version')
        version = v if isinstance(v, str) and re.fullmatch(r'[0-9]+(?:\.[0-9]+)*', v) else None
        devices = data.get('result', {}).get('devices')
        if not isinstance(devices, list) or not all(isinstance(x, dict) for x in devices):
            raise ValueError('No complete device-object array')
        if any(not isinstance(d.get(group, {}), dict) for d in devices
               for group in ('hardwareProperties', 'connectionProperties', 'deviceProperties')):
            raise ValueError('Invalid nested device metadata')
    except (ValueError, TypeError, AttributeError):
        parse_error = 'JSON_OR_DEVICE_ARRAY_INVALID'
        devices = None
else:
    parse_error = 'JSON_OUTPUT_ABSENT'

success = code == 0 and not timed_out and launch_error is None and outcome == 'success' and devices is not None
counts = None
physical_fields = {}
if success:
    physical = [d for d in devices if d.get('hardwareProperties', {}).get('reality') == 'physical']
    simulated = [d for d in devices if d.get('hardwareProperties', {}).get('reality') == 'simulated']
    counts = {'listed': len(devices), 'physical': len(physical), 'simulated': len(simulated),
              'unknownReality': len(devices) - len(physical) - len(simulated),
              'connectedSimulatedTunnels': sum(d.get('connectionProperties', {}).get('tunnelState') == 'connected' for d in simulated)}
    for group, keys in (
        ('connectionProperties', ['pairingState', 'tunnelState', 'isConnected', 'connected', 'isUSBConnected',
                                  'authenticationType', 'isTrusted', 'trusted', 'trustState', 'permissionState', 'permissionStatus']),
        ('deviceProperties', ['isLocked', 'isUnlocked', 'lockState', 'unlockState', 'developerModeStatus',
                              'ddiServicesAvailable', 'permissionState', 'permissionStatus'])):
        for key in keys:
            seen = [d.get(group, {})[key] for d in physical if key in d.get(group, {})]
            physical_fields[group + '.' + key] = {
                'exposedPhysicalRows': len(seen), 'notExposedPhysicalRows': len(physical) - len(seen),
                'observedValues': dict(sorted(collections.Counter(public_value(x) for x in seen).items()))}

observation = {
    'schemaVersion': 1, 'hostLabel': HOST_LABEL, 'privateDirectory': str(ROOT),
    'scope': 'One original supported Apple device-discovery invocation; metadata only.',
    'startedUTC': started, 'finishedUTC': finished, 'durationSeconds': duration,
    'argv': argv, 'toolPath': TOOL, 'toolVersionFromThisJSON': version,
    'historicalToolVersionAt1902UTC': '651.32', 'historicalVersionIsNotFreshVersionProof': True,
    'cliTimeoutSeconds': 15, 'processTimeoutSeconds': 20, 'returnCode': code,
    'timedOut': timed_out, 'launchErrorClass': launch_error, 'jsonOutcome': outcome,
    'parseError': parse_error, 'jsonInfoFieldNames': json_info_keys,
    'status': 'OBSERVED' if success else 'UNKNOWN_LISTING_FAILED', 'counts': counts,
    'classificationBasis': 'Explicit hardwareProperties.reality only; names/models/pairing do not imply physical hardware.',
    'physicalMetadata': physical_fields,
    'physicalConnectionTrustLockPermissionConclusion': 'NO_PHYSICAL_ROW_OBSERVED; those physical states are not exposed' if success and counts['physical'] == 0 else 'Use exposed physicalMetadata values only; missing states remain unknown.',
    'discoveryInvocations': 1, 'pollingPerformed': False,
    'deviceActionBootInstallBuildPairTrustResetSigningOrCredentialOperations': 0,
    'physicalExecutionPerformed': False, 'physicalDeviceAcceptance': False,
    'rawIdentifiersNamesSerialsAndStdoutKeptPrivate': True,
    'rawFileBindings': [identity(ROOT / 'device-list.stdout'), identity(ROOT / 'device-list.stderr')]
        + ([identity(ROOT / 'device-list.json')] if (ROOT / 'device-list.json').is_file() else []),
    'priorCaptureSource': 'docs/runtime/linux/device-readiness-1902-20261208/' + HOST_LABEL.lower() + '-capture.py',
    'adaptationScope': 'Reuse exact original list argv/15-second CLI deadline and 20-second child bound. Use already known tool path and fresh JSON version; no separate discovery/version commands. Export aggregate counts only.',
    'limitation': 'One point-in-time listing does not establish absence of hardware outside this tool view or unlocked/trusted execution readiness.',
}
json_write(ROOT / 'observation.json', observation)
manifest = {'schemaVersion': 1, 'hostLabel': HOST_LABEL, 'privateDeviceIdentifiers': True,
            'files': [identity(p) for p in sorted(ROOT.iterdir()) if p.is_file()]}
json_write(ROOT / 'manifest.json', manifest)
observation_identity = identity(ROOT / 'observation.json')
manifest_identity = identity(ROOT / 'manifest.json')
for p in ROOT.iterdir():
    if p.is_file():
        os.chmod(p, 0o400)
os.chmod(ROOT, 0o500)
print(json.dumps({'observation': observation, 'observationIdentity': observation_identity,
                  'manifestIdentity': manifest_identity, 'captureSourceIdentity': identity(ROOT / 'observation-reader.py'),
                  'privateReadOnlyPinned': True}, sort_keys=True))
