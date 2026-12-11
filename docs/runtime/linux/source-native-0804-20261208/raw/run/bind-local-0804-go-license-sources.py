#!/usr/bin/env python3
"""Read-only binding of closed local source receipts to existing license inventories."""
import base64
import datetime
import hashlib
import json
import pathlib
import stat
import subprocess
import zipfile

REPO = pathlib.Path('/Users/m1/builds/hanlin-linux-native-0804-ff770f81/source')
ROOT = pathlib.Path('/Users/m1/builds/hanlin-linux-native-0804-ff770f81/evidence/native-r2')
PRIVATE_ROOT = pathlib.Path('/Users/m1/builds/hanlin-linux-native-0804-ff770f81')
PRIOR_ROOT = '2fd54ff72c0ceaa7d16f6497416f0f3a7a76c374'
PRIOR_ADDITIONAL = 'ffc2674f0ee22cb409804097a3a9e7e9361ecd05'
PRODUCER = '3e36254af48c34214e739f5b5a0c09ae220a49ca'
PRIOR_PRODUCER = '05619decd1b7af167232d589cbd9081931d2ad51'
CURRENT_SINGTUN_VERSION = 'v0.9.7-0.20261208115507-8bea429fe24d'
RUN = 'hanlin-local-0804-ff770f81-20261208-02'


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def json_file(relative):
    path = ROOT / relative
    info = path.lstat()
    if not stat.S_ISREG(info.st_mode) or info.st_size > 2 * 1024 * 1024:
        raise ValueError('receipt is not a bounded regular file: ' + relative)
    raw = path.read_bytes()
    return json.loads(raw), {'path': relative, 'bytes': len(raw), 'sha256': sha(raw)}


def git_json(commit, path):
    raw = subprocess.run(['git', 'show', commit + ':' + path], cwd=REPO,
                         capture_output=True, check=True, timeout=10).stdout
    return json.loads(raw), {'commit': commit, 'path': path, 'bytes': len(raw), 'sha256': sha(raw)}


def safe_relative(path):
    value = pathlib.PurePosixPath(path)
    if value.is_absolute() or any(part in ('', '.', '..') for part in value.parts):
        raise ValueError('unsafe retained path')
    candidate = ROOT.joinpath(*value.parts)
    if ROOT.resolve() not in candidate.resolve().parents:
        raise ValueError('retained path escapes source evidence')
    return candidate


def verify_bytes(path, size, digest, maximum=32 * 1024 * 1024):
    before = path.lstat()
    if not stat.S_ISREG(before.st_mode) or before.st_size != size or size > maximum:
        raise ValueError('artifact size/type mismatch: ' + str(path))
    h = hashlib.sha256()
    with path.open('rb') as handle:
        for chunk in iter(lambda: handle.read(256 * 1024), b''):
            h.update(chunk)
    after = path.lstat()
    if (before.st_ino, before.st_size, before.st_mtime_ns) != (after.st_ino, after.st_size, after.st_mtime_ns):
        raise ValueError('artifact changed during binding: ' + str(path))
    if h.hexdigest() != digest:
        raise ValueError('artifact digest mismatch: ' + str(path))


def verify_modules(actual, expected, scope):
    wanted = {(row['module'], row['version']): row for row in expected}
    seen = set()
    results = []
    for row in actual:
        key = (row['path'], row['version'])
        if key not in wanted or key in seen:
            raise ValueError('unexpected/duplicate source module: ' + str(key))
        seen.add(key)
        old = wanted[key]
        if (row['sha256'], row['sizeBytes'], row['goSum'], row['goModSum']) != (
                old['zip_sha256'], old['zip_bytes'], old['recomputed_go_h1'], old['archive_go_mod_h1']):
            raise ValueError('module differs from existing license inventory: ' + str(key))
        if row['contentH1Verified'] is not True:
            raise ValueError('collector did not authenticate module content')
        archive = safe_relative(row['archive'])
        verify_bytes(archive, row['sizeBytes'], row['sha256'])
        manifest = safe_relative(row['manifest'])
        verify_bytes(manifest, row['manifestDigest']['sizeBytes'], row['manifestDigest']['sha256'], 256 * 1024)
        raw_mod = manifest.read_bytes()
        with zipfile.ZipFile(archive) as handle:
            member = row['path'] + '@' + row['version'] + '/go.mod'
            info = handle.getinfo(member)
            if info.file_size != len(raw_mod):
                raise ValueError('separate .mod differs in size from authenticated ZIP')
            if handle.read(member) != raw_mod:
                raise ValueError('separate .mod differs from authenticated ZIP bytes')
        mod_h1 = 'h1:' + base64.b64encode(hashlib.sha256((sha(raw_mod) + '  go.mod\n').encode()).digest()).decode()
        if mod_h1 != row['goModSum']:
            raise ValueError('separate .mod content hash differs from prior authenticated pin')
        results.append({'module': row['path'], 'version': row['version'], 'scope': scope,
                        'archive': row['archive'], 'archive_bytes': row['sizeBytes'], 'archive_sha256': row['sha256'],
                        'manifest': row['manifest'], 'manifest_bytes': len(raw_mod), 'manifest_sha256': sha(raw_mod),
                        'module_h1': row['goSum'], 'go_mod_h1': mod_h1,
                        'archive_bytes_match_existing_license_inventory': True,
                        'separate_manifest_matches_authenticated_archive': True,
                        'prior_review_commit': PRIOR_ADDITIONAL if ((row['path'].startswith('golang.org/x/') and scope == 'original bootstrap') or (row['path'], row['version']) == ('github.com/sagernet/sing-tun', CURRENT_SINGTUN_VERSION)) else PRIOR_ROOT})
    if seen != set(wanted):
        raise ValueError('missing actual retained source modules')
    return results


def main():
    started = datetime.datetime.now(datetime.timezone.utc).isoformat()
    prior, prior_id = git_json(PRIOR_ROOT, 'docs/runtime/linux/go-license-review-20261208/archives/archive-review.json')
    additional, additional_id = git_json(PRIOR_ADDITIONAL, 'docs/runtime/linux/go-additional-license-review-20261208/archive-review.json')
    receipt, receipt_id = json_file('receipt.json')
    root_modules, root_id = json_file('source/go-modules.json')
    retention, retention_id = json_file('source/go-modules-retention.json')
    bootstrap, bootstrap_id = json_file('source/go-bootstrap-tools.json')
    if receipt['sourceRevision'] != PRODUCER or prior['source_revision'] != PRIOR_PRODUCER:
        raise ValueError('wrong original producer revision')
    if receipt['status'] != 'BUILT' or receipt['producerOutcome'] != 'success':
        raise ValueError('original native build receipt is not closed BUILT')
    if receipt['goVersion'] != 'go1.26.8' or receipt['executorKind'] != 'local-native-continuation':
        raise ValueError('unexpected producer/toolchain execution kind')
    execution = receipt['execution']
    if execution['localRunID'] != RUN or execution['kind'] != 'local-native-continuation':
        raise ValueError('unexpected local run identity')
    if bootstrap['execution'] != execution or retention['execution'] != execution:
        raise ValueError('retention execution identity differs from native receipt')
    if bootstrap['sourceRevision'] != PRODUCER or retention['sourceRevision'] != PRODUCER:
        raise ValueError('retention source identity differs')
    for item in [bootstrap, retention]:
        if item['status'] != 'COMPLETE' or item['errors'] != [] or item['distributionAllowed'] is not False:
            raise ValueError('incomplete retention or unsupported distribution claim')
    if receipt['bootstrapTools'] != bootstrap:
        raise ValueError('bootstrap manifest differs from embedded native receipt')
    if receipt['goModuleRetention'] != {'sha256': retention_id['sha256'], 'sizeBytes': retention_id['bytes']}:
        raise ValueError('native receipt does not bind actual module retention manifest')
    if retention['inventory'] != {'sha256': root_id['sha256'], 'sizeBytes': root_id['bytes']}:
        raise ValueError('retention does not bind actual module array')
    if receipt['goModuleSourceCount'] != 24 or retention['retainedCount'] != 24 or len(root_modules) != 24:
        raise ValueError('wrong original declared-module count')
    spec = json.loads((PRIVATE_ROOT / 'local-spec-r2.json').read_bytes())
    if receipt['sourceProfile'] != spec['sourceProfile'] or receipt['sourceProfile']['name'] != 'original-0804':
        raise ValueError('current source profile differs from frozen0804 specification')
    if receipt['originExecution'] != {'GITHUB_REPOSITORY':'davidpovarsky/hanlin-ai','GITHUB_SHA':'08eb5e7c245fa31dfc2050c16def565f97a31599','GITHUB_RUN_ID':'48077466209','GITHUB_RUN_ATTEMPT':'1'}:
        raise ValueError('wrong current-run source origin')
    upstream = PRIVATE_ROOT / 'upstream-source'
    if subprocess.check_output(['git','rev-parse','HEAD'],cwd=upstream,text=True,timeout=10).strip() != PRODUCER:
        raise ValueError('current original producer checkout identity differs')
    current_source_inputs = {}
    for name, key in [('go.mod','goMod'),('go.sum','goSum')]:
        raw = subprocess.check_output(['git','show',PRODUCER+':'+name],cwd=upstream,timeout=10)
        if len(raw)>65536 or receipt[key] != {'sizeBytes':len(raw),'sha256':sha(raw)}:
            raise ValueError('current producer pin bytes differ from exact original Git object')
        current_source_inputs[name] = {'producer':PRODUCER,'bytes':len(raw),'sha256':sha(raw)}
    candidate_singtun = next(r for r in additional['modules'] if r['module']=='github.com/sagernet/sing-tun')
    if candidate_singtun['version'] != CURRENT_SINGTUN_VERSION:
        raise ValueError('additional license inventory does not contain exact0804 sing-tun')
    expected_current_root = [r for r in prior['modules'] if r['module']!='github.com/sagernet/sing-tun'] + [candidate_singtun]
    if len(expected_current_root)!=24:
        raise ValueError('current24 root review must be23 unchanged plus exact previously reviewed sing-tun')
    original_gomobile = next(row for row in prior['modules'] if row['module'] == 'github.com/sagernet/gomobile')
    older_bootstrap = [row for row in additional['modules'] if row['module'].startswith('golang.org/x/')]
    if {(r['module'], r['version']) for r in older_bootstrap} != {
            ('golang.org/x/mod', 'v0.27.0'), ('golang.org/x/sync', 'v0.16.0'), ('golang.org/x/tools', 'v0.36.0')}:
        raise ValueError('prior additional review does not describe the three original tool versions')
    root_results = verify_modules(root_modules, expected_current_root, 'original producer root requirements')
    bootstrap_results = verify_modules(bootstrap['modules'], [original_gomobile] + older_bootstrap, 'original bootstrap')
    expected_selected = {(r['module'], r['version'], r['module_h1']) for r in bootstrap_results}
    tools = []
    if set(bootstrap['tools']) != {'gomobile', 'gobind'}:
        raise ValueError('expected both actual original bootstrap tools')
    for name, record in bootstrap['tools'].items():
        if record['status'] != 'VERIFIED':
            raise ValueError('tool metadata not verified')
        info_path = safe_relative(record['buildInfo'])
        verify_bytes(info_path, record['buildInfoDigest']['sizeBytes'], record['buildInfoDigest']['sha256'], 65536)
        text = info_path.read_text()
        first, *lines = text.splitlines()
        executable, version = first.rsplit(': ', 1)
        binary = pathlib.Path(executable)
        if binary != PRIVATE_ROOT / 'go/bin' / name or version != 'go1.26.8':
            raise ValueError('unexpected installed bootstrap tool path or Go version')
        verify_bytes(binary, record['binary']['sizeBytes'], record['binary']['sha256'], 16 * 1024 * 1024)
        parsed, tool_path, settings = set(), None, {}
        for line in lines:
            fields = line.split()
            if not fields:
                continue
            if fields[0] in ('mod', 'dep'):
                if len(fields) != 4:
                    raise ValueError('unexpected tool module metadata')
                parsed.add(tuple(fields[1:]))
            elif fields[0] == 'path':
                tool_path = fields[1]
            elif fields[0] == 'build' and len(fields) > 1 and '=' in fields[1]:
                key, value = fields[1].split('=', 1)
                settings[key] = value
        declared = {(r['path'], r['version'], r['goSum']) for r in record['selectedModules']}
        if parsed != expected_selected or declared != parsed or len(record['selectedModules']) != 4:
            raise ValueError('actual tool-selected module metadata differs from reviewed module bytes')
        if tool_path != 'github.com/sagernet/gomobile/cmd/' + name:
            raise ValueError('wrong original tool package')
        if settings.get('GOOS') != 'darwin' or settings.get('GOARCH') != 'arm64':
            raise ValueError('wrong native tool target')
        tools.append({'name': name, 'binary_path': str(binary), 'binary_bytes': record['binary']['sizeBytes'],
                      'binary_sha256': record['binary']['sha256'], 'current_binary_bytes_match_collector': True,
                      'go_version': version, 'tool_package': tool_path, 'build_info': record['buildInfo'],
                      'build_info_sha256': record['buildInfoDigest']['sha256'], 'build_info_bytes': record['buildInfoDigest']['sizeBytes'],
                      'parsed_module_count': len(parsed), 'selected_modules_match_reviewed_archives': True,
                      'goos': settings['GOOS'], 'goarch': settings['GOARCH']})
    actual_singtun = next(r for r in root_results if r['module'] == 'github.com/sagernet/sing-tun')
    if actual_singtun['version'] != candidate_singtun['version']:
        raise ValueError('actual0804 sing-tun differs from exact previously reviewed additional source')
    for row in [receipt_id, root_id, retention_id, bootstrap_id]:
        verify_bytes(safe_relative(row['path']), row['bytes'], row['sha256'], 2 * 1024 * 1024)
    result = {'schema_version': 1, 'status': 'ACTUAL_LOCAL_SOURCE_LICENSE_IDENTITIES_BOUND',
              'started_at': started, 'finished_at': datetime.datetime.now(datetime.timezone.utc).isoformat(),
              'scope': 'Closed local original0804 native producer binding:23 unchanged root modules from prior0801 review plus exact8bea sing-tun from additional review; four bootstrap sources bound by exact bytes. Existing legal text review reused without relabeling prior source or execution.',
              'source_revision': PRODUCER, 'execution': execution, 'origin_execution': receipt['originExecution'],
              'receipts': [receipt_id, bootstrap_id, root_id, retention_id],
              'prior_license_inventory_records': [prior_id, additional_id],
              'root_modules': root_results, 'bootstrap_modules': bootstrap_results, 'bootstrap_tools': tools,
              'summary': {'root_module_archives': 24, 'bootstrap_module_archives': 4,
                          'distinct_module_versions': len({(r['module'], r['version']) for r in root_results + bootstrap_results}),
                          'archive_bytes_hashed': sum(r['archive_bytes'] for r in root_results + bootstrap_results),
                          'both_tool_binary_bytes_hashed': sum(r['binary_bytes'] for r in tools),
                          'all_archives_match_prior_review': True, 'all_separate_go_mod_files_match_authenticated_archives': True},
              'current_source_input_bindings': current_source_inputs,
              'review_reuse': {'prior_source_revision': PRIOR_PRODUCER, 'current_source_revision': PRODUCER,
                              'unchanged_root_archives':23,'additional_exact_sing_tun_archives':1,
                              'actual0804_sing_tun':actual_singtun['version'],
                              'prior_inventory_execution_or_release_relabelled':False},
              'method': 'Current archives and installed tool binaries SHA256 hashed read-only; current .mod bytes compared with authenticated ZIP members and original h1 pins; original independently recomputed ZIP content-h1 evidence reused via exact ZIP byte identity; recorded go version -m text parsed, not reexecuted.',
              'no_new_build_test_download_or_source_execution': True,
              'target_linked_package_graph_proven': False, 'full_license_clearance': False,
              'distribution_accepted': False, 'product_accepted': False, 'physical_device_accepted': False,
              'security_accepted': False, 'hosted_apple_job_claim': False,
              'functional_smoke_scope': 'Separate actual same-run canonical functional receipt; this read-only identity audit does not repeat or certify runtime execution'}
    print(json.dumps(result, sort_keys=True))


if __name__ == '__main__':
    main()
