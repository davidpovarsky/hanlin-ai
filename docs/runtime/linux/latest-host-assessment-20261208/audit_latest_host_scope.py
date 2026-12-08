#!/usr/bin/env python3
"""Bounded read-only source/retained-host inspection; never stages or runs an engine."""
import argparse
import ast
import datetime
import hashlib
import json
import pathlib
import stat
import subprocess

LATEST = '39e7a491c3fa61fd0325cbb96fef0669b52cb5a0'
PREVIOUS = '65901ab12e170d140b6317a71a238f6a464bf895'
COEXISTENCE_BASE = 'aa2ad17349f7b7ba1b2c302f5049a3d1e83077ab'
COEXISTENCE_EVIDENCE = 'e04bcdbb86575e451cc60a1c544fa6bbaa7b40a4'
HOST_DELTAS = [
    'AI_HLY/Downstream/RuntimeCore/Node/Host/Tests/miniapp-visual-native-values.test.mjs',
    'AI_HLY/Downstream/RuntimeCore/Node/Host/miniapp-authoring.mjs',
    'AI_HLY/Downstream/RuntimeCore/Node/Host/miniapp-visual-native-values.mjs',
    'AI_HLY/Downstream/RuntimeCore/Node/Host/miniapp-visual-structured-values.mjs',
]
REQUIRED_SYMBOL_NAMES = [
    'HanlinPythonInvokeApple', 'PythonRuntimeBridge', 'PythonAppleContext',
    'Py_Initialize', 'PyConfig', 'HanlinRuntimeAppleBinding', 'RuntimeCommandDispatcher',
    'PythonRuntimeService', 'ShellRuntimeService', 'NodeRuntimeService',
    'HanlinHostServicesBroker', 'IOSSystemLite', 'AppRuntimeCore', 'HanlinRuntimeBroker',
]
PRE = 'Evidence/Share11ConsumerBuild02-20261208/'
PUBLISHED = {
    PRE + 'README.md': '8f8cca24a136ac3f68ae0fa40976516ca2cc66f3530aaa62c2d821da0cc0c2fe',
    PRE + 'Native/build02-product-review/SOURCE-COMPILE-LINK-REVIEW.json': '1cbf2320ef2e1e31bb135634aab3539025ef8223256ca5f70cdf3944a9155714',
    PRE + 'Native/build02-product-review/LOADER-LINK-RESOURCE-REVIEW.json': '957bbc79c0e299a599e6d107871f08b76676b98f4bbb428d4c243584273b4310',
    PRE + 'Native/build02-product-review/RUNTIME-APP-MANIFEST.json': '67eacf3b0c2ad4863b4cddb16f6431cdd1e0d1d47ad71a946df324f5dc9fcded',
    PRE + 'Native/controller-consumer03/RUN_CONFIG.json': 'a7a5c5a08909cde6d3e18473defe7593a268fcf1f52fdeec8412f37f1ab290e7',
}
PRIVATE_INPUTS = {
    'BUILD01-PRODUCT-REUSE-REVIEW.json': (51615, 'b284f94c1d7bf650b82a1eeba1a3a1376422ca3587a148f2136741d561cd4c38'),
    'fixture/SOURCE_MANIFEST.json': (57938, '943548709c0bb1d02232b786d2c49541ccfd3efb887be61b54e79bf4a55c2727'),
    'fixture/FIXTURE_COMPLETE_MANIFEST.json': (40248, '9e32d76c1f9b21d1871eb908da3bbe902de671adb6328dc2e00f1dfc73cdd6b8'),
    'fixture/PROJECTION.json': (2750, '5aced45363b036ee8ee3c37e80d40b3d1dcc0d6e4f7b6a8fb2bef502d37ccf02'),
    'fixture/packages/HanlinRequestFileNativeHost/Package.swift': (10423, '8adc387ab3bd96c397975dff2749ffaa8e593e3daaf01db98f35fd9f8ce4ae9c'),
    'fixture/packages/HanlinRequestFileNativeHost/Sources/HanlinRequestFileNativeHost/NativeHost.swift': (308, 'ce8cf8bc73ee179fd639de76d816aae305f265f29b42213847a94b8fdada8acf'),
}
LINK_MAP = 'xcode-derived/Build/Intermediates.noindex/HanlinRequestFileNativeHost.build/Debug-iphonesimulator/HanlinRequestFileNativeHost-product-t.build/HanlinRequestFileNativeHost-LinkMap-normal-arm64.txt'
LINK_MAP_SIZE = 52984047
LINK_MAP_SHA = 'c07f074d476cada0fdf69af389dddfa9669d3f3c01ee7e359ed710c20c31d0c6'


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def git(repo, *args):
    return subprocess.run(['git', '-C', str(repo), *args], capture_output=True, check=True, timeout=20).stdout


def blob(repo, commit, path):
    raw = git(repo, 'show', commit + ':' + path)
    if len(raw) > 2 * 1024 * 1024:
        raise ValueError('source/receipt exceeds finite read bound: ' + path)
    return raw


def source_identity(repo, path):
    old, current = blob(repo, PREVIOUS, path), blob(repo, LATEST, path)
    return {'path': path, 'bytes': len(current), 'sha256': sha(current), 'unchanged_since_659': old == current}


def git_assessment(repo):
    published, identities = {}, []
    for path, expected in PUBLISHED.items():
        raw = blob(repo, LATEST, path)
        if sha(raw) != expected:
            raise ValueError('published evidence identity mismatch: ' + path)
        identities.append({'path': path, 'bytes': len(raw), 'sha256': expected})
        if path.endswith('.json'):
            published[path] = json.loads(raw)
    compile_review = published[PRE + 'Native/build02-product-review/SOURCE-COMPILE-LINK-REVIEW.json']
    loader_review = published[PRE + 'Native/build02-product-review/LOADER-LINK-RESOURCE-REVIEW.json']
    app_manifest = published[PRE + 'Native/build02-product-review/RUNTIME-APP-MANIFEST.json']
    config = published[PRE + 'Native/controller-consumer03/RUN_CONFIG.json']
    if compile_review['actualFreshProductionSwiftSourceCount'] != 0 or compile_review['actualHostAndWholeTestSwiftCount'] != 4:
        raise ValueError('unexpected consumer build scope')
    if loader_review['runtimeTests'] != 0 or app_manifest['runtimeAdmitted'] is not False:
        raise ValueError('unexpected runtime qualification claim')
    installer_path = 'Scripts/SDK/native_artifacts.py'
    old, current = blob(repo, PREVIOUS, installer_path), blob(repo, LATEST, installer_path)
    functions = [{n.name: ast.dump(n, include_attributes=False) for n in ast.parse(raw).body if isinstance(n, ast.FunctionDef)}
                 for raw in (old, current)]
    added = sorted(functions[1].keys() - functions[0].keys())
    removed = sorted(functions[0].keys() - functions[1].keys())
    changed = sorted(k for k in functions[0].keys() & functions[1].keys() if functions[0][k] != functions[1][k])
    if added != ['verify_pristine_tracked_libffi'] or removed or changed != ['install']:
        raise ValueError('installer delta exceeds audited Libffi scope')
    node_inputs = [
        'AI_HLY/Downstream/RuntimeCore/Node/Package.swift',
        'AI_HLY/Downstream/RuntimeCore/Node/Native/NodeRunner.mm',
        'AI_HLY/Downstream/RuntimeCore/Node/Native/NodeRunner.h',
        'AI_HLY/Downstream/RuntimeCore/Node/Native/NodeRuntimeBridge.swift',
        'Vendor/NodeMobile/Package.swift', 'Vendor/NodeMobile/LICENSE.md', 'Vendor/NodeMobile/THIRD_PARTY_NOTICES.md',
    ]
    node_records = []
    for path in node_inputs:
        raw = blob(repo, LATEST, path)
        if raw != blob(repo, COEXISTENCE_BASE, path):
            raise ValueError('native Node input differs from coexistence source: ' + path)
        node_records.append(source_identity(repo, path))
    host_prefix = 'AI_HLY/Downstream/RuntimeCore/Node/Host'
    host_delta = git(repo, 'diff', '--name-status', COEXISTENCE_BASE, LATEST, '--', host_prefix).decode().splitlines()
    if sorted(line.split('\t')[-1] for line in host_delta) != HOST_DELTAS:
        raise ValueError('Host authoring delta differs from recorded four-path scope')
    latest_host_delta = git(repo, 'diff', '--name-only', PREVIOUS, LATEST, '--', host_prefix).decode().splitlines()
    if latest_host_delta:
        raise ValueError('new Host changes occurred in the latest Libffi/evidence update')
    host_records = []
    for line in host_delta:
        status, path = line.split('\t')
        raw = blob(repo, LATEST, path)
        host_records.append({'status': status, 'path': path, 'bytes': len(raw), 'sha256': sha(raw)})
    catalog = blob(repo, LATEST, 'docs/native-artifacts.json')
    if catalog != blob(repo, COEXISTENCE_BASE, 'docs/native-artifacts.json'):
        raise ValueError('current Node catalog differs from audited catalog')
    node = next(row for row in json.loads(catalog)['artifacts'] if row['target'] == 'NodeMobile')
    staging_path = 'Scripts/Runtime/linux-poc/coexistence/run_coexistence.py'
    staging = blob(repo, COEXISTENCE_EVIDENCE, staging_path)
    if b'native_artifacts' in staging:
        raise ValueError('staging source has an installer reference requiring additional review')
    callback_paths = [
        'AI_HLY/Downstream/RuntimeCore/Python/Native/PythonRuntimeBridge.mm',
        'AI_HLY/Downstream/RuntimeCore/Python/Native/PythonRuntimeBridge.h',
        'AI_HLY/Downstream/RuntimeCore/Python/Native/PythonAppleContext.hpp',
        'AI_HLY/Downstream/RuntimeCore/Python/PythonRuntimeBridge.swift',
        'AI_HLY/Downstream/RuntimeCore/Core/HanlinRuntimeAppleBinding.swift',
        'AI_HLY/Downstream/RuntimeCore/Node/RuntimeCommandDispatcher.swift',
    ]
    return {
        'mode': 'immutable-git-source', 'latest_commit': LATEST, 'previous_commit': PREVIOUS,
        'published_receipts': identities,
        'request_file_consumer': {
            'source_commit': config['sourceCommit'], 'fresh_production_swift_count': 0,
            'fresh_host_and_test_sources': compile_review['actualSwiftSourceFiles'],
            'runtime_tests': 0, 'runtime_admitted': False,
            'runtime_single_image_proof': loader_review['runtimeSingleImageProof'],
            'app_file_count': len(app_manifest['files']),
            'producer_source_manifest_sha256': config['sourceManifestSHA256'],
            'producer_fixture_manifest_sha256': config['producerFixtureManifestSHA256'],
            'producer_framework': config['producedFramework'],
        },
        'original_cpython_dependencies': [source_identity(repo, path) for path in callback_paths],
        'installer_delta': {'path': installer_path, 'previous_sha256': sha(old), 'current_sha256': sha(current),
                            'added_functions': added, 'changed_functions': changed, 'removed_functions': removed,
                            'unchanged_function_count': sum(functions[0][k] == functions[1][k] for k in functions[0].keys() & functions[1].keys()),
                            'reviewed_branch': 'New unmanaged-target exception requires item target Libffi, kind xcframework and exact original Libffi destination. Other targets retain previous refusal.',
                            'scope': 'source-level impact comparison; no installer execution'},
        'node_staging': {'catalog_sha256': sha(catalog), 'catalog_unchanged_since_coexistence_base': True,
                         'native_inputs': node_records, 'current_node_catalog_record': node,
                         'staging_source_commit': COEXISTENCE_EVIDENCE, 'staging_source_path': staging_path,
                         'staging_source_sha256': sha(staging), 'staging_installer_reference': False,
                         'interpretation': 'Existing coexistence staging reads the original catalog/archives directly; the Libffi install branch is outside this executed staging path.'},
        'host_freshness': {'coexistence_base': COEXISTENCE_BASE, 'changed_paths_since_coexistence_base': host_records,
                           'changed_paths_since_659': [], 'whole_current_host_receipt_transfer_allowed': False,
                           'interpretation': 'Four authoring/native-value changes predate the latest659-to39e update; recorded original Host execution is not a wholesale qualification of current39e Host sources.'},
    }


def retained_host_assessment(root):
    records, parsed = [], {}
    for relative, (expected_bytes, expected_sha) in PRIVATE_INPUTS.items():
        path = root / relative
        info = path.lstat()
        if not stat.S_ISREG(info.st_mode) or info.st_size != expected_bytes or info.st_size > 128 * 1024:
            raise ValueError('private retained receipt size/type mismatch: ' + relative)
        raw = path.read_bytes()
        if sha(raw) != expected_sha:
            raise ValueError('private retained receipt hash mismatch: ' + relative)
        records.append({'path': relative, 'bytes': len(raw), 'sha256': expected_sha})
        parsed[relative] = json.loads(raw) if relative.endswith('.json') else raw.decode()
    source = parsed['fixture/SOURCE_MANIFEST.json']
    projection = parsed['fixture/PROJECTION.json']
    complete = {row['path']: row for row in parsed['fixture/FIXTURE_COMPLETE_MANIFEST.json']['files']}
    for relative in ['packages/HanlinRequestFileNativeHost/Package.swift',
                     'packages/HanlinRequestFileNativeHost/Sources/HanlinRequestFileNativeHost/NativeHost.swift']:
        row = complete[relative]
        raw = (root / 'fixture' / relative).read_bytes()
        if len(raw) != row['bytes'] or sha(raw) != row['sha256']:
            raise ValueError('private projection source differs from original complete fixture manifest')
    runtime_sources = [row for row in source['sourceFiles']
                       if 'RuntimeCore' in row.get('originalPath', '') or any(n in row.get('path', '') for n in REQUIRED_SYMBOL_NAMES)]
    if runtime_sources:
        raise ValueError('source projection unexpectedly includes original runtime prerequisites')
    link = root / LINK_MAP
    info = link.lstat()
    if not stat.S_ISREG(info.st_mode) or info.st_size != LINK_MAP_SIZE:
        raise ValueError('retained original link-map size/type mismatch')
    digest = hashlib.sha256()
    counts = {name: 0 for name in REQUIRED_SYMBOL_NAMES}
    with link.open('rb') as handle:
        for line in handle:
            digest.update(line)
            for name in counts:
                counts[name] += int(name.encode() in line)
    if digest.hexdigest() != LINK_MAP_SHA:
        raise ValueError('retained original link map differs from published hash')
    if any(counts.values()):
        raise ValueError('link-map evidence contains a requested runtime name; inspect before disposition')
    return {
        'mode': 'retained-mac2-host-evidence', 'private_root': str(root), 'input_identities': records,
        'source_projection': {'source_commit': source['sourceCommit'], 'source_tree': source['sourceTree'],
                              'original_production_and_fixture_sources': source['originalSwiftProductionAndFixtureFiles'],
                              'whole_test_sources': source['wholeTestSwiftFiles'], 'source_inventory_records': len(source['sourceFiles']),
                              'original_runtime_core_source_entries': [], 'fresh_whole_targets': projection['freshWholeTargets'],
                              'cached_whole_targets': projection['cachedWholeTargets'], 'scope': projection['scope'],
                              'retained_dependency_archive': projection['retainedArchive']},
        'native_host_anchor': parsed['fixture/packages/HanlinRequestFileNativeHost/Sources/HanlinRequestFileNativeHost/NativeHost.swift'],
        'link_map': {'path': LINK_MAP, 'bytes': LINK_MAP_SIZE, 'sha256': LINK_MAP_SHA, 'literal_match_counts': counts,
                     'scope': 'Authenticated original framework link-map text; not a new nm/binary/runtime observation'},
        'conclusion': 'This newly signed RequestFile consumer does not supply the original CPython Swift callback and complete RuntimeCore service graph needed for the planned three-engine experiment.',
        'header_visibility_caveat': 'Compiler module-map/include flags mention original Python/Node headers; header visibility is not a linked definition of HanlinPythonInvokeApple or its Swift/runtime dependencies.',
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--mode', choices=['git', 'host'], required=True)
    parser.add_argument('--git-repo', type=pathlib.Path)
    parser.add_argument('--host-root', type=pathlib.Path)
    args = parser.parse_args()
    started = datetime.datetime.now(datetime.timezone.utc).isoformat()
    if args.mode == 'git':
        if args.git_repo is None:
            parser.error('--git-repo is required for git mode')
        result = git_assessment(args.git_repo)
    else:
        if args.host_root is None:
            parser.error('--host-root is required for host mode')
        result = retained_host_assessment(args.host_root)
    print(json.dumps({'schema_version': 1, 'started_at': started,
                      'finished_at': datetime.datetime.now(datetime.timezone.utc).isoformat(),
                      'read_only': True, 'engine_build_stage_or_run_performed': False,
                      'product_acceptance': False, 'physical_device_acceptance': False,
                      'result': result}, sort_keys=True))


if __name__ == '__main__':
    main()
