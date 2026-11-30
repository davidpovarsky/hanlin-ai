#!/usr/bin/env python3
"""One inactive, source-bound hosted execution of Hanlin's original H6 generator.

The original generator and all nineteen Package.swift inputs remain whole.
This controller owns only a fresh sparse checkout and its manifest evaluation;
it does not resolve packages, build products, run tests, or alter a source ref.
"""
from __future__ import annotations

import argparse
import ctypes
import fcntl
import hashlib
import importlib.util
import json
import os
from pathlib import Path, PurePosixPath
import re
import plistlib
import shutil
import signal
import stat
import sys
import threading
import time
import traceback
import types

sys.dont_write_bytecode = True
WORKSPACE = Path(os.environ.get("GITHUB_WORKSPACE", "/__missing_workspace__")).resolve()
RUNNER_TEMP = Path(os.environ.get("RUNNER_TEMP", "/__missing_runner_temp__")).resolve()
RUNNER_UID, RUNNER_GID = os.geteuid(), os.getegid()
RUN_ID, RUN_ATTEMPT = os.environ.get("GITHUB_RUN_ID", ""), os.environ.get("GITHUB_RUN_ATTEMPT", "")
PREPARED = WORKSPACE / "Tools/H6OriginalGenerator"
OUTPUT = RUNNER_TEMP / ("pinkha-h6-generator-" + RUN_ID + "-" + RUN_ATTEMPT)
BOUND_PATH = RUNNER_TEMP / (OUTPUT.name + ".bound.json")
PYTHON = str(Path(sys.executable).resolve())
DEVELOPER = "/Applications/Xcode_27.2.app/Contents/Developer"
COMMIT = "2819de8802adb6a658c2f9289fcb2c423bddee6f"
TREE = "81e9d8f4a0950744a70eb2ff2be2b913a615fc0d"
REMOTE = "https://github.com/davidpovarsky/hanlin-ai.git"
WINDOW = "W3-H6-original-generator-hosted-2819-20261130-1"
CONTROL_PINS = {'source-input-map.json': {'bytes': 909402, 'sha256': '8509fe52d746357fc5e93043c979b2c9886830aef4712cc531066fac38250e43', 'gitBlob': 'b023b75f75f5be8761147deacb5b0417e0939001'}, 'source-after-expectation.json': {'bytes': 909402, 'sha256': '1d7be63173783c5656cbc9ee718d98eef876aa47ffe350b986df53fa6b03167a', 'gitBlob': 'cbc6ad604ef1005b34b38f4879d753432d0eb37b'}, 'sparse-patterns.original.txt': {'bytes': 435, 'sha256': '91c2a1b569a023aff33cc9a9121172c5c74c8c021d323b2eda467279afd1e05f', 'gitBlob': 'd7bc25108fdc86ae13e875f9c304e41ab01dab29'}, 'resource-basis.json': {'bytes': 2536, 'sha256': 'e82485d7305389a42746c2854bf8ab846c069b035dffcdae8a0dcfdb24687613', 'gitBlob': 'f25cea3006739d62d75a624847af047b87ca6ec6'}, 'owned73bb.observed.py': {'bytes': 65546, 'sha256': '5c1f5f36347f7598bcb4ce6957b7f2d46b5bc70ad4b49cbb4a317dfbc55e3a7c', 'gitBlob': 'c40b1d03e8074d9104256cf92eca3de19b0f4edc'}, 'owned73bb.original.py': {'bytes': 63344, 'sha256': '73bb6a4f6dde58faa723c38fddd322b6a6ff356fbbee44ecdeb949a77d358e1a', 'gitBlob': '84d83377bf23fa25e7b4cd598bcf3a6fd9159187'}, 'owner-full-inverse.json': {'bytes': 4832, 'sha256': '38428fb71b21dea7ae1fb40375efdab3551b38cc1f56457bb97e5c652ea98497', 'gitBlob': '0d431a67932226638a59644dafa3940ece02f2bf'}, 'owner-hosted-full-inverse.json': {'bytes': 1054, 'sha256': 'c755ce7916fdb9eacf6886df3ff681d7b41e666df64bd5c0674c114a41bf43d8', 'gitBlob': '275d8e7b39c3f2374a41ed70b725183adc67d0a6'}, 'darwin_owned_processes.py': {'bytes': 29312, 'sha256': 'e3ec669b83da36b773e943ab77486b9566a218d695c12ceffd649a098f73b577', 'gitBlob': '01171c2e81a171f93d30415be5ed56713c22bd2f'}, 'mac_memory.original.py': {'bytes': 1188, 'sha256': 'd2d633dca5364a0d8d17422aa8337806177d94461d1ddd8fabd08e6735c8cce6', 'gitBlob': 'a0a636f466a972493dae55745a9694ed5c4579b0'}, 'shared-monitor-independent-peer.json': {'bytes': 3444, 'sha256': '417e3642a0dd4919467f9437839be007030136a956f970ec98985e5b9b7987cc', 'gitBlob': '96ac432dc9458aaf15b473b950448ec18a6e8d54'}, 'expected-package.source-derived.swift': {'bytes': 88986, 'sha256': '593b442379bd32c1c5efadcb2cfcfdf1d4e7cab889b3c038c1d1a6ecfa80597a', 'gitBlob': '52d5d0de543b0f8dac916587d98e8f2f8ee5f819'}, 'expected-metadata.source-derived.json': {'bytes': 4053, 'sha256': 'd8b724b1314b58ccdab2736041e126fd20a7c61782faa89f30f88be5d5df9562', 'gitBlob': '0d526b78a57827fc74997368fb9aa65d34ec239d'}, 'expected-package.before.original.swift': {'bytes': 88935, 'sha256': '19941dae0308d9b58320dab728381f342b517b6f43feddda59682716e1278aaf', 'gitBlob': '29e37335038255d67f9d01f08ee125daee1eeeb6'}, 'expected-metadata.before.original.json': {'bytes': 4053, 'sha256': '7c7a46ea0b8771ff8a4090e4f94008af7ca1af02ebd3315bd4394b606a6017ca', 'gitBlob': '06d3b46404351b32abbd6c092666069e9d35ea49'}, 'launch.py': {'bytes': 2449, 'sha256': 'fb5198ab9b383b59c960f7e19d6a0f0653fb09d48a1a91923166761ddb428202', 'gitBlob': '8c80a520372b3b88a906e9949ec3986075566788'}}
PLAN_FIXED = {'schema': 'hanlin-h6-hosted-original-generation-plan-v1', 'repository': 'davidpovarsky/hanlin-ai', 'sourceCommit': '2819de8802adb6a658c2f9289fcb2c423bddee6f', 'sourceTree': '81e9d8f4a0950744a70eb2ff2be2b913a615fc0d', 'controlRelativePath': 'Tools/H6OriginalGenerator', 'workflowRelativePath': '.github/workflows/h6-original-sdk-generation.yml', 'expectedRootWindow': 'W3-H6-original-generator-hosted-2819-20261130-1', 'sourceInput': {'bytes': 909402, 'sha256': '8509fe52d746357fc5e93043c979b2c9886830aef4712cc531066fac38250e43', 'gitBlob': 'b023b75f75f5be8761147deacb5b0417e0939001'}, 'sourceAfterExpectation': {'bytes': 909402, 'sha256': '1d7be63173783c5656cbc9ee718d98eef876aa47ffe350b986df53fa6b03167a', 'gitBlob': 'cbc6ad604ef1005b34b38f4879d753432d0eb37b'}, 'resourceBasis': {'bytes': 2536, 'sha256': 'e82485d7305389a42746c2854bf8ab846c069b035dffcdae8a0dcfdb24687613', 'gitBlob': 'f25cea3006739d62d75a624847af047b87ca6ec6'}, 'owner': {'bytes': 65546, 'sha256': '5c1f5f36347f7598bcb4ce6957b7f2d46b5bc70ad4b49cbb4a317dfbc55e3a7c', 'gitBlob': 'c40b1d03e8074d9104256cf92eca3de19b0f4edc'}, 'monitor': {'bytes': 29312, 'sha256': 'e3ec669b83da36b773e943ab77486b9566a218d695c12ceffd649a098f73b577', 'gitBlob': '01171c2e81a171f93d30415be5ed56713c22bd2f'}, 'commandCount': 17, 'generatorCommands': 1, 'innerManifestEvaluations': 19, 'maximumWorkers': 2, 'ownerSeconds': 1800, 'cleanupSeconds': 120, 'providerSeconds': 1980, 'executionScope': 'One normal-mode invocation of the whole original generator; nineteen original dump-package evaluations, max_workers=2. Only its two original output files may change. No resolver, tests, App/native build, selected13 install or runtime.', 'workflowSource': {'bytes': 2613, 'sha256': '9f6e634971239c0d5cbb9d058269a1c33676aa455f66fffbc1fe453c70eef365', 'gitBlob': '0669a6807674bbc119a9d1d85e79df5010d03d56'}, 'hostedIdentity': {'xcode': 'Xcode 27.2\nBuild version 27B52', 'developerDir': '/Applications/Xcode_27.2.app/Contents/Developer', 'python': '3.12.10', 'macOS': '27.0.1', 'macOSBuild': '26A434', 'architecture': 'arm64', 'swiftVersion': '6.4.2', 'swiftBuild': 'swiftlang-6.4.2.1.9'}}
GIT_OPTIONS = ['-c', 'core.autocrlf=false', '-c', 'core.eol=lf',
               '-c', 'core.sparseCheckout=true', '-c', 'core.sparseCheckoutCone=false',
               '-c', 'core.hooksPath=/dev/null', '-c', 'submodule.recurse=false']


def require(value, message):
    if not value:
        raise RuntimeError(message)


def meta(path):
    s = Path(path).lstat()
    return {key: getattr(s, key) for key in
            ('st_dev', 'st_ino', 'st_mode', 'st_uid', 'st_gid', 'st_nlink',
             'st_size', 'st_mtime_ns', 'st_ctime_ns')}


def error(exc):
    return {'type': type(exc).__name__, 'message': str(exc)}


def decode(raw):
    def pairs(items):
        result = {}
        for key, value in items:
            require(key not in result, 'Duplicate JSON key: ' + key)
            result[key] = value
        return result
    return json.loads(raw, object_pairs_hook=pairs,
                      parse_constant=lambda _: (_ for _ in ()).throw(ValueError('Nonfinite JSON')))


def write(path, value):
    raw = value if isinstance(value, bytes) else (json.dumps(value, indent=2, sort_keys=True,
                                                           allow_nan=False) + '\n').encode()
    require(len(raw) <= 16 * 1024**2, 'Finite evidence file bound')
    with Path(path).open('xb') as stream:
        stream.write(raw)
        stream.flush()
        os.fsync(stream.fileno())


def regular(path, maximum, expected=None, *, owned=True):
    path = Path(path)
    before = meta(path)
    require(stat.S_ISREG(before['st_mode']) and before['st_nlink'] >= 1
            and (not owned or before['st_nlink'] == 1)
            and before['st_size'] <= maximum, 'Bounded original regular file: ' + str(path))
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_CLOEXEC)
    try:
        opened = os.fstat(fd)
        require(all(getattr(opened, key) == value for key, value in before.items()),
                'Opened identity differs: ' + str(path))
        h = hashlib.sha256()
        g = hashlib.sha1(('blob ' + str(before['st_size']) + '\0').encode())
        chunks, count = [], 0
        while True:
            part = os.read(fd, 1024**2)
            if not part:
                break
            count += len(part)
            require(count <= maximum and count <= before['st_size'], 'Original file grew')
            h.update(part)
            g.update(part)
            if maximum <= 16 * 1024**2:
                chunks.append(part)
        final_fd = os.fstat(fd)
        require(all(getattr(final_fd, key) == value for key, value in before.items()),
                'Descriptor metadata changed: ' + str(path))
    finally:
        os.close(fd)
    require(meta(path) == before and count == before['st_size'], 'Original path changed: ' + str(path))
    row = {'path': str(path), 'bytes': count, 'sha256': h.hexdigest(),
           'gitBlob': g.hexdigest(), 'metadata': before}
    if expected is not None:
        for key in ('bytes', 'sha256', 'gitBlob'):
            if expected.get(key) is not None:
                require(row[key] == expected[key], 'Pinned ' + key + ' differs: ' + str(path))
    return row, b''.join(chunks) if maximum <= 16 * 1024**2 else None


def control_snapshot():
    require(PREPARED.resolve() == PREPARED and PREPARED.is_dir(), 'Exact physical control root')
    result, bodies = {}, {}
    for name, pin in CONTROL_PINS.items():
        path = PREPARED / name
        require(path.parent == PREPARED, 'Flat frozen control membership')
        row, body = regular(path, 4 * 1024**2, pin)
        require((row['metadata']['st_uid'], row['metadata']['st_gid']) == (RUNNER_UID, RUNNER_GID),
                'Original control owner')
        result[name], bodies[name] = row, body
    return result, bodies


def load_module(name, path, body, extra=None):
    module = types.ModuleType(name)
    module.__file__ = str(path)
    if extra:
        module.__dict__.update(extra)
    sys.modules[name] = module
    exec(compile(body, str(path), 'exec'), module.__dict__)
    return module


def qualify_owner_inverse(bodies):
    original = bodies['owned73bb.original.py'].decode('utf-8')
    selected = bodies['owned73bb.observed.py'].decode('utf-8')
    hosted = decode(bodies['owner-hosted-full-inverse.json'])
    old_lines = selected.splitlines(keepends=True)
    for operation in reversed(hosted['operations']):
        a, b = operation['afterStart'], operation['afterEnd']
        require(''.join(old_lines[a:b]) == operation['after'], 'Hosted owner exact after seam')
        old_lines[a:b] = operation['before'].splitlines(keepends=True)
    selected_before_hosted = ''.join(old_lines)
    inverse = decode(bodies['owner-full-inverse.json'])
    value = original
    for operation in inverse['operations']:
        require(value.count(operation['before']) == 1, 'Original full owner inverse seam')
        value = value.replace(operation['before'], operation['after'], 1)
    require(value == selected_before_hosted, 'Whole original owner forward equality')
    for operation in reversed(inverse['operations']):
        require(value.count(operation['after']) == 1, 'Selected full owner inverse seam')
        value = value.replace(operation['after'], operation['before'], 1)
    require(value == original and len(inverse['operations']) == 7, 'Whole original owner restoration')


class Budget:
    def __init__(self, policy, memory, initial, start):
        self.policy, self.memory, self.initial, self.start = policy, memory, initial, start
        self.lock = threading.RLock()
        self.last_quick, self.last_scan = 0.0, 0.0
        self.minimum_free, self.minimum_memory = initial['freeBytes'], initial['memory']['availableBytes']
        self.peak_allocated, self.peak_components, self.samples = 0, {}, 0
        self.maximum_aggregate_free_decrease = 0

    def quick(self, force=False, cleanup=False):
        with self.lock:
            now = time.monotonic()
            if not force and now - self.last_quick < 1:
                return
            self.last_quick = now
            allowed = self.policy['ownerSeconds'] + (self.policy['cleanupSeconds'] if cleanup else 0)
            require(now - self.start < allowed, 'Finite source phase deadline')
            free = shutil.disk_usage(OUTPUT.parent).free
            memory = self.memory()
            self.minimum_free = min(self.minimum_free, free)
            self.minimum_memory = min(self.minimum_memory, memory['availableBytes'])
            decrease = max(0, self.initial['freeBytes'] - free)
            self.maximum_aggregate_free_decrease = max(self.maximum_aggregate_free_decrease, decrease)
            self.samples += 1
            require(free >= self.policy['liveDataBytes'], 'Original 2 GiB live floor plus reserve')
            require(memory['availableBytes'] >= self.policy['liveMemoryBytes'], 'Live original Mach memory bound')
            require(decrease <= self.policy['ownedAllocationCap'] + self.policy['defaultSwiftPMCacheGrowthAllowance'],
                    'Bounded aggregate Data free-space decrease; no ownership attribution')

    def scan(self, force=False, cleanup=False):
        with self.lock:
            self.quick(force=force, cleanup=cleanup)
            now = time.monotonic()
            if not force and now - self.last_scan < 2:
                return
            self.last_scan = now
            totals = {key: 0 for key in self.policy['componentCaps']}
            entries = 0
            if not OUTPUT.exists():
                return
            device = OUTPUT.lstat().st_dev
            pending = [OUTPUT]
            while pending:
                parent = pending.pop()
                for item in os.scandir(parent):
                    path = Path(item.path)
                    s = item.stat(follow_symlinks=False)
                    entries += 1
                    require(entries <= 60000 and s.st_dev == device and s.st_uid == RUNNER_UID,
                            'Bounded owned no-follow allocation inventory')
                    rel = path.relative_to(OUTPUT).parts
                    if rel[:2] == ('source', '.git'):
                        role = 'gitObjectsAndIndex'
                    elif rel[:1] == ('source',):
                        role = 'sourceCheckout'
                    elif rel[:1] == ('module-cache',):
                        role = 'moduleCache'
                    elif rel[:1] == ('tmp',):
                        role = 'temporary'
                    else:
                        role = 'commandsControlsAndReceipts'
                    totals[role] += int(s.st_blocks) * 512
                    require(stat.S_ISREG(s.st_mode) or stat.S_ISDIR(s.st_mode) or stat.S_ISLNK(s.st_mode),
                            'Unexpected owned filesystem object')
                    if stat.S_ISDIR(s.st_mode):
                        pending.append(path)
                    if role == 'commandsControlsAndReceipts' and stat.S_ISREG(s.st_mode):
                        require(s.st_size <= 16 * 1024**2, 'Per-command/evidence file bound')
            totals['commandsControlsAndReceipts'] += OUTPUT.lstat().st_blocks * 512
            for role, value in totals.items():
                self.peak_components[role] = max(self.peak_components.get(role, 0), value)
                require(value <= self.policy['componentCaps'][role], 'Owned allocation cap: ' + role)
            total = sum(totals.values())
            self.peak_allocated = max(self.peak_allocated, total)
            require(total <= self.policy['ownedAllocationCap'], 'Complete owned allocation cap')

    def summary(self):
        return {'minimumFreeBytes': self.minimum_free, 'minimumMemoryBytes': self.minimum_memory,
                'peakAllocatedBytes': self.peak_allocated, 'peakComponentAllocation': self.peak_components,
                'maximumAggregateDataFreeDecrease': self.maximum_aggregate_free_decrease,
                'aggregateDecreaseOwnershipAttributed': False, 'samples': self.samples,
                'defaultSwiftPMCacheTraversalOrDeletion': False}


def source_snapshot(source, input_map, budget):
    require(source.resolve() == source and source.is_dir(), 'Fresh physical source root')
    rows, names, parents = [], set(), set()
    for item in input_map['rows']:
        name = item['path']
        rel = PurePosixPath(name)
        require(not rel.is_absolute() and '..' not in rel.parts and str(rel) == name
                and name.casefold() not in names, 'Canonical unique source path')
        names.add(name.casefold())
        path = source.joinpath(*rel.parts)
        for parent in path.parents:
            if parent == source.parent:
                break
            if parent in parents:
                continue
            s = parent.lstat()
            require(stat.S_ISDIR(s.st_mode) and s.st_uid == RUNNER_UID, 'Source parent alias or owner')
            parents.add(parent)
        if item['mode'] == '120000':
            before = meta(path)
            require(stat.S_ISLNK(before['st_mode']) and before['st_uid'] == RUNNER_UID,
                    'Original source link type/owner')
            body = os.readlink(path).encode()
            require(meta(path) == before and path.resolve().is_relative_to(source),
                    'Original source link escaped or changed')
            row = {'path': str(path), 'bytes': len(body), 'sha256': hashlib.sha256(body).hexdigest(),
                   'gitBlob': hashlib.sha1(('blob ' + str(len(body)) + '\0').encode() + body).hexdigest(),
                   'metadata': before, 'linkTarget': body.decode()}
            require(row['bytes'] == item['bytes'] and row['gitBlob'] == item['gitBlob'], 'Original source link bytes')
            if item.get('sha256') is not None:
                require(row['sha256'] == item['sha256'], 'Original source link SHA')
        else:
            row, _ = regular(path, 256 * 1024**2, item)
            require(row['metadata']['st_uid'] == RUNNER_UID and row['metadata']['st_gid'] == RUNNER_GID,
                    'Source checkout owner')
            require(bool(row['metadata']['st_mode'] & 0o111) == (item['mode'] == '100755'),
                    'Original Git executable intent')
        row['relativePath'], row['gitMode'] = name, item['mode']
        rows.append(row)
        budget.quick()
    require(len(rows) == input_map['fileCount'] and sum(row['bytes'] for row in rows) == input_map['sourceLogicalBytes'],
            'Complete original selected source membership')
    return {'commit': COMMIT, 'rootTree': TREE, 'rows': rows, 'count': len(rows),
            'physicalModeDistinctFromGitMode': True, 'sourceBytes': sum(row['bytes'] for row in rows)}


def qualify_index(raw, expected):
    actual = {}
    skipped = 0
    for part in raw.split(b'\0'):
        if not part:
            continue
        match = re.fullmatch(rb'([HS]) (100644|100755|120000) ([0-9a-f]{40}) 0\t([^\0]+)', part)
        require(match is not None, 'Original Git stage/skip-worktree grammar')
        flag, mode, blob, path = match.groups()
        name = path.decode('utf-8', 'strict')
        if flag == b'S':
            skipped += 1
            continue
        require(name not in actual, 'Duplicate selected Git index path')
        actual[name] = (mode.decode(), blob.decode())
    wanted = {row['path']: (row['mode'], row['gitBlob']) for row in expected}
    require(actual == wanted, 'Actual sparse membership/modes/Git objects differ from complete primary map')
    return {'selectedEntries': len(actual), 'skippedEntries': skipped, 'wholeSelectedIndexExact': True}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--plan', required=True, type=Path)
    parser.add_argument('--plan-sha256', required=True)
    parser.add_argument('--prepared-plan-sha256', required=True)
    args = parser.parse_args()
    start = time.monotonic()
    result = {'schema': 'hanlin-h6-hosted-original-generation-actual-v1', 'status': 'FAIL',
              'sourceCommit': COMMIT, 'sourceTree': TREE, 'generatorInvocations': 0,
              'manifestEvaluationsExpected': 19, 'originalMaximumManifestWorkers': 2,
              'testsRun': 0, 'resolverInvocations': 0, 'productBuilds': 0,
              'runtimeAcceptance': False, 'commands': [], 'cleanupErrors': []}
    locks, commands, budget, original_handlers = [], None, None, {}
    exclusive_owner = None
    owner_identity = None
    after_input_map = None

    before_source, before_controls, plan_meta, prepared_meta, self_ref = None, None, None, None, None
    root_created, all_commands_closed = False, False
    exit_code = 1
    try:
        require(sys.platform == 'darwin' and os.uname().machine == 'arm64'
                and (os.getuid(), os.getgid()) == (RUNNER_UID, RUNNER_GID) and RUNNER_UID > 0,
                'Observed hosted Darwin owner and architecture')
        require(sys.version_info[:3] == (3, 12, 10), 'Explicit hosted Python3.12.10')
        require(os.environ.get('GITHUB_ACTIONS') == 'true'
                and os.environ.get('GITHUB_REPOSITORY') == 'davidpovarsky/hanlin-ai'
                and os.environ.get('GITHUB_EVENT_NAME') == 'workflow_dispatch'
                and os.environ.get('GITHUB_JOB') == 'h6-original-generator'
                and re.fullmatch(r'[1-9][0-9]*', RUN_ID)
                and re.fullmatch(r'[1-9][0-9]*', RUN_ATTEMPT)
                and re.fullmatch(r'[0-9a-f]{40}', os.environ.get('GITHUB_SHA', '')),
                'Exact authenticated hosted workflow context')
        require(os.environ.get('GITHUB_WORKFLOW_REF', '').startswith(
            'davidpovarsky/hanlin-ai/.github/workflows/h6-original-sdk-generation.yml@refs/heads/'),
            'Selected isolated workflow and branch')
        require(os.environ.get('DEVELOPER_DIR') == DEVELOPER and Path(DEVELOPER).is_dir(),
                'Explicit hosted Xcode path')
        system_ref, system_raw = regular('/System/Library/CoreServices/SystemVersion.plist', 65536, owned=False)
        system = plistlib.loads(system_raw)
        require(system['ProductVersion'] == '27.0.1' and system['ProductBuildVersion'] == '26A434',
                'Explicit hosted macOS27.0.1/26A434')
        result['hostedContext'] = {key: os.environ[key] for key in ('GITHUB_REPOSITORY', 'GITHUB_SHA',
            'GITHUB_REF', 'GITHUB_WORKFLOW_REF', 'GITHUB_RUN_ID', 'GITHUB_RUN_ATTEMPT', 'GITHUB_JOB')}
        result['hostedContext'].update(uid=RUNNER_UID, gid=RUNNER_GID, workspace=str(WORKSPACE),
            runnerTemp=str(RUNNER_TEMP), system=system, systemOriginal=system_ref)
        result['historicalMacToolchainNotRelabeled'] = True
        require(Path(__file__).resolve() == PREPARED / 'run_h6_original_generator.py', 'Frozen controller path')
        require(args.plan == BOUND_PATH and args.plan.resolve() == args.plan,
                'Exact root-bound plan path')
        plan_meta, raw_plan = regular(args.plan, 1024**2)
        require(plan_meta['sha256'] == args.plan_sha256, 'Executed plan command-line hash')
        plan = decode(raw_plan)
        prepared_meta, prepared_raw = regular(PREPARED / 'run-plan.prepared.json', 1024**2)
        require(prepared_meta['sha256'] == args.prepared_plan_sha256, 'Frozen prepared plan command-line hash')
        prepared_plan = decode(prepared_raw)
        require(prepared_plan['ready'] is False and prepared_plan['rootWindow'] is None
                and prepared_plan['admissionEpoch'] is None, 'Literal inactive prepared plan')
        require(plan.get('ready') is True and plan.get('rootWindow') == WINDOW,
                'Inactive source packet has no execution grant')
        require(type(plan.get('admissionEpoch')) in (int, float)
                and 0 <= time.time() - plan['admissionEpoch'] <= 120, 'Fresh explicit root admission binding')
        fixed = {key: value for key, value in plan.items() if key not in ('ready', 'rootWindow', 'admissionEpoch')}
        prepared_fixed = {key: value for key, value in prepared_plan.items()
                          if key not in ('ready', 'rootWindow', 'admissionEpoch')}
        require(fixed == prepared_fixed and {key: value for key, value in fixed.items() if key != 'controller'} == PLAN_FIXED,
                'Only three declared execution bindings may differ')
        self_ref, _ = regular(Path(__file__), 1024**2, plan['controller'])
        result['controllerOriginal'] = self_ref
        workflow_ref, workflow_raw = regular(WORKSPACE / PLAN_FIXED['workflowRelativePath'],
                                             65536, PLAN_FIXED['workflowSource'])
        activation_ref, activation_raw = regular(PREPARED / 'activation.json', 65536)
        activation = decode(activation_raw)
        require(activation == {**plan, 'admissionEpoch': None}, 'Exact Root activation source binding')
        result['workflowOriginal'] = workflow_ref
        result['activationOriginal'] = activation_ref
        before_controls, bodies = control_snapshot()
        qualify_owner_inverse(bodies)
        policy, input_map = decode(bodies['resource-basis.json']), decode(bodies['source-input-map.json'])
        require(input_map['commit'] == COMMIT and input_map['rootTree'] == TREE
                and input_map['fileCount'] == 3589 and input_map['all35CandidatePathsIncluded'] is True,
                'Original candidate and complete selected source map')
        require(input_map['sparsePatterns'].encode() == bodies['sparse-patterns.original.txt'], 'Exact sparse map bytes')
        after_input_map = decode(bodies['source-after-expectation.json'])
        require(after_input_map['generatedOutputPaths'] == input_map['generatedOutputPaths'], 'Exact two original output roles')
        result['sourceExpectationIsNotPriorExecution'] = True
        memory_module = load_module('h6_original_mach_memory', PREPARED / 'mac_memory.original.py',
                                   bodies['mac_memory.original.py'], {'ctypes': ctypes, 'sys': sys,
                                                                   'os': os, 'require': require, 'RUNNER_UID': RUNNER_UID, 'RUNNER_GID': RUNNER_GID})
        memory = memory_module.mac_memory
        initial = {'freeBytes': shutil.disk_usage(OUTPUT.parent).free, 'memory': memory(),
                   'requiredFreeBytes': policy['requiredFreshBytes'],
                   'requiredMemoryBytes': policy['admissionMemoryBytes'], 'at': time.time()}
        result['admission'] = initial
        print(json.dumps({'phase': 'fresh-before-hosted-owner-admission', **initial}), flush=True)
        require(initial['freeBytes'] >= policy['requiredFreshBytes']
                and initial['memory']['availableBytes'] >= policy['admissionMemoryBytes'], 'Fresh source phase capacity refused')
        require(OUTPUT.parent.resolve() == OUTPUT.parent and not OUTPUT.exists(), 'Fresh create-only output root')
        prelude_allocated = 0
        prelude_entries = 0
        pending = [WORKSPACE]
        while pending:
            directory = pending.pop()
            for item in os.scandir(directory):
                s = item.stat(follow_symlinks=False)
                prelude_entries += 1
                require(prelude_entries <= 20000 and s.st_uid == RUNNER_UID,
                        'Bounded owned hosted control checkout')
                require(stat.S_ISREG(s.st_mode) or stat.S_ISDIR(s.st_mode) or stat.S_ISLNK(s.st_mode),
                        'Hosted provider object type')
                prelude_allocated += s.st_blocks * 512
                if stat.S_ISDIR(s.st_mode):
                    pending.append(Path(item.path))
        prelude_allocated += meta(BOUND_PATH)['st_size'] + 16384
        require(prelude_allocated <= policy['hostedControlsAndProviderAllowance'],
                'Hosted controls and bound-plan allocation cap')
        result['hostedControlAllocation'] = {'allocatedBytes': prelude_allocated, 'entries': prelude_entries,
                                           'cap': policy['hostedControlsAndProviderAllowance']}
        exclusive_owner = RUNNER_TEMP / (OUTPUT.name + '.owner')
        exclusive_owner.mkdir(mode=0o700)
        write(exclusive_owner / 'owner.json', {'context': result['hostedContext'],
            'sourceCommit': COMMIT, 'sourceTree': TREE, 'startedAt': time.time(),
            'rootWindow': WINDOW, 'mode': 'one exclusive hosted run/attempt; no Mac lock substitution'})
        owner_identity = regular(exclusive_owner / 'owner.json', 65536)[0]
        locked = {'freeBytes': shutil.disk_usage(OUTPUT.parent).free, 'memory': memory(), 'at': time.time()}
        result['lockedAdmission'] = locked
        print(json.dumps({'phase': 'fresh-under-exclusive-hosted-owner', **locked}), flush=True)
        require(locked['freeBytes'] >= policy['requiredFreshBytes']
                and locked['memory']['availableBytes'] >= policy['admissionMemoryBytes'], 'Fresh hosted-owner capacity refused')
        os.umask(0o077)
        OUTPUT.mkdir(mode=0o700)
        root_created = True
        for name in ('source', 'module-cache', 'tmp', 'evidence'):
            (OUTPUT / name).mkdir(mode=0o700)
        source, evidence = OUTPUT / 'source', OUTPUT / 'evidence'
        write(evidence / 'run-plan.executed.json', raw_plan)
        write(evidence / 'activation.original.json', activation_raw)
        write(evidence / 'workflow.original.yml', workflow_raw)
        write(evidence / 'controller.original.py', Path(__file__).read_bytes())
        write(evidence / 'control-inputs-before.json', before_controls)
        write(evidence / 'resource-basis.original.json', bodies['resource-basis.json'])
        budget = Budget(policy, memory, locked, start)
        owner = load_module('h6_original_owned73bb_observed', PREPARED / 'owned73bb.observed.py',
                            bodies['owned73bb.observed.py'])
        monitor = load_module('h6_original_darwin_monitor', PREPARED / 'darwin_owned_processes.py',
                              bodies['darwin_owned_processes.py'])
        real_disk = shutil.disk_usage
        class Storage:
            @staticmethod
            def disk_usage(path):
                budget.scan()
                return real_disk(path)
        owner.shutil = Storage()
        require(owner.FLOOR == policy['originalOwnerFloor'] == 2 * 1024**3, 'Original73bb floor unchanged')
        commands = owner.Commands(OUTPUT / 'commands', source)
        commands.descendant_monitor_factory = lambda path: monitor.DescendantMonitor(path, live=budget.quick)
        for key in tuple(commands.environment):
            if key in ('GH_TOKEN', 'GITHUB_TOKEN', 'ACTIONS_RUNTIME_TOKEN', 'ACTIONS_ID_TOKEN_REQUEST_TOKEN') or key.endswith('_TOKEN'):
                commands.environment.pop(key, None)
        commands.environment.update(GIT_CONFIG_NOSYSTEM='1', GIT_CONFIG_GLOBAL='/dev/null', TMPDIR=str(OUTPUT / 'tmp'),
                                    SWIFTPM_MODULECACHE_OVERRIDE=str(OUTPUT / 'module-cache'),
                                    CLANG_MODULE_CACHE_PATH=str(OUTPUT / 'module-cache'),
                                    PYTHONDONTWRITEBYTECODE='1', GIT_TERMINAL_PROMPT='0', GIT_LFS_SKIP_SMUDGE='1')
        require(commands.environment['DEVELOPER_DIR'] == DEVELOPER, 'Original developer route')
        swift_driver = shutil.which('swift', path=commands.environment['PATH'])
        require(swift_driver is not None and Path(swift_driver).resolve() == Path('/usr/bin/swift').resolve(),
                'Original generator swift argv must select the admitted Apple driver')
        def interrupted(signum, _frame):
            commands.cancelled = True
            raise KeyboardInterrupt('Owned signal ' + str(signum))
        for signum in (signal.SIGTERM, signal.SIGINT):
            original_handlers[signum] = signal.signal(signum, interrupted)
        def run(argv, label, seconds):
            require(len(result['commands']) < policy['maximumCommandCount'], 'Finite command count')
            budget.scan(force=True)
            remaining = policy['ownerSeconds'] - (time.monotonic() - start)
            require(remaining >= seconds + 30, 'Full original command bound and closure margin remain')
            try:
                log, row = commands.run(argv, label, seconds, checked=False)
            finally:
                path = commands.root / label / 'result.json'
                if path.exists():
                    result['commands'].append(decode(regular(path, 16 * 1024**2)[1]))
            require(row['status'] == 'PASS_COMMAND' and row['exitCode'] == 0
                    and row['ownedGroupObservationStatus'] == 'ABSENT_ESRCH', 'Original command failed: ' + label)
            record, body = regular(log, 16 * 1024**2)
            budget.scan(force=True)
            return body, row, record
        python_version = run([PYTHON, '--version'], 'python-version', 10)[0].decode().strip()
        git_version = run(['/usr/bin/git', '--version'], 'git-version', 10)[0].decode().strip()
        xcode = run(['/usr/bin/xcodebuild', '-version'], 'xcode-version', 20)[0].decode().strip()
        swift = run(['/usr/bin/swift', '--version'], 'swift-version', 20)[0].decode().strip()
        swift_path = run(['/usr/bin/xcrun', '--find', 'swift'], 'swift-tool-path', 15)[0].decode().strip()
        require(python_version == 'Python 3.12.10' and git_version.startswith('git version '), 'Actual hosted tool identities')
        require(xcode == 'Xcode 27.2\nBuild version 27B52', 'Explicit hosted Xcode27.2/27B52')
        require('Apple Swift version 6.4.2' in swift and 'swiftlang-6.4.2.1.9' in swift
                and 'Target: arm64-apple-macosx27.0.0' in swift,
                'Explicit hosted Swift6.4.2.1.9 toolchain')
        require(swift_path == DEVELOPER + '/Toolchains/XcodeDefault.xctoolchain/usr/bin/swift',
                'Actual selected Swift executable path')
        tool_paths = (PYTHON, '/usr/bin/git', '/usr/bin/xcodebuild', '/usr/bin/swift', swift_path)
        tool_before = {path: regular(Path(path).resolve(), 512 * 1024**2, owned=False)[0] for path in tool_paths}
        result['actualTools'] = {'python': python_version, 'git': git_version, 'xcode': xcode,
                                'swift': swift, 'selectedSwift': swift_path, 'before': tool_before}
        control_identity = run(['/usr/bin/git', '-C', str(WORKSPACE), 'rev-parse', 'HEAD', 'HEAD^{tree}'],
                               'hosted-control-git-identity', 15)[0].decode().splitlines()
        require(len(control_identity) == 2 and control_identity[0] == os.environ['GITHUB_SHA'],
                'Actual workflow checkout SHA equals authenticated event')
        result['hostedContext']['controlCheckoutIdentity'] = control_identity
        git = ['/usr/bin/git', *GIT_OPTIONS]
        run([*git, 'init', '--template=', str(source)], 'git-init', 15)
        run([*git, 'remote', 'add', 'origin', REMOTE], 'git-remote', 15)
        sparse_path = source / '.git/info/sparse-checkout'
        sparse_path.parent.mkdir(mode=0o700, exist_ok=True)
        write(sparse_path, bodies['sparse-patterns.original.txt'])
        run([*git, 'fetch', '--no-tags', '--depth=1', '--filter=blob:none', 'origin', COMMIT],
            'git-fetch-exact-candidate', policy['sourceFetchSeconds'])
        run([*git, 'checkout', '--detach', COMMIT], 'git-checkout-exact-candidate', policy['checkoutSeconds'])
        identity = run([*git, 'rev-parse', 'HEAD', 'HEAD^{tree}'], 'git-before-identity', 15)[0].decode().splitlines()
        require(identity == [COMMIT, TREE], 'Actual immutable candidate commit/tree')
        index_raw = run([*git, 'ls-files', '-t', '-s', '-z'], 'git-before-index', 30)[0]
        result['sourceIndexBefore'] = qualify_index(index_raw, input_map['rows'])
        status = run([*git, 'status', '--porcelain=v1', '-z', '--untracked-files=no'], 'git-before-status', 20)[0]
        require(status == b'', 'Fresh selected checkout has tracked modifications')
        before_source = source_snapshot(source, input_map, budget)
        write(evidence / 'source-before.json', before_source)
        require(len(input_map['manifestPins']) == 19, 'All nineteen original manifests required')
        actual_app_sources = sorted(row['relativePath'].removeprefix('AI_HLY/') for row in before_source['rows']
            if row['relativePath'].startswith('AI_HLY/') and row['relativePath'].endswith('.swift')
            and Path(row['relativePath']).name != 'AI_HLY.swift')
        require(actual_app_sources == input_map['applicationSources'], 'Complete actual App source enumeration')
        write(evidence / 'Package.before.original.swift', regular(source / 'Package.swift', 1024**2,
              input_map['expectedPackage'])[1])
        write(evidence / 'metadata.before.original.json', regular(source / 'docs/agent-sdk/unified-package-manifest.json',
              1024**2, input_map['expectedMetadata'])[1])
        result['generatorAdmissionAttempts'] = 1
        printed, generated_row, generated_ref = run([PYTHON, 'Scripts/SDK/generate_manifest.py'],
                                                  'original-generator-generate', policy['generatorSeconds'])
        result['generatorInvocations'] = 1
        actual_receipt = decode(printed)
        stored_row, stored_metadata = regular(source / 'docs/agent-sdk/unified-package-manifest.json',
                                             1024**2, input_map['expectedGeneratedOutputs']['docs/agent-sdk/unified-package-manifest.json'])
        require(actual_receipt == decode(stored_metadata) == input_map['expectedReceipt'],
                'Actual original printed receipt must equal the exact stored expected metadata')
        require(actual_receipt['applicationSourceCount'] == len(actual_app_sources) and actual_receipt['targets'] == 121
                and len(actual_receipt['products']) == 52 and actual_receipt['localPackageEdgesRemaining'] == 0,
                'Complete original App enumeration/target/product counts')
        package_row, package_raw = regular(source / 'Package.swift', 1024**2,
                input_map['expectedGeneratedOutputs']['Package.swift'])
        require(package_raw == bodies['expected-package.source-derived.swift']
                and stored_metadata == bodies['expected-metadata.source-derived.json'],
                'Whole actual generator outputs equal explicit source-derived expectations')
        result['actualGeneratedPackage'] = package_row
        require(generated_row['witnessedDescendantClosure']['closed'] is True,
                'Separate actual witnessed descendant closure required')
        result['originalGenerator'] = {'input': input_map['originalGenerator'], 'command': generated_row,
                                      'printedReceiptOriginal': generated_ref, 'printedReceipt': actual_receipt,
                                      'storedMetadataOriginal': stored_row, 'metadataEqual': True,
                                      'packageByteEqualityToExplicitSourceDerivedExpectation': True,
                                      'historicalCheckWasNotExecuted': True,
                                      'innerManifestLogsFabricated': False,
                                      'originalLoopExpectedCalls': 19, 'originalLoopWorkers': 2}
        identity_after = run([*git, 'rev-parse', 'HEAD', 'HEAD^{tree}'], 'git-after-identity', 15)[0].decode().splitlines()
        require(identity_after == identity, 'Final source commit/tree changed')
        index_after = run([*git, 'ls-files', '-t', '-s', '-z'], 'git-after-index', 30)[0]
        result['sourceIndexAfter'] = qualify_index(index_after, input_map['rows'])
        require(index_after == index_raw, 'Whole original selected/skipped Git index fields changed')
        status_after = run([*git, 'status', '--porcelain=v1', '-z', '--untracked-files=no'], 'git-after-status', 20)[0]
        require(status_after == b' M Package.swift\0 M docs/agent-sdk/unified-package-manifest.json\0',
                'Only the exact two original generator outputs may change')
        result['trackedOutputDeltaOriginal'] = status_after.decode()
        require(regular('/System/Library/CoreServices/SystemVersion.plist', 65536, owned=False)[0] == system_ref,
                'Hosted system identity changed')
        tool_after = {path: regular(Path(path).resolve(), 512 * 1024**2, owned=False)[0] for path in tool_paths}
        require(tool_after == tool_before, 'Actual tool whole bytes/metadata changed')
        result['actualTools']['after'] = tool_after
        result['status'] = 'PASS_ORIGINAL_H6_HOSTED_GENERATION_AND_ACTUAL_METADATA_ONLY'
    except BaseException as exc:
        result['failure'] = {**error(exc), 'traceback': traceback.format_exc()}
    finally:
        if commands is not None:
            result['groups'] = []
            for group in commands.groups:
                if group in commands.absent_groups:
                    result['groups'].append({'pgid': group, 'positiveAbsenceFromOriginalOwner': True,
                                             'historicalGroupReprobed': False})
                else:
                    try:
                        observation = commands._observe_exited_group(group)
                        result['groups'].append({'pgid': group, **observation})
                    except BaseException as exc:
                        result['groups'].append({'pgid': group, 'failure': error(exc)})
                    result['status'] = 'FAIL_UNRESOLVED_ORIGINAL_GROUP'
            all_commands_closed = all(group in commands.absent_groups for group in commands.groups)
            result['allOriginalGroupsClosed'] = all_commands_closed
            generation_rows = [row for row in result['commands']
                               if row.get('argv') == [PYTHON, 'Scripts/SDK/generate_manifest.py']
                               and type(row.get('pid')) is int]
            result['generatorInvocations'] = len(generation_rows)
            generator_dir = commands.root / 'original-generator-generate'
            if generator_dir.exists() and not generation_rows and not (generator_dir / 'result.json').exists():
                result['generatorInvocations'] = None
                result['generatorInvocationQualification'] = 'Original terminal missing; invocation count is unresolved'
        if root_created:
            if before_source is not None:
                try:
                    # Resource violations remain failures; preserve complete tracked inputs whenever readable.
                    final_outputs = {}
                    for name, evidence_name in (('Package.swift', 'Package.after.original.swift'),
                            ('docs/agent-sdk/unified-package-manifest.json', 'metadata.after.original.json')):
                        row, body = regular(OUTPUT / 'source' / name, 1024**2)
                        write(OUTPUT / 'evidence' / evidence_name, body)
                        final_outputs[name] = row
                    result['actualOutputOriginals'] = final_outputs
                    after_source = source_snapshot(OUTPUT / 'source', after_input_map, budget)
                    write(OUTPUT / 'evidence/source-after.json', after_source)
                    excluded = set(input_map['generatedOutputPaths'])
                    left = {r['relativePath']:r for r in before_source['rows'] if r['relativePath'] not in excluded}
                    right = {r['relativePath']:r for r in after_source['rows'] if r['relativePath'] not in excluded}
                    require(left == right and len(left) == input_map['fileCount'] - 2,
                            'Every other original source byte/mode/metadata is unchanged')
                    result['wholeSourceInverse'] = {'allOtherRowsWholeUnchanged': len(left),
                        'twoOriginalOutputBeforeRows': [r for r in before_source['rows'] if r['relativePath'] in excluded],
                        'twoActualGeneratedAfterRows': [r for r in after_source['rows'] if r['relativePath'] in excluded],
                        'beforeSourceMap': 'evidence/source-before.json', 'afterSourceMap': 'evidence/source-after.json'}
                except BaseException as exc:
                    result['cleanupErrors'].append({'phase': 'source-after', **error(exc)})
                    result['status'] = 'FAIL_SOURCE_CUSTODY'
            try:
                after_controls, _ = control_snapshot()
                require(after_controls == before_controls, 'Frozen original control bytes/metadata changed')
                require(regular(args.plan, 1024**2)[0] == plan_meta, 'Executed plan bytes/metadata changed')
                require(regular(PREPARED / 'run-plan.prepared.json', 1024**2)[0] == prepared_meta,
                        'Prepared plan bytes/metadata changed')
                require(regular(Path(__file__), 1024**2)[0] == self_ref, 'Original executed controller changed')
                require(regular(WORKSPACE / PLAN_FIXED['workflowRelativePath'], 65536)[0] == workflow_ref,
                        'Actual workflow source changed')
                require(regular(PREPARED / 'activation.json', 65536)[0] == activation_ref,
                        'Actual Root activation changed')
                write(OUTPUT / 'evidence/control-inputs-after.json', after_controls)
                result['controlCustodyUnchanged'] = True
            except BaseException as exc:
                result['cleanupErrors'].append({'phase': 'control-after', **error(exc)})
                result['status'] = 'FAIL_CONTROL_CUSTODY'
            if budget is not None:
                try:
                    budget.scan(force=True, cleanup=True)
                except BaseException as exc:
                    result['cleanupErrors'].append({'phase': 'final-resource', **error(exc)})
                    result['status'] = 'FAIL_RESOURCE'
                result['resources'] = budget.summary()
        result['historicalMacLocksNotUsedOrChanged'] = True
        if exclusive_owner is not None:
            try:
                after_owner = regular(exclusive_owner / 'owner.json', 65536)[0]
                require(after_owner == owner_identity, 'Exclusive hosted owner changed')
                result['exclusiveHostedOwner'] = {'path': str(exclusive_owner), 'before': owner_identity,
                    'after': after_owner, 'allOriginalGroupsClosed': all_commands_closed,
                    'retained': True}
            except BaseException as exc:
                result['cleanupErrors'].append({'phase':'hosted-owner-custody', **error(exc)})
                result['status'] = 'FAIL_HOSTED_OWNER_CUSTODY'
        for signum, old in original_handlers.items():
            signal.signal(signum, old)
        result['durationSeconds'] = time.monotonic() - start
        result['freeAfter'] = shutil.disk_usage(OUTPUT.parent).free
        if root_created:
            write(OUTPUT / 'receipt.json', result)
            result_ref, _ = regular(OUTPUT / 'receipt.json', 16 * 1024**2)
            print(json.dumps({'receipt': result_ref, 'status': result['status'],
                              'generatorInvocations': result['generatorInvocations'],
                              'allOriginalGroupsClosed': all_commands_closed,
                              'failure': result.get('failure')}), flush=True)
        else:
            print(json.dumps({'notAdmittedOrNotStartedOriginal': result}, sort_keys=True), flush=True)
        exit_code = 0 if result['status'] == 'PASS_ORIGINAL_H6_HOSTED_GENERATION_AND_ACTUAL_METADATA_ONLY' else 1
    return exit_code


if __name__ == '__main__':
    raise SystemExit(main())
