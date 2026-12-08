"""Validate retained evidence; --close creates one private ZIP and docs-only closure.

No build, engine, collector run, download, process signal or external upload.
The existing frozen parsers/statistics are reused for offline evidence checks.
"""
import argparse
import datetime
import hashlib
import io
import json
from pathlib import Path, PurePosixPath
import shutil
import stat
import subprocess
import sys
import zipfile

SOURCE = Path('/Users/m1/builds/hanlin-linux-benchmark-0804-source-ff770f81')
WORK = Path('/Users/m1/builds/hanlin-linux-benchmark-0804-ff770f81')
QUAL = Path('/Users/m1/builds/hanlin-linux-benchmark-0804-qualification-ff770f81')
PRIOR_VMM = Path('/Users/m1/builds/hanlin-linux-vmm-0804-ff770f81')
HEAD = '17ada23a476757a50d21fab56912ec35a18dd911'
SUMMARY_SHA = 'd63104abb76b059592f42932668240229c74ae38296287ac5fd2b6fc4c9df294'
INTAKE_SHA = '4993d56bb8c9b86a0ebbce21102f8ff753f313f4243a04254a2778d1ce78e882'
DOCS = SOURCE / 'docs/runtime/linux/benchmark-vmm-native-0804-20261208'


def require(value, why):
    if not value:
        raise RuntimeError('closed comparison: ' + why)


def sha(path):
    h = hashlib.sha256()
    with path.open('rb') as file:
        for chunk in iter(lambda: file.read(1024 * 1024), b''):
            h.update(chunk)
    return h.hexdigest()


def write(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open('x') as file:
        json.dump(value, file, indent=2, sort_keys=True, allow_nan=False)
        file.write('\n')


def git(root, *args):
    return subprocess.check_output(['/usr/bin/git', '-C', str(root), *args], timeout=10)


def copy_exact(source, target):
    require(source.is_file() and not source.is_symlink(), 'nonregular copy input ' + str(source))
    target.parent.mkdir(parents=True, exist_ok=True)
    require(not target.exists(), 'refusing existing closure payload ' + str(target))
    shutil.copyfile(source, target)
    require(sha(source) == sha(target), 'copy digest differs')


def inspect():
    sys.path.insert(0, str(SOURCE / 'Scripts/Runtime/linux-poc'))
    import vmm_benchmark_driver as benchmark
    import vmm_driver as vmm
    collector = benchmark.load_module('closed_original_collector', SOURCE / 'Scripts/Runtime/runtime_benchmark_evidence.py')
    helpers = benchmark.load_module('closed_original_paired_helpers', SOURCE / benchmark.PAIRED_HELPER, benchmark.PAIRED_HELPER_SHA)
    summary_path = WORK / 'receipts/campaign-summary.json'
    require(sha(summary_path) == SUMMARY_SHA, 'terminal summary changed')
    summary = vmm.read_json(summary_path)
    require(summary['status'] == 'HOST_MEASUREMENTS_COMPLETE' and summary['sourceCommit'] == HEAD and
            summary['completedInvocations'] == 70 and not summary['eligibleToChangeRouting'] and
            not summary['productAcceptance'] and not summary['physicalDeviceAcceptance'] and
            not summary['distributionAllowed'] and not summary['licenseAccepted'] and
            not summary['securityAccepted'] and not summary['automaticReplay'], 'wrong terminal acceptance/scope')
    for name, digest in summary['sourceFilesSHA256'].items():
        require(sha(SOURCE / name) == digest and hashlib.sha256(git(SOURCE, 'show', HEAD + ':' + name)).hexdigest() == digest,
                'frozen source differs: ' + name)
    binding = vmm.read_json(WORK / 'receipts/native-harness-label-binding.json')
    require(benchmark.native_binding(WORK / 'native-retained') == binding, 'retained native source/binary binding changed')
    rows = []
    for route in ('native', 'vmm'):
        for line in (WORK / 'receipts' / (route + '-samples.jsonl')).read_text().splitlines():
            row = collector._json(line, 'closed retained original sample')
            name = row['sampleID']
            require(vmm.read_json(WORK / 'receipts' / (name + '.sample.json'), 256 * 1024) == row, 'sample JSONL/individual file differs')
            for label in ('stdout', 'stderr', 'nativeTime', 'nativeLabelBinding'):
                collector._artifact(WORK, row[label], 'closed sample ' + label)
            collector._artifact(WORK, row['conditions']['hostSnapshot'], 'closed host condition snapshot')
            parsed, output = benchmark.parse_benchmark((WORK / row['stdout']['path']).read_bytes(), route, binding)
            require(parsed == row['originalReceipt'], 'raw original result differs from admitted copy')
            launch = vmm.read_json(WORK / 'receipts' / (name + '.json'))
            require(launch['exit'] == 0 and abs(row['wallMs'] - launch['duration_seconds'] * 1000) < 1e-7,
                    'external lifetime or launcher exit differs')
            measured = helpers.time_metrics((WORK / row['nativeTime']['path']).read_bytes())
            require(all(row[k] == v for k, v in measured.items()), 'native time metrics differ')
            retirement = vmm.read_json(WORK / 'receipts' / (name + '.retirement.json'))
            require(retirement['rootRemoved'] and retirement['successfulRawReceiptRetained'] and
                    not retirement['insideTimedRegion'] and not Path(retirement['root']).exists(), 'clone retirement incomplete')
            rows.append(row)
    rows.sort(key=lambda x: x['sequence'])
    benchmark.verify_complete(rows)
    require(not list((WORK / 'active-roots').iterdir()), 'residual invocation roots')
    templates = vmm.read_json(WORK / 'receipts/templates.json')
    for route in ('native', 'vmm'):
        require(benchmark.root_fingerprint(WORK / 'templates' / route) == templates[route]['fileMetadata'], 'template changed')
        require(not (WORK / 'templates' / route / '.hanlin-benchmark-used').exists() and
                not (WORK / 'templates' / route / '.preboot_snapshot').exists(), 'prepared template used as runtime root')
    binaries = vmm.read_json(WORK / 'receipts/executed-binary-identities.json')
    for binary in binaries.values():
        require(sha(Path(binary['path'])) == binary['sha256'] and Path(binary['path']).stat().st_size == binary['bytes'], 'closed binary changed')
    require(summary['vmmLinkProof']['binary_sha256'] == binaries['vmm']['sha256'] and
            summary['vmmLinkProof']['status'] == 'VERIFIED_SCOPED_ABSENCE', 'wrong link proof binding')
    require(vmm.read_json(WORK / 'vmm-consumer/receipts/candidate-consumed-identity.json') == summary['vmmConsumedIdentity'],
            'consumed identity copy differs')
    for name, key in (('vmm-link.map', 'link_map_sha256'), ('vmm-symbols.json', 'symbols_sha256'), ('vmm-libraries.json', 'libraries_sha256')):
        require(sha(WORK / 'vmm-consumer/receipts' / name) == summary['vmmLinkProof'][key], 'link proof raw artifact changed')
    intake_path = WORK / 'intake/runtime-benchmark-evidence.json'
    require(sha(intake_path) == INTAKE_SHA, 'closed collector output changed')
    intake = vmm.read_json(intake_path)
    require(intake['status'] == 'MEASUREMENTS_COMPLETE' and intake['comparisons'] == [] and not intake['eligibleToChangeRouting'] and
            len(intake['rows']) == 2 and all(x['status'] == 'MEASURED' and x['warmupCount'] == 5 and x['timedCount'] == 30 and
            not x['physicalDeviceEvidence'] for x in intake['rows']), 'collector status/scope mismatch')
    watchdogs, samples, known = [], [], {}
    for path in (WORK / 'receipts').glob('*-resource-summary.json'):
        record = vmm.read_json(path)
        require(record['thread_closed'] and record['reason'] is None and record['samples'] > 0, 'watchdog not closed')
        raw = path.with_name(path.name.replace('-resource-summary.json', '-resources.jsonl'))
        require(sha(raw) == record['samples_sha256'], 'watchdog raw samples changed')
        observations = [collector._json(line, 'closed resource observation') for line in raw.read_text().splitlines()]
        require(sum('group_rss_bytes' in x for x in observations) == record['samples'], 'resource sample count differs')
        samples += observations; watchdogs.append(record)
        for value in list(record['known_descendants'].values()) + ([record['owned_identity']] if record['owned_identity'] else []):
            known[(value['pid'], value['started'])] = value
    require(len(watchdogs) == 71, 'exactly one build and70 measured watchdogs required')
    current = vmm.processes()
    remaining = [value for (pid, start), value in known.items() if pid in current and current[pid]['started'] == start]
    require(not remaining, 'matching owned process remains')
    conditions = [vmm.read_json(p) for p in sorted((WORK / 'receipts/conditions').glob('*.json'))]
    require(len(conditions) == 35, 'missing pair conditions')
    result = {'schema': 1, 'status': 'CLOSED_ORIGINAL_HOST_COMPARISON_VERIFIED', 'at': datetime.datetime.now(datetime.timezone.utc).isoformat(),
        'executedSourceCommit': HEAD, 'summarySHA256': SUMMARY_SHA, 'intakeSHA256': INTAKE_SHA,
        'rawSuccessfulInvocations': 70, 'warmupsPerRoute': 5, 'timedPerRoute': 30, 'hostConditionSnapshots': len(conditions),
        'rawNativeLabels': sorted({x['originalReceipt']['upstream_revision'] for x in rows if x['engine'] == 'native'}),
        'rawVMMLabels': sorted({x['originalReceipt']['upstream_revision'] for x in rows if x['engine'] == 'vmm'}),
        'nativeBindingSHA256': sha(WORK / 'receipts/native-harness-label-binding.json'), 'binaryIdentities': binaries,
        'sourceFilesSHA256': summary['sourceFilesSHA256'], 'allRawArtifactsRehashed': True,
        'watchdogsClosed': len(watchdogs), 'rawResourceSamples': len(samples), 'ownedIdentityCount': len(known),
        'remainingExactOwnedIdentities': remaining, 'ownedIdentityObservation': list(known.values()),
        'maxObservedGroupRSSBytes': max(x.get('group_rss_bytes', 0) for x in samples),
        'maxObservedAllocatedBytes': max(x.get('owned_allocated_bytes', 0) for x in samples),
        'minimumObservedFreeDiskBytes': min(x['free_disk_bytes'] for x in samples if 'free_disk_bytes' in x),
        'minimumObservedMemoryFreePercent': min(x['memory_pressure']['free_percent'] for x in samples if 'memory_pressure' in x),
        'successfulRootsRetired': 70, 'remainingActiveRoots': [], 'preparedTemplatesRetained': templates,
        'sparseImageContentHashesComputed': False, 'energy': 'UNAVAILABLE', 'thermal': 'UNAVAILABLE in all35 raw pmset snapshots',
        'formalComparisons': [], 'eligibleToChangeRouting': False, 'physicalDeviceAcceptance': False,
        'newNativeExecutionByThisAuditor': False, 'newCollectorRunByThisAuditor': False}
    return result, summary, templates


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--close', action='store_true')
    args = parser.parse_args()
    audit, summary, templates = inspect()
    if not args.close:
        print(json.dumps(audit, sort_keys=True)); return
    require(git(SOURCE, 'rev-parse', 'HEAD').decode().strip() == HEAD and not git(SOURCE, 'status', '--porcelain').strip(), 'closure source not pristine exact execution HEAD')
    result_dir = DOCS / 'result'
    require(not result_dir.exists(), 'closure already exists')
    result_dir.mkdir()
    (result_dir / '.gitattributes').write_text('* -text\n')
    for name in ('receipts', 'intake', 'vmm-consumer/receipts'):
        for path in sorted((WORK / name).rglob('*')):
            if path.is_file():
                copy_exact(path, result_dir / 'campaign' / path.relative_to(WORK))
    for name in ('spec.json', 'benchmark-intake.json', 'guest-argument-contract.json', 'workload.sh', 'expected.txt',
                 'vmm-consumer/Package.swift', 'vmm-consumer/Package.resolved'):
        copy_exact(WORK / name, result_dir / 'campaign' / name)
    for name in ('dispatch_guard.py', 'preflight-r1.json', 'preflight-r1.stdout', 'preflight-r1.stderr',
                 'preflight-live-r1.json', 'peer-review.json', 'dispatch-command.json',
                 'sentinel-job-result.json', 'single-progress-observation.json',
                 'prior-rootfs-provenance.json', 'prior-rootfs-provenance-origin.json'):
        copy_exact(QUAL / name, result_dir / 'qualification' / name)
    for name in ('Package.swift', 'Package.resolved', 'candidate-spec.json', 'receipts/candidate-consumed-identity.json',
                 'Sources/HanlinLinuxUpstreamPOC/main.swift'):
        copy_exact(WORK / 'native-retained' / name, result_dir / 'native-source-binding' / name)
    write(result_dir / 'offline-closeout.json', audit)
    copy_exact(Path(__file__), result_dir / 'close_campaign.py')
    copy_exact(QUAL / 'RESULT.md', DOCS / 'RESULT.md')
    private_inputs = json.loads((PRIOR_VMM / 'private-inputs-closure.json').read_text())
    payloads = {}
    def payload(name, path):
        require(name not in payloads and not PurePosixPath(name).is_absolute() and '..' not in PurePosixPath(name).parts,
                'duplicate/unsafe private archive member')
        require(path.is_file() and not path.is_symlink() and path.stat().st_size < 128 * 1024 ** 2, 'unbounded/nonregular archive payload')
        payloads[name] = path
    for path in sorted(result_dir.rglob('*')):
        if path.is_file(): payload('evidence/' + str(path.relative_to(result_dir)), path)
    payload('RESULT.md', DOCS / 'RESULT.md')
    for name in summary['sourceFilesSHA256']:
        payload('controller/' + name, SOURCE / name)
    payload('controller/benchmark-spec.json', DOCS / 'spec.json')
    for route, value in audit['binaryIdentities'].items():
        payload('binaries/' + route + '/' + Path(value['path']).name, Path(value['path']))
    vmm_spec = json.loads((PRIOR_VMM / 'vmm-spec.json').read_text())
    for name, item in vmm_spec['upstream']['assets'].items():
        path = Path(item['source_path']); require(sha(path) == item['sha256'], 'framework changed before closure')
        payload('inputs/' + name + '.xcframework.zip', path)
    payload('inputs/alpine-minirootfs-3.25.0-aarch64.tar.gz', WORK / 'inputs/alpine-minirootfs-3.25.0-aarch64.tar.gz')
    for item in private_inputs['files']:
        path = Path(item['path'])
        require(path.stat().st_size == item['sizeBytes'] and sha(path) == item['sha256'], 'qualified Alpine input changed')
        payload('qualified/' + str(path.relative_to(PRIOR_VMM)), path)
    prior_rootfs = json.loads((QUAL / 'prior-rootfs-provenance-origin.json').read_text())
    require(prior_rootfs['priorArchiveSHA256'] == '5f9d0c37ce93c9834abe6104ec456eb4679a0cc6d44a48613293fc0363338337' and
            sha(QUAL / 'prior-rootfs-provenance.json') == prior_rootfs['sha256'], 'prior rootfs provenance binding changed')
    payload('qualified/prior-rootfs-provenance.json', QUAL / 'prior-rootfs-provenance.json')
    checkout = WORK / 'vmm-consumer/build/checkouts/SwiptermKit'
    require(git(checkout, 'rev-parse', 'HEAD').decode().strip() == '12384d711b95fce50da5ec43acba78e3be45c0b6' and
            not git(checkout, 'status', '--porcelain').strip(), 'consumed original checkout changed')
    tree = []
    for entry in git(checkout, 'ls-tree', '-rz', 'HEAD').split(b'\0'):
        if not entry: continue
        metadata, rawname = entry.split(b'\t', 1); mode, kind, object_id = metadata.decode().split()
        name = rawname.decode(); tree.append({'path': name, 'mode': mode, 'kind': kind, 'gitObject': object_id})
        if mode in ('100644', '100755'):
            payload('consumed-upstream-source/' + name, checkout / name)
        else:
            raise RuntimeError('Explicit source archive handling required for ' + mode + ' ' + name)
    write(result_dir / 'consumed-source-tree.json', {'revision': '12384d711b95fce50da5ec43acba78e3be45c0b6', 'entries': tree})
    payload('evidence/consumed-source-tree.json', result_dir / 'consumed-source-tree.json')
    index = {'schema': 1, 'scope': 'Private immutable benchmark evidence; no redistribution/license approval',
        'executedController': HEAD, 'summarySHA256': SUMMARY_SHA,
        'excludedRetainedSparseImages': {route: {'path': str(WORK / 'templates' / route), 'metadata': value,
            'reason': '64GiB logical sparse prepared template; contents not hashed or archived; original inputs/import receipts retained'}
            for route, value in templates.items()},
        'files': [{'path': name, 'bytes': path.stat().st_size, 'sha256': sha(path)} for name, path in sorted(payloads.items())]}
    require(len(index['files']) < 3000 and sum(x['bytes'] for x in index['files']) < 256 * 1024 ** 2, 'private payload budget exceeded')
    index_bytes = (json.dumps(index, indent=2, sort_keys=True) + '\n').encode()
    archive = QUAL / 'benchmark-0804-r1-closed.zip'
    with zipfile.ZipFile(archive, 'x', compression=zipfile.ZIP_DEFLATED, compresslevel=1) as z:
        for name, path in sorted(payloads.items()):
            z.write(path, name, compress_type=zipfile.ZIP_STORED if path.suffix in ('.zip', '.gz', '.apk') else zipfile.ZIP_DEFLATED)
        z.writestr('PRIVATE-MANIFEST.json', index_bytes)
    with zipfile.ZipFile(archive) as z:
        require(set(z.namelist()) == set(payloads) | {'PRIVATE-MANIFEST.json'}, 'private archive members differ')
        for item in index['files']:
            h = hashlib.sha256(); count = 0
            with z.open(item['path']) as file:
                for chunk in iter(lambda: file.read(1024 * 1024), b''):
                    h.update(chunk); count += len(chunk)
            require(count == item['bytes'] and h.hexdigest() == item['sha256'], 'archive digest/CRC readback failed')
    archive.chmod(0o444)
    archive_result = {'schema': 1, 'status': 'PRIVATE_ZIP_CLOSED_AND_VERIFIED_NO_UPLOAD', 'path': str(archive),
        'bytes': archive.stat().st_size, 'sha256': sha(archive), 'payloadCount': len(index['files']),
        'uncompressedPayloadBytes': sum(x['bytes'] for x in index['files']),
        'privateManifestSHA256': hashlib.sha256(index_bytes).hexdigest(), 'allPayloadHashesAndZIPCRCVerified': True,
        'distributionAllowed': False, 'archiveServiceInvoked': False, 'sourceCommit': HEAD}
    write(result_dir / 'private-archive.json', archive_result)
    manifest = {'schema': 1, 'scope': 'Actual one-campaign host evidence; no physical/routing/distribution acceptance',
        'executedControllerCommit': HEAD, 'files': [{'path': str(p.relative_to(SOURCE)), 'bytes': p.stat().st_size, 'sha256': sha(p)}
            for p in sorted([DOCS / 'RESULT.md'] + [p for p in result_dir.rglob('*') if p.is_file()])]}
    write(DOCS / 'result-manifest.json', manifest)
    print(json.dumps({'archive': archive_result, 'gitEvidencePayloads': len(manifest['files']),
        'gitEvidenceBytes': sum(x['bytes'] for x in manifest['files']),
        'resultManifestSHA256': sha(DOCS / 'result-manifest.json'), 'offlineAuditSHA256': sha(result_dir / 'offline-closeout.json'),
        'resultSHA256': sha(DOCS / 'RESULT.md')}, sort_keys=True))


if __name__ == '__main__':
    main()
