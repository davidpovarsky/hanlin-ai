#!/usr/bin/env python3
"""Project closed R6 text evidence; never resolve, download, verify or run APKs.

This is a one-off evidence reader. The original compatibility parser is reused
only for package-database decoding. Full indexes and binary payloads are never
opened. The output is a custom evidence schema, not SPDX/CycloneDX certification.
"""
import argparse
import collections
import datetime
import hashlib
import importlib.util
import json
import re
import subprocess
import sys
from pathlib import Path

sys.dont_write_bytecode = True
BASE = 'e059cdf1c69c176b98938e343053ac49380461c9'
RUN = 'docs/runtime/linux/functional-compatibility-run-r6-20261208/'
POC = 'Scripts/Runtime/linux-poc/'
COMPAT = POC + 'compatibility/'
BUSYBOX = 'docs/runtime/linux/busybox-disposition-20261208/'
APK = 'docs/runtime/linux/functional-compatibility-source-20261208/cli-references/'
ROOTFS_SHA = 'd5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672'
LOCKS = {
    POC + 'compatibility_contract.py': '01c5b31085a1cd61aa692e9388507e44bf2e8739c1de7e193ed8b40cbc6ef4f9',
    COMPAT + 'catalog.json': 'fd4fc0ddc8075ad307cb0b568687ec48f2177b938aefb46a656c7e69455fb48d',
    COMPAT + 'installed-rootfs.db': '3f2dc44df77d221b0c2ddb47fc4df82524d27770aab1ea94074a4697eaed7792',
    POC + 'evidence/20261208/upstream/alpine-rootfs-sbom.json': 'd63ee8d2c48a0c4e730c87ec439b7d45a876cd9386903733f4f77852d985a42b',
    RUN + 'attempt-summary.json': 'ba4c58ce8b339bf22ef3c27d78bdb6707aa6b0a99f074d5c9ccfd4edf3e26b82',
    RUN + 'manifest.json': '0d4699f1cee9ab109d88f41a875357662290e6458ac37632e193ac4f3658c922',
    RUN + 'raw/final-db': 'a4ebb3fbdb09a892c05580428a4725cdd916ba983e62f4a458ce0e3cf6c296f4',
    RUN + 'raw/apk-installed.stdout': '80aec44c42c8f0dccaad24d653cadc6b274f525e2347d82b6401b847b67fea08',
    RUN + 'raw/apk-query.stdout': '146b61bcb9ea7d57e4f562f68df389b41ee123bb791865b3ffe33c798b2f0f06',
    RUN + 'receipts/authenticated-package-payloads.json': '49ea442001c4762644620c4572b32776baa28c6c6f25ab07b28a5af6e0717aa3',
    RUN + 'receipts/inputs-before.json': '14be98be3cd150752e5284af403e2c79fd8a663bf66a6d3e458c37fd06d81930',
    RUN + 'receipts/inputs-after.json': '14be98be3cd150752e5284af403e2c79fd8a663bf66a6d3e458c37fd06d81930',
    RUN + 'review/closed/attempt-r6-result-review.json': '5978165544573ada2246b6f22975bc1debd30ba6d2bdb30e58e48f159eab7346',
    COMPAT + 'fixtures.json': '5cb73ba7b4aae55016271568cd50b0cc39a475dffe33fc8a949fb462d5deed08',
}


def require(ok, text):
    if not ok:
        raise ValueError(text)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def encode(value):
    return (json.dumps(value, ensure_ascii=False, sort_keys=True, indent=2, allow_nan=False) + '\n').encode()


class Inputs:
    def __init__(self, repository):
        self.repository = repository
        self.records = {}
        self.cache = {}

    def read(self, relative):
        if relative in self.cache:
            return self.cache[relative]
        require(relative.startswith(('Scripts/', 'docs/')) and '..' not in Path(relative).parts,
                'unexpected evidence path')
        require(not relative.endswith(('.apk', '.bin', '.whl', '.zip', '.tar.gz', '.tar.bz2')),
                'binary payload read is outside this projection')
        path = self.repository / relative
        require(path.is_file() and not path.is_symlink(), 'regular text input required: ' + relative)
        data = path.read_bytes()
        require(len(data) <= 4 * 1024**2, 'text input exceeds bound')
        data.decode('utf-8')
        committed = subprocess.check_output(['git', 'show', BASE + ':' + relative],
                                            cwd=self.repository, timeout=10)
        require(data == committed, 'input differs from closed Git snapshot: ' + relative)
        digest = sha(data)
        require(relative not in LOCKS or digest == LOCKS[relative], 'pinned input mismatch: ' + relative)
        self.records[relative] = {'path': relative, 'bytes': len(data), 'sha256': digest,
                                 'gitBlob': hashlib.sha1(b'blob ' + str(len(data)).encode() + b'\0' + data).hexdigest()}
        self.cache[relative] = data
        return data

    def json(self, relative):
        return json.loads(self.read(relative))

    def ref(self, relative):
        self.read(relative)
        return dict(self.records[relative])


def by_name(rows):
    result = {x['name']: x for x in rows}
    require(len(result) == len(rows), 'duplicate query package')
    return result


def header_only(data):
    """Preserve every package-header field, stopping before file inventory F:."""
    result = {}
    for block in data.decode().strip().split('\n\n'):
        fields = {}
        for line in block.splitlines():
            if line.startswith('F:'):
                break
            require(len(line) >= 2 and line[1] == ':', 'unexpected installed header line')
            fields.setdefault(line[0], []).append(line[2:])
        require(len(fields.get('P', [])) == 1, 'one header name required')
        require(fields['P'][0] not in result, 'duplicate installed header')
        result[fields['P'][0]] = fields
    return result


def one(fields, key, default=None):
    values = fields.get(key, [])
    require(len(values) <= 1, 'repeated header field ' + key)
    return values[0] if values else default


def tokens(fields, key):
    return [token for raw in fields.get(key, []) for token in raw.split()]


def source_coverage(inputs):
    """Read ordinary recipe/manifest metadata only; no patch/archive contents."""
    busy_recipe = inputs.read(BUSYBOX + 'inputs/APKBUILD')
    busy_checks = inputs.json(BUSYBOX + 'inputs/checksums.json')
    busy_manifest = inputs.json(BUSYBOX + 'manifest.json')
    busy_source = inputs.json(BUSYBOX + 'http/busybox-source.receipt.json')
    busy_ref_path = 'docs/runtime/linux/rootfs-security-20261208/http/busybox-pinned-apkbuild.receipt.json'
    busy_ref = inputs.json(busy_ref_path)
    require(sha(busy_recipe) == 'cb3b747181db45907d3cbff3f58b7496386f9df92199ae14884cbb884837b0ff', 'BusyBox recipe identity')
    require(busy_source['body_sha256'] == '34f9ea6ff8636f2c9241153b9114eefa9e65674a45318ae1ef95bb5f31c53bb2'
            and busy_source['apkbuild_sha512_verified'] is True, 'inherited BusyBox source receipt')
    represented = []
    missing = []
    for name, declared_sha512 in sorted(busy_checks.items()):
        # Match original declared inputs, not later selected patch excerpts that
        # legitimately share basenames while containing only a subset of bytes.
        original_paths = {name, 'inputs/' + name, 'patches/' + name}
        matches = [row for row in busy_manifest['files'] if row['path'] in original_paths]
        require(len(matches) <= 1, 'ambiguous ordinary recipe input manifest entry')
        if matches:
            represented.append({'declaredFilename': name, 'declaredSHA512': declared_sha512,
                                'retainedManifestEntry': matches[0]})
        else:
            missing.append({'declaredFilename': name, 'declaredSHA512': declared_sha512})
    require((len(busy_checks), len(represented), len(missing)) == (74, 44, 30), 'closed BusyBox source inventory changed')
    apk_recipe = inputs.read(APK + 'apk-tools.APKBUILD').decode()
    apk_ref = inputs.json(APK + 'apk-tools-aports-reference.json')
    apk_patch = inputs.json(APK + 'apk-tools-vendor-patch-receipt.json')
    apk_license = inputs.json(APK + 'license-reference-receipt.json')
    require(apk_ref['sourceRevision'] == '2352a603e541c6c9f08c6099c8c101178779fb7d', 'apk-tools recipe revision')
    require(apk_ref['sha256'] == sha(apk_recipe.encode()), 'apk-tools recipe receipt binding')
    require(apk_patch.get('apkbuildChecksumVerified') is True, 'inherited vendor patch checksum receipt')
    source_match = re.search(r'^source="([^\"]*)"', apk_recipe, re.MULTILINE)
    checksum_match = re.search(r'^sha512sums="([^\"]*)"', apk_recipe, re.MULTILINE)
    require(source_match and checksum_match, 'quoted source/checksum declarations required')
    apk_declared = []
    for line in checksum_match.group(1).strip().splitlines():
        match = re.fullmatch(r'([0-9a-f]{128})\s+(\S+)', line.strip())
        require(match is not None, 'unexpected declared checksum syntax')
        apk_declared.append({'filename': match.group(2), 'declaredSHA512': match.group(1)})
    require(len(apk_declared) == 2, 'apk-tools source declaration count')
    return {
        'busybox': {
            'origin': 'busybox', 'aportsCommit': '670c4c332e98ff2e88db95867c088c82161d1cf5',
            'exactRecipe': inputs.ref(BUSYBOX + 'inputs/APKBUILD'),
            'recipeAuthenticationReceipt': inputs.ref(busy_ref_path),
            'sourceArchive': {'authenticationReceipt': inputs.ref(BUSYBOX + 'http/busybox-source.receipt.json'),
                              'url': busy_source['url'], 'bytes': busy_source['body_bytes'],
                              'sha256Inherited': busy_source['body_sha256'],
                              'sha512Inherited': busy_source['body_sha512'],
                              'receiptReportsRecipeSHA512Verified': True, 'rehashedHere': False},
            'inputManifest': inputs.ref(BUSYBOX + 'manifest.json'),
            'declaredChecksumMetadata': inputs.ref(BUSYBOX + 'inputs/checksums.json'),
            'declaredInputCount': 74, 'representedInRetainedManifest': represented,
            'representedInputCount': 44, 'notRepresentedInputCount': 30,
            'notRepresentedInputs': missing,
            'coverageStatus': 'EXACT_RECIPE_AND_PARTIAL_SOURCE_INPUT_RETENTION',
            'correspondingSourceCompleteness': 'NOT_ESTABLISHED',
            'limits': [
                'Manifest representation is inherited evidence, not a new file/hash verification.',
                'Missing names include support source, configuration and service inputs; some may apply only to sibling subpackages.',
                'No per-subpackage source-relevance analysis, reproducible APK build, toolchain closure or complete license-text audit is claimed.',
            ],
        },
        'apk-tools': {
            'origin': 'apk-tools', 'aportsCommit': apk_ref['sourceRevision'],
            'exactRecipe': inputs.ref(APK + 'apk-tools.APKBUILD'),
            'recipeAuthenticationReceipt': inputs.ref(APK + 'apk-tools-aports-reference.json'),
            'sourceDeclarationUnexpanded': source_match.group(1).strip().splitlines(),
            'declaredInputs': apk_declared,
            'vendorPatchReceipt': inputs.ref(APK + 'apk-tools-vendor-patch-receipt.json'),
            'selectedOriginalSourceRevision': '06d2fcf249ff45257f695d422c00aca108c4fb23',
            'selectedOriginalSourceDirectory': APK + 'original/',
            'licenseTextReceipt': inputs.ref(APK + 'license-reference-receipt.json'),
            'licenseTextSHA256Inherited': apk_license['sha256'],
            'completeSourceArchive': {'status': 'NOT_RETAINED_IN_REFERENCED_EVIDENCE', 'archiveSHA256': None},
            'coverageStatus': 'EXACT_RECIPE_VENDOR_PATCH_AND_SELECTED_ORIGINAL_SOURCE',
            'correspondingSourceCompleteness': 'NOT_ESTABLISHED',
            'limits': ['A declared source URL/SHA512 and selected API source files do not constitute the complete original source archive.',
                       'Build-dependency/toolchain source closure, complete notices and an APK reproduction are not established.'],
        },
    }


def project(repository):
    inputs = Inputs(repository)
    parser_path = POC + 'compatibility_contract.py'
    inputs.read(parser_path)
    module_spec = importlib.util.spec_from_file_location('original_compatibility_contract', repository / parser_path)
    module = importlib.util.module_from_spec(module_spec)
    module_spec.loader.exec_module(module)
    final_bytes = inputs.read(RUN + 'raw/final-db')
    final = module.parse_database(final_bytes)
    headers = header_only(final_bytes)
    initial_bytes = inputs.read(RUN + 'raw/initial-db')
    require(initial_bytes == inputs.read(COMPAT + 'installed-rootfs.db'), 'initial DB does not bind original rootfs metadata')
    initial = module.parse_database(initial_bytes)
    baseline = inputs.json(POC + 'evidence/20261208/upstream/alpine-rootfs-sbom.json')
    baseline = {x['P']: x for x in baseline}
    catalog = inputs.json(COMPAT + 'catalog.json')
    records = catalog['records']
    installed = by_name(inputs.json(RUN + 'raw/apk-installed.stdout'))
    discovery = by_name(inputs.json(RUN + 'raw/apk-query.stdout'))
    initial_query = by_name(inputs.json(RUN + 'raw/apk-installed-before.stdout'))
    payloads = inputs.json(RUN + 'receipts/authenticated-package-payloads.json')
    payload_by_filename = {x['filename']: x for x in payloads}
    install_request = inputs.json(RUN + 'gates/install.request.json')
    captured = {Path(x['guest_path']).name: x for x in install_request['payloads']}
    closure = inputs.json(RUN + 'manifest.json')
    closure_rows = {x['path']: x for x in closure['files']}
    solver = inputs.json(RUN + 'receipts/original-solver-admission.json')
    solver_selected = {x['name']: x for x in solver['packages']}
    attempt = inputs.json(RUN + 'attempt-summary.json')
    summary = inputs.json(RUN + 'receipts/compatibility-summary.json')
    before = inputs.json(RUN + 'receipts/inputs-before.json')
    after = inputs.json(RUN + 'receipts/inputs-after.json')
    review = inputs.json(RUN + 'review/closed/attempt-r6-result-review.json')
    require(before == after and before['rootfs_sha256'] == ROOTFS_SHA, 'original input custody mismatch')
    require(summary['status'] == 'ORDINARY_APK_AND_SEVEN_TOOL_FIXTURES_PASSED' and summary['runtime']['exit'] == 0,
            'scoped successful execution receipt required')
    require(set(final) == set(headers) == set(records) == set(installed) == set(discovery) and len(final) == 56,
            'actual final 56 identity-set mismatch')
    require(set(initial) == set(baseline) == set(initial_query) == set(catalog['installed_names']) and len(initial) == 16,
            'initial embedded16 identity-set mismatch')
    require(set(solver_selected) == set(final) - set(initial) and len(payloads) == len(payload_by_filename) == len(captured) == 40,
            'actual downloaded40 identity-set mismatch')
    require(solver['archive_sha256'] == 'NOT_DOWNLOADED', 'historical solver state must remain pre-download')
    require(sum(x['bytes'] for x in payloads) == 65581656 == summary['package_archive_bytes'], 'actual archive byte total')
    coverage = source_coverage(inputs)
    components = []
    dependency_declaration_count = 0
    installed_size_total = 0
    for name in sorted(final):
        fields = final[name]
        raw_header = headers[name]
        for key, value in raw_header.items():
            require(value == fields[key], 'header projection disagrees with original database parser')
        record = records[name]
        query = installed[name]
        discovered = discovery[name]
        mapping = {'version': ('V', 'version'), 'architecture': ('A', 'arch'),
                   'licenseFromMetadata': ('L', 'license'), 'originPackage': ('o', 'origin'),
                   'aportsCommit': ('c', 'commit')}
        for catalog_key, (field, query_key) in mapping.items():
            require(record[catalog_key] == one(fields, field) == query[query_key] == discovered[query_key],
                    name + ': identity/declared metadata disagreement: ' + field)
        require(one(fields, 'P') == record['name'] == name, 'package name mismatch')
        require(query['status'] == ['installed'], 'actual installed status must remain a list containing installed')
        require(record['indexControlChecksum'] == one(fields, 'C'), name + ': control checksum mismatch')
        for key, field, query_key in [('archiveBytesFromMetadata', 'S', 'file-size'), ('installedBytesFromMetadata', 'I', 'installed-size')]:
            expected = int(one(fields, field))
            require(expected == record[key], name + ': declared size mismatch')
            for row in (query, discovered):
                value = row.get(query_key, 0)
                require(type(value) is int and value >= 0 and value == expected, name + ': query size/omission mismatch')
        require(tokens(fields, 'D') == record['dependencies'] and tokens(fields, 'p') == record['provides']
                and tokens(fields, 'i') == record['installIf'] and one(fields, 'k') == record.get('providerPriority'),
                name + ': relationship declaration mismatch')
        require(record['archiveSha256'] == 'NOT_DOWNLOADED', 'historical frozen catalog modified')
        origin = one(fields, 'o')
        origin_commit = one(fields, 'c')
        retained_recipe = origin in coverage and coverage[origin]['aportsCommit'] == origin_commit
        dependency_declaration_count += len(tokens(fields, 'D'))
        installed_size_total += int(one(fields, 'I'))
        acquisition = 'EMBEDDED_IN_ORIGINAL_ROOTFS' if name in initial else 'DOWNLOADED_BY_ORIGINAL_APK_IN_R6'
        if name in initial:
            for key in ('P', 'V', 'A', 'C', 'L', 'S', 'I', 'o', 'c', 'D', 'p', 'i', 'k'):
                require(fields.get(key, []) == initial[name].get(key, []), name + ': embedded identity/declarations changed')
            for key, value in baseline[name].items():
                require(value == one(fields, key), name + ': existing rootfs SBOM mismatch')
            require(initial_query[name]['status'] == ['installed'], 'embedded initial status missing')
            artifact = {'archiveSHA256': None, 'archiveBytesActual': None,
                        'reason': 'Individual APK archive was not captured; this package was embedded in the original rootfs.',
                        'rootfsSHA256Inherited': ROOTFS_SHA, 'rootfsArchiveBytesInherited': 4043683,
                        'initialDatabase': inputs.ref(COMPAT + 'installed-rootfs.db'),
                        'existingRootfsSBOM': inputs.ref(POC + 'evidence/20261208/upstream/alpine-rootfs-sbom.json'),
                        'originalInputCustody': inputs.ref(RUN + 'receipts/inputs-before.json')}
            download_url = None
        else:
            filename = name + '-' + record['version'] + '.apk'
            require(filename in payload_by_filename and filename in captured, 'missing captured payload metadata')
            payload = payload_by_filename[filename]
            capture = captured[filename]
            manifest = closure_rows.get(capture['path'])
            require(manifest is not None and manifest['publicMetadata'] is False, 'private payload closure link missing')
            require(payload['bytes'] == capture['bytes'] == manifest['bytes'] == record['archiveBytesFromMetadata'],
                    'actual package byte size mismatch')
            require(payload['sha256'] == capture['sha256'] == manifest['sha256'], 'closed payload hash references disagree')
            require(payload['index_control_checksum'] == record['indexControlChecksum'], 'actual control checksum mismatch')
            require(solver_selected[name] == record, 'actual original solver selection differs from frozen record')
            download_url = discovered.get('download-url')
            expected_url = 'https://dl-cdn.alpinelinux.org/alpine/v3.25/' + record['repository'] + '/aarch64/' + filename
            require(download_url == expected_url, 'retained actual discovery download URL mismatch')
            artifact = {'archiveFilename': filename, 'archiveSHA256': payload['sha256'], 'archiveBytesActual': payload['bytes'],
                        'authenticatedPayloadReceipt': inputs.ref(RUN + 'receipts/authenticated-package-payloads.json'),
                        'capturedPayloadMetadata': capture, 'closedManifestEntry': manifest,
                        'binaryReadOrRehashByThisProjection': False}
        components.append({
            'componentID': 'apk:aarch64/' + name + '@' + record['version'],
            'name': name, 'version': record['version'], 'architecture': record['architecture'],
            'installedStatus': query['status'], 'acquisition': acquisition,
            'declaredLicenseExpression': record['licenseFromMetadata'], 'licenseNormalization': 'NONE',
            'licenseTextCompleteness': 'NOT_ESTABLISHED',
            'originPackage': origin, 'aportsCommitDeclared': origin_commit,
            'descriptionDeclared': one(fields, 'T'), 'homepageDeclared': one(fields, 'U'),
            'maintainerDeclared': one(fields, 'm'), 'buildTimeEpochDeclared': one(fields, 't'),
            'repositoryInFrozenEvidence': record['repository'], 'downloadURLInActualDiscovery': download_url,
            'authenticatedIndexRecordSHA256Inherited': record['recordSha256'],
            'apkControlChecksum': one(fields, 'C'),
            'controlChecksumMeaning': 'Original APK C:Q1 control identity; it is not the whole-archive SHA-256.',
            'archiveBytesDeclared': record['archiveBytesFromMetadata'],
            'installedBytesDeclared': record['installedBytesFromMetadata'],
            'installedSizeFieldPresentInActualQuery': 'installed-size' in query,
            'rawInstalledPackageHeader': raw_header,
            'declarations': {
                'dependsRaw': raw_header.get('D', []), 'dependsTokens': tokens(fields, 'D'),
                'providesRaw': raw_header.get('p', []), 'providesTokens': tokens(fields, 'p'),
                'installIfRaw': raw_header.get('i', []), 'installIfTokens': tokens(fields, 'i'),
                'replacesRaw': raw_header.get('r', []), 'replacesTokens': tokens(fields, 'r'),
                'providerPriorityRaw': raw_header.get('k', []),
                'resolvedDependencyEdges': None, 'edgeResolutionStatus': 'NOT_RECONSTRUCTED_OR_SELECTED'},
            'artifactProvenance': artifact,
            'sourceCoverage': {'originCoverageKey': origin if retained_recipe else None,
                               'exactRecipeEvidence': 'RETAINED' if retained_recipe else 'NOT_ESTABLISHED_IN_REFERENCED_EVIDENCE',
                               'completeCorrespondingSource': 'NOT_ESTABLISHED',
                               'declaredOriginAndCommitAreNotSourceRetrievalProof': True},
        })
    require(sum(x['acquisition'] == 'EMBEDDED_IN_ORIGINAL_ROOTFS' for x in components) == 16, 'embedded component count')
    license_groups = collections.defaultdict(list)
    origin_groups = collections.defaultdict(list)
    for component in components:
        license_groups[component['declaredLicenseExpression']].append(component['name'])
        origin_groups[(component['originPackage'], component['aportsCommitDeclared'])].append(component['name'])
    origins = [{'originPackage': origin, 'aportsCommitDeclared': commit, 'packages': names,
                'exactRecipeEvidence': coverage[origin]['exactRecipe'] if origin in coverage and coverage[origin]['aportsCommit'] == commit else None,
                'missingEvidence': (['Complete build-input/toolchain/notice closure and reproduction are not established.']
                                    if origin in coverage and coverage[origin]['aportsCommit'] == commit else
                                    ['Exact APKBUILD contents and full declared input list are not established in the referenced evidence.',
                                     'Complete corresponding-source archive identities, patches, license/notice contents and build/toolchain closure are not established.'])}
               for (origin, commit), names in sorted(origin_groups.items())]
    require(len(origins) == 40 and len(license_groups) == 22, 'origin/license group count')
    fixtures = inputs.json(COMPAT + 'fixtures.json')
    npm_path = COMPAT + 'fixtures/npm-package/package.json'
    npm_package = inputs.json(npm_path)
    npm_index = COMPAT + 'fixtures/npm-package/index.js'
    inputs.read(npm_index)
    require(npm_package['name'] == 'hanlin-compat-fixture' and npm_package['version'] == '1.0.0'
            and npm_package['license'] == 'MIT' and not npm_package.get('dependencies'), 'owned npm metadata')
    author_path = COMPAT + 'author_fixtures.py'
    author = inputs.read(author_path).decode()
    require('License: MIT\\n' in author and 'Name: hanlin-compat-fixture\\n' in author
            and 'Requires-Dist:' not in author, 'owned Python fixture authored metadata')
    wheel = fixtures['files']['hanlin_compat_fixture-1.0.0-py3-none-any.whl']
    require(wheel == {'bytes': 1207, 'sha256': 'f9731e460f4157613ef6187857e5b0db2d7131ea0517929fb00b53831f50d416'}, 'inherited wheel identity')
    tool_results = inputs.json(RUN + 'receipts/tool-results.json')
    require(len(tool_results) == 7 and all(x['exit'] == 0 for x in tool_results), 'closed tool result scope')
    all_recipe_packages = sorted(x['name'] for x in components if x['sourceCoverage']['exactRecipeEvidence'] == 'RETAINED')
    result = {
        'schema': 'hanlin.apk-runtime-evidence-projection/1',
        'scope': 'Exact APK package database after the one closed R6 ordinary compatibility operation; custom evidence projection, not a distribution SBOM certification.',
        'baseEvidenceGitCommit': BASE, 'conversationID': 'conv-ff770f81be75451e8b0afb40f1d7e7da',
        'executionEvidence': {'sentinelJobID': 'job_c81fb48d6e58', 'controllerRevision': 'a57e71263429906c7dd95b1124313a82b0833cab',
                              'specificationSHA256': summary['specification_sha256'], 'sourceRevision': summary['source_revision'],
                              'binarySHA256Inherited': summary['binary_sha256'],
                              'sourceReceiptSHA256Inherited': summary['source_receipt_sha256'],
                              'attemptSummary': inputs.ref(RUN + 'attempt-summary.json'),
                              'independentClosedOutcomeReview': inputs.ref(RUN + 'review/closed/attempt-r6-result-review.json')},
        'counts': {'installedAPKPackages': 56, 'embeddedRootfsPackages': 16, 'downloadedAPKPackages': 40,
                   'actualDownloadedArchiveBytes': 65581656, 'declaredInstalledBytesAllPackages': installed_size_total,
                   'declaredDependencyTokens': dependency_declaration_count, 'originCommitGroups': len(origins),
                   'verbatimLicenseExpressionGroups': len(license_groups), 'exactRetainedRecipeOrigins': 2,
                   'packagesWithReferencedExactRecipe': len(all_recipe_packages),
                   'packagesWithoutReferencedExactRecipe': 56 - len(all_recipe_packages),
                   'separateOwnedFixtureGroups': 2},
        'components': components,
        'declaredLicenseGroups': [{'expressionVerbatim': key, 'packageCount': len(names), 'packages': names}
                                  for key, names in sorted(license_groups.items())],
        'originGroups': origins, 'retainedSourceCoverage': coverage,
        'ownedWorkloadInputsOutsideAPKInventory': [
            {'ecosystem': 'npm', 'name': npm_package['name'], 'version': npm_package['version'],
             'licenseDeclared': npm_package['license'], 'authorship': 'HANLIN_OWNED_FIXTURE',
             'metadata': inputs.ref(npm_path), 'entrypoint': inputs.ref(npm_index),
             'manifest': inputs.ref(COMPAT + 'fixtures.json'), 'registryDependenciesDeclared': [],
             'runtimeOperation': 'Original npm offline local pack/install/import, scripts disabled; included only as a workload input.',
             'generatedTarballSHA256': None, 'generatedTarballHashStatus': 'NOT_CAPTURED_AS_A_WHOLE_SHA256_IN_THIS_PROJECTION'},
            {'ecosystem': 'pip', 'name': 'hanlin-compat-fixture', 'version': '1.0.0',
             'licenseDeclared': 'MIT', 'authorship': 'HANLIN_OWNED_FIXTURE',
             'authoringSource': inputs.ref(author_path), 'manifest': inputs.ref(COMPAT + 'fixtures.json'),
             'wheelIdentityInherited': dict(wheel, filename='hanlin_compat_fixture-1.0.0-py3-none-any.whl'),
             'requiresDistDeclared': [], 'binaryWheelReadOrRehashHere': False,
             'runtimeOperation': 'Original pip --no-index --no-deps into private target, followed by import.'},
        ],
        'historicalReceiptTreatment': {'originalSolverReceipt': inputs.ref(RUN + 'receipts/original-solver-admission.json'),
                                      'historicalArchiveState': 'NOT_DOWNLOADED', 'historicalReceiptModified': False,
                                      'laterActualPayloadReceipt': inputs.ref(RUN + 'receipts/authenticated-package-payloads.json')},
        'method': {'databaseParser': inputs.ref(parser_path), 'parserFunction': 'parse_database',
                   'existingRootfsSBOMReused': True,
                   'existingCycloneDXGenerator': POC.replace('linux-poc/', '') + 'verify-swiftpm-update.py',
                   'existingCycloneDXGeneratorNotRunReason': 'Its current emitted component set is specific to Yams/CYaml, not the actual APK package database.',
                   'fullIndexEnumeration': False, 'dependencySolverExecuted': False, 'providerSelectionPerformed': False,
                   'binaryPayloadReadOrRehash': False, 'signatureCommandExecuted': False,
                   'runtimeOrTestExecuted': False, 'networkAccess': False,
                   'newChecks': 'Bounded text identity and cross-record equality assertions only; inherited execution/signature/hash claims remain attributed.'},
        'limits': [
            'All license expressions are vendor metadata preserved verbatim; no SPDX normalization, compatibility ruling or complete notice audit is performed.',
            'This is an APK-level inventory, not a complete component inventory of bundled Node/npm/Python dependencies, VMM/kernel/Go/Swift frameworks or the host application.',
            'Dependency, provide, install-if, replace and priority declarations are preserved; no provider graph or hidden bundled dependency closure is inferred.',
            'Installed byte values are declared package metadata, not measured disk consumption.',
            'The 16 embedded APK archives were not separately captured; their C:Q1 values are not substituted for whole-APK SHA256.',
            'Complete corresponding source, build recipes for the other 38 origin groups, build dependencies/toolchains and full license notices remain unestablished within referenced evidence.',
            'The owned local npm/pip workload artifacts are separate from the 56 APK identities.',
            'No existing receipt, upstream source, shipping pin or product policy is modified.',
        ],
        'acceptance': {'legalClearance': False, 'securityClearance': False, 'G0Approved': False,
                       'productAcceptance': False, 'physicalDeviceAcceptance': False, 'distributionAllowed': False},
    }
    return result, sorted(inputs.records.values(), key=lambda x: x['path'])


def render_readme(result):
    counts = result['counts']
    lines = [
        '# R6 installed APK inventory and declared-license projection', '',
        'This report projects the **56 APK identities actually installed** by the closed original0804 R6 compatibility operation: **16 embedded in the authenticated Alpine rootfs and 40 downloaded by the original guest apk client**. The 40 captured APK archives total **65,581,656 bytes**. It does not rerun the guest, package manager, signature verification, dependency solver, full indexes or binary hashing.', '',
        'The custom JSON is an evidence projection, not a standardized SPDX/CycloneDX attestation or distribution approval. All license expressions and dependency declarations are retained exactly as recorded. G0, legal, security, device, product and distribution acceptance remain false.', '',
        '## Evidence basis', '',
        '- Closed source evidence: `' + BASE + '`.',
        '- Actual operation: `job_c81fb48d6e58`, controller `a57e71263429906c7dd95b1124313a82b0833cab`.',
        '- Actual final database: `../functional-compatibility-run-r6-20261208/raw/final-db`.',
        '- Actual final original query: `../functional-compatibility-run-r6-20261208/raw/apk-installed.stdout`; all 56 records retain `status: ["installed"]`.',
        '- The later `authenticated-package-payloads.json` supplies the 40 whole-APK SHA256 values. Each is cross-linked to the actual install gate and closed private-payload manifest by filename, size and hash, without reading the APKs again.',
        '- The earlier `original-solver-admission.json` and frozen catalog still say `NOT_DOWNLOADED`. Those historical records are unchanged.',
        '- The 16 embedded identities match the existing rootfs SBOM, initial installed DB and actual before/after source-custody receipt. Separate APK archives and whole-APK hashes were not captured for those 16.', '',
        'The original pure `compatibility_contract.parse_database` reads the installed database. Its other runtime/admission functions are not called. The existing `verify-swiftpm-update.py` CycloneDX generator emits a Yams/CYaml-specific component set and is not used for this APK projection. `projection.py` performs only bounded text reads and equality assertions against the closed Git snapshot. `input-manifest.json` records every text input and its Git/SHA identity.', '',
        '## Inventory', '',
        '| Package | Version | Acquisition | Declared license, verbatim | Origin |',
        '|---|---|---|---|---|',
    ]
    for row in result['components']:
        acquisition = 'rootfs' if row['acquisition'] == 'EMBEDDED_IN_ORIGINAL_ROOTFS' else 'R6 download'
        lines.append('| ' + ' | '.join([row['name'], row['version'], acquisition,
                                      row['declaredLicenseExpression'].replace('|', '\\|'), row['originPackage']]) + ' |')
    lines += ['', 'All architectures are `aarch64`. The JSON additionally preserves exact origin commits, descriptions, homepage and maintainer declarations, build epochs, original header fields, declared sizes, control checksums and all 40 later whole-archive identities.', '',
              '## Declared licenses', '',
              'The 56 records contain **' + str(counts['verbatimLicenseExpressionGroups']) + ' distinct verbatim expressions**. Parentheses and `AND`/`OR` are preserved; no expression is rewritten or interpreted as a legal clearance.', '',
              '| Verbatim expression | Packages |', '|---|---:|']
    for row in result['declaredLicenseGroups']:
        lines.append('| ' + row['expressionVerbatim'] + ' | ' + str(row['packageCount']) + ' |')
    lines += ['', '## Dependency and artifact meaning', '',
              'The projection retains **' + str(counts['declaredDependencyTokens']) + ' declared dependency tokens**, plus `provides`, `install-if`, replacement and provider-priority fields. Raw strings and split tokens are both present. It does not resolve these to new edges or select providers. The actual original apk transaction remains the execution evidence; this report is not another solver.', '',
              '`C:Q1` is the APK control identity. It is explicitly separate from each downloaded file’s whole-archive SHA256. The 16 embedded packages have `archiveSHA256: null` and rootfs/database provenance. The actual installed query omits numeric zero for `pyc` and `python3-pyc`; the original DB/catalog zero remains explicit and the field-presence flag records that omission. Declared installed sizes are metadata, not a fresh disk measurement.', '',
              '## Exact retained source coverage and remaining gaps', '',
              'The 56 binaries form **40 origin+aports-commit groups**. Referenced exact recipes are retained for **2 origins / 5 binaries**; **38 origins / 51 binaries** have their origin and aports commit recorded but no exact retained recipe/source closure established by the evidence used here. An origin commit is a lookup identity, not proof that its complete source has been retained.', '',
              '| Origin | Installed packages covered | Retained evidence | Remaining gap |',
              '|---|---|---|---|',
              '| busybox | busybox, busybox-binsh, ssl_client | Exact APKBUILD, existing source-archive authentication receipt, declared input checksums and existing manifest | 74 declared input names; 44 represented in that manifest, 30 not represented. Complete subpackage-relevant input/toolchain/notices closure and APK reproduction remain unestablished. |',
              '| apk-tools | apk-tools, libapk | Exact APKBUILD, checksum-bound vendor patch, selected original source and LICENSE receipt |The recipe’s complete original source archive is not retained in this lane; selected source files do not replace it. Build dependency/toolchain and notice closure remain unestablished. |', '',
              'BusyBox’s existing receipt binds the 2,695,723-byte `busybox-1.38.0.tar.bz2` to SHA256 `34f9ea6ff8636f2c9241153b9114eefa9e65674a45318ae1ef95bb5f31c53bb2` and reports the APKBUILD SHA512 comparison. This projection inherits that result and does not open or rehash the archive. Counts of represented inputs come only from the existing ordinary-source manifest; no patch contents or vulnerability fixtures were read.', '',
              'The 30 declared BusyBox filenames not represented in that manifest are:', '']
    lines.extend('- `' + row['declaredFilename'] + '`' for row in result['retainedSourceCoverage']['busybox']['notRepresentedInputs'])
    lines += ['', 'Some of these inputs may apply only to sibling subpackages. This projection does not claim that every missing filename is required by each of the three installed subpackages, or that every declared license has identical source obligations. It records the incomplete evidence precisely; a distribution-specific source/notice review is still required.', '',
              'For every other origin, `originGroups` retains the exact origin+commit and affected package names. Exact recipe contents, complete source archive hashes and patches, license texts/notices, build dependencies and build environment are not established in the referenced evidence. Bundled language/runtime components are not expanded from APK-level metadata. No external source download was attempted.', '',
              '## Owned workload inputs outside the 56 APKs', '',
              'The local npm package and Python wheel are two authored compatibility inputs named `hanlin-compat-fixture` version 1.0.0, with MIT declared by their authoring metadata. They are listed separately and excluded from the 56 APK count. Their source/fixture-manifest identities and actual successful tool results are inherited from R6. npm used an offline local pack/install/import; pip used `--no-index --no-deps` into a private target. No registry package or global host installation is added by this projection.', '',
              'The wheel SHA256 comes from the already-closed fixture manifest; its binary is not opened again. The locally generated npm tarball has no newly invented whole-file SHA256. Neither fixture closes the third-party source/license graph of the npm or Python APK itself.', '',
              '## Files and reproducibility', '',
              '- `runtime-apk-sbom.json`:56 components, 40 origin groups, 22 license-expression groups, declaration records, provenance and explicit limitations.',
              '- `projection.py`:one-off stdlib reader using the original pure DB parser.',
              '- `schema.md`:field and null/status meanings.',
              '- `input-manifest.json`:exact text inputs against the closed source snapshot.',
              '- `execution.json`:this projection’s own execution, script identity and checked counts; no native/test execution.',
              '- `manifest.json`:identities of authored projection artifacts.', '',
              'To reproduce in a checkout containing the closed base Git object, invoke the script with an explicit repository and a new output directory. It refuses to overwrite existing projection output and fails on changed consumed metadata. There is no network, package-management or runtime path.', '',
              '```sh', 'python3 projection.py --repository /absolute/hanlin-checkout --output /absolute/new-projection-output', '```', '',
              'This report changes no upstream source, product dependency, shipping pin or policy. No legal/security approval or broader functional acceptance follows from the inventory.', '']
    return '\n'.join(lines).encode()


SCHEMA = '''# Projection schema

`hanlin.apk-runtime-evidence-projection/1` is a custom evidence schema. It does not claim SPDX or CycloneDX conformance.

| Field | Meaning |
|---|---|
| `components` | Exactly 56 actual APK identities; component IDs are local evidence identifiers. |
| `rawInstalledPackageHeader` | All package-header keys/values before the first file-inventory `F:` line, preserved as arrays of original strings. |
| `declaredLicenseExpression` | Vendor `L:` value, verbatim; no normalization or legal interpretation. |
| `declarations` | Raw and tokenized depends/provides/install-if/replaces, plus raw priority. No dependency edges/provider decisions are reconstructed. |
| `apkControlChecksum` | Actual installed `C:Q1` value; separate from whole-APK SHA256. |
| `artifactProvenance.archiveSHA256` | Later captured whole-file identity for 40 downloads; `null` for 16 individually uncaptured embedded APKs. |
| `archiveBytesDeclared` / `installedBytesDeclared` | APK metadata values, not measured storage. |
| `installedSizeFieldPresentInActualQuery` | Whether the original query serialized the numeric field; omission is permitted only when the DB/catalog value is zero. |
| `authenticatedIndexRecordSHA256Inherited` | Frozen catalog record identity, not a new full-index parse or signature check; for rootfs entries it binds the initial DB record. |
| `originGroups` | Exact declared origin+aports-commit grouping, with affected names and scoped retention gaps. |
| `retainedSourceCoverage` | Referenced recipe/source retention evidence for two origins; it does not certify complete corresponding source. |
| `ownedWorkloadInputsOutsideAPKInventory` | Two authored npm/pip input groups, not Alpine APK components or third-party registry dependency closure. |
| `historicalReceiptTreatment` | Preserves the earlier NOT_DOWNLOADED solver receipt and separately cites later actual hashes. |
| `acceptance` | All broader legal, security, G0, device, product and distribution flags remain false. |

`null` means the stated evidence was not captured or not reconstructed. Status text explicitly identifies which; no missing hash is synthesized. Input identities are SHA256 of text evidence compared byte-for-byte to the frozen Git object. Binary identities and successful original signature/runtime results are inherited from already-closed receipts, not revalidated here.
'''


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--repository', required=True, type=Path)
    parser.add_argument('--output', required=True, type=Path)
    args = parser.parse_args()
    repository = args.repository.resolve()
    out = args.output.resolve()
    require(not out.exists(), 'new absent output directory required')
    started = datetime.datetime.now(datetime.timezone.utc).isoformat()
    result, input_rows = project(repository)
    finished = datetime.datetime.now(datetime.timezone.utc).isoformat()
    source = Path(__file__).read_bytes()
    artifacts = {
        'projection.py': source,
        'runtime-apk-sbom.json': encode(result),
        'README.md': render_readme(result),
        'schema.md': SCHEMA.encode(),
        'input-manifest.json': encode({'schema': 1, 'sourceEvidenceGitCommit': BASE, 'files': input_rows}),
        'execution.json': encode({'schema': 1, 'status': 'CLOSED_METADATA_PROJECTION_CREATED',
                                 'startedAtUTC': started, 'finishedAtUTC': finished,
                                 'sourceEvidenceGitCommit': BASE, 'projectionScriptSHA256': sha(source),
                                 'arguments': {'repository': str(repository), 'output': str(out)},
                                 'textInputCount': len(input_rows), 'counts': result['counts'],
                                 'checks': ['Frozen Git/text/hash parity', 'Actual 56 + initial 16 + downloaded 40 exact identity sets',
                                            'Verbatim DB/query/catalog identity and relationship equality',
                                            'Later payload receipt/install-gate/closed-manifest metadata equality',
                                            'Historical NOT_DOWNLOADED receipt preserved',
                                            'Original input custody and source-recipe evidence references'],
                                 'nativeOrTestOrSignatureOrNetworkExecution': False,
                                 'binaryPayloadOrFullIndexRead': False}),
    }
    manifest = {'schema': 1, 'files': [{'path': name, 'bytes': len(data), 'sha256': sha(data)}
                                      for name, data in sorted(artifacts.items())]}
    artifacts['manifest.json'] = encode(manifest)
    out.mkdir(parents=True, exist_ok=False)
    for name, data in artifacts.items():
        with (out / name).open('xb') as handle:
            handle.write(data)
    print(json.dumps({'status': 'CLOSED_METADATA_PROJECTION_CREATED', 'output': str(out), 'counts': result['counts'],
                      'artifacts': manifest['files'], 'manifestSHA256': sha(artifacts['manifest.json'])}, sort_keys=True))


if __name__ == '__main__':
    main()
