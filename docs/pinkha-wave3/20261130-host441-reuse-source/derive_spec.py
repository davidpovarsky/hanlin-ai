import copy
import hashlib
import json
from pathlib import Path

B = Path(__file__).resolve().parent
BASE = B.parent
ACTUAL = BASE / 'companion_host441_run46464161362/attempt2'
before = (B / 'before/spec.json').read_bytes()
value = json.loads(before)
assert before == (json.dumps(value, ensure_ascii=False, indent=2) + '\n').encode()
previous = copy.deepcopy(value)
operations = []


def identity(raw):
    return {'bytes': len(raw), 'sha256': hashlib.sha256(raw).hexdigest(),
            'gitBlob': hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest()}


def ref(path):
    return identity(Path(path).read_bytes())


def replace(path, after):
    parent = value
    for key in path[:-1]:
        parent = parent[key]
    key = path[-1]
    exists = key in parent
    if exists and parent[key] == after:
        return
    operations.append({'path': path, 'beforePresent': exists, 'before': copy.deepcopy(parent.get(key)),
                       'after': copy.deepcopy(after), 'parentKeyOrderBefore': list(parent)})
    parent[key] = after
    operations[-1]['parentKeyOrderAfter'] = list(parent)


intake = json.loads((ACTUAL / 'intake.receipt.json').read_bytes())
packed = json.loads((ACTUAL / 'packed-source-custody.receipt.json').read_bytes())
qualified = json.loads((ACTUAL / 'qualification.json').read_bytes())
assert intake['status'] == 'PASS_COMPLETE_ORIGINAL_CUSTODY'
assert qualified['workflowConclusion'] == 'FAILURE' and qualified['closedDirectCommands'] == 42
assert packed['status'] == 'PASS_SELECTED_PACKED_ORIGINALS'
selected_names = [
    'app-split-evidence/composition-restore.receipt.json',
    'app-split-evidence/composition-restore-current-original-host191.command.json',
    'app-split-evidence/composition-restore-current-original-host191.log',
    'app-split-evidence/composition-restore-current-original-host191.descendants.jsonl',
    'app-split-evidence/composition-restore-original-host-refreshed-complete-native-export.command.json',
    'app-split-evidence/composition-restore-original-host-refreshed-complete-native-export.log',
    'app-split-evidence/host-test-evidence.json', 'app-split-evidence/host-tests-current.log',
    'app-split-evidence/package-lifecycle.log', 'app-split-evidence/miniapp-cli-relocation.log',
    'app-split-evidence/sdk-mini-composition-workflow-outcomes.json',
    'runtime-host/RuntimeHostResources.zip', 'runtime-host/host-metadata.json', 'runtime-host/runtime-host.sha256',
]
members = {row['path']: row for row in intake['members']}
assert len(members) == len(intake['members']) == 449
member_pins = {name: {key: members[name][key] for key in ('bytes', 'sha256')} for name in selected_names}
assert sum(pin['bytes'] for pin in member_pins.values()) < 128 * 1024**2
for name in selected_names:
    if name not in ('runtime-host/RuntimeHostResources.zip', 'runtime-host/runtime-host.sha256'):
        p = ACTUAL / 'originals' / name
        assert {k: ref(p)[k] for k in ('bytes', 'sha256')} == member_pins[name]
    else:
        assert members[name]['wholeCRCAndSHARead'] is True
packed_pins = {row['path']: row for row in packed['selected']}
documents = {}
for name in value['generatedEffectiveInputs']['preparedDocumentationPaths']:
    row = packed_pins['MiniAppSDK/' + name]
    assert row['mode'] == 0o100644
    documents[name] = {**{key: row[key] for key in ('bytes', 'sha256', 'gitBlob')}, 'mode': '100644'}
origin = {
    'repository': 'davidpovarsky/hanlin-ai', 'runID': '46464161362', 'runAttempt': '2',
    'jobID': 142022329360, 'workflowID': 419196373,
    'sourceCommit': '441b0cb4ca01e4bbd4db477cb5ca9e68a514f868',
    'sourceTree': '07ef07fb106c7f17ecdccf4c70ba9c7dcc8c4c51',
    'parent': '48a0f040c6fa9c63c6c81946dee8586da55b3339',
    'overall': 'FAIL', 'host': 'EXECUTED_PASS', 'paired': 'NOT_RUN',
}
host = {
    'schema': 'hanlin-original-host441-reuse-v1', 'status': 'ACTUAL_ORIGINAL_BOUND_CURRENT_REUSE_NOT_RUN',
    'origin': origin,
    'artifact': {'id': 15402863731, 'name': 'app-split-46464161362',
        'bytes': 234618057, 'sha256': 'c3d74f42f5cd110ffb083b73b5656a8b47c36b6997c869c9eab398a784f6ce8d',
        'inventory': {'members': 449, 'uncompressedBytes': 272477227,
            'canonicalFormat': 'UTF8_JSON_SORTED_KEYS_COMPACT_NO_NEWLINE',
            'sha256': hashlib.sha256(json.dumps(intake['members'], sort_keys=True, separators=(',', ':')).encode()).hexdigest()}},
    'hostArchive': member_pins['runtime-host/RuntimeHostResources.zip'],
    'originalMemberPins': member_pins,
    'sdkManifest': {key: packed_pins['MiniAppSDK/miniapp-sdk.json'][key] for key in ('bytes', 'sha256')},
    'packedDocumentPins': documents,
    'sourceInputCount': 151, 'sourceInputSHA256': qualified['hostSourceInputSHA256'],
    'sdkSourceInputCount': 404, 'sdkInputSHA256': qualified['sdkInputSHA256'],
    'counts': {'host': 191, 'lifecycle': 7, 'relocatedCLI': 1},
    'originalHostElapsedSeconds': qualified['hostCommand']['elapsedSeconds'],
    'originalHostMaximumSeconds': 3600,
    'originalHostDescendantAccounting': {
        'retainedOwned': 102, 'retainedProvisional': 0, 'retainedTotal': 102,
        'cumulativeLimit': 2048, 'unclosedLimit': 512, 'unclosedTotal': 0,
        'events': 221, 'traceBytes': 118938, 'signals': [], 'failures': []},
    'originalFailure': {
        'message': qualified['originalFailure']['text'],
        'wholeLog': member_pins['app-split-evidence/composition-restore-original-host-refreshed-complete-native-export.log'],
        'commands': 42, 'first41ExitCode': 0, 'lastExitCode': 1,
        'actualFailedLauncherBodyRetained': False,
        'sourceDerivedExplanation': 'The original Host producer ran genuine npm ci after the original19 native/support install because its original tooling receipt was absent. npm ci can replace the NativeScript package launcher. The exact failed launcher bytes were not retained; only the original wrapper-marker refusal is proven.',
        'laterFiveReuse': 'SKIPPED', 'pairedBuild': 'NOT_RUN', 'newCatalog': None, 'companionProduct': None},
    'transport': {
        'apiGETs': 4, 'maximumTokenFreeStorageRedirects': 1, 'maximumHTTPRequests': 5,
        'ownerCalls': 1, 'childCommands': 0, 'seconds': 600,
        'metadataBytes': 1048576, 'packedBytes': 268435456,
        'expandedBytes': 536870912, 'memberBytes': 134217728, 'retainedBytes': 134217728},
    'transportGETs': [
        'https://api.github.com/repos/davidpovarsky/hanlin-ai/actions/runs/46464161362',
        'https://api.github.com/repos/davidpovarsky/hanlin-ai/actions/runs/46464161362/attempts/2/jobs?per_page=100',
        'https://api.github.com/repos/davidpovarsky/hanlin-ai/actions/artifacts/15402863731',
        'https://api.github.com/repos/davidpovarsky/hanlin-ai/actions/artifacts/15402863731/zip'],
    'storageRedirect': 'At most one additional GET to the exact returned HTTPS Actions storage URL, without Authorization; no retry or redirect chain. The four API GETs and this optional fifth HTTP hop are separately recorded.',
    'originalQualification': ref(ACTUAL / 'qualification.json'),
    'originalOuterCustody': ref(ACTUAL / 'intake.receipt.json'),
    'originalPackedSelectedCustody': ref(ACTUAL / 'packed-source-custody.receipt.json'),
    'durableWholeArtifact': {
        'libraryFileID': 'libfile_fde3_f-f0b10abb36ec819197dfbd8a7b8f1f2c_d52b211aea588191a4774fdc87e8f421',
        'backingFileID': 'file_00000000e9bc822f87ce9966ed6c4cb6', 'version': 0},
    'newOwnerCallsForWrapperAdmission': 0,
    'nativeWrapperAuthority': {
        'archive': 'HanlinNativeScriptHostSupport.zip', 'bytes': 12837976,
        'sha256': 'ba72f71a6b5f61c78e26857bad5155b6c119ac3234073417ff4d9de771aa9da4',
        'source': 'Scripts/NativeScript/build-step-metadata-generator-wrapper.py',
        'exactInstalledLeaves': ['build-step-metadata-generator.py', 'build-step-metadata-generator-upstream.py'],
        'originalSupportPathsGuardRequired': True,
        'wholeArchiveMemberCRCAndInstalledModeRequired': True,
        'wrapperWholeSourceEqualityRequired': True, 'upstreamReconstructionAllowed': False},
    'newSDKGeneration': False, 'newHostTests': 0, 'newPackedJitlessExecution': False,
    'historicalRawMetadataOrSourceAttributionRewrite': False,
    'originalNative19AndInput16RemainExact': True,
    'onlyCurrentHostSupportArchiveReexport': True,
    'trackedNativeCatalogTransition': {
        'originalFunction': 'Scripts/ProductSplit/query_isolation_route.py:bind_regenerated_tracked_inputs',
        'wholeOriginalOwnerSourceSHA256': '2f0670a53e752dcc266e2b9cd961a35735f6531330a10a25eaa200ab60e11143',
        'calledAfterGenuinePublicationBeforeOriginalFullInstall': True,
        'allTenExpectedLeafIdentitiesUnchanged': True, 'trackedChangedPathSetUnchanged': True,
        'originalBeforeAndNewCatalogTagReceiptRetained': True,
        'ownerCalls': 0, 'nativeSourceOrArchiveChangesAllowed': False},
    'currentAppABIOrDeviceAcceptance': 'NOT_RUN', 'automaticTestFallback': False,
}
replace(['ready'], False)
replace(['readinessMeaning'], 'Inactive exact direct441 child: retain literal failed preparation and its actual Host191/lifecycle7/CLI1/packed PASS; reinstall original19, restore exact441 archive/docs/proofs under complete151/404 source/runtime joins, authenticate original wrapper/upstream whole bytes, then run the unchanged exporter/publish/install and pending companion phases. Root alone activates. No accepted199/foreground53/unmodified5 replay.')
replace(['preparationEvidenceReuse', 'completedHostReuse'], host)
pin = ref(B / 'after/helper.py')
replace(['fixedSources', 'Scripts/Runtime/current_preparation_reuse.py'], {key: pin[key] for key in ('bytes', 'sha256')})
replace(['preparationEvidenceReuse', 'executionPlan', 'restore'],
        'Observe the original system tool; authenticate direct441 ancestry plus all original source generations; restore5fa evidence/native inputs. Install exactly19 original native/support archives, retain both original Expo producer receipts, and require exact source/CRC/mode wrapper/upstream equality. One owned transport performs the four explicitly enumerated same-repository API GETs plus at most one token-free storage redirect, retaining whole original441 ZIP and selected raw bodies. Restore original441 archive/metadata/docs without relabeling, invoke unchanged original full export/verify/publish/install/signature gates, and admit original199/probe through exact151/404/runtime joins. No original accepted behavioral cohort reexecutes.')
replace(['preparationEvidenceReuse', 'executionPlan', 'completedAcceptanceReplayed'], False)
replace(['preparationEvidenceReuse', 'executionPlan', 'replayScope'], 'No accepted Host199/probe, foreground53, unmodified5, lineage1 or four admission methods are replayed. Fresh physical native installation, exact original receipt reauthentication, archive/source validation, original publication and current companion build remain real prerequisites.')
replace(['currentAcceptance', 'host', 'status'], 'ORIGINAL441_HOST199_PASS_BOUND_CURRENT_SOURCE_RUNTIME_REUSE_PENDING')
replace(['currentAcceptance', 'host', 'historicalProofReuseAllowed'], True)
replace(['currentAcceptance', 'host', 'completed441Reuse'], {
    'status': 'NOT_RUN_CURRENT_ADMISSION', 'origin': origin,
    'whole151SourceAnd404SDKInputAndRuntimeEqualityRequired': True,
    'originalHost': 191, 'originalLifecycle': 7, 'originalRelocatedCLI': 1,
    'packedProbeOrigin': 'EXECUTED_PASS_ORIGINAL441', 'testsExecutedHere': 0,
    'oldAggregatesRemainLiteral': True, 'wholeFailedLauncherBytesKnown': False})
replace(['currentAcceptance', 'widgetFixtures'], 'Original deterministic widget generation reconstructs the exact25 declared5fa outputs. Four actual441 generated docs are retained byte/mode-exact from the original packed SDK with their original441 source identity. Neither deterministic reconstruction nor original document restoration is rendering acceptance.')
for name, result in {
    'status': 'COMPLETED441_HOST_RESTORE_EXPORT_PUBLISH_INSTALL_NOT_RUN_NATIVE19_REUSE_REQUIRED',
    'currentHostMustExecuteFirst': False, 'currentHostReuseMustBeFullyQualifiedFirst': True,
    'currentSDKMustBeGenuinelyStaged': True,
    'currentSDKSource': 'The genuine441 stage-sdk/Host output already exists and passed original199/packed probe. Restore that exact archive and four original docs only after whole original custody; all151/404 current source and actual runtime joins remain mandatory. Do not synthesize current generation or reuse the stale5fa packed SDK.'}.items():
    replace(['currentAcceptance', 'runtimeArtifactPreparation', name], result)
replace(['companionContinuation', 'completedBehavioralAcceptanceReplayed'], False)
replace(['companionContinuation', 'currentHostRefreshMeaning'],
        'Fresh441 Host199 and packed Jitless actually passed before the original exporter wrapper refusal. This exact direct441 child reuses that original acceptance with complete151/404/archive/runtime eligibility and restores physical bytes. Literal441 FAIL and prior48 FAIL stay separate; no Application9e catalog or ABI acceptance is inferred.')
replace(['limits', 'maximumRestorationOwnedCommands'], 61)
replace(['limits', 'totalDirectOwnerRunCalls'], 73)
accounting = {
    'schema': 'hanlin-completed441-explicit-call-accounting-v1',
    'original441Allocation': 60, 'original441ActualCommandsBeforeExporterFailure': 42,
    'original441WholeReceipt': member_pins['app-split-evidence/composition-restore.receipt.json'],
    'newExact441ToCurrentChildDiffCalls': 1,
    'newExact441ToCurrentChildDiffArgv': ['git', 'diff', '--no-renames', '--name-status', origin['sourceCommit'], '$GITHUB_SHA'],
    'removedFreshHostOwnerCalls': 1, 'replacementTransportOwnerCalls': 1,
    'replacementTransportArgv': ['python3', '-B', 'Scripts/Runtime/current_preparation_reuse.py', 'restore-host441'],
    'transportAPIGETs': host['transportGETs'], 'maximumTokenFreeStorageRedirectGETs': 1,
    'maximumActualHTTPRequests': 5, 'childCommandsBatchedInsideTransport': 0,
    'equation': '60 + 1 - 1 + 1 = 61; 61 + 7 + 5 = 73',
    'restorationMaximum': 61, 'lifetimeReuseMaximum': 7, 'pairedMaximum': 5,
    'totalMaximum': 73, 'originalPerOwnerCap': 80,
    'exactAncestryOperands': 38, 'checkoutFetchDepth': 18,
    'originalHost199MaximumSecondsRetainedAsHistory': 3600,
    'newTransportMaximumSeconds': 600, 'globalActiveSeconds': 12480, 'jobMinutes': 210,
    'witnessedCumulativeMaximum': 2048, 'witnessedUnclosedMaximum': 512,
    'censusScope': 'One attached DescendantMonitor per original owned command; no in-command reset or record eviction. Transport, genuine Xcode resolve and original paired runner remain separate command lifetimes.',
    'original441HostCensus': host['originalHostDescendantAccounting'],
    'prior19aPairedCensus': {'retained': 1917, 'limit': 2048, 'remaining': 131,
        'status': 'Original failed Mini compile; later AI/UI unobserved',
        'notSummedWithHostOrTransport': True, 'futureCapacityCredit': False},
    'nativeWrapperReadsOwnerCalls': 0, 'nativeProducerReceiptReadsOwnerCalls': 0,
    'originalTrackedCatalogBindingOwnerCalls': 0,
    'originalActiveDiskMemoryLogAndCleanupControlsChanged': False,
    'phaseAllocationChangedExplicitly': True, 'ownedCeilingRaised': False,
    'newTestsOrNativeFrameworkBuilds': 0, 'currentExecution': 'NOT_RUN',
}
replace(['limits', 'physicalRestorationAccounting', 'completedHost441Continuation'], accounting)
after = (json.dumps(value, ensure_ascii=False, indent=2) + '\n').encode()
(B / 'after/spec.json').write_bytes(after)
(B / 'spec-operations.json').write_text(json.dumps(operations, ensure_ascii=False, indent=2) + '\n')
(B / 'budget-proof.json').write_text(json.dumps(accounting, ensure_ascii=False, indent=2) + '\n')
reverse = copy.deepcopy(value)
for op in reversed(operations):
    parent = reverse
    for key in op['path'][:-1]: parent = parent[key]
    assert list(parent) == op['parentKeyOrderAfter'] and parent[op['path'][-1]] == op['after']
    if op['beforePresent']: parent[op['path'][-1]] = op['before']
    else: del parent[op['path'][-1]]
    assert list(parent) == op['parentKeyOrderBefore']
assert (json.dumps(reverse, ensure_ascii=False, indent=2) + '\n').encode() == before
print(json.dumps({'operations': len(operations), 'wholeInverse': 'PASS', 'spec': identity(after),
                  'selectedOriginalBytes': sum(row['bytes'] for row in member_pins.values()),
                  'runtime': 'NOT_RUN'}))
