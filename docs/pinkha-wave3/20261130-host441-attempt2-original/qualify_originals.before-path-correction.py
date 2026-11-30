#!/usr/bin/env python3
"""Offline original-evidence qualification; no Host/test/native execution."""
from pathlib import Path
import ast
import hashlib
import json
import re

B = Path(__file__).resolve().parent
E = B / 'originals/app-split-evidence'
def meta(path):
    raw = path.read_bytes()
    return {'path': str(path), 'bytes': len(raw), 'sha256': hashlib.sha256(raw).hexdigest(),
            'gitBlob': hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest()}
def read(path):
    return json.loads(path.read_bytes())
def digest(value):
    return hashlib.sha256(json.dumps(value, sort_keys=True, separators=(',', ':')).encode()).hexdigest()

intake = read(B / 'intake.receipt.json')
assert intake['status'] == 'PASS_COMPLETE_ORIGINAL_CUSTODY'
assert len(intake['members']) == 449 and intake['expandedBytes'] == 272477227
assert intake['archive']['bytes'] == 234618057
assert intake['archive']['sha256'] == 'c3d74f42f5cd110ffb083b73b5656a8b47c36b6997c869c9eab398a784f6ce8d'
for row in intake['retained']:
    actual = meta(Path(row['localPath']))
    assert all(actual[k] == row[k] for k in ('bytes', 'sha256', 'gitBlob'))

receipt = read(E / 'composition-restore.receipt.json')
commands = receipt['commands']
assert receipt['status'] == 'FAIL' and receipt['phase'] == 'restore'
assert len(commands) == receipt['directOwnerCalls'] == receipt['totalDirectOwnerCalls'] == 42
assert receipt['maximumDirectOwnerCalls'] == 60 and receipt['originalPerOwnerCallCap'] == 80
assert receipt['allKnownGroupsClosed'] and receipt['witnessedDescendantsClosed']
assert receipt['unobservedDescendantClosureClaimed'] is False
assert all(c['closed'] is True and c['signals'] == [] for c in commands)
assert all(c['exitCode'] == 0 for c in commands[:-1]) and commands[-1]['exitCode'] == 1
failure = (E / 'composition-restore-original-host-refreshed-complete-native-export.log').read_bytes()
assert failure == b"Hanlin native artifacts: NativeScript launcher has not received Hanlin's original wrapper\n"
assert commands[-1]['original']['bytes'] == len(failure) == 90
assert commands[-1]['original']['sha256'] == hashlib.sha256(failure).hexdigest()
host = commands[-2]
assert host['argv'] == ['bash', 'Scripts/Runtime/prepare-runtime-host-sdk-mini-composition.sh']
assert host['timeoutSeconds'] == 3600 and host['exitCode'] == 0
assert host['pid'] == host['pgid'] == 6838
closure = host['descendantClosure']
assert closure['closed'] is True and closure['failures'] == [] and closure['traceDescriptorClosed'] is True
assert closure['processRecordAccounting'] == {
    'closedPIDsReprobedForAccounting': False, 'closedRecordsEvicted': False,
    'cumulativeLimit': 2048, 'retainedOwned': 102, 'retainedProvisional': 0,
    'retainedTotal': 102, 'unclosedLimit': 512, 'unclosedOwned': 0,
    'unclosedTotal': 0, 'unresolvedProvisional': 0}
assert all(p['closed'] is True and p['signals'] == [] for p in closure['processes'])
assert closure['unadmittedObservations'] == []
trace = meta(E / 'composition-restore-current-original-host191.descendants.jsonl')
assert trace['bytes'] == closure['traceBytes'] == 118938

proof_source = B.parents[2] / 'companion_host_refresh1/originals/Scripts/Runtime/host_test_proof_sdk_mini.py'
source = proof_source.read_text()
assert hashlib.sha256(source.encode()).hexdigest() == '3f268aab18d79c80fbe14dc7f6c3251700bffeb7d4abe32a1fc8c0d4f28c7593'
node = next(n for n in ast.parse(source).body if isinstance(n, ast.FunctionDef) and n.name == 'summary')
pure = ast.get_source_segment(source, node)
namespace = {'re': re}
exec(compile(pure, str(proof_source) + ':original-summary-only', 'exec'), namespace)
host_evidence = read(E / 'host-test-evidence.json')
assert host_evidence['schemaVersion'] == 2 and host_evidence['cohort'] == 'sdk-mini-191-v1'
assert host_evidence['status'] == 'EXECUTED_PASS' and host_evidence['executedCurrentHostTests'] is True
cohorts = {}
for key, name, count in [('host', 'host-tests-current.log', 191),
                         ('lifecycle', 'package-lifecycle.log', 7),
                         ('relocatedCLI', 'miniapp-cli-relocation.log', 1)]:
    ref = host_evidence['currentLogs'][name]
    raw = (E / name).read_bytes()
    assert len(raw) == ref['bytes'] and hashlib.sha256(raw).hexdigest() == ref['sha256']
    actual = namespace['summary'](raw.decode(), count)
    assert actual == host_evidence['results'][key]
    cohorts[key] = {'status': 'EXECUTED_PASS', 'counts': actual['counts'], 'rawLog': meta(E / name)}
binding = host_evidence['currentSourceBinding']
assert binding['sourceCommit'] == '441b0cb4ca01e4bbd4db477cb5ca9e68a514f868'
assert binding['sourceTree'] == '07ef07fb106c7f17ecdccf4c70ba9c7dcc8c4c51'
assert binding['runID'] == '46464161362' and binding['runAttempt'] == '2'
assert len(binding['sourceInputs']) == 151 and digest(binding['sourceInputs']) == binding['inputSHA256']
metadata = read(B / 'originals/runtime-host/host-metadata.json')
assert metadata['hostTests'] == 'EXECUTED_PASS' and metadata['tests'] == metadata['jitlessArchiveSmoke'] == 'passed'
assert metadata['hostTestEvidence']['sha256'] == meta(E / 'host-test-evidence.json')['sha256']
archive = next(r for r in intake['members'] if r['path'] == 'runtime-host/RuntimeHostResources.zip')
assert archive['sha256'] == metadata['archiveSha256'] == 'a443719925fc6089eb9b81b5d338d3d2cbb07e21b688032b41d7a1eb4a214cf7'
assert archive['bytes'] == 81951109 and archive['wholeCRCAndSHARead']
manifest = read(B / 'packed-host-originals/MiniAppSDK/miniapp-sdk.json')
assert len(manifest['sourceInputs']) == 404
assert hashlib.sha256(json.dumps(manifest['sourceInputs'], ensure_ascii=False, separators=(',', ':')).encode()).hexdigest() == manifest['inputSHA256']
assert manifest['inputSHA256'] == '0e93d8c8de9a684e9d3e65abf471b48616ece3c1193369a8f40a616d78807363'
platform = next(r for r in manifest['sourceInputs'] if r['path'] == 'AI_HLY/Downstream/ScriptingPlatform/HanlinScriptingPlatform.swift')
assert platform['sha256'] == '62b284f1c6d9b84b9b98c18847bd3d05c7e45d7f8ba530bb3d37822dc3aa1721'
assert all('metadata-generator' not in r['path'] for r in manifest['sourceInputs'])
catalog = read(E / 'prepared-native/native-artifacts.json')
assert meta(E / 'prepared-native/native-artifacts.json')['sha256'] == 'add212d25fd778de3fa12d9293baa1ea2e0505cd61167bb8e7d9755ade9625d7'
records = [r for r in catalog['artifacts'] + catalog['supportArtifacts'] if r['target'] != 'HanlinNodeHostSupport']
assert len(records) == 19
expected_paths = {name: r['checksum'] for r in records for name in
                  ([r['installPath']] if r['kind'] == 'xcframework' else r['installPaths'])}
partial = read(E / 'host-refresh/native-nineteen-install.original.json')
assert partial['paths'] == expected_paths and partial['releaseTag'] == catalog['releaseTag']
compiler = read(E / 'host-refresh/native-compiler-identities.original.json')
assert len(compiler['rows']) == 2 and {r['target'] for r in compiler['rows']} == {'ExpoUI', 'ExpoAsset'}
assert all(r['literalProducerXcode'] == 'Xcode 27.2\nBuild version 27B52' and r['swiftInterfaceMembers'] == [] for r in compiler['rows'])
workflow = read(E / 'sdk-mini-composition-workflow-outcomes.json')
result = {
    'schema': 'host441-attempt2-original-qualification-v1',
    'status': 'PASS_ORIGINAL_CUSTODY_AND_DISTINCT_ACCEPTANCE_SCOPES',
    'workflowConclusion': 'FAILURE', 'preparationAggregate': 'FAIL',
    'sourceCommit': binding['sourceCommit'], 'sourceTree': binding['sourceTree'],
    'runID': 46464161362, 'runAttempt': 2, 'jobID': 142022329360, 'artifactID': 15402863731,
    'intake': meta(B / 'intake.receipt.json'), 'library': read(B / 'library-custody.json'),
    'originalFailure': {'text': failure.decode(), 'rawLog': meta(E / 'composition-restore-original-host-refreshed-complete-native-export.log'),
                        'command': commands[-1], 'actualLauncherBytesRetained': False},
    'originalRestoreReceipt': meta(E / 'composition-restore.receipt.json'),
    'closedDirectCommands': 42, 'all42SignalsEmpty': True,
    'hostCommand': {'raw': meta(E / 'composition-restore-current-original-host191.command.json'),
                    'elapsedSeconds': host['finishedUnix'] - host['startedUnix'], 'exitCode': 0,
                    'directAndWitnessedClosure': True, 'witnessedProcessRecords': 102,
                    'retainedEventCount': closure['events'], 'signals': []},
    'cohorts': cohorts, 'packedProbe': 'EXECUTED_PASS_ORIGINAL_COMMAND',
    'hostEvidence': meta(E / 'host-test-evidence.json'), 'hostMetadata': meta(B / 'originals/runtime-host/host-metadata.json'),
    'originalHostArchive': archive, 'hostSourceInputCount': 151,
    'hostSourceInputSHA256': binding['inputSHA256'], 'actualRuntime': host_evidence['runtime'],
    'sdkSourceInputCount': 404, 'sdkInputSHA256': manifest['inputSHA256'],
    'sdkManifest': {**meta(B / 'packed-host-originals/MiniAppSDK/miniapp-sdk.json'), 'gitObjectStatus': 'COMPUTED_ONLY_ARCHIVE_CUSTODY'},
    'nineteenArchives': [{'target': r['target'], 'bytes': r['bytes'], 'sha256': r['checksum']} for r in records],
    'nativeInstallBeforeHost': 'EXECUTED_PASS_ORIGINAL_INSTALLER',
    'nativePhysicalAfterHostFullEquality': 'NOT_QUALIFIED_WRAPPER_EXPORT_REFUSED',
    'newFullCatalog': None, 'newPublishedHostSupportArchive': None,
    'fiveReuseInThisRun': 'SKIPPED', 'pairedBuild': 'NOT_RUN', 'companionProduct': None,
    'overwriteExplanation': 'Source-supported ordering: original install-tooling missing-receipt npm ci follows the19 installer; actual npm installation is printed. Exact overwritten launcher bytes were not retained.',
    'sourceCorrectionDirection': 'Fresh original19 install followed by explicit reauthentication/restoration of this genuine441 Host/proof/documents, with exact wrapper/upstream source checks before the unchanged exporter; no accepted199 replay.',
    'newBehavioralTestsExecutedByQualification': 0, 'nativeOrSwiftCommandsExecutedByQualification': 0,
    'originalPureParserUsed': {'name': 'summary', 'source': meta(proof_source), 'bodySHA256': hashlib.sha256(pure.encode()).hexdigest()},
    'limits': 'All original workflow/owner/2048-retained/512-open and custody limits remain unchanged.'}
raw = (json.dumps(result, indent=2) + '\n').encode()
(B / 'qualification.json').open('xb').write(raw)
print(json.dumps({'status': result['status'], 'workflow': result['workflowConclusion'],
                  'host191': 191, 'lifecycle7': 7, 'cli1': 1, 'qualified': meta(B / 'qualification.json')}))
