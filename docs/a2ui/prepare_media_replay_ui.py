"""Prepare the original shared A2UI/media/TaskWorkspace packages in the UI test host.

When run, this exercises the shared SDK component path. Full ChatView/provider
and application persistence acceptance remain separate. The product project and
user data are never opened or modified.
"""
import argparse
import json
from pathlib import Path
import re
import sys
import subprocess
from prepare_exact_pin_proof import REPOSITORY, UPSTREAM, REVISION, sha

APP = 'docs/a2ui/MediaReplayUI/App.swift'
TEST = 'docs/a2ui/MediaReplayUI/MediaReplayUITests.swift'
FIXTURE = 'AI_HLYUITests/Fixtures/A2UIReplayMedia.jsonl'
SWIFTSOUP_URL = 'https://github.com/scinfu/SwiftSoup.git'
SWIFTSOUP_REVISION = 'bba848db50462894e7fc0891d018dfecad4ef11e'
TASKVIZ_URL = 'https://github.com/davidpovarsky/task-visualization-kit'
TASKVIZ_REVISION = 'c26ea9b07345e0950d2849830bb6e8883016d626'
PACKAGE_ROOTS = ('Packages/HanlinPresentationSDK', 'Packages/HanlinPlatform', 'Packages/HanlinAgentSDK')
MEDIA_CASES = (
    'testHistoryYouTubeAllowsOnlyExplicitLocalMedia',
    'testHistoryVideoAllowsExplicitLoadAndApprovedSource',
    'testHistoryAudioAllowsExplicitLoadAndApprovedSource',
    'testSealingALiveOwnerDoesNotGrantHistoryMediaPermission',
    'testParentDisabledBlocksAndUnloadsEveryMediaBuilder',
    'testBoundURLReplacementUnloadsEveryRequestedPlayer',
    'testBackgroundDisappearanceAndDisposalUnloadEveryPlayer',
    'testHistoryGalleryLoadsThreeRealSourcesAndNativeQuickLook',
    'testHistoryLinkPreviewFetchesRealMetadataWithoutGrantingFormAuthority',
    'testGalleryAndLinkSourceReplacementRequireAnotherRequest',
    'testGalleryAndLinkParentDisableAndBackgroundRevokeLocalLoading',
    'testPrivateGalleryAndCredentialedLinkSourcesHaveNoLoadControl',
)
WORKSPACE_CASES = (
    'testTaskWorkspaceUsesInstalledCatalogAndOriginalModeBinding',
    'testTaskWorkspaceWaitsForTypedAcknowledgmentAndReportsFailure',
    'testTaskWorkspaceDisableUnmountAndRetirementKeepOriginalAuthority',
    'testTaskWorkspaceRejectsUnknownSourcesInvalidModesAndHistoryActions',
    'testTaskWorkspacePendingHideCancelsAndRemountKeepsTheOwner',
    'testTaskWorkspacePendingDisableCancelsAndReenableAcceptsANewAction',
)


def package_inputs():
    # Keep the canonical manifests and their original relative source/resource
    # layout. No proof-only Package.swift or flattened compatibility aliases.
    selectors = [root + '/' + child for root in PACKAGE_ROOTS
                 for child in ('Package.swift', 'Sources', 'Tests', 'Examples', 'Vendor')]
    tracked = subprocess.check_output(
        ['git', '-C', str(REPOSITORY), 'ls-files', '-z', '--', *selectors], timeout=10)
    paths = sorted(REPOSITORY / name.decode('utf-8') for name in tracked.split(b'\0') if name)
    assert len(paths) == len(set(paths)) and paths, 'Missing or ambiguous package inputs'
    assert all(REPOSITORY / (root + '/Package.swift') in paths for root in PACKAGE_ROOTS)
    for path in paths:
        assert path.is_file() and not path.is_symlink(), path
    manifest = (REPOSITORY / PACKAGE_ROOTS[0] / 'Package.swift').read_text(encoding='utf-8')
    for url, revision in ((UPSTREAM, REVISION), (SWIFTSOUP_URL, SWIFTSOUP_REVISION),
                          (TASKVIZ_URL, TASKVIZ_REVISION)):
        pattern = (r'\.package\(\s*url:\s*"' + re.escape(url.removesuffix('.git')) +
                   r'(?:\.git)?",\s*revision:\s*"' + revision + r'"\s*\)')
        assert len(re.findall(pattern, manifest)) == 1, (url, revision)
    return paths


def plan():
    paths = package_inputs()
    paths += [REPOSITORY / path for path in [APP, TEST, FIXTURE]]
    cases = re.findall(r'^    func (test\w+)\(', (REPOSITORY / TEST).read_text(encoding='utf-8'), re.M)
    assert cases == list(MEDIA_CASES + WORKSPACE_CASES) and len(cases) == len(set(cases)), cases
    # Authenticate parseable complete fixture frames before dispatch; SDK validation is native.
    frames = [json.loads(line) for line in (REPOSITORY / FIXTURE).read_text(encoding='utf-8').splitlines()]
    assert len(frames) == 3 and all(frame['version'] == '1.0' for frame in frames)
    return {'scope': 'shared SDK component UI; full app/provider/domain persistence/Share/Snippet/physical NOT_RUN',
            'upstream': UPSTREAM, 'revision': REVISION, 'taskviz_revision': TASKVIZ_REVISION,
            'package_roots': list(PACKAGE_ROOTS), 'source_bytes': sum(p.stat().st_size for p in paths),
            'media_cases': list(MEDIA_CASES), 'workspace_cases': list(WORKSPACE_CASES), 'cases': cases,
            'files': [{'path': p.relative_to(REPOSITORY).as_posix(), 'sha256': sha(p.read_bytes())} for p in paths],
            'project_spec_sha256': sha(json.dumps(spec(), indent=2).encode())}


def spec():
    common = {'GENERATE_INFOPLIST_FILE': 'YES', 'SWIFT_VERSION': '6.0',
              'CODE_SIGNING_ALLOWED': 'NO', 'TARGETED_DEVICE_FAMILY': '1,2',
              'SWIFT_ACTIVE_COMPILATION_CONDITIONS': '$(inherited) DEBUG HANLIN_A2UI_POC'}
    return {'name': 'MediaReplay', 'options': {'deploymentTarget': {'iOS': '27.0'}},
            'settings': {'base': common},
            'packages': {'A2UI': {'url': UPSTREAM, 'revision': REVISION},
                         'SwiftSoup': {'url': SWIFTSOUP_URL, 'revision': SWIFTSOUP_REVISION},
                         'TaskVisualizationKit': {'url': TASKVIZ_URL, 'revision': TASKVIZ_REVISION},
                         'HanlinPresentationSDK': {'path': PACKAGE_ROOTS[0]}},
            'targets': {
                'MediaReplay': {'type': 'application', 'platform': 'iOS',
                    'settings': {'base': {'PRODUCT_BUNDLE_IDENTIFIER': 'ai.hanlin.media-replay-proof',
                        'INFOPLIST_KEY_UIApplicationSceneManifest_Generation': 'YES',
                        'INFOPLIST_KEY_UILaunchScreen_Generation': 'YES'}},
                    'sources': [{'path': 'App/App.swift'},
                        {'path': 'App/A2UIReplayMedia.jsonl', 'buildPhase': 'resources'}],
                    'dependencies': [{'package': 'A2UI', 'product': product} for product in
                        ['A2UISwiftCore', 'A2UISwiftUI', 'BasicCatalog', 'BasicCatalogSwiftUI']]
                        + [{'package': 'SwiftSoup', 'product': 'SwiftSoup'},
                           {'package': 'TaskVisualizationKit', 'product': 'TaskVisualizationKit'}]
                        + [{'package': 'HanlinPresentationSDK', 'product': product} for product in
                           ['HanlinA2UI', 'HanlinPresentationKit', 'HanlinTaskVisualizationUI']]},
                'MediaReplayUITests': {'type': 'bundle.ui-testing', 'platform': 'iOS',
                    'sources': ['UITests'], 'dependencies': [{'target': 'MediaReplay'}],
                    'settings': {'base': {'PRODUCT_BUNDLE_IDENTIFIER': 'ai.hanlin.media-replay-proof.uitests',
                                         'TEST_TARGET_NAME': 'MediaReplay'}}}},
            'schemes': {'MediaReplay': {'build': {'targets': {'MediaReplay': 'all'}},
                                      'test': {'targets': ['MediaReplayUITests']}}}}


def verify_media_pins(lock):
    from prepare_exact_pin_proof import verify_pin
    verify_pin(lock)
    pins = [p for p in lock['pins'] if p.get('identity') == 'swiftsoup']
    assert len(pins) == 1 and pins[0]['location'].removesuffix('.git') == SWIFTSOUP_URL.removesuffix('.git')
    assert pins[0]['state']['revision'] == SWIFTSOUP_REVISION
    product_lock = json.loads((REPOSITORY / 'AI_HLY.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved').read_text())
    original = [p for p in product_lock['pins'] if p.get('identity') == 'swiftsoup']
    assert len(original) == 1 and original[0]['state']['revision'] == SWIFTSOUP_REVISION
    workspace = [p for p in lock['pins'] if p.get('identity') == 'task-visualization-kit']
    assert len(workspace) == 1 and workspace[0]['location'].removesuffix('.git') == TASKVIZ_URL
    assert workspace[0]['state']['revision'] == TASKVIZ_REVISION


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path)
    args = parser.parse_args()
    inputs = plan()
    if args.output:
        target = args.output.resolve()
        if sys.platform != 'darwin' or target.exists() or target.is_relative_to(REPOSITORY):
            raise ValueError('Use a fresh macOS scratch directory outside the checkout')
        target.mkdir()
        for row in inputs['files']:
            original = REPOSITORY / row['path']
            data = original.read_bytes()
            assert sha(data) == row['sha256'], row['path']
            if row['path'] in [APP, FIXTURE]:
                destination = target / 'App' / original.name
            elif row['path'] == TEST:
                destination = target / 'UITests' / original.name
            else:
                assert any(row['path'].startswith(root + '/') for root in PACKAGE_ROOTS), row['path']
                destination = target / row['path']
            destination.parent.mkdir(parents=True, exist_ok=True)
            destination.write_bytes(data)
        (target / 'project.json').write_bytes(json.dumps(spec(), indent=2).encode())
        (target / 'proof-inputs.json').write_bytes((json.dumps(inputs, indent=2) + '\n').encode())
    print(json.dumps(inputs, indent=2))


if __name__ == '__main__':
    main()
