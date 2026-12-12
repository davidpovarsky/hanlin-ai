"""Restore an authenticated, unchanged Host archive; never reuse iOS/UI acceptance."""
from pathlib import Path
from contextlib import contextmanager
import hashlib
import json
import os
import re
import shutil
import stat
import subprocess
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[2]
EVIDENCE = Path(os.environ['SPLIT_EVIDENCE'])


def output(*arguments):
    return subprocess.check_output(arguments, cwd=ROOT, text=True)


def summary(raw):
    return {key: int(value) for key, value in re.findall(
        r'(?m)^ℹ (tests|pass|fail|skipped) (\d+)\s*$', raw)}


# These are the original preparer's five provenance-bearing outputs, not an
# exemption from the Host fingerprint. All other SDK inputs must already match.
PREPARED_DOCS = tuple('docs/miniapp-sdk/'+name for name in (
    'MANIFEST_REFERENCE.md', 'extension-reachability.json',
    'extension-reachability.md', 'source-inventory.json'))
WIDGET_RECEIPT = ('Packages/HanlinExpoRuntime/Sources/ExpoWidgets/Resources/'
                  'ExpoWidgets.bundle/original-runtime-receipt.json')
PREPARED_OUTPUTS = PREPARED_DOCS + (WIDGET_RECEIPT,)
AUDIT_PRODUCERS = (
    'Scripts/Audit/audit-miniapp-sdk.mjs', 'Scripts/Audit/audit_miniapp_reachability.py',
    'Scripts/Audit/miniapp-manifest-contracts.mjs', 'Scripts/Audit/miniapp-runtime-contract.mjs',
    'Scripts/Audit/miniapp-expo-operations.mjs',
    'Scripts/CI/IntegrationValidation/project_graph.py', 'Scripts/ProductSplit/extension_inventory.py')


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def proof_json(data):
    def unique(pairs):
        value = {}
        for key, item in pairs:
            if key in value:
                raise ValueError('Duplicate proof JSON key: '+key)
            value[key] = item
        return value
    return json.loads(data, object_pairs_hook=unique)


def proof_member(packed, name, limit=8_000_000):
    entries = [entry for entry in packed.infolist() if entry.filename == name]
    if (len(entries) != 1 or entries[0].is_dir() or entries[0].file_size > limit
            or stat.S_ISLNK(entries[0].external_attr >> 16)):
        raise ValueError('Missing, duplicate, unsafe, or oversized prepared proof member: '+name)
    return packed.read(entries[0])


def source_file(name):
    path = Path(name)
    if (not isinstance(name, str) or path.is_absolute() or path.as_posix() != name
            or not name or any(part in ('', '.', '..') for part in name.split('/'))
            or '\\' in name or '\0' in name):
        raise ValueError('Unsafe prepared source path: '+str(name))
    current = ROOT
    for component in path.parts:
        current = current/component
        mode = current.lstat().st_mode
        if stat.S_ISLNK(mode) or not (stat.S_ISREG(mode) if current == ROOT/path else stat.S_ISDIR(mode)):
            raise ValueError('Prepared source is not a regular, confined file: '+name)
    return current


def source_hash(name):
    return sha256(source_file(name).read_bytes())


def input_rows(rows):
    result = {}
    if not isinstance(rows, list) or not rows:
        raise ValueError('Missing prepared input closure')
    for row in rows:
        name, digest = row['path'], row['sha256']
        if name in result or not re.fullmatch(r'[0-9a-f]{64}', digest):
            raise ValueError('Duplicate or invalid prepared source input')
        # Check the path and actual source kind even for an already-exact output.
        source_file(name)
        result[name] = digest
    return result


def prepared_postimage(diff, name, current, preimage_blob, postimage_sha256):
    """Apply one exact original text section; never apply the producer's other changes."""
    sections = re.split(r'(?=^diff --git )', diff, flags=re.M)
    selected = [s for s in sections if s.startswith(f'diff --git a/{name} b/{name}\n')]
    if len(selected) != 1:
        raise ValueError('Missing or duplicate exact preparation section: '+name)
    lines = selected[0].splitlines(keepends=True)
    match = re.fullmatch(r'index ([0-9a-f]{8}|[0-9a-f]{40})\.\.([0-9a-f]{8}|[0-9a-f]{40}) 100644\n', lines[1])
    if (not match or len(match[1]) != len(match[2])
            or not re.fullmatch(r'[0-9a-f]{40}', preimage_blob)
            or not re.fullmatch(r'[0-9a-f]{64}', postimage_sha256)
            or not preimage_blob.startswith(match[1])
            or lines[2:4] != [f'--- a/{name}\n', f'+++ b/{name}\n']):
        raise ValueError('Unsupported preparation diff identity: '+name)
    def blob(data):
        return hashlib.sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()
    # Original text diffs use 8-hex headers. Their prefixes are syntax only:
    # the clean preimage has its complete current Git object, and every return
    # has the complete original SDK source SHA256 (including already-prepared).
    if sha256(current) == postimage_sha256 and blob(current).startswith(match[2]):
        return current
    if blob(current) != preimage_blob:
        raise ValueError('Prepared destination is neither exact preimage nor postimage: '+name)
    source, result, position, index = current.decode().splitlines(keepends=True), [], 0, 4
    while index < len(lines):
        hunk = re.fullmatch(r'@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@[^\n]*\n', lines[index])
        if not hunk:
            raise ValueError('Unsupported preparation hunk: '+name)
        old_count, new_count = int(hunk[2] or 1), int(hunk[4] or 1)
        start = int(hunk[1]) - (1 if old_count else 0)
        if start < position or start > len(source):
            raise ValueError('Overlapping preparation hunk: '+name)
        result.extend(source[position:start]); position = start; index += 1
        old, new = 0, 0
        while index < len(lines) and not lines[index].startswith('@@ '):
            line = lines[index]; index += 1
            if line[:1] in (' ', '-'):
                if position >= len(source) or source[position] != line[1:]:
                    raise ValueError('Preparation context differs: '+name)
                position += 1; old += 1
            if line[:1] in (' ', '+'):
                result.append(line[1:]); new += 1
            if line[:1] not in (' ', '+', '-'):
                raise ValueError('Unsupported preparation text: '+name)
        if (old, new) != (old_count, new_count):
            raise ValueError('Incomplete preparation hunk: '+name)
    result.extend(source[position:]); after = ''.join(result).encode()
    if not blob(after).startswith(match[2]) or sha256(after) != postimage_sha256:
        raise ValueError('Prepared postimage Git identity differs: '+name)
    return after


def prepared_input_plan(packed, host, origin_sha):
    """Authenticate the existing producer's complete inputs before any source write."""
    prefix = 'app-split-evidence/'
    identity_bytes = proof_member(packed, prefix+'source-identity.json')
    identity = proof_json(identity_bytes)
    acceptance = proof_json(proof_member(packed, prefix+'acceptance.json'))
    diff_bytes = proof_member(packed, prefix+'source-preparation.diff')
    if (identity.get('commit') != origin_sha
            or acceptance.get('sha') != origin_sha
            or acceptance.get('source_identity_sha256') != sha256(identity_bytes)
            or identity.get('preparation_diff_name') != 'source-preparation.diff'
            or identity.get('preparation_diff_sha256') != sha256(diff_bytes)):
        raise ValueError('Original prepared source/acceptance lineage differs')
    recorded = identity['tracked_file_sha256']
    if proof_json(proof_member(packed, prefix+'source-inputs.json')) != recorded:
        raise ValueError('Original prepared source manifests disagree')
    native = [proof_json(proof_member(packed, prefix+name)) for name in (
        'sdk-native-locked-before.json', 'sdk-native-locked-after.json', 'sdk-native-locked-catalog.json')]
    catalog = proof_json(proof_member(packed, prefix+'prepared-native/native-artifacts.json'))
    current_native = proof_json((EVIDENCE/'sdk-native-locked-before.json').read_bytes())
    current_sha = output('git', 'rev-parse', 'HEAD').strip()
    inputs = native[0]['inputSHA256']
    if (any(n != native[0] for n in native[1:]) or native[0].get('schemaVersion') != 1
            or native[0].get('sourceCommit') != origin_sha or native[0].get('declaredInputCount') != 16
            or len(inputs) != 16 or catalog.get('schemaVersion') != 1
            or catalog.get('sourceCommit') != origin_sha or catalog.get('inputSHA256') != inputs
            or current_native.get('schemaVersion') != 1 or current_native.get('declaredInputCount') != 16
            or current_native.get('sourceCommit') != os.environ['GITHUB_SHA']
            or current_sha != current_native.get('sourceCommit')
            or current_native.get('inputSHA256') != inputs):
        raise ValueError('Original/current locked native input lineage differs')
    for name, digest in inputs.items():
        if source_hash(name) != digest:
            raise ValueError('Current locked native input changed: '+name)
    metadata = proof_json((host/'host-metadata.json').read_bytes())
    if sha256((host/'RuntimeHostResources.zip').read_bytes()) != metadata.get('archiveSha256'):
        raise ValueError('Nested original Host archive checksum differs')
    with zipfile.ZipFile(host/'RuntimeHostResources.zip') as sdk_archive:
        sdk = proof_json(proof_member(sdk_archive, 'MiniAppSDK/miniapp-sdk.json'))
        original = input_rows(sdk['sourceInputs'])
        encoded = json.dumps(sdk['sourceInputs'], ensure_ascii=False, separators=(',', ':')).encode()
        if sdk.get('schemaVersion') != 1 or sdk.get('inputSHA256') != sha256(encoded):
            raise ValueError('Original SDK input manifest identity differs')
        # Authenticate the original collector before running its read-only mode.
        for name in ('Scripts/MiniApps/stage-sdk.mjs', 'Scripts/MiniApps/install-tooling.mjs'):
            if source_hash(name) != original.get(name):
                raise ValueError('Original SDK input collector changed: '+name)
        current = proof_json(output('node', 'Scripts/MiniApps/stage-sdk.mjs', '--fingerprint'))
        current_rows = input_rows(current['files'])
        encoded = json.dumps(current['files'], ensure_ascii=False, separators=(',', ':')).encode()
        if set(current_rows) != set(original) or current.get('sha256') != sha256(encoded):
            raise ValueError('Current SDK input membership or receipt changed')
        for name in original:
            if name not in PREPARED_OUTPUTS and current_rows[name] != original[name]:
                raise ValueError('Unchanged SDK input required: '+name)
        plan = []
        for name in PREPARED_OUTPUTS:
            before = source_file(name).read_bytes()
            committed_blob = output('git', 'rev-parse', 'HEAD:'+name).strip()
            after = prepared_postimage(diff_bytes.decode(), name, before, committed_blob, original[name])
            if sha256(before) != current_rows.get(name) or sha256(after) != original.get(name):
                raise ValueError('Prepared SDK output checksum differs: '+name)
            if name in PREPARED_DOCS and proof_member(sdk_archive, 'MiniAppSDK/'+name) != after:
                raise ValueError('Prepared documentation differs from original packed SDK: '+name)
            plan.append((name, before, after))
        postimages = {name:after for name, _, after in plan}
        inventory = proof_json(postimages['docs/miniapp-sdk/source-inventory.json'])
        reachability = proof_json(postimages['docs/miniapp-sdk/extension-reachability.json'])
        if (inventory.get('sourceCommit') != origin_sha or reachability.get('sourceCommit') != origin_sha
                or inventory.get('schemaVersion') != 1 or reachability.get('schemaVersion') != 1
                or reachability.get('sdkSources') != inventory['sources']):
            raise ValueError('Original documentation source attribution differs')
        required = input_rows(inventory['sources'])
        def require(name, digest):
            if name in required and required[name] != digest:
                raise ValueError('Original documentation source records disagree: '+name)
            required[name] = digest
        for record in reachability['sourceRefs'].values():
            require(record['file'], record['sha256'])
        for name, record in reachability['entitlements'].items():
            require(name, record['sha256'])
        # The original reachability writer scans every tracked Swift body, not
        # only its positive symbol hits. Bind additions/deletions as well.
        swift = {name for name in output('git', 'ls-files', '-z', '--', '*.swift').split('\0') if name}
        original_swift = {name for name in recorded if name.endswith('.swift')}
        if swift != original_swift:
            raise ValueError('Complete tracked Swift membership changed')
        for name in swift:
            require(name, recorded[name])
        for name in AUDIT_PRODUCERS+('AI_HLY.xcodeproj/project.pbxproj',):
            require(name, recorded[name])
        for name, digest in required.items():
            if source_hash(name) != digest:
                raise ValueError('Prepared documentation producer/input changed: '+name)
        widget = proof_json(postimages[WIDGET_RECEIPT])
        package = proof_json(source_file('Scripts/Expo/package.json').read_bytes())
        lock = proof_json(source_file('Scripts/Expo/dependency-lock.json').read_bytes())
        upstream = proof_json(source_file('docs/widget-engines/UPSTREAM_SOURCE_MANIFEST.json').read_bytes())
        rows = [row for row in upstream['files'] if row['local'].startswith(
            'Packages/HanlinExpoRuntime/Sources/ExpoWidgets/Original/')]
        widget_sources = [{'path':row['local'], 'sha256':row['localSHA256']} for row in rows]
        if (not rows or widget.get('schemaVersion') != 1 or widget.get('nativeSources') != widget_sources
                or widget.get('packageVersion') != package['dependencies']['expo-widgets']
                or widget.get('packageVersion') != lock['expo']['widgetsVersion']
                or any(row['upstreamPublication']['package'] != 'expo-widgets'
                       or row['upstreamPublication']['version'] != widget['packageVersion'] for row in rows)):
            raise ValueError('Original Widget source/version provenance changed')
        for record in widget_sources:
            if source_hash(record['path']) != record['sha256']:
                raise ValueError('Original Widget native source changed')
        for key, name in [('packageLockSHA256','Scripts/Expo/package-lock.json'),
                          ('babelSHA256','Scripts/Expo/babel.config.cjs'),
                          ('producerSHA256','Scripts/Expo/build-original-widget-runtime.mjs')]:
            if widget.get(key) != inputs[name]:
                raise ValueError('Original Widget producer/native16 binding differs')
        original_producer = proof_member(sdk_archive, 'MiniAppSDK/expo/node_modules/expo-widgets/scripts/build-bundle.mjs')
        if sha256(original_producer) != widget.get('originalProducerSHA256'):
            raise ValueError('Original upstream Widget producer differs')
        widget_inputs = {key:widget[key] for key in ('packageVersion','packageLockSHA256','babelSHA256',
                                                   'producerSHA256','nativeSources','originalProducerSHA256')}
        if sha256((json.dumps(widget_inputs, ensure_ascii=False, indent=2)+'\n').encode()) != widget.get('inputSHA256'):
            raise ValueError('Original Widget input receipt differs')
        for key, name in [('bundleSHA256','ExpoWidgets.bundle'), ('registrySHA256','ExpoWidgetsLayoutRegistry.json')]:
            if source_hash(str(Path(WIDGET_RECEIPT).with_name(name))) != widget.get(key):
                raise ValueError('Original Widget runtime/registry bytes changed')
    return plan, {'origin_sha':origin_sha, 'current_sha':current_sha,
                  'source_identity_sha256':sha256(identity_bytes),
                  'source_preparation_sha256':sha256(diff_bytes), 'sdk_input_sha256':sdk['inputSHA256'],
                  'sdk_input_count':len(original), 'native_input_count':len(inputs),
                  'tracked_swift_count':len(swift), 'audit_input_count':len(required)}


@contextmanager
def prepared_input_transaction(plan, provenance, run_id):
    """Own only five exact paths; retain backups and restore them on any refusal."""
    custody = EVIDENCE/'host-prepared-inputs'/run_id
    custody.mkdir(parents=True, exist_ok=False)
    originals, installed = {}, []
    receipt = {**provenance, 'status':'PREVALIDATED', 'outputs':[]}
    def record():
        (custody/'materialization.json').write_text(json.dumps(receipt, indent=2)+'\n')
    for index, (name, before, after) in enumerate(plan):
        target = source_file(name)
        if target.read_bytes() != before:
            raise ValueError('Prepared source changed after prevalidation: '+name)
        originals[name] = target.stat()
        (custody/f'{index}.before').write_bytes(before)
        receipt['outputs'].append({'path':name, 'before_sha256':sha256(before), 'after_sha256':sha256(after),
                                   'changed':before != after, 'backup':f'{index}.before'})
    record()
    def replace(name, data, information):
        target = source_file(name)
        descriptor, temporary = tempfile.mkstemp(prefix='.host-prepared-', dir=target.parent)
        try:
            with os.fdopen(descriptor, 'wb') as stream:
                stream.write(data); stream.flush(); os.fsync(stream.fileno())
            os.chmod(temporary, stat.S_IMODE(information.st_mode))
            os.utime(temporary, ns=(information.st_atime_ns, information.st_mtime_ns))
            os.replace(temporary, target)
        finally:
            Path(temporary).unlink(missing_ok=True)
    try:
        for name, before, after in plan:
            if source_file(name).read_bytes() != before:
                raise ValueError('Prepared source changed before installation: '+name)
            if before != after:
                # Own rollback before the atomic replacement: an interruption
                # may occur after replacement but before this call returns.
                installed.append((name, before, after))
                replace(name, after, originals[name])
        yield receipt
        receipt['status'] = 'MATERIALIZED_AND_FULL_HOST_VERIFIED'; record()
    except BaseException as error:
        conflicts = []
        for name, before, after in reversed(installed):
            try:
                actual = source_file(name).read_bytes()
                if actual == before:
                    continue
                if actual != after:
                    raise ValueError('Concurrent source change; backup retained')
                replace(name, before, originals[name])
            except BaseException as rollback_error:
                conflicts.append({'path':name, 'reason':str(rollback_error)})
        receipt.update(status='ROLLBACK_CONFLICT' if conflicts else 'ROLLED_BACK',
                       reason=str(error), rollback_conflicts=conflicts)
        record()
        if conflicts:
            raise ValueError('Prepared input rollback conflict; exact backups retained at '+str(custody)) from error
        raise


@contextmanager
def verified_host_inputs(archive, host, origin_sha, run_id, fingerprint):
    command = ['python3','Scripts/Runtime/runtime_host_archive.py','reuse',str(host),
               '--node-fingerprint',fingerprint]
    try:
        subprocess.run(command, cwd=ROOT, check=True)
    except subprocess.CalledProcessError:
        with zipfile.ZipFile(archive) as packed:
            # Existing valid/legacy archives retain their original path and
            # failure. Only an original prepared-source receipt enables repair.
            if 'app-split-evidence/source-identity.json' not in packed.namelist():
                raise
            plan, provenance = prepared_input_plan(packed, host, origin_sha)
        with prepared_input_transaction(plan, provenance, run_id) as receipt:
            subprocess.run(command, cwd=ROOT, check=True)
            yield receipt
    else:
        yield None


# The observed E862 Host350 cohort has 110 original test/fixture files plus its
# package recipe. This pin does not replace the full Host/SDK/Node/archive proof.
HOST350_TEST_INPUT_SHA256 = '5bccc357bad4ab425cd6db76b75896a2ded263a3b2e1376a101285bb0eab8dcf'


def host350_test_input_hash():
    prefix = Path('AI_HLY/Downstream/RuntimeCore/Node/Host')
    tests = ROOT/prefix/'Tests'
    if tests.is_symlink() or not tests.is_dir():
        raise ValueError('Original350 Host test source directory is unavailable')
    names = [(prefix/'package.json').as_posix()]
    for path in sorted(tests.rglob('*')):
        if stat.S_ISDIR(path.lstat().st_mode):
            continue
        names.append(path.relative_to(ROOT).as_posix())
    rows = [{'path': name, 'sha256': source_hash(name)} for name in sorted(names)]
    return sha256(json.dumps(rows, sort_keys=True, separators=(',', ':')).encode())


def restore(run_id):
    repository = os.environ['GITHUB_REPOSITORY']
    if not re.fullmatch(r'[1-9][0-9]*', run_id):
        raise ValueError('Invalid origin run ID')
    run = json.loads(output('gh', 'api', f'repos/{repository}/actions/runs/{run_id}'))
    if run['status'] != 'completed' or run['head_repository']['full_name'] != repository:
        raise ValueError('Origin must be a completed same-repository run')
    jobs = json.loads(output('gh', 'api', f'repos/{repository}/actions/runs/{run_id}/jobs?per_page=100'))['jobs']
    matching_jobs = [j for j in jobs if j['name'] == 'miniapps' or j['name'].endswith('/ miniapps')]
    if len(matching_jobs) != 1:
        raise ValueError('Original standalone Host job is missing or ambiguous')
    job = matching_jobs[0]
    steps = {s['name']: s['conclusion'] for s in job['steps']}
    for name in ['Verify actual Mac toolchain, disk and installed simulator tooling',
                 'Reproduce and verify affected package lifecycle on the actual Mac first',
                 'Prepare existing native dependencies and Runtime host']:
        if steps.get(name) != 'success':
            raise ValueError('Original Host prerequisite did not pass: '+name)
    artifacts = json.loads(output('gh', 'api', f'repos/{repository}/actions/runs/{run_id}/artifacts'))['artifacts']
    matches = [a for a in artifacts if a['name'] == 'app-split-'+run_id and not a['expired']]
    if len(matches) != 1:
        raise ValueError('Missing unique live original proof artifact')
    artifact = matches[0]
    with tempfile.TemporaryDirectory(prefix='hanlin-host-proof-', dir=os.environ['RUNNER_TEMP']) as temp:
        temp = Path(temp)
        archive = temp/'origin.zip'
        with archive.open('wb') as stream:
            subprocess.run(['gh','api',f'repos/{repository}/actions/artifacts/{artifact["id"]}/zip'],
                           cwd=ROOT, stdout=stream, check=True)
        digest = 'sha256:'+hashlib.sha256(archive.read_bytes()).hexdigest()
        if digest != artifact.get('digest'):
            raise ValueError('Original artifact outer checksum mismatch')
        host = temp/'host'
        host.mkdir()
        raw = {}
        with zipfile.ZipFile(archive) as packed:
            # Read only fixed known members: never extract arbitrary archive paths.
            for name in ['RuntimeHostResources.zip','host-metadata.json','runtime-host.sha256']:
                entry = packed.getinfo('runtime-host/'+name)
                if entry.file_size > 200_000_000:
                    raise ValueError('Oversized original Host artifact')
                (host/name).write_bytes(packed.read(entry))
            for name in ['preflight.log','package-lifecycle.log','native-dependencies.log']:
                raw[name] = packed.read('app-split-evidence/'+name).decode()
        current = output('sw_vers')+output('uname','-m')+output('xcodebuild','-version')
        if not ' '.join(raw['preflight.log'].split()).startswith(' '.join(current.split())+' '):
            raise ValueError('Mac OS/architecture/Xcode fingerprint changed')
        focused, complete = summary(raw['package-lifecycle.log']), summary(raw['native-dependencies.log'])
        # Preserve the original complete signature and admit the current
        # 47264940363 Host cohort. Counts do not replace the unchanged verifier
        # below: every Host/test/fixture/build input and Node fingerprint must match.
        complete_signatures = (
            {'tests':153,'pass':152,'fail':0,'skipped':1},
            {'tests':220,'pass':219,'fail':0,'skipped':1},
        )
        if complete == {'tests':350, 'pass':349, 'fail':0, 'skipped':1}:
            if host350_test_input_hash() != HOST350_TEST_INPUT_SHA256:
                raise ValueError('Original350 Host test-source fingerprint changed')
            complete_signatures += (complete,)
        if focused != {'tests':7,'pass':7,'fail':0,'skipped':0} or complete not in complete_signatures:
            raise ValueError('Original exact Host case counts changed or were incomplete')
        fingerprint = output('node','-p','JSON.stringify({versions:process.versions,platform:process.platform,arch:process.arch})').strip()
        with verified_host_inputs(archive, host, run['head_sha'], run_id, fingerprint) as prepared:
            # The existing verifier checks every Host/test/fixture/build input,
            # complete Node fingerprint, archive checksum and actual packed modules.
            destination = ROOT/'build/runtime-host'
            destination.mkdir(parents=True,exist_ok=True)
            for source in host.iterdir():
                target = destination/source.name
                if target.exists() and target.read_bytes() != source.read_bytes():
                    raise ValueError('Existing prepared Host output differs; kept original files')
            for source in host.iterdir():
                shutil.copy2(source,destination/source.name)
            proof = EVIDENCE/'reused-host-origin'/run_id
            proof.mkdir(parents=True,exist_ok=True)
            for name, text in raw.items():
                (proof/name).write_text(text)
            result = {'status':'REUSED_VERIFIED_PASS','origin_run':run_id,'origin_sha':run['head_sha'],
                    'origin_job':job['id'],'artifact_id':artifact['id'],'artifact_sha256':digest,
                    'focused':focused,'host':complete,'scope':'Host prerequisites/archive only; UI NOT_RUN',
                    'host_metadata':json.loads((host/'host-metadata.json').read_text())}
            if prepared is not None:
                result['prepared_inputs'] = prepared
            return result



def foreground_inputs():
    """Mirror the authenticated runner's actual foreground source closure."""
    contracts = sorted(p for p in (ROOT/'Packages/HanlinPlatform/Sources/HanlinPlatformContracts').glob('*.swift')
                       if p.name != 'HanlinManifestSchema.swift')
    core = ROOT/'Packages/HanlinPlatform/Sources/HanlinMiniAppCore'
    split = sorted((ROOT/'Packages/HanlinProductSplit/Sources/HanlinProductSplit').glob('*.swift'))
    return contracts + [core/'HanlinMiniAppRequestBroker.swift', core/'HanlinCanonicalMiniAppCatalog.swift'] + split + [
        ROOT/'Packages/HanlinProductSplit/Tests/ForegroundSchemeTests.swift']


def file_record(path):
    path = Path(path)
    return {'path':str(path),'bytes':path.stat().st_size,'sha256':hashlib.sha256(path.read_bytes()).hexdigest()}


def validate_foreground(packed, origin_sha, platform, toolchain, compiler_tools):
    """Verify the original native execution, all current inputs, and raw lineage."""
    prefix = 'app-split-evidence/foreground/'
    def member(name):
        entries = [entry for entry in packed.infolist() if entry.filename == name]
        if len(entries) != 1 or entries[0].file_size > 20_000_000:
            raise ValueError('Missing, duplicate, or oversized foreground proof member: '+name)
        return packed.read(entries[0])

    report_bytes = member(prefix+'foreground-results.json')
    report = json.loads(report_bytes)
    if (report.get('status') != 'EXECUTED_PASS' or report.get('count') != 53
            or report.get('commit_base_at_execution') != origin_sha):
        raise ValueError('Original foreground53 report is incomplete or has the wrong source')
    preflight = member('app-split-evidence/preflight.log')
    if not ' '.join(preflight.decode().split()).startswith(' '.join(platform.split())+' '):
        raise ValueError('Foreground Mac OS/architecture/Xcode fingerprint changed')
    if report['toolchain'] != toolchain.strip() or report['compiler_tools'] != compiler_tools:
        raise ValueError('Foreground Swift version or actual compiler fingerprint changed')
    expected = {p.relative_to(ROOT).as_posix():hashlib.sha256(p.read_bytes()).hexdigest()
                for p in foreground_inputs()}
    if len(expected) != 35 or report.get('source_sha256') != expected:
        raise ValueError('Foreground source/test closure or content changed')
    binaries = report.get('binaries', [])
    if len(binaries) != 1 or binaries[0].get('group') != 'foreground':
        raise ValueError('Missing unique original foreground binary lineage')
    binary = binaries[0]
    origin_root = Path(binary['compile_event']['cwd'])
    def relative(record):
        return Path(record['path']).relative_to(origin_root).as_posix()
    runners = report.get('runner_sources', [])
    runner_names = ['Scripts/ProductSplit/run_portable.py','Scripts/ProductSplit/provenance.py']
    if len(runners) != 2 or {relative(r) for r in runners} != set(runner_names):
        raise ValueError('Foreground runner/provenance source closure changed')
    for record in runners:
        current = file_record(ROOT/relative(record))
        if (current['bytes'],current['sha256']) != (record['bytes'],record['sha256']):
            raise ValueError('Foreground runner/provenance content changed')

    manifest_record = report['raw_evidence_manifest']
    raw_root = Path(manifest_record['path']).parent
    def checked(data, record):
        if len(data) != record['bytes'] or hashlib.sha256(data).hexdigest() != record['sha256']:
            raise ValueError('Original raw foreground proof checksum mismatch: '+record['path'])
        return data
    manifest_bytes = checked(member(prefix+'raw-origin/manifest.json'), manifest_record)
    manifest = json.loads(manifest_bytes)
    records = {}
    payload = {'foreground-results.json':report_bytes,'raw-origin/manifest.json':manifest_bytes}
    for record in manifest['files']:
        path = Path(record['path'])
        if path.parent != raw_root or path.name in records or path.name in ('','..'):
            raise ValueError('Ambiguous or escaped foreground raw manifest')
        records[path.name] = record
        payload['raw-origin/'+path.name] = checked(member(prefix+'raw-origin/'+path.name),record)
    def raw_record(record):
        name = Path(record['path']).name
        if records.get(name) != record:
            raise ValueError('Raw foreground lineage reference is absent from the manifest')
        return payload['raw-origin/'+name]
    def raw_json(name):
        if name not in records:
            raise ValueError('Missing original foreground lineage: '+name)
        return json.loads(payload['raw-origin/'+name])

    trace = [json.loads(line) for line in payload['raw-origin/commands.jsonl'].decode().splitlines()]
    invocations = [e for e in trace if e['kind'] == 'invocation']
    if len(invocations) != 1 or invocations[0].get('suite') != 'foreground':
        raise ValueError('Original trace is not a single foreground invocation')
    starts = [e for e in trace if e['kind'] == 'start']
    completed = [e for e in trace if e['kind'] == 'completed']
    labels = ['toolchain','compile-contracts','compile-core','link-foreground','tests-foreground','commit-base','working-tree']
    if [e['label'] for e in starts] != labels or len(completed) != len(labels):
        raise ValueError('Original foreground trace is incomplete')
    events = {}
    for start,event in zip(starts,completed):
        if event.get('exit_code') != 0 or event['argv'] != start['argv'] or event['cwd'] != str(origin_root):
            raise ValueError('Original foreground command failed or its trace changed')
        raw_record(event['stdout']); raw_record(event['stderr'])
        events[start['label']] = event
    def event_matches(actual, recorded):
        return {k:v for k,v in actual.items() if k != 'utc'} == recorded
    raw_result = json.loads(raw_record(events['tests-foreground']['stdout']))
    if (raw_result.get('status') != 'EXECUTED_PASS' or raw_result.get('count') != 53
            or len(raw_result.get('tests',[])) != 53 or len(set(raw_result['tests'])) != 53
            or report.get('groups') != [{**raw_result,'group':'foreground'}]
            or raw_record(events['tests-foreground']['stderr'])):
        raise ValueError('Actual original foreground test output does not prove 53 unique passes')
    if (raw_record(events['commit-base']['stdout']).decode().strip() != origin_sha
            or raw_record(events['toolchain']['stdout']).decode().strip() != report['toolchain']):
        raise ValueError('Original native source/toolchain trace disagrees with its report')

    linked = []
    canonical_sources = {}
    for name,key in [('contracts','contracts'),('core','catalog_request')]:
        entry = report['canonical_provenance'][key]
        if entry['status'] != 'FRESH_COMPILED_RECORDED_LINEAGE':
            raise ValueError('Foreground reuse requires the original fresh native canonical lineage')
        proof = json.loads(raw_record(entry['provenance']))
        descriptor = proof['inputs']
        if (proof['outputs'] != entry['outputs']
                or descriptor['compiler'] != compiler_tools[0]
                or descriptor['toolchain'].strip() != report['toolchain']
                or descriptor['dependency_outputs'] != compiler_tools+linked
                or not event_matches(events['compile-'+name],proof['compile_event'])):
            raise ValueError('Original canonical compiler/output lineage is inconsistent')
        for log in proof['origin_logs']:
            raw_record(log)
        for record in descriptor['sources']:
            path = relative(record)
            if path in canonical_sources:
                raise ValueError('Duplicate canonical source in foreground lineage')
            canonical_sources[path] = record['sha256']
        linked += proof['outputs']
    original_binary = raw_json('foreground-binary-provenance.json')
    if (original_binary != binary or binary['linked_canonical_outputs'] != linked
            or binary['compiler_tools'] != compiler_tools
            or not event_matches(events['link-foreground'],binary['compile_event'])
            or events['tests-foreground']['argv'][0] != binary['binary']['path']
            or len(events['tests-foreground']['argv']) != 2):
        raise ValueError('Original linked foreground binary does not match the executed test')
    compiled_sources = dict(canonical_sources)
    for record in binary['source_inputs']:
        path = relative(record)
        if path in compiled_sources:
            raise ValueError('Duplicate compiled source in foreground lineage')
        compiled_sources[path] = record['sha256']
    if compiled_sources != expected:
        raise ValueError('Compiled foreground source closure disagrees with current source')
    return report, payload, preflight


def restore_foreground(run_id):
    repository = os.environ['GITHUB_REPOSITORY']
    if not re.fullmatch(r'[1-9][0-9]*',run_id):
        raise ValueError('Invalid foreground origin run ID')
    run = json.loads(output('gh','api',f'repos/{repository}/actions/runs/{run_id}'))
    if (run['status'] != 'completed' or run['head_repository']['full_name'] != repository
            or run['path'] != '.github/workflows/validate-app-split.yml'):
        raise ValueError('Foreground origin must be a completed original same-repository workflow')
    jobs = json.loads(output('gh','api',f'repos/{repository}/actions/runs/{run_id}/jobs?per_page=100'))['jobs']
    matching = [j for j in jobs if j['name'] == 'miniapps' or j['name'].endswith('/ miniapps')]
    if len(matching) != 1:
        raise ValueError('Missing unique original native foreground job')
    job = matching[0]
    steps = {s['name']:s['conclusion'] for s in job['steps']}
    for name in ['Verify actual Mac toolchain, disk and installed simulator tooling',
                 'Execute strict foreground route and ledger cases on the actual Mac']:
        if steps.get(name) != 'success':
            raise ValueError('Original foreground prerequisite did not pass: '+name)
    artifacts = json.loads(output('gh','api',f'repos/{repository}/actions/runs/{run_id}/artifacts'))['artifacts']
    matching = [a for a in artifacts if a['name'] == 'app-split-'+run_id and not a['expired']]
    if len(matching) != 1:
        raise ValueError('Missing unique live original foreground artifact')
    artifact = matching[0]
    with tempfile.TemporaryDirectory(prefix='hanlin-foreground-proof-',dir=os.environ['RUNNER_TEMP']) as temp:
        archive = Path(temp)/'origin.zip'
        with archive.open('wb') as stream:
            subprocess.run(['gh','api',f'repos/{repository}/actions/artifacts/{artifact["id"]}/zip'],
                           cwd=ROOT,stdout=stream,check=True)
        digest = 'sha256:'+hashlib.sha256(archive.read_bytes()).hexdigest()
        if digest != artifact.get('digest') or archive.stat().st_size != artifact['size_in_bytes']:
            raise ValueError('Original foreground artifact checksum or size mismatch')
        compiler = shutil.which('swiftc')
        if not compiler:
            raise ValueError('Native Swift compiler is unavailable')
        frontend = Path(compiler).with_name('swift-frontend')
        compiler_tools = [file_record(compiler)]+([file_record(frontend)] if frontend.exists() else [])
        platform = output('sw_vers')+output('uname','-m')+output('xcodebuild','-version')
        toolchain = output(compiler,'--version')
        with zipfile.ZipFile(archive) as packed:
            report,payload,preflight = validate_foreground(packed,run['head_sha'],platform,toolchain,compiler_tools)
        destination = EVIDENCE/'foreground'
        if destination.exists():
            raise ValueError('Existing foreground proof preserved; refusing to replace it')
        # Stage only authenticated, fixed-prefix proof bytes; no binary is restored or executed.
        with tempfile.TemporaryDirectory(prefix='.foreground-proof-',dir=EVIDENCE) as staging:
            staged = Path(staging)/'foreground'
            for name,data in payload.items():
                target = staged/name
                target.parent.mkdir(parents=True,exist_ok=True)
                target.write_bytes(data)
            (staged/'origin-preflight.log').write_bytes(preflight)
            staged.rename(destination)
        return {'status':'REUSED_VERIFIED_PASS','origin_run':run_id,'origin_sha':run['head_sha'],
                'current_sha':output('git','rev-parse','HEAD').strip(),'origin_job':job['id'],
                'artifact_id':artifact['id'],'artifact_sha256':digest,'count':53,'source_files':35,
                'runner_sources':2,'toolchain':report['toolchain'],
                'scope':'Original native foreground prerequisites only; both products still build and paired UI NOT_RUN'}



def main():
    EVIDENCE.mkdir(parents=True,exist_ok=True)
    run_id = os.environ.get('HOST_PROOF_RUN_ID','')
    result = {'status':'NOT_REQUESTED','scope':'Host prerequisites only'}
    reused = False
    if run_id:
        try:
            result = restore(run_id)
            reused = True
        except Exception as error:
            result = {'status':'INVALIDATED','origin_run':run_id,
                      'reason':str(error),'next':'Execute actual affected Host prerequisites'}
    (EVIDENCE/'host-reuse.json').write_text(json.dumps(result,indent=2)+'\n')
    with open(os.environ['GITHUB_OUTPUT'],'a') as stream:
        stream.write('reused='+str(reused).lower()+'\n')
    print(json.dumps(result))
    # The standalone workflow exposes the shared Host proof input while its
    # separate foreground input is wired only for the paired lane. Reuse the
    # same explicitly supplied origin through the full existing 53-case
    # source/toolchain/receipt verifier; an invalid origin still executes tests.
    foreground_id = os.environ.get('FOREGROUND_PROOF_RUN_ID','') or run_id
    foreground = {'status':'NOT_REQUESTED','scope':'Native foreground prerequisites only'}
    foreground_reused = False
    if foreground_id:
        try:
            foreground = restore_foreground(foreground_id)
            foreground_reused = True
        except Exception as error:
            foreground = {'status':'INVALIDATED','origin_run':foreground_id,
                          'reason':str(error),'next':'Execute actual foreground53 prerequisites'}
    (EVIDENCE/'foreground-reuse.json').write_text(json.dumps(foreground,indent=2)+'\n')
    with open(os.environ['GITHUB_OUTPUT'],'a') as stream:
        stream.write('foreground_reused='+str(foreground_reused).lower()+'\n')
    print(json.dumps(foreground))
    if os.environ.get('PAIRED_PROOF_REUSE_REQUIRED') == 'true' and not (reused and foreground_reused):
        raise SystemExit('Requested paired proof reuse was invalidated; original receipts retained. '
                         'Inspect the mismatch before executing any prerequisite suite.')


if __name__ == '__main__':
    main()
