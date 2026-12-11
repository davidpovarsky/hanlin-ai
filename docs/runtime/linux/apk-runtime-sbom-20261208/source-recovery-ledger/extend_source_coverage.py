#!/usr/bin/env python3
"""Add text-only source custody facts to the original closed APK SBOM ledger.

Reads immutable Git text blobs. Reuses UNIT1's exact lexical function for the
two older recipes; consumes its retained observations for the other 38. It does
not evaluate shell, resolve dependencies, open source archives, or use network.
"""
import argparse
import ast
import collections
import hashlib
import json
import re
import subprocess
from pathlib import Path

BASE = '24aa7058009ff57c1d0363cb8846a91b1dff87ae'
UNIT2 = 'f5d14b95f455c9ce60b30e404dafee34d3447e6c'
LEDGER = 'docs/runtime/linux/apk-runtime-sbom-20261208/'
RECIPES = 'docs/runtime/linux/apk-recipe-recovery-20261208/'
SUPPORT = 'docs/runtime/linux/busybox-support-unit2-20261208/execution/'
ARCHIVE = 'docs/runtime/linux/apk-tools-source-unit3-20261208/execution/'
LEXER = RECIPES + 'source/collect_recipes.py'
MAX_BLOB = 4 * 1024**2
MAX_TOTAL = 16 * 1024**2


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def encode(value):
    return (json.dumps(value, sort_keys=True, indent=2, ensure_ascii=False,
                       allow_nan=False) + '\n').encode()


class TextInputs:
    def __init__(self, repository):
        self.repository, self.cache, self.records = repository, {}, {}

    def git(self, *args, data=None):
        return subprocess.run(['git', '-C', str(self.repository), *args], input=data,
                              check=True, stdout=subprocess.PIPE,
                              stderr=subprocess.PIPE, timeout=20).stdout

    def prime(self, keys):
        keys = sorted(set(keys) - set(self.cache))
        if not keys:
            return
        for ref, path in keys:
            require(re.fullmatch('[0-9a-f]{40}', ref) and path.startswith('docs/')
                    and '..' not in Path(path).parts and '\n' not in path,
                    'fixed Git text identity required')
            require(not path.endswith(('.apk', '.zip', '.tar.gz', '.tar.bz2', '.bin')),
                    'archive or binary read excluded')
        query = ''.join(ref + ':' + path + '\n' for ref, path in keys).encode()
        checks = self.git('cat-file', '--batch-check', data=query).decode().splitlines()
        require(len(checks) == len(keys), 'Git size response count')
        sizes = []
        for row in checks:
            parts = row.split()
            require(len(parts) == 3 and parts[1] == 'blob', 'Git text blob required')
            size = int(parts[2])
            require(0 <= size <= MAX_BLOB, 'per-text input cap')
            sizes.append(size)
        require(sum(sizes) + sum(len(x) for x in self.cache.values()) <= MAX_TOTAL,
                'aggregate text input cap')
        raw = self.git('cat-file', '--batch', data=query)
        cursor = 0
        for key, expected, size in zip(keys, checks, sizes):
            end = raw.index(b'\n', cursor)
            require(raw[cursor:end].decode() == expected, 'Git response identity')
            data = raw[end + 1:end + 1 + size]
            cursor = end + size + 2
            require(len(data) == size and raw[cursor - 1:cursor] == b'\n', 'Git framing')
            data.decode('utf-8')
            oid = hashlib.sha1(b'blob ' + str(size).encode() + b'\0' + data).hexdigest()
            require(oid == expected.split()[0], 'Git blob content hash')
            self.cache[key] = data
            self.records[key] = dict(gitCommit=key[0], path=key[1], bytes=size,
                                     sha256=sha(data), gitBlob=oid)
        require(cursor == len(raw), 'unexpected trailing Git output')

    def read(self, ref, path):
        self.prime([(ref, path)])
        return self.cache[ref, path]

    def json(self, ref, path):
        return json.loads(self.read(ref, path))

    def identity(self, ref, path):
        self.read(ref, path)
        return dict(self.records[ref, path])


def checksum_rows(declarations):
    """Same literal SHA512/filename syntax used by original source_coverage()."""
    rows, issues = [], []
    for declaration in declarations:
        if declaration['name'] != 'sha512sums':
            continue
        literal = declaration['literalValueIfUnambiguous']
        if literal is None:
            issues.append({'line': declaration['startLine'],
                           'reason': 'computed or incomplete checksum declaration'})
            continue
        for line in literal.strip().splitlines():
            match = re.fullmatch(r'([0-9a-f]{128})\s+(\S+)', line.strip())
            if match is None:
                issues.append({'line': declaration['startLine'], 'raw': line,
                               'reason': 'nonliteral checksum row'})
                continue
            name = match.group(2)
            kind = ('archive_filename_hint' if re.search(r'\.(?:tar\.(?:gz|bz2|xz|zst)|tgz|tbz2|zip|crate)$', name)
                    else 'patch_filename_hint' if name.endswith(('.patch', '.diff'))
                    else 'other_support_filename_hint')
            rows.append({'filename': name, 'declaredSHA512': match.group(1),
                         'declarationStartLine': declaration['startLine'],
                         'filenameHintOnly': kind,
                         'custody': 'NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE'})
    return rows, issues


def extend(repository):
    inputs = TextInputs(repository)
    inputs.prime([(BASE, LEDGER + 'runtime-apk-sbom.json'), (BASE, LEDGER + 'projection.py'),
                  (BASE, LEXER), (BASE, RECIPES + 'result/run/summary.json'),
                  (BASE, ARCHIVE + 'receipt.json'), (UNIT2, SUPPORT + 'capture/summary.json')])
    previous = inputs.json(BASE, LEDGER + 'runtime-apk-sbom.json')
    require(sha(inputs.read(BASE, LEDGER + 'runtime-apk-sbom.json')) ==
            'ad786157f25cc2ee14245daa1e1b349b02361d8ae297cd5088ddb6913d1ce1b4', 'original ledger pin')
    recovery = inputs.json(BASE, RECIPES + 'result/run/summary.json')
    require(recovery['authenticatedRecipes'] == 38 and recovery['failure'] is None,
            'closed 38-recipe recovery')
    recovered = {row['origin']: row for row in recovery['origins']}
    require(len(recovered) == 38 and len(previous['originGroups']) == 40, 'origin scope')
    lexer_bytes = inputs.read(BASE, LEXER)
    require(sha(lexer_bytes) == 'e6fe318eed7f86d8aacb52ae70175fa0d2184ccb30b605505e6939d770c04406',
            'original lexical helper pin')
    tree = ast.parse(lexer_bytes)
    fn = next(n for n in tree.body if isinstance(n, ast.FunctionDef) and n.name == 'source_observations')
    keys = next(n for n in tree.body if isinstance(n, ast.Assign) and
                any(isinstance(q, ast.Name) and q.id == 'SOURCE_KEYS' for q in n.targets))
    scope = {'re': re, 'SOURCE_KEYS': ast.literal_eval(keys.value)}
    exec(compile(ast.Module(body=[fn], type_ignores=[]), '<original-own-lexer-only>', 'exec'), scope)
    observe = scope['source_observations']
    pending = []
    for origin in previous['originGroups']:
        name = origin['originPackage']
        if name in recovered:
            parent = RECIPES + 'result/run/' + recovered[name]['recipePath'].rsplit('/', 1)[0] + '/'
            pending.extend((BASE, parent + file) for file in ('APKBUILD', 'lexical-declarations.json', 'authenticated-source.json'))
        else:
            pending.append((BASE, previous['retainedSourceCoverage'][name]['exactRecipe']['path']))
    inputs.prime(pending)
    support = inputs.json(UNIT2, SUPPORT + 'capture/summary.json')
    require(support['authenticatedInputs'] == 30 and support['failure'] is None, 'closed support recovery')
    support_by_name = {row['filename']: row for row in support['inputs']}
    archive = inputs.json(BASE, ARCHIVE + 'receipt.json')
    require(archive['sourceCustodyQualified'] is True and archive['recipeArchiveSHA512Verified'] is True,
            'closed original source archive receipt')
    components = {row['name']: row for row in previous['components']}
    origins = []
    for old in previous['originGroups']:
        name = old['originPackage']
        if name in recovered:
            recovered_row = recovered[name]
            path = RECIPES + 'result/run/' + recovered_row['recipePath']
            parent = path.rsplit('/', 1)[0] + '/'
            raw = inputs.read(BASE, path)
            identity = inputs.identity(BASE, path)
            auth = inputs.json(BASE, parent + 'authenticated-source.json')
            require(identity['sha256'] == recovered_row['decodedSHA256'] == auth['decodedSHA256'] and
                    identity['bytes'] == recovered_row['decodedBytes'] == auth['decodedBytes'] and
                    identity['gitBlob'] == recovered_row['gitBlob'] == auth['computedGitBlob'] and
                    old['aportsCommitDeclared'] == recovered_row['expectedAportsCommit'] == auth['commit_id'],
                    'recovered recipe identity: ' + name)
            lex = inputs.json(BASE, parent + 'lexical-declarations.json')
            lexical_evidence = inputs.identity(BASE, parent + 'lexical-declarations.json')
            authentication = inputs.identity(BASE, parent + 'authenticated-source.json')
        else:
            historic = previous['retainedSourceCoverage'][name]
            path = historic['exactRecipe']['path']
            raw = inputs.read(BASE, path)
            identity = inputs.identity(BASE, path)
            require(identity['sha256'] == historic['exactRecipe']['sha256'], 'old recipe pin')
            lex = observe(raw.decode())
            lexical_evidence = {'method': 'same original lexical function, applied to already retained text'}
            authentication = historic['recipeAuthenticationReceipt']
        declarations = lex['declarations']
        declared, checksum_issues = checksum_rows(declarations)
        for item in declared:
            if name == 'busybox':
                existing = {r['declaredFilename']: r for r in previous['retainedSourceCoverage'][name]['representedInRetainedManifest']}
                if item['filename'] in existing:
                    inherited = existing[item['filename']]
                    require(item['declaredSHA512'] == inherited['declaredSHA512'], 'historical input checksum')
                    item.update(custody='HISTORICAL_MANIFEST_REPRESENTATION_INHERITED_NOT_REHASHED',
                                evidence=inherited['retainedManifestEntry'])
                elif item['filename'] in support_by_name:
                    found = support_by_name[item['filename']]
                    require(item['declaredSHA512'] == found['expectedRecipeSHA512'] == found['decodedSHA512'],
                            'support checksum binding')
                    item.update(custody='UNIT2_AUTHENTICATED_SOURCE_RECEIPT_INHERITED',
                                evidence={'summary': inputs.identity(UNIT2, SUPPORT + 'capture/summary.json'),
                                          'row': found})
            elif name == 'apk-tools':
                if item['filename'] == archive['qualifiedArchive']['filename']:
                    require(item['declaredSHA512'] == archive['qualifiedArchive']['sha512'], 'archive checksum binding')
                    item.update(custody='UNIT3_PRIVATE_ARCHIVE_AUTHENTICATION_INHERITED',
                                evidence={'receipt': inputs.identity(BASE, ARCHIVE + 'receipt.json'),
                                          'archive': archive['qualifiedArchive']})
                elif item['filename'] == 'repo-hash-sha1.patch':
                    item.update(custody='HISTORICAL_VENDOR_PATCH_RECEIPT_INHERITED_NOT_REHASHED',
                                evidence=previous['retainedSourceCoverage'][name]['vendorPatchReceipt'])
        control_lines = [{'line': index + 1, 'raw': line} for index, line in enumerate(raw.decode().splitlines())
                         if re.match(r'^\s*(?:if\b|elif\b|case\b|for\b|while\b)', line)]
        declaration_counts = collections.Counter(x['name'] for x in declarations)
        origins.append({'originPackage': name, 'aportsCommitDeclared': old['aportsCommitDeclared'],
                        'packages': [{key: components[p][key] for key in
                                     ('name', 'version', 'architecture', 'declaredLicenseExpression')}
                                     for p in old['packages']],
                        'exactRecipe': identity, 'recipeAuthenticationEvidence': authentication,
                        'lexicalEvidence': lexical_evidence,
                        'rawRecipeDeclarations': declarations,
                        'literalChecksumRows': declared, 'checksumSyntaxUnresolved': checksum_issues,
                        'controlFlowLexicalHintsNotEvaluated': control_lines,
                        'repeatedLexicalFields': sorted(k for k, v in declaration_counts.items() if v > 1),
                        'computedOrIncompleteFields': sorted({x['name'] for x in declarations if x['literalValueIfUnambiguous'] is None}),
                        'fieldsWithoutColumnZeroLexicalOccurrence': lex['requestedFieldsWithoutLexicalOccurrence'],
                        'historicalRecipeEvidenceWasAbsent': old['exactRecipeEvidence'] is None,
                        'completeCorrespondingSource': 'NOT_ESTABLISHED',
                        'completeLicenseNoticeInventory': 'NOT_ESTABLISHED',
                        'buildToolchainAndTransitiveSources': 'NOT_ESTABLISHED',
                        'limits': ['Checksum rows and filename hints are declarations, not a selected or complete build-input graph.',
                                   'Raw build/dependency/license assignments remain authoritative; shell scope and branches were not evaluated.',
                                   'Inherited custody receipts are not a new archive, patch, signature, payload or license audit.']})
    zlib = next(x for x in origins if x['originPackage'] == 'zlib')
    zd = zlib['rawRecipeDeclarations']
    require([x['literalValueIfUnambiguous'] for x in zd if x['name'] == 'pkgver'] == ['1.4'], 'zlib sole literal version')
    require([x['rawAssignmentOrFirstLine'] for x in zd if x['name'] == 'source'] ==
            ['source="https://zlib.net/fossils/zlib-$pkgver.tar.gz"'], 'zlib original source statement')
    require(len(zlib['literalChecksumRows']) == 1, 'one zlib declared input')
    all_rows = [r for origin in origins for r in origin['literalChecksumRows']]
    document = {'schema': 1, 'scope': 'Additive source-custody supplement to the original closed 56-package APK runtime ledger',
                'baseEvidenceGitCommit': BASE, 'unit2EvidenceGitCommit': UNIT2,
                'originalLedgerUnchanged': inputs.identity(BASE, LEDGER + 'runtime-apk-sbom.json'),
                'method': {'originalProjection': inputs.identity(BASE, LEDGER + 'projection.py'),
                           'originalLexicalHelper': inputs.identity(BASE, LEXER),
                           'shellEvaluated': False, 'sourceScopeResolved': False, 'networkRequests': 0,
                           'sourceArchivesRead': 0, 'binaryPayloadsRead': 0,
                           'old38LexicalObservationsReused': True,
                           'licenseExpressionsNormalized': False},
                'counts': {'originCommitGroups': len(origins), 'installedPackages': sum(len(x['packages']) for x in origins),
                           'exactRetainedRecipeOriginsPreviously': 2, 'exactRetainedRecipeOriginsNow': 40,
                           'literalChecksumRows': len(all_rows),
                           'literalChecksumRowsWithReferencedCustody': sum(r['custody'] != 'NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE' for r in all_rows),
                           'literalChecksumRowsWithoutReferencedCustody': sum(r['custody'] == 'NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE' for r in all_rows),
                           'filenameHints': dict(collections.Counter(r['filenameHintOnly'] for r in all_rows)),
                           'originsWithChecksumSyntaxUnresolved': sum(bool(x['checksumSyntaxUnresolved']) for x in origins)},
                'originGroups': origins,
                'acceptance': {k: False for k in ('G0Approved', 'completeCorrespondingSource', 'licenseClearance',
                                                'securityClearance', 'productAcceptance', 'distributionAllowed')},
                'remainingCommonEvidence': ['Original full source archives and local inputs not represented by the cited custody receipts.',
                                            'Complete license and notice texts, subcomponent attribution and redistribution terms.',
                                            'Exact build environment, compiler/linker/abuild versions, flags, generated inputs and transitive build-tool sources.',
                                            'Actual package reproduction and source-to-installed-binary correspondence; no such run is performed here.']}
    proposal = {'schema': 1, 'unit': 'NEXT_ZLIB_1_4_ORIGINAL_ARCHIVE', 'status': 'SOURCE_ONLY_NO_NETWORK_AUTHORIZED',
                'installedPackage': zlib['packages'], 'aportsCommit': zlib['aportsCommitDeclared'],
                'exactRecipe': zlib['exactRecipe'], 'authenticationReceipt': zlib['recipeAuthenticationEvidence'],
                'rawSourceStatement': 'source="https://zlib.net/fossils/zlib-$pkgver.tar.gz"',
                'literalExpansion': {'pkgver': '1.4', 'method': 'one documented direct literal substitution; no shell evaluation'},
                'url': 'https://zlib.net/fossils/zlib-1.4.tar.gz', 'filename': 'zlib-1.4.tar.gz',
                'declaredSHA512': zlib['literalChecksumRows'][0]['declaredSHA512'],
                'archiveBytesKnown': None, 'expandedBytesKnown': None,
                'proposedCapsNotMeasuredSizes': {'singleHTTPSRequests': 1, 'redirects': 0, 'retries': 0, 'alternateURLs': 0,
                    'compressedBytes': 8 * 1024**2, 'expandedBytesIncludingHeaders': 64 * 1024**2,
                    'members': 10000, 'ownedStorageBytes': 96 * 1024**2, 'campaignSeconds': 600},
                'reuse': 'Reviewed UNIT3 single-request/hash-first/bounded non-extracting tar custody helpers, with original zlib identity only.',
                'successEvidence': ['Exact original recipe SHA512 checked before tar parsing; retain actual complete SHA256 and size.',
                                    'Bounded member inventory and actual original license/notice member bytes/hashes if present.',
                                    'Private archive custody and explicit limits; no Git PAX revision is required or inferred.'],
                'remainingLimits': ['No archive has been fetched or inspected for this proposal.',
                                    'A single source archive does not establish build-toolchain, reproduction or legal/distribution closure.'],
                'productAcceptance': False, 'distributionAllowed': False}
    return document, proposal, sorted(inputs.records.values(), key=lambda r: (r['gitCommit'], r['path']))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--repository', required=True, type=Path)
    parser.add_argument('--output', required=True, type=Path)
    args = parser.parse_args()
    require(not args.output.exists(), 'fresh output required')
    document, proposal, inputs = extend(args.repository)
    args.output.mkdir(parents=True)
    for name, value in [('source-coverage.json', document), ('next-unit-proposal.json', proposal),
                        ('input-manifest.json', {'schema': 1, 'files': inputs})]:
        (args.output / name).write_bytes(encode(value))
    print(json.dumps({'status': 'SOURCE_ONLY_LEDGER_EXTENDED', 'counts': document['counts'],
                      'readOnlyInputFiles': len(inputs), 'networkRequests': 0,
                      'proposal': proposal['url'], 'allAcceptanceFalse': True}, sort_keys=True))


if __name__ == '__main__':
    main()
