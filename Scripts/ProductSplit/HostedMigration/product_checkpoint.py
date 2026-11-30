"""Read-only identity seal for all products of the original MiniApps scheme."""
import hashlib
import json
import os
from pathlib import Path
import plistlib
import stat


def digest(path):
    with path.open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def inventory(base):
    rows = []
    for path in [base] + sorted(base.rglob('*')):
        value = path.lstat()
        row = {'path': str(path.relative_to(base)), 'mode': stat.S_IMODE(value.st_mode)}
        if stat.S_ISLNK(value.st_mode):
            row.update(kind='symlink', target=os.readlink(path))
        elif stat.S_ISDIR(value.st_mode):
            row['kind'] = 'directory'
        elif stat.S_ISREG(value.st_mode):
            row.update(kind='file', bytes=value.st_size, sha256=digest(path))
        else:
            raise RuntimeError('Unsupported built product entry: ' + str(path))
        rows.append(row)
    return rows


def capture(derived, evidence, sdk, architecture, platform_path, state):
    products = derived / 'Build/Products'
    descriptor = products / ('HanlinMiniApps_iphonesimulator' + sdk + '-' + architecture + '.xctestrun')
    value = plistlib.loads(descriptor.read_bytes())
    if 'TestConfigurations' in value:
        configurations = value['TestConfigurations']
        assert len(configurations) == 1, 'Multiple native configurations need explicit admission'
        targets = {row['BlueprintName']: row for row in configurations[0]['TestTargets']}
        assert len(targets) == len(configurations[0]['TestTargets'])
    else:
        targets = {name: row for name, row in value.items() if not name.startswith('__')}
    expected = {'HanlinMiniAppsBootstrapTests', 'HanlinMiniAppsTests', 'HanlinMiniAppsUITests'}
    assert set(targets) == expected, 'Original scheme must produce all three test bundles'
    debug = products / 'Debug-iphonesimulator'
    expected_bundles = {
        'HanlinMiniAppsBootstrapTests': debug / 'HanlinMiniAppsBootstrapTests.xctest',
        'HanlinMiniAppsTests': debug / 'HanlinMiniApps.app/PlugIns/HanlinMiniAppsTests.xctest',
        'HanlinMiniAppsUITests': debug / 'HanlinMiniAppsUITests-Runner.app/PlugIns/HanlinMiniAppsUITests.xctest',
    }
    def resolve(text, host=None):
        result = text.replace('__TESTROOT__', str(products)).replace('__PLATFORMS__', str(Path(platform_path).parent))
        if host is not None:
            result = result.replace('__TESTHOST__', str(host))
        assert '__' not in result, 'Unresolved xctestrun path macro'
        return Path(result).resolve(strict=True)
    resolved = {}
    for name, row in targets.items():
        host = resolve(row['TestHostPath'])
        bundle = resolve(row['TestBundlePath'], host)
        assert bundle == expected_bundles[name].resolve(strict=True)
        info = plistlib.loads((bundle / 'Info.plist').read_bytes())
        executable = info['CFBundleExecutable']
        assert Path(executable).name == executable and (bundle / executable).is_file()
        resolved[name] = {'testHost': str(host), 'testBundle': str(bundle),
                          'bundleIdentifier': info['CFBundleIdentifier'],
                          'testExecutableSHA256': digest(bundle / executable)}
        if name == 'HanlinMiniAppsUITests':
            assert resolve(row['UITargetAppPath']) == (debug / 'HanlinMiniApps.app').resolve(strict=True)
    roots = {'app': debug / 'HanlinMiniApps.app',
             'uiRunner': debug / 'HanlinMiniAppsUITests-Runner.app',
             'bootstrapTests': debug / 'HanlinMiniAppsBootstrapTests.xctest'}
    snapshot = {'source': state['sha'], 'descriptor': str(descriptor),
                'descriptorSHA256': digest(descriptor), 'targets': resolved,
                'roots': {name: {'path': str(path), 'entries': inventory(path)} for name, path in roots.items()}}
    (evidence / 'original-three-bundle-products.json').write_text(json.dumps(snapshot, indent=2) + '\n')
    state['original_three_bundles'] = {'status': 'BUILT_AND_PATHS_HASHES_MODES_VERIFIED',
        'descriptorSHA256': snapshot['descriptorSHA256'], 'testTargets': sorted(expected),
        'productManifestSHA256': digest(evidence / 'original-three-bundle-products.json')}


def verify_after(evidence):
    path = evidence / 'original-three-bundle-products.json'
    if not path.exists():
        return {'status': 'NOT_CREATED_BUILD_OR_PACKAGING_FAILED'}
    before = json.loads(path.read_bytes())
    assert digest(Path(before['descriptor'])) == before['descriptorSHA256']
    for row in before['roots'].values():
        assert inventory(Path(row['path'])) == row['entries'], 'Actual built product changed during XCTest'
    return {'status': 'UNCHANGED_AFTER_ORIGINAL_XCTEST', 'productManifestSHA256': digest(path)}
