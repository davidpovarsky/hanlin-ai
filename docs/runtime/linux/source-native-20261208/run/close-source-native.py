"""Freeze closed native source receipts and a self-contained, private archive."""
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import zipfile

ROOT = Path('/Users/m1/builds/hanlin-linux-native-ci3-ff770f81')
CONTROL = Path('/Users/m1/builds/hanlin-linux-native-continuation-source-ff770f81')
OUT = ROOT / 'evidence/native-r2'
REPO_EVIDENCE = CONTROL / 'docs/runtime/linux/source-native-20261208'
CLOSED = ROOT / 'closed'
REPO_EVIDENCE.mkdir(parents=True, exist_ok=False)
CLOSED.mkdir(exist_ok=False)


def sha(path):
    h = hashlib.sha256()
    with path.open('rb') as stream:
        while chunk := stream.read(1024 * 1024):
            h.update(chunk)
    return {'sizeBytes': path.stat().st_size, 'sha256': h.hexdigest()}


def write(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + '\n')


outcome = json.loads((ROOT / 'outcome-r2.json').read_text())
receipt = json.loads((OUT / 'receipt.json').read_text())
functional = json.loads((OUT / 'functional/summary.json').read_text())
comparison = json.loads((ROOT / 'comparison/local-native-artifact-comparison.json').read_text())
assert outcome['status'] == 'BUILT_AND_FUNCTIONALLY_EXECUTED' and receipt['status'] == 'BUILT' and functional['status'] == 'PASS'
assert len(functional['checks']) == 12 and all(row['status'] == 'passed' for row in functional['checks'])
assert subprocess.check_output(['git', 'status', '--porcelain', '--untracked-files=no'], cwd=ROOT / 'source', text=True) == ''
observations = [row for command in outcome['commands'] for row in command['observations']]
summary = {
    'schemaVersion': 1, 'status': 'EXECUTED_PASS', 'scope': 'original0801 source native build and one canonical macOS functional execution',
    'sourceProducerRevision': receipt['sourceRevision'], 'baselinePackageRevision': '3ddefa0506f162e45c7191497f959726c9530334',
    'baselineRelease': '2026.1208.0801', 'current0802SourceAcceptance': False,
    'sourceControllerRevision': outcome['commands'][0]['argv'][1] and '3bea92bb8144bb08c603c5c5d6186ec94e2b2cc9',
    'execution': receipt['execution'], 'originalLinuxOrigin': receipt['originExecution'],
    'startedAt': outcome['startedAt'], 'completedAt': outcome['completedAt'], 'totalSeconds': outcome['durationSeconds'],
    'originalNativeProducerCommand': receipt['producerCommand'],
    'nativeProducerSeconds': next(row['durationSeconds'] for row in outcome['commands'] if row['label'] == 'original-native-producer'),
    'consumerBuildSeconds': functional['swiftBuild']['duration_seconds'], 'nativeExecutionSeconds': functional['runtime']['duration_seconds'],
    'canonicalCheckCount': 12, 'checks': [row['check'] for row in functional['checks']],
    'outputs': receipt['outputs'], 'sourceBuildReceipt': sha(OUT / 'receipt.json'),
    'functionalReceipt': sha(OUT / 'functional/summary.json'), 'executedBinary': functional['executedBinary'],
    'canonicalHarness': functional['canonicalHarness'], 'canonicalRunner': functional['canonicalRunner'],
    'goRootSourceArchives': receipt['goModuleSourceCount'], 'goBootstrapSourceArchives': len(receipt['bootstrapTools']['modules']),
    'generatedArmTables': len(receipt['aarchmrsGenerated']['generated']),
    'sourceProvenance': 'Original unmodified05619 producer, source-pinned CI3 Linux outputs, authenticated exact Go1.26.8 and Arm input; real hosted Linux stages plus separately identified local Apple continuation',
    'resourceSamples': {'count': len(observations), 'unavailable': sum('processObservationUnavailable' in r or 'resourceObservationUnavailable' in r for r in observations),
                        'maxOwnedAggregateRSSBytes': max(r.get('aggregateRSSBytes', 0) for r in observations),
                        'maxOwnedAllocatedStorageBytes': max(r.get('ownAllocatedStorageBytes', 0) for r in observations),
                        'minimumHostMemoryFreePercent': min(r.get('memoryFreePercent', 100) for r in observations),
                        'minimumHostFreeDiskBytes': min(r['freeDiskBytes'] for r in observations),
                        'scope': 'Sampled shared-host build/resource safety observations; not comparative engine performance or device energy'},
    'publishedArchivesIdentical': False, 'publishedArchiveEquality': receipt['publishedArchiveEquality'],
    'comparisonStatus': comparison['status'], 'comparisonReceipt': sha(ROOT / 'comparison/local-native-artifact-comparison.json'),
    'comparisonLimitation': 'Kernel runtime.c.o text/relocations and compact-unwind differ on all3 slices against both published0801 andCI2. LibSwipterm has LLVM bitcode/cmdline differences; original positional parser stops at000005.o section-layout mismatch. No non-DWARF equivalence or complete causal explanation is claimed.',
    'originalGitHubWorkflowPassed': False, 'byteReproducibilityVerified': False,
    'fullNativeAcceptanceVerified': False, 'physicalDeviceAcceptance': False, 'consumerIntegrationAcceptance': False,
    'licenseClearance': False, 'securityClearance': False, 'distributionAllowed': False,
    'runtimeRawGateWording': 'Unchanged canonical raw G1 text still says incomplete_physical_device_and_rebuild. This separately authenticated source-build receipt establishes execution; it does not rewrite the original raw runtime record or close other gates.',
    'archiveStatus': 'PREPARED_LOCALLY_FOR_ROOT_COORDINATED_UPLOAD; no independent upload or restore claim',
}
write(ROOT / 'closure-summary.json', summary)

manifest = {}


def add(path, name):
    if path.is_symlink():
        path = path.resolve(strict=True)
    if not path.is_file() or name in manifest or '..' in Path(name).parts:
        raise ValueError('Invalid closed archive member: ' + name)
    manifest[name] = {'path': path, **sha(path)}


for name in ('environment-r2.json', 'local-spec.json', 'local-spec-r2.json', 'outcome-r2.json', 'progress-r2.json',
             'toolchain-consumed-r2.json', 'signatures-r2.json', 'closure-summary.json', 'execute-local-ci3.py',
             'check-launcher-ownership.py', 'launcher-ownership-check.json', 'compare-local-source-artifacts.py',
             'comparison-execution.json', 'comparison.stdout', 'comparison.stderr', 'go-local-ci3-license-binding.json',
             'bind_local_go_license_sources.py', 'close-source-native.py'):
    add(ROOT / name, 'run/' + name)
for folder, prefix in ((OUT, 'native'), (ROOT / 'evidence/native/local-origin', 'initial-auth-only'),
                       (ROOT / 'comparison', 'comparison'), (ROOT / 'inspection', 'inspection')):
    for path in sorted(folder.rglob('*')):
        if path.is_file():
            add(path, prefix + '/' + str(path.relative_to(folder)))
for name in ('go1.26.8.darwin-arm64.tar.gz', 'receipt.json', 'download.stderr'):
    add(ROOT / 'toolchain' / name, 'toolchain/' + name)
for name in ('Scripts/Runtime/swipterm-source-poc.py', 'Scripts/Runtime/Tests/test_swipterm_local_continuation.py',
             'Scripts/Runtime/Tests/test_linux_source_poc.py', 'Scripts/Runtime/Tests/test_swipterm_source_smoke.py',
             'Scripts/Runtime/linux-poc/run_poc.py', 'Scripts/Runtime/linux-poc/candidate_identity.py',
             'Scripts/Runtime/linux-poc/Package.swift', 'Scripts/Runtime/linux-poc/Sources/HanlinLinuxUpstreamPOC/main.swift'):
    add(CONTROL / name, 'controller/' + name)
origin = Path('/Users/m1/builds/hanlin-linux-ci-ff770f81/run-48054994062')
for name, expected in (('guest-artifact.zip', '168962815c862e750a184c9cc1027afea77dfa037f8f6303f3ab109ab1e55aa1'),
                       ('kernel-artifact.zip', '8b9253289a70966e56dc20856ddcde92c5a7b7a02d62911c70919ee703cd9b3c')):
    assert sha(origin / name)['sha256'] == expected
    add(origin / name, 'origin-ci3/' + name)
for name in ('download-verification.json', 'github-artifacts.json'):
    add(origin / name, 'origin-ci3/' + name)
for name in ('.github/workflows/check-runtime-dependency-updates.yml', 'Scripts/Runtime/swipterm-source-poc.py'):
    target = CLOSED / 'origin-controls' / name
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_bytes(subprocess.check_output(['git', 'show', '8b216ed048007724a4cb7e9acf5a9ac0a92b2c70:' + name], cwd=CONTROL))
    add(target, 'origin-ci3/controls/' + name)
for item in comparison['inputs']['archives']:
    if item['kind'] == 'ci2':
        add(Path(item['path']), 'comparison-inputs/ci2/' + Path(item['path']).name)
for item in comparison['inputs']['publishedAR']:
    add(Path(item['path']), 'comparison-inputs/published0801/' + item['library'] + '/' + item['platform'] + '.a')
ci2 = Path('/Users/m1/builds/hanlin-linux-ci-ff770f81/run-48047989349/native')
for name in ('receipt.json', 'toolchain.log'):
    add(ci2 / name, 'comparison-inputs/ci2/' + name)
add(Path('/Users/m1/builds/hanlin-linux-admission-ff770f81/docs/runtime/linux/integration-validation/source-ci2-framework-member-comparison.json'),
    'comparison-inputs/source-ci2-framework-member-comparison.json')

# Commit reviewable text; binary/source archives stay in the private closed bundle.
for name, item in manifest.items():
    if name.startswith(('toolchain/', 'comparison-inputs/', 'origin-ci3/')) or name.endswith(('.zip', '.gz', '.xz')):
        continue
    path = item['path']
    if path.stat().st_size > 4 * 1024**2:
        continue
    try:
        path.read_bytes().decode('utf-8')
    except UnicodeError:
        continue
    target = REPO_EVIDENCE / name
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(path, target)
    assert sha(target) == {key: item[key] for key in ('sizeBytes', 'sha256')}
file_manifest = {name: {key: item[key] for key in ('sizeBytes', 'sha256')} for name, item in manifest.items()}
write(REPO_EVIDENCE / 'closed-content-manifest.json', {'schemaVersion': 1, 'members': file_manifest,
      'scope': 'Full closed binary/source ZIP contents; text subset is committed. All CI3 Linux containers and native producer/Go/Arm/module sources retained; no live cache or guest disk.'})
archive = CLOSED / 'closed-source-native-ci3-20261208T131525Z.zip'
with zipfile.ZipFile(archive, 'x', compression=zipfile.ZIP_DEFLATED, compresslevel=1, allowZip64=True) as bundle:
    for name, item in manifest.items():
        method = zipfile.ZIP_STORED if name.endswith(('.zip', '.gz', '.xz')) else zipfile.ZIP_DEFLATED
        bundle.write(item['path'], 'closed-source-native-ci3/' + name, compress_type=method, compresslevel=1)
    bundle.write(REPO_EVIDENCE / 'closed-content-manifest.json', 'closed-source-native-ci3/closed-content-manifest.json')
with zipfile.ZipFile(archive) as bundle:
    assert bundle.testzip() is None
    assert len(bundle.namelist()) == len(manifest) + 1
    for name, expected in file_manifest.items():
        h = hashlib.sha256()
        with bundle.open('closed-source-native-ci3/' + name) as stream:
            while chunk := stream.read(1024 * 1024):
                h.update(chunk)
        assert h.hexdigest() == expected['sha256']
receipt = {'status': 'CLOSED_LOCAL_ARCHIVE_ALL_MEMBERS_VERIFIED', 'path': str(archive), **sha(archive),
           'memberCount': len(manifest) + 1, 'expandedBytes': sum(item['sizeBytes'] for item in manifest.values()),
           'contentManifest': sha(REPO_EVIDENCE / 'closed-content-manifest.json'), 'completedAt': datetime.now(timezone.utc).isoformat(),
           'remoteUploadVerified': False, 'remoteRestoreVerified': False, 'uploadOwner': '/root'}
write(CLOSED / 'archive-preparation.json', receipt)
write(REPO_EVIDENCE / 'archive-preparation.json', receipt)
print(json.dumps({'archive': receipt, 'summarySHA256': sha(ROOT / 'closure-summary.json')['sha256'],
                  'textEvidenceFiles': len([p for p in REPO_EVIDENCE.rglob('*') if p.is_file()])}))
