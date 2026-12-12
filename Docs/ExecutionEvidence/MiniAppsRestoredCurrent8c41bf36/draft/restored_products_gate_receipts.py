"""Authenticate the one UI17 Products gate from saved records only.

Both current Products and the new preserved namespace must match the same fixed
complete ad0f manifest. Historical damaged custody remains separate evidence.
"""
from pathlib import Path
import datetime, hashlib, json, os, stat, time, sys

B = Path('/Users/m1/builds/hanlin-miniapps-release-8c41bf36')
V = B / 'evidence/mini8403-products13-fresh-custody-verifier-source08'
HISTORICAL_O = B / 'evidence/mini8403-products13-fresh-custody-verifier-runtime06'
O = B / 'evidence/mini8403-products13-restored-current-verifier-runtime01'
U = B / 'evidence/mini8403-ui17-fresh-custody-source07'
R = B / 'evidence/mini8403-original-ui12-restored-current-runtime01'
SUCCESSOR_ROOT = B / 'evidence/mini8403-restored-current-source01'
F = B / 'evidence/mini8403-products13-fresh-custody-runtime01'
A = B / 'evidence/mini8403-products13-fresh-custody01-actual-closure01'
SOURCE = '22e44627f0cd6b8ea0bd72e5c59f3daf0bfed3e3'
TREE = 'b9f96d9a621b12306c191abe453993d93960984c'
HISTORICAL_SUCCESS = 'FIXED_AD0F_CURRENT_AND_FRESH_PRESERVED_PRODUCTS_VERIFIED'
SUCCESS = 'FIXED_AD0F_RESTORED_CURRENT_AND_FRESH_PRESERVED_PRODUCTS_VERIFIED'
# Bound only when the verifier packet and genuine ROOT peer exist.
MANIFEST_SHA = 'b1f8a8c4d697defbbff04134d437ca0938f7b62a74f02bf1be50cac7a651944f'
PEER_SHA = '45d0b46d75c92a527a526c8f42050e3940b80d4a06a4fdfa8fc3ba2c0e918c98'
PLAN_SHA = '1ef85436d22019e33c72dd4328e1fbbac1089138ec9b5eea13f485d2ac654539'
PRODUCER_SHA = '29f1493d9eb4e432628ca6acd95513d8c91f509f9cb0d17c85aa59b176844a86'
AUTHORITY_SHA = '852eb174595594735ed6a6718d8e3dd8a38c4dcac0b110f79879e7cd2ae76863'
AUTHORITY_HELPER_SHA = 'bae75d0ccafd4c4828cea575e76fec24e8384c7aa913ff06a587911b75229b85'
SOURCE_MANIFEST_BYTES = 39716
SOURCE_PEER_BYTES = 2828
CURRENT_SHA = 'ad0f88452bef01bd61374943237f457b0a39d17093f8456582f748b406856450'
PRESERVED_SHA = CURRENT_SHA
MANIFEST_BYTES = 6977823
CACHE_HELPER_SHA = 'a514986ebe6196bc9ee1fd7ad3e5490cfc5ec0c88e5c9b04ec6f7a20c7073913'


def identity(info):
    return (info.st_dev, info.st_ino, info.st_mode, info.st_uid, info.st_gid,
            info.st_nlink, info.st_size, info.st_mtime_ns, info.st_ctime_ns)


class SavedReader:
    def __init__(self, deadline):
        self.deadline = deadline
        self.total = 0
        self.seen = {}

    def read(self, path, expected=None):
        path = Path(path)
        assert path.is_absolute() and '..' not in path.parts
        assert path.is_relative_to(B / 'evidence') and path.resolve(strict=True) == path
        assert time.monotonic() < self.deadline
        before = identity(path.lstat()); parent = path.parent.lstat()
        assert stat.S_ISREG(before[2]) and before[3] == 501 and before[5] == 1
        assert stat.S_ISDIR(parent.st_mode) and parent.st_uid == 501
        assert 0 <= before[6] <= MANIFEST_BYTES
        if expected is not None:
            assert set(expected) == {'path', 'sha256', 'bytes'} and expected['path'] == str(path)
            assert type(expected['bytes']) is int and before[6] == expected['bytes']
        if str(path) in self.seen:
            old, old_parent, raw, ref = self.seen[str(path)]
            assert before == old and (parent.st_dev, parent.st_ino) == old_parent
            assert expected is None or ref == expected
            return raw, ref
        self.total += before[6]; assert self.total <= 20 * 1024**2
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_CLOEXEC)
        try:
            assert identity(os.fstat(fd)) == before
            chunks = []; size = 0; digest = hashlib.sha256()
            while True:
                assert time.monotonic() < self.deadline
                block = os.read(fd, min(65536, before[6] + 1 - size))
                if not block: break
                chunks.append(block); digest.update(block); size += len(block)
                assert size <= before[6]
            assert size == before[6] and identity(os.fstat(fd)) == before and identity(path.lstat()) == before
            current_parent = path.parent.lstat()
            assert (current_parent.st_dev, current_parent.st_ino) == (parent.st_dev, parent.st_ino)
        finally:
            os.close(fd)
        raw = b''.join(chunks); ref = {'path': str(path), 'sha256': digest.hexdigest(), 'bytes': size}
        assert expected is None or ref == expected
        self.seen[str(path)] = (before, (parent.st_dev, parent.st_ino), raw, ref)
        return raw, ref

    def object(self, path, expected=None):
        raw, ref = self.read(path, expected)
        return json.loads(raw), ref

    def stable(self):
        assert time.monotonic() < self.deadline
        for path, (before, parent, _, _) in self.seen.items():
            current = Path(path).parent.lstat()
            assert identity(Path(path).lstat()) == before and (current.st_dev, current.st_ino) == parent


def products_gate_context(consumer, phase, plan, deadline):
    """Bind closed fresh custody and ROOT's two real coordinated phases before spawn."""
    assert all(isinstance(v, str) and len(v) == 64 and all(c in '0123456789abcdef' for c in v)
               for v in [MANIFEST_SHA, PEER_SHA, PLAN_SHA, PRODUCER_SHA, AUTHORITY_SHA, AUTHORITY_HELPER_SHA])
    assert type(SOURCE_MANIFEST_BYTES) is int and type(SOURCE_PEER_BYTES) is int
    reader = SavedReader(deadline)
    _, packet_module = reader.read(SUCCESSOR_ROOT / 'successor_packet.py')
    assert packet_module['sha256'] == 'e49f4c3aa3e22ee4d834be565324338c83d77b6064428a9625cd3dc3cad81b52'
    sys.path.insert(0, str(SUCCESSOR_ROOT))
    from successor_packet import load_packet, require_phase_binding, restoration_context
    successor = load_packet(phase['restoredCurrentConsumerBindingSHA256'], 'consumer', 'gate', deadline)
    require_phase_binding(successor, phase, plan)
    descriptor = consumer['productsVerification']
    assert phase['productsVerification'] == descriptor
    assert descriptor['sourceManifest'] == {'path': str(V / 'MANIFEST.json'), 'sha256': MANIFEST_SHA, 'bytes': SOURCE_MANIFEST_BYTES}
    assert descriptor['sourcePeer'] == {'path': str(V / 'REVIEW.json'), 'sha256': PEER_SHA, 'bytes': SOURCE_PEER_BYTES}
    manifest, _ = reader.object(V / 'MANIFEST.json', descriptor['sourceManifest'])
    peer, _ = reader.object(V / 'REVIEW.json', descriptor['sourcePeer'])
    verifier_plan, _ = reader.object(V / 'PLAN.json', descriptor['sourcePlan'])
    _, producer = reader.read(V / 'verify-products-fresh-custody.py', descriptor['producer'])
    authority, _ = reader.object(A / 'FRESH-PRODUCTS-CUSTODY-AUTHORITY.json', descriptor['authority'])
    reader.read(V / 'fresh_custody_authority.py', descriptor['freshCustodyAuthorityHelper'])
    assert manifest['schema'] == 'HANLIN_MINI_PRODUCTS13_FRESH_CUSTODY_VERIFY_SOURCE_V1'
    assert manifest['source'] == peer['source'] == plan['source'] == SOURCE and manifest['tree'] == plan['tree'] == TREE
    assert peer['status'] == 'SOURCE_PROCEDURE_PEER_PASS' and peer['sourceManifestSHA256'] == MANIFEST_SHA
    assert peer['producerSHA256'] == manifest['producerSHA256'] == producer['sha256'] == PRODUCER_SHA
    assert peer['planSHA256'] == manifest['planSHA256'] == descriptor['sourcePlan']['sha256'] == PLAN_SHA
    assert manifest['freshCustodyAuthoritySHA256'] == peer['freshCustodyAuthoritySHA256'] == descriptor['authority']['sha256'] == AUTHORITY_SHA
    assert manifest['freshCustodyAuthorityHelperSHA256'] == peer['freshCustodyAuthorityHelperSHA256'] == descriptor['freshCustodyAuthorityHelper']['sha256'] == AUTHORITY_HELPER_SHA
    assert descriptor['authority'] == consumer['freshCustodyAuthority'] == phase['freshCustodyAuthority'] == plan['freshCustodyAuthority'] == verifier_plan['freshCustodyAuthority']
    assert manifest['runtimeRoot'] == descriptor['runtimeRoot'] == str(HISTORICAL_O)
    cache_ref = consumer['currentPackageCacheAuthority']
    assert cache_ref == phase['currentPackageCacheAuthority'] == plan['currentPackageCacheAuthority'] == descriptor['currentPackageCacheAuthority'] == verifier_plan['currentPackageCacheAuthority'] == authority['currentPackageCacheAuthority']
    assert cache_ref['path'] == str(B / 'evidence/mini8403-package-cache-reconstruction01-actual-closure01/CURRENT-PACKAGE-CACHE-AUTHORITY.json')
    cache_proof, _ = reader.object(cache_ref['path'], cache_ref)
    assert cache_proof['schema'] == 'HANLIN_MINI_CURRENT_PACKAGE_CACHE_AUTHORITY_V1' and cache_proof['status'] == 'ACTUAL_CLOSED_FRESH_EMPTY_PACKAGE_CACHE_AUTHORITY'
    assert cache_proof['source'] == SOURCE and cache_proof['tree'] == TREE and cache_proof['historicalPayloadRestored'] is False
    assert cache_proof['creation']['manifest']['sha256'] == '3704ffd4c14d5a620f108d282593cdf8c909e1acd4ead208ac757a3fe7cb9ba5'
    assert peer['currentCacheAuthoritySHA256'] == manifest['currentCacheAuthoritySHA256'] == consumer['currentCacheAuthoritySHA256'] == CACHE_HELPER_SHA
    _, cache_module = reader.read(V / 'current_cache_authority.py')
    assert cache_module['sha256'] == CACHE_HELPER_SHA
    assert manifest['standaloneDispatchAuthorized'] is False and descriptor['standaloneDispatchAllowed'] is False
    assert descriptor['invocationMode'] == 'ONCE_AS_UI17_MANDATORY_INITIAL_PRODUCTS_GATE'
    assert descriptor['innerSeconds'] == 170 and descriptor['uiChildSeconds'] == 180
    assert descriptor['currentExpectedSHA256'] == descriptor['preservedExpectedSHA256'] == CURRENT_SHA == PRESERVED_SHA
    assert descriptor['successStatus'] == HISTORICAL_SUCCESS and descriptor['bothSidesUseOneFixedCompleteManifest'] is True
    assert descriptor['dynamicBaselineAdoptionAllowed'] is False and descriptor['filesystemTimestampWritesAllowed'] is False
    assert authority['schema'] == 'HANLIN_MINI_FRESH_COMPLETE_PRODUCTS_CUSTODY_AUTHORITY_V1'
    assert authority['status'] == 'ACTUAL_CLOSED_FRESH_COMPLETE_PRODUCTS_CUSTODY_AUTHORITY' and authority['source'] == SOURCE
    assert authority['fixedManifestSHA256'] == CURRENT_SHA and authority['fixedManifestBytes'] == MANIFEST_BYTES
    assert authority['newRuntimeRoot'] == str(F) and authority['newPreservedRoot'] == str(F / 'Products')
    assert authority['historicalDamagedRoot'] == str(B / 'evidence/mini8403-original-bft-runtime13/Products')
    assert authority['historicalDamagedCopyMutated'] is False and authority['historicalStrictPreservedEqualityRestored'] is False
    assert authority['allRecordedGroupsClosed'] is True and authority['allReaderGroupsClosed'] is True and authority['newCloneOnly'] is True
    assert authority['newBuilds'] == authority['newResolves'] == authority['newUIInvocations'] == 0
    assert authority['sourceManifest']['sha256'] == plan['postBuildConsumerManifestSHA256'] == '0e27650764724d4affa425e0b48c1b1b5e692086c99117e1cf1c7d5ae612f231'
    assert authority['sourcePeer']['sha256'] == plan['postBuildConsumerPeerSHA256']
    assert authority['custody']['path'] == str(F / 'PRODUCTS-CUSTODY.json') and authority['custody']['sha256'] == plan['productsCustodySHA256']
    closed, _ = reader.object(authority['actualClosure']['path'], authority['actualClosure'])
    assert closed['status'] == 'ACTUAL_FRESH_PRODUCTS13_CUSTODY_CLOSED' and closed['ProductsCustodyAccepted'] is True
    assert closed['allOriginalCapturedGroupsClosed'] is True and closed['readback'] == authority['actualReadback']
    assert closed['custody'] == authority['custody'] and closed['state'] == authority['creationState']
    assert closed['manifest'] == authority['sourceManifest'] and closed['peer'] == authority['sourcePeer']
    sys.path.insert(0, str(V))
    from fresh_custody_authority import authenticate_fresh_custody
    prior, _ = reader.object(F / 'PRODUCTS-CUSTODY.json', authority['custody'])
    fresh = authenticate_fresh_custody(descriptor['authority'], plan['postBuildConsumerManifestSHA256'],
                                      plan['postBuildConsumerPeerSHA256'], prior, deadline)
    restored = restoration_context(successor, fresh, deadline)
    products_coord_row = phase['productsVerificationCoordination']
    assert products_coord_row['path'] == str(SUCCESSOR_ROOT / 'VERIFIER-COORDINATION.json')
    products_coord, _ = reader.object(SUCCESSOR_ROOT / 'VERIFIER-COORDINATION.json', products_coord_row)
    assert products_coord['owner'] == '/root' and products_coord['source'] == SOURCE and products_coord['gateDispatchAuthorized'] is True
    assert products_coord['phase'] == 'products-verification-restored-current' and products_coord['runtimeRoot'] == str(O)
    assert products_coord['sourcePlanSHA256'] == plan['sourcePlanSHA256']
    assert products_coord['standaloneDispatchAllowed'] is False and products_coord['invocationMode'] == 'RESTORED_CURRENT_REQUIRED_INITIAL_PRODUCTS_GATE'
    assert products_coord['enclosingUIRuntimeRoot'] == str(R) and products_coord['filesystemTimestampNormalizationAllowed'] is False
    assert products_coord['custodyPhaseAllowed'] is False and products_coord['nativeBuildOrTestAllowed'] is False
    assert products_coord['runtimeEvidenceBudgetBytes'] == verifier_plan['runtimeEvidenceBudgetBytes']
    ui_rows = [{'path': str(U / 'MANIFEST.json'), 'sha256': plan['uiConsumerManifestSHA256']},
               {'path': str(U / 'REVIEW.json'), 'sha256': plan['uiConsumerPeerSHA256']}]
    assert products_coord['currentPackageCacheAuthority'] == cache_ref and products_coord['freshCustodyAuthority'] == descriptor['authority']
    for required in [descriptor['sourceManifest'], descriptor['sourcePeer'], descriptor['sourcePlan'], cache_ref, descriptor['authority'], *ui_rows]:
        assert sum(row['path'] == required['path'] and row['sha256'] == required['sha256'] for row in products_coord['authorityReceiptBindings']) == 1
    ui_coord_path = SUCCESSOR_ROOT / 'RUNTIME-COORDINATION.json'
    ui_coord, ui_coord_ref = reader.object(ui_coord_path)
    assert ui_coord_ref['sha256'] == phase['coordinationSHA256']
    assert ui_coord['scope'] == 'EXACT_CURRENT_PHASE_RESOURCE_HANDOFF' and ui_coord['phase'] == 'runtime' and ui_coord['gateDispatchAuthorized'] is True
    assert ui_coord['source'] == SOURCE and ui_coord['sourcePlanSHA256'] == plan['sourcePlanSHA256']
    assert ui_coord['currentPackageCacheAuthority'] == cache_ref and ui_coord['freshCustodyAuthority'] == descriptor['authority']
    for required in [products_coord_row, descriptor['sourceManifest'], descriptor['sourcePeer'], cache_ref, descriptor['authority'], *ui_rows]:
        assert sum(row['path'] == required['path'] and row['sha256'] == required['sha256'] for row in ui_coord['authorityReceiptBindings']) == 1
    for coordination in (products_coord, ui_coord):
        assert coordination['restoredCurrentAuthority'] == restored['authorityRef']
        for required in [successor['grant'][key] for key in ('sourceManifest', 'sourcePeer', 'sourcePlan', 'restoredCurrentAuthority')]:
            assert sum(row['path'] == required['path'] and row['sha256'] == required['sha256']
                       for row in coordination['authorityReceiptBindings']) == 1
    now = datetime.datetime.now(datetime.timezone.utc)
    for value in [products_coord, ui_coord]:
        then = datetime.datetime.fromisoformat(value['atUTC']); assert then.tzinfo is not None
        assert 0 <= (now - then).total_seconds() <= 600
        assert type(value['remainingFutureDiskBytes']) is int and value['remainingFutureDiskBytes'] >= 0
        assert type(value['remainingFutureRSSBytes']) is int and value['remainingFutureRSSBytes'] >= 0
    argv = [str(SUCCESSOR_ROOT / 'verify-products-restored-current.py'), '--phase', 'verify', '--custody-sha', plan['productsCustodySHA256'],
            '--consumer-manifest-sha', plan['postBuildConsumerManifestSHA256'], '--consumer-peer-sha', plan['postBuildConsumerPeerSHA256'],
            '--diagnostic-manifest-sha', MANIFEST_SHA, '--diagnostic-peer-sha', PEER_SHA, '--coordination-sha', products_coord_row['sha256'],
            '--successor-binding-sha', successor['grantRef']['sha256']]
    reader.stable()
    return {'argvAfterPython': argv, 'descriptor': descriptor, 'coordination': products_coord_row,
            'authority': authority, 'sourceInputsClosed': True, 'currentPackageCacheAuthority': cache_ref, 'currentCacheProof': cache_proof,
            'successor': successor, 'restored': restored}


def qualify_products_gate(context, plan, child_record, child_output, deadline):
    """Require current and fresh preserved ad0f equality before UI can proceed."""
    assert child_record['exit'] == 0 and child_record.get('timedOut', False) is False
    assert child_record['termination']['owned_process_group_empty'] is True
    assert child_record['command'][1:] == context['argvAfterPython']
    reader = SavedReader(deadline)
    state, state_ref = reader.object(O / 'STATE.json')
    assert json.loads(child_output) == {key: value for key, value in state.items() if key != 'stages'}
    assert state['status'] == SUCCESS and state['phase'] == 'verify' and state['source'] == SOURCE
    assert state['producerSHA256'] == context['successor']['files']['verify-products-restored-current.py']['sha256'] and state['sourcePlanSHA256'] == plan['sourcePlanSHA256']
    assert state['procedureManifestSHA256'] == plan['sourceProcedureManifestSHA256']
    assert state['buildReceiptSHA256'] == plan['buildReceiptSHA256'] and state['custodySHA256'] == plan['productsCustodySHA256']
    assert state['diagnosticSource'] == {'manifestSHA256': MANIFEST_SHA, 'peerSHA256': PEER_SHA, 'coordinationSHA256': context['coordination']['sha256']}
    assert state['diagnosticOnly'] is True and state['UIAcceptanceGranted'] is False and state['allCommandGroupsClosed'] is True
    assert state['currentPackageCacheAuthority'] == context['currentPackageCacheAuthority'] == plan['currentPackageCacheAuthority']
    cache = context['currentCacheProof']
    assert state['packageCacheOwnership'] == cache['packageCacheOwnership'] and state['historicalPackageCacheOwnership'] == cache['historicalCacheOwnership']
    assert set(state['currentCacheWitnesses']) == {'before', 'after-verification'}
    for witness in state['currentCacheWitnesses'].values():
        assert witness['authority'] == context['currentPackageCacheAuthority'] and witness['path'] == cache['packageRoot']
        assert witness['physicalIdentity'] == cache['packageCacheOwnership']['identity'] and witness['markerSHA256'] == cache['packageCacheOwnership']['keepSHA256']
        assert witness['markerBytes'] == cache['packageCacheOwnership']['keepBytes'] and witness['namedOnly'] is True and witness['payloadContentsQualified'] is False
    assert 'activeCommand' not in state and 'error' not in state and 'manifestMismatch' not in state
    assert state['newNativeBuildInvocations'] == state['newTestInvocations'] == state['newResolveInvocations'] == 0
    authority = context['authority']
    assert state['freshCustodyAuthority'] == context['descriptor']['authority'] == plan['freshCustodyAuthority']
    fixed = state['fixedFreshCustodyVerification']
    assert fixed == {'authority': context['descriptor']['authority'], 'custody': authority['custody'],
                     'fixedManifest': authority['savedFullManifests'][0],
                     'currentRoot': authority['sourcePhysicalBoundary']['path'], 'preservedRoot': str(F / 'Products'),
                     'bothSidesComparedToSameFixedManifest': True,
                     'historicalDamagedRoot': authority['historicalDamagedRoot'],
                     'historicalDamagedCopyMutated': False, 'historicalStrictPreservedEqualityRestored': False,
                     'newFilesystemTimestampWrites': 0}
    assert state['currentComparedToFixedFreshCustodyManifest'] is True and state['newPreservedComparedToFixedFreshCustodyManifest'] is True
    assert state['historicalDamagedPreservedTreeUnchanged'] is True
    from restored_current_products_boundary import require_restored_boundary
    assert state['restoredCurrentAuthority'] == context['restored']['authorityRef'] == plan['restoredCurrentAuthority']
    assert state['historicalSourcePhysicalBoundary'] == context['restored']['historicalSourcePhysicalBoundary']
    assert state['successorSource'] == {key: context['successor']['grant'][key] for key in ('sourceManifest', 'sourcePeer', 'sourcePlan')}
    assert state['restoredBoundaryBefore'] == require_restored_boundary(context['restored'], state['currentProductPhysicalBefore'])
    assert state['restoredBoundaryAfter'] == require_restored_boundary(context['restored'], state['currentProductPhysicalAfter'])
    assert state['currentProductPhysicalBefore'] == state['currentProductPhysicalAfter']
    assert state['preservedProductPhysicalBefore'] == state['preservedProductPhysicalAfter']
    assert state['currentProductPhysicalBefore']['path'] == fixed['currentRoot']
    assert state['preservedProductPhysicalBefore']['path'] == str(F / 'Products')
    assert set(state['freshRuntimeOwnershipWitnesses']) == {'before-products', 'after-verification'}
    for witness in state['freshRuntimeOwnershipWitnesses'].values():
        assert witness['status'] == 'CURRENT_FRESH_CUSTODY_PARENT_AND_KEEP_VERIFIED'
        assert witness['authority'] == context['descriptor']['authority'] and witness['runtimeRoot'] == str(F)
        assert witness['keep'] == authority['runtimeOwnership']['keep']
        assert witness['existingOuterKeep'] == authority['runtimeOwnership']['existingOuterKeep']['ref']
        assert witness['ProductsPayloadRead'] is False and witness['ProductsEqualityGranted'] is False and witness['timestampWrites'] == 0
    assert state['diagnosticStage']['stage'] == 'source-after-verification' and state['fullProductEntries'] == 18978
    expected_saved = {'current-products': {'path': str(O / 'current-products.json'), 'sha256': CURRENT_SHA, 'bytes': MANIFEST_BYTES},
                      'preserved-products': {'path': str(O / 'preserved-products.json'), 'sha256': PRESERVED_SHA, 'bytes': MANIFEST_BYTES}}
    assert state['savedManifestReferences'] == expected_saved
    for item in expected_saved.values(): reader.read(item['path'], item)
    labels = [prefix + suffix for prefix in ['before', 'after-verification'] for suffix in ['-head', '-tree', '-clean']]
    assert [stage['label'] for stage in state['stages']] == labels
    receipts = []
    for stage in state['stages']:
        label = stage['label']; path = O / (label + '.process.json')
        assert stage['receipt'] == str(path)
        raw, ref = reader.object(path); assert ref['sha256'] == stage['sha256']
        assert raw['exit_code'] == stage['exitCode'] == 0 and raw['timed_out'] is stage['timedOut'] is False
        assert raw.get('interrupted', False) is False and stage['groupEmpty'] is True
        assert raw['termination']['owned_process_group_empty'] is True and raw['termination']['owned_group_status'] == 'CONFIRMED_EMPTY'
        assert raw['owned_process_group'] == stage['group']
        suffix = label.rsplit('-', 1)[1]
        tail = ['status', '--porcelain=v1', '--untracked-files=all'] if suffix == 'clean' else ['rev-parse', 'HEAD' if suffix == 'head' else 'HEAD^{tree}']
        assert raw['argv'] == ['/usr/bin/git', '-C', str(B / 'source'), *tail]
        streams = {}
        for kind in ['stdout', 'stderr']:
            stream = Path(raw[kind]); stream = stream if stream.is_absolute() else O / stream
            assert stream == O / (label + '.' + kind + '.log')
            data, stream_ref = reader.read(stream)
            assert stream_ref['sha256'] == raw[kind + '_sha256'] == stage[kind + 'SHA256']
            if kind == 'stdout': assert data.strip() == (b'' if suffix == 'clean' else (SOURCE if suffix == 'head' else TREE).encode())
            streams[kind] = stream_ref
        receipts.append({'receipt': ref, 'streams': streams, 'recordedGroupClosed': True})
    reader.stable()
    return {'status': 'RESTORED_CURRENT_INITIAL_PRODUCTS_GATE_CLOSED_FIXED_AD0F_FRESH_CUSTODY_AND_CURRENT_CACHE', 'state': state_ref,
            'sourceManifestSHA256': MANIFEST_SHA, 'sourcePeerSHA256': PEER_SHA, 'coordination': context['coordination'],
            'freshCustodyAuthority': context['descriptor']['authority'], 'fixedManifestSHA256': CURRENT_SHA,
            'savedManifests': expected_saved, 'originalCapturedGroups': 6, 'originalStreams': 12,
            'closedReceipts': receipts, 'bothSidesStrictlyEqualFixedCompleteManifest': True,
            'historicalDamagedCopyMutated': False, 'historicalStrictPreservedEqualityRestored': False, 'timestampWrites': 0,
            'verifierInvocations': 1, 'newNativeBuildOrTestsOrResolve': 0, 'historicalPIDProbes': 0,
            'currentComparedToFixedFreshCustodyManifest': True, 'newPreservedComparedToFixedFreshCustodyManifest': True,
            'freshRuntimeOwnershipWitnesses': state['freshRuntimeOwnershipWitnesses'],
            'currentPackageCacheAuthority': context['currentPackageCacheAuthority'], 'currentCacheWitnesses': state['currentCacheWitnesses'], 'historicalPayloadRestored': False,
            'restoredCurrentAuthority': state['restoredCurrentAuthority'], 'historicalSourcePhysicalBoundary': state['historicalSourcePhysicalBoundary'],
            'restoredBoundaryBefore': state['restoredBoundaryBefore'], 'restoredBoundaryAfter': state['restoredBoundaryAfter'], 'successorSource': state['successorSource']}
