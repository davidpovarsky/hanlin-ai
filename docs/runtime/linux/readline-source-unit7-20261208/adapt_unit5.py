"""Prepare UNIT7 from retained Git text only; never import or run the collector."""
import ast
import copy
import datetime
import difflib
import hashlib
import json
from pathlib import Path
import subprocess

WORK = Path('/Users/m1/builds/hanlin-linux-ci-controls-ff770f81')
BASE_HEAD = 'b15114104b981f10e1e06caee8edd7adfdbebd0e'
BASE_COMMIT = 'a6f89e41e6eeb4f6cd836cc732110ef781977773'
BASE_PREFIX = 'docs/runtime/linux/musl-source-unit5-20261208'
PREFIX = 'docs/runtime/linux/readline-source-unit7-20261208'
OUTPUT = '/Users/m1/builds/hanlin-linux-readline-source-ff770f81-r1'
REFERENCE = '24aa7058009ff57c1d0363cb8846a91b1dff87ae'
LEDGER_REFERENCE = '4dbcbe5d5768fdf8b0b5c0458aa2e01fc280e2d5'
REF_PREFIX = 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/32-readline-main/'
LEDGER_PATH = 'docs/runtime/linux/apk-runtime-sbom-20261208/source-recovery-ledger/result/source-coverage.json'
APORTS = 'a854c03acdac188901fb012f7acbee70a36e8041'
URL = 'https://ftp.gnu.org/gnu/readline/readline-8.3.tar.gz'
ARCHIVE = 'readline-8.3.tar.gz'
SHA512 = '513002753dcf5db9213dbbb61d51217245f6a40d33b1dd45238e8062dfa8eef0c890b87a5548e11db959e842724fb572c4d3d7fb433773762a63c30efe808344'


def git(*args, data=None):
    return subprocess.run(['git', '--no-optional-locks', '-C', str(WORK), *args],
                          input=data, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                          check=True, timeout=12).stdout


def sha(data):
    return hashlib.sha256(data).hexdigest()


def blob(commit, path):
    return git('show', commit + ':' + path)


def identity(path):
    b = path.read_bytes()
    return {'bytes': len(b), 'sha256': sha(b)}


def write_json(path, obj):
    with path.open('x') as f:
        json.dump(obj, f, indent=2, sort_keys=True)
        f.write('\n')


assert git('rev-parse', 'HEAD').decode().strip() == BASE_HEAD
assert not git('status', '--porcelain=v1', '--untracked-files=all').strip()
target = WORK / PREFIX
assert not target.exists() and not Path(OUTPUT).exists()
old = blob(BASE_COMMIT, BASE_PREFIX + '/collect_musl_source.py')
assert len(old) == 28883 and sha(old) == '9a35af65914d8663180d0d4169cb678ad69914d4831cb068ec37be35cd0ab7aa'
old_text = old.decode()
old_tree = ast.parse(old_text)
old_functions = {node.name: node for node in old_tree.body if isinstance(node, (ast.FunctionDef, ast.ClassDef))}
old_auth = ast.get_source_segment(old_text, old_functions['authenticate_references'])

new_auth = '''def authenticate_references(bindings):
    expected_paths = {REF_PREFIX + name for name in
                      ('APKBUILD', 'response.body', 'response-receipt.json',
                       'request.json', 'authenticated-source.json', 'lexical-declarations.json')}
    expected_paths.add(LEDGER_PATH)
    require(len(bindings['documents']) == len(expected_paths) and
            {row['path'] for row in bindings['documents']} == expected_paths,
            'fixed original reference document set mismatch')
    docs = {}
    for row in bindings['documents']:
        revision = LEDGER_REFERENCE if row['path'] == LEDGER_PATH else REFERENCE
        require(row['gitCommit'] == revision, 'fixed reference commit mismatch')
        docs[row['path']] = read_blob(revision, row['path'], row)
    ledger = json.loads(docs[LEDGER_PATH])
    origin_rows = [row for row in ledger['originGroups'] if row['originPackage'] == 'readline']
    require(len(origin_rows) == 1, 'one original readline origin required')
    origin = origin_rows[0]
    require(origin['aportsCommitDeclared'] == APORTS_REVISION,
            'frozen original readline ledger identity mismatch')
    package_identity = {(row['name'], row['version'], row['architecture']) for row in origin['packages']}
    require(len(origin['packages']) == 1 and package_identity ==
            {('readline', '8.3.3-r1', 'aarch64')}, 'closed installed package identity mismatch')
    recipe = docs[REF_PREFIX + 'APKBUILD']
    api_bytes = docs[REF_PREFIX + 'response.body']
    api = json.loads(api_bytes)
    response = json.loads(docs[REF_PREFIX + 'response-receipt.json'])
    request = json.loads(docs[REF_PREFIX + 'request.json'])
    auth = json.loads(docs[REF_PREFIX + 'authenticated-source.json'])
    lexical = json.loads(docs[REF_PREFIX + 'lexical-declarations.json'])
    require(api['ref'] == api['commit_id'] == APORTS_REVISION, 'aports API revision mismatch')
    require(api['file_path'] == 'main/readline/APKBUILD' and api['encoding'] == 'base64', 'wrong recipe API')
    require(base64.b64decode(api['content'], validate=True) == recipe, 'recipe API bytes mismatch')
    require(api['content_sha256'] == sha(recipe) and api['blob_id'] == git_blob(recipe)
            and api['size'] == len(recipe), 'recipe API content identity mismatch')
    require(response['httpStatus'] == 200 and response['responseBodyComplete'] is True
            and response['status'] == 'AUTHENTICATED_EXACT_RECIPE_CONTENT'
            and response['responseBodySHA256'] == sha(api_bytes)
            and response['decodedRecipeSHA256'] == sha(recipe)
            and response['decodedRecipeBytes'] == len(recipe), 'retained response binding mismatch')
    require(request['expectedAportsCommit'] == APORTS_REVISION
            and request['expectedPath'] == 'main/readline/APKBUILD'
            and request['url'] == response['responseURL'], 'original request binding mismatch')
    require(auth['ref'] == auth['commit_id'] == APORTS_REVISION
            and auth['computedGitBlob'] == git_blob(recipe)
            and auth['decodedSHA256'] == sha(recipe), 'original authenticated source receipt mismatch')
    require(origin['exactRecipe']['sha256'] == sha(recipe)
            and origin['exactRecipe']['gitBlob'] == git_blob(recipe)
            and origin['exactRecipe']['bytes'] == len(recipe), 'ledger recipe identity mismatch')
    text = recipe.decode('utf-8')
    declarations = lexical['declarations']
    require(declarations == origin['rawRecipeDeclarations'], 'retained lexical/ledger parity mismatch')
    for name, value in [('pkgname', 'readline'), ('pkgver', '8.3.3'), ('pkgrel', '1')]:
        require(text.splitlines().count(name + '=' + value) == 1 and
                [d['literalValueIfUnambiguous'] for d in declarations if d['name'] == name] == [value],
                'ambiguous literal package identity declaration')
    require(text.splitlines().count('_myver=${pkgver%.*}') == 1,
            'original archive-version derivation statement mismatch')
    literal_pkgver = '8.3.3'
    derived_myver = literal_pkgver.rsplit('.', 1)[0]
    require(derived_myver == ORIGINAL_VERSION == '8.3', 'fixed archive-version derivation mismatch')
    source_rows = [d for d in declarations if d['name'] == 'source']
    require(len(source_rows) == 1 and source_rows[0]['simpleLexicalCaptureComplete'] is True,
            'one complete retained initial source declaration required')
    source_text = source_rows[0]['rawAssignmentOrFirstLine']
    require(source_text.startswith('source="https://ftp.gnu.org/gnu/readline/readline-$_myver.tar.gz\\n')
            and text.count(source_text) == 1, 'original archive URL/source statement mismatch')
    local_tokens = [line.strip() for line in source_text.splitlines()[1:-1] if line.strip()]
    require(local_tokens == ['fix-ncurses-underlinking.patch', 'inputrc'],
            'static local-input declaration boundary mismatch')
    require(text.splitlines().count('while [ $_i -le ${pkgver##*.} ]; do') == 1,
            'retained appended-source loop statement mismatch')
    sum_rows = [d for d in declarations if d['name'] == 'sha512sums']
    require(len(sum_rows) == 1 and isinstance(sum_rows[0]['literalValueIfUnambiguous'], str)
            and text.count(sum_rows[0]['rawAssignmentOrFirstLine']) == 1,
            'one literal original checksum statement required')
    declared = {}
    for line in sum_rows[0]['literalValueIfUnambiguous'].strip().splitlines():
        fields = line.split()
        require(len(fields) == 2 and len(fields[0]) == 128
                and set(fields[0]) <= set('0123456789abcdef') and fields[1] not in declared,
                'unexpected literal checksum row')
        declared[fields[1]] = fields[0]
    recorded = {row['filename']: row['declaredSHA512'] for row in origin['literalChecksumRows']}
    require(len(origin['literalChecksumRows']) == len(declared) == 6 and recorded == declared,
            'complete retained declaration-table parity mismatch')
    patch_names = ['readline83-001.patch', 'readline83-002.patch', 'readline83-003.patch']
    require(declared.get(ARCHIVE_NAME) == EXPECTED_SHA512 and
            set(declared) == {ARCHIVE_NAME, *local_tokens, *patch_names},
            'archive/other-input declaration boundary mismatch')
    return {'exactRecipeSHA256': sha(recipe), 'recipeGitBlobID': git_blob(recipe),
            'aportsRevision': APORTS_REVISION, 'sourceVersion': ORIGINAL_VERSION,
            'officialRecipeResponseSHA256': sha(api_bytes), 'referenceDocuments': len(docs),
            'installedPackagesInClosedLedger': origin['packages'],
            'literalSubstitution': {'pkgver': literal_pkgver,
                                    'originalAssignment': '_myver=${pkgver%.*}',
                                    'derivedMyver': derived_myver, 'resultURL': URL,
                                    'shellEvaluated': False},
            'otherDeclaredInputsNotCollected': [{'filename': name, 'declaredSHA512': declared[name]}
                                                for name in declared if name != ARCHIVE_NAME],
            'otherDeclaredInputCount': 5, 'staticLocalInputCount': 2,
            'appendedUpstreamPatchChecksumRowsNotCollected': patch_names,
            'appendedSourceLoopEvaluated': False, 'vendorPatchesApplied': False,
            'buildInputCompletenessEstablished': False, 'conditionalRecipeScopeEvaluated': False,
            'shellEvaluated': False, 'sourceGitRevisionAsserted': False,
            'signatureVerificationPerformed': False}'''

assert old_text.count(old_auth) == 1
new_text = old_text.replace(old_auth, new_auth)
replacements = [
    (BASE_PREFIX, PREFIX),
    ('/Users/m1/builds/hanlin-linux-musl-source-ff770f81-r1', OUTPUT),
    ('requests/22-musl-main/', 'requests/32-readline-main/'),
    ("URL = 'https://musl.libc.org/releases/musl-1.2.6.tar.gz'", "URL = '" + URL + "'"),
    ("HTTP_PATH = '/releases/musl-1.2.6.tar.gz'", "HTTP_PATH = '/gnu/readline/readline-8.3.tar.gz'"),
    ("ARCHIVE_NAME = 'musl-1.2.6.tar.gz'", "ARCHIVE_NAME = 'readline-8.3.tar.gz'"),
    ("ROOT_NAME = 'musl-1.2.6'", "ROOT_NAME = 'readline-8.3'"),
    ("ORIGINAL_VERSION = '1.2.6'", "ORIGINAL_VERSION = '8.3'"),
    ('68e3a21a1aa6cc7d2b493f6dcf2e3489d85bccac', APORTS),
    ('1adad96eddb3a2eb0cacb3e363b0046568925fcdd75cf8b0503f2139df1f693d64730779ca0ce8131b7624ab2d37f4247bb1d3393c523de6e30d2b1d7732555c', SHA512),
    ("http.client.HTTPSConnection('musl.libc.org'", "http.client.HTTPSConnection('ftp.gnu.org'"),
    ('ORIGINAL_MUSL_RELEASE_ARCHIVE_RECIPE_SHA512_VERIFIED', 'ORIGINAL_READLINE_RELEASE_ARCHIVE_RECIPE_SHA512_VERIFIED'),
    ('UNIT5_MUSL_ORIGINAL_SOURCE', 'UNIT7_READLINE_ORIGINAL_SOURCE'),
    ('collect_musl_source.py', 'collect_readline_source.py'),
]
replacement_counts = []
for before, after in replacements:
    count = new_text.count(before)
    assert count >= 1, before
    replacement_counts.append({'before': before, 'after': after, 'occurrences': count})
    new_text = new_text.replace(before, after)
assert 'musl' not in new_text.lower()
new_bytes = new_text.encode()
new_tree = ast.parse(new_text)
new_functions = {node.name: node for node in new_tree.body if isinstance(node, (ast.FunctionDef, ast.ClassDef))}
assert set(old_functions) == set(new_functions)
unchanged = [name for name in old_functions if ast.dump(old_functions[name]) == ast.dump(new_functions[name])]
changed = [name for name in old_functions if name not in unchanged]
assert set(changed) == {'authenticate_references', 'collect', 'main'} and len(unchanged) == 14
# The HTTPS transport and terminal handling differ by endpoint/status identity only.
old_collect = ast.get_source_segment(old_text, old_functions['collect'])
expected_collect = old_collect.replace("HTTPSConnection('musl.libc.org'", "HTTPSConnection('ftp.gnu.org'").replace(
    'ORIGINAL_MUSL_RELEASE_ARCHIVE_RECIPE_SHA512_VERIFIED', 'ORIGINAL_READLINE_RELEASE_ARCHIVE_RECIPE_SHA512_VERIFIED')
assert expected_collect == ast.get_source_segment(new_text, new_functions['collect'])

docs = []
raw = {}
for name in ('APKBUILD', 'response.body', 'response-receipt.json', 'request.json', 'authenticated-source.json', 'lexical-declarations.json'):
    path = REF_PREFIX + name
    b = blob(REFERENCE, path)
    raw[name] = b
    docs.append({'path': path, 'gitCommit': REFERENCE, 'gitBlobID': git('rev-parse', REFERENCE + ':' + path).decode().strip(),
                 'bytes': len(b), 'sha256': sha(b)})
ledger_bytes = blob(LEDGER_REFERENCE, LEDGER_PATH)
assert sha(ledger_bytes) == 'daba8e818b02fe6f0e61bd12fbe91337372347451574bd7cd9a3637d6117349b'
docs.append({'path': LEDGER_PATH, 'gitCommit': LEDGER_REFERENCE,
             'gitBlobID': git('rev-parse', LEDGER_REFERENCE + ':' + LEDGER_PATH).decode().strip(),
             'bytes': len(ledger_bytes), 'sha256': sha(ledger_bytes)})
ledger = json.loads(ledger_bytes)
origin = next(row for row in ledger['originGroups'] if row['originPackage'] == 'readline')
assert origin['aportsCommitDeclared'] == APORTS
assert sha(raw['APKBUILD']) == origin['exactRecipe']['sha256'] == 'd6ea7771ae1475b0f0843ed543664beba1beea893a99000dbb34ef20878cf4e9'
assert len(raw['APKBUILD']) == 2415
archive_row = [row for row in origin['literalChecksumRows'] if row['filename'] == ARCHIVE]
assert len(archive_row) == 1 and archive_row[0]['declaredSHA512'] == SHA512
assert archive_row[0]['custody'] == 'NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE'
remaining = [row for row in origin['literalChecksumRows'] if row['filename'] != ARCHIVE]
assert len(remaining) == 5
initial_source = next(row['rawAssignmentOrFirstLine'] for row in origin['rawRecipeDeclarations'] if row['name'] == 'source')
recipe_lines = raw['APKBUILD'].decode().splitlines()
assert recipe_lines.count('_myver=${pkgver%.*}') == 1
literal_expansion = {'pkgverLiteral': '8.3.3', 'originalAssignment': '_myver=${pkgver%.*}',
                     'operation': 'Remove the final dot and following suffix from the one retained literal.',
                     'derivedMyver': '8.3', 'resultURL': URL, 'shellEvaluated': False,
                     'appendedSourceLoopEvaluated': False, 'alternateURL': False}

target.mkdir(parents=True)
(target / 'collect_readline_source.py').write_bytes(new_bytes)
bindings = {'schema': 1, 'scope': 'Seven exact already-retained readline official recipe/API and original 40-origin ledger Git blobs; no new metadata request.',
            'documents': docs, 'archiveMemberComparisons': 0, 'upstreamGitRevisionAsserted': False}
write_json(target / 'reference-bindings.json', bindings)
scope = {
    'schema': 1, 'originPackage': 'readline', 'aportsRevision': APORTS,
    'exactRecipe': docs[0], 'installedPackagesInClosedLedger': origin['packages'],
    'sourceVersionExpansion': literal_expansion, 'rawInitialSourceDeclaration': initial_source,
    'rawControlFlowHints': origin['controlFlowLexicalHintsNotEvaluated'],
    'archiveDeclaration': archive_row[0], 'remainingRecipeInputsNotFetched': remaining,
    'remainingRecipeInputCount': 5, 'staticLocalInputs': ['fix-ncurses-underlinking.patch', 'inputrc'],
    'upstreamPatchChecksumRowsNotFetched': ['readline83-001.patch', 'readline83-002.patch', 'readline83-003.patch'],
    'limits': ['The source archive is 8.3; the installed package is 8.3.3-r1 and retains a separate patch-level declaration.',
               'No shell, append loop, recipe, source, patch or security behavior is evaluated or executed.',
               'All five other checksum rows, source/build dependencies and notice obligations remain unresolved.',
               'Literal row coverage is not a complete selected build-input or corresponding-source determination.'],
    'networkRequests': 0, 'sourceExecuted': False, 'testsExecuted': 0,
    'conditionalRecipeScopeEvaluated': False,
}
write_json(target / 'source-scope.json', scope)
plan = json.loads(blob(BASE_COMMIT, BASE_PREFIX + '/plan.json'))
baseline_bounds = copy.deepcopy(plan['bounds'])
plan.update({
    'unit': 'UNIT7_READLINE_ORIGINAL_SOURCE', 'originalSourceVersion': '8.3', 'aportsRevision': APORTS,
    'aportsRecipeSHA256': sha(raw['APKBUILD']), 'url': URL, 'archiveFilename': ARCHIVE,
    'expectedRootDirectory': 'readline-8.3', 'expectedSHA512': SHA512,
    'outputDirectory': OUTPUT, 'collectorSHA256': sha(new_bytes),
    'referenceBindingsSHA256': identity(target / 'reference-bindings.json')['sha256'],
    'sourceScopeSHA256': identity(target / 'source-scope.json')['sha256'],
    'installedPackagesInClosedLedger': origin['packages'],
    'rawRecipeSourceDeclaration': initial_source, 'literalVersionExpansion': literal_expansion,
    'remainingRecipeInputsNotCollected': 5, 'staticLocalRecipeInputsNotCollected': 2,
    'upstreamPatchChecksumRowsNotCollected': 3,
    'originalReviewedCollector': {'gitCommit': BASE_COMMIT, 'path': BASE_PREFIX + '/collect_musl_source.py', 'sha256': sha(old)},
    'originalCustodyLineage': 'UNIT5 reused UNIT4/UNIT3. Fourteen top-level definitions including the entire archive/physical-tar parsers remain AST-identical to reviewed UNIT5; collect/main change identities only.',
    'excluded': ['All five other declared readline checksum inputs, including two static local inputs and three upstream patch declarations.',
                 'Patch/source execution and all vulnerability/reproducer/security-behavior work.',
                 'Other origin archives, new source discovery and metadata requests.',
                 'Simulator/native/package/runtime execution.',
                 'Package managers, locks, CI and production integration changes.'],
    'sourceQualification': [
        'Re-read seven exact retained Git blobs and bind existing official API/base64/ref/path/Git-blob/SHA receipts to the frozen recipe and ledger.',
        'Require literal readline / 8.3.3 / release1 and the exact _myver=${pkgver%.*} declaration; derive archive8.3 by fixed string truncation without shell evaluation.',
        'Bind all six literal checksum rows. Only the initial original archive URL is authorized; two static local inputs and three appended patch declarations remain excluded and the append loop is not evaluated.',
        *plan['sourceQualification'][2:],
    ],
    'formatAndSizeQualification': 'The retained recipe names a gzip tar archive. Actual format, compressed/expanded sizes and member count remain unknown; the unchanged reviewed parser/caps may refuse the first operation. No retrieval was used to choose this unit.',
})
plan.pop('remainingLocalRecipeInputs')
assert plan['bounds'] == baseline_bounds
assert plan['expectedArchiveBytes'] is None and plan['expectedArchiveSHA256'] is None
assert plan['expectedExpandedBytes'] is None and plan['networkRequestsExecuted'] == 0
assert plan['originalSourceGitRevision'] is None and plan['archiveGitPAXRevisionAssertion'] is False
write_json(target / 'plan.json', plan)
diff = ''.join(difflib.unified_diff(old_text.splitlines(True), new_text.splitlines(True),
                                  fromfile=BASE_PREFIX + '/collect_musl_source.py', tofile=PREFIX + '/collect_readline_source.py'))
(target / 'collector-delta.patch').write_text(diff)
reuse = {
    'schema': 1, 'baseline': {'gitCommit': BASE_COMMIT, 'path': BASE_PREFIX + '/collect_musl_source.py', 'bytes': len(old), 'sha256': sha(old)},
    'successor': {'path': PREFIX + '/collect_readline_source.py', 'bytes': len(new_bytes), 'sha256': sha(new_bytes)},
    'unchangedDefinitions': unchanged, 'unchangedDefinitionCount': len(unchanged), 'changedDefinitions': changed,
    'collectOnlyEndpointAndStatusIdentityChanged': True, 'transportParserSizeTimeControlsUnchanged': True,
    'identityReplacements': replacement_counts, 'archiveParserOrCollectorImportedOrExecuted': False,
    'testsExecuted': 0, 'newRequests': 0, 'analysisMethod': 'Static AST and exact source-segment comparison only.',
}
write_json(target / 'reuse-analysis.json', reuse)
write_json(target / 'preparation-observation.json', {
    'schema': 1, 'createdUTC': datetime.datetime.now(datetime.timezone.utc).isoformat(),
    'baseHEAD': BASE_HEAD, 'sourceState': 'SOURCE_ONLY_NOT_RUN', 'archiveOutputAbsent': not Path(OUTPUT).exists(),
    'firstMetadataRead': 'A direct sparse-worktree APKBUILD path was absent; no source change or source download occurred.',
    'readCorrection': 'Read the already authenticated exact Git blob at 24aa7058 instead, as the original collector already does.',
    'collectorImports': 0, 'collectorExecutions': 0, 'archiveParses': 0, 'HTTPRequests': 0, 'testsExecuted': 0,
})
(target / 'adapt_unit5.py').write_bytes(Path(__file__).read_bytes())
(target / 'README.md').write_text('''# UNIT7 source proposal: original readline 8.3 archive

This is source preparation only. No archive request, collector import, archive parse, test, patch application or native operation has run. Root owns any later single dispatch and independent review is required first.

The frozen Alpine recipe at aports a854c03acdac188901fb012f7acbee70a36e8041 declares installed readline 8.3.3-r1. Its literal pkgver is 8.3.3; the exact original assignment _myver=${pkgver%.*} removes the final component, producing source archive version 8.3. The sole proposed URL is https://ftp.gnu.org/gnu/readline/readline-8.3.tar.gz, bound to the recipe's original 128-digit SHA512 in plan.json. No shell is evaluated. The recipe and all six reference/API records were already retained; this preparation makes no new metadata request.

The original ledger has six literal checksum rows. Only the archive is in this unit. The static fix-ncurses-underlinking.patch and inputrc inputs, plus readline83-001.patch through readline83-003.patch from the appended-source declaration, remain uncollected. The loop is preserved as raw source context and is not executed or generalized into a dependency resolver. Archive version 8.3 must not be mislabeled as the complete patched package 8.3.3-r1.

The source is a narrow adaptation of the reviewed UNIT5 collector, which inherited UNIT4/UNIT3 custody. Fourteen top-level definitions, including the complete gzip/tar/physical-header/name/link/notice inspection, remain AST-identical. Only the exact-reference authentication, endpoint/status identity and main unit/path identity change. The authenticated recipe/API/checksum chain remains mandatory before the one archive request; original SHA512 must pass before archive inspection. The raw delta and reusable-definition proof are retained.

All previous controls stay fixed: one original URL, no redirects/retries/alternates, TLS verification, credential-free direct transport, 120-second request limit, 570 seconds work plus 30 seconds closeout, 600-second total; 8 MiB compressed, 64 MiB expanded including headers/padding, 96 MiB owned storage, 10,000 physical headers and logical members each, 8 MiB inventory, 4 MiB aggregate notices and 256 KiB per notice. Fresh free space must cover the existing 96 MiB envelope plus 64 MiB margin. These are proposed caps, not measured archive sizes. A future format/size mismatch stops the first operation; no fallback is authorized.

The unchanged inspector may retain UTF-8 LICENSE/COPYING/NOTICE/COPYRIGHT basename candidates and the root README, with at least one required candidate. Exact member names and hashes will be actual evidence only after an authorized successful collection. Links are recorded without following them, no members are extracted, and global PAX comments remain observed metadata without an asserted source Git revision. The archive stays private; root owns replication and publication.

The original recipe declares GPL-3.0-or-later for readline. This statement is retained attribution, not a new legal conclusion. Other declared inputs, selected patch applicability, complete notices, build/toolchain/transitive source requirements and complete corresponding source remain open. This proposal grants no product, security, G0, signing or distribution acceptance and does not modify runtime engines, package managers, locks, the upstream updater or Simulator work.
''')
files = []
for path in sorted(target.iterdir()):
    if path.is_file():
        files.append({'path': path.name, **identity(path)})
write_json(target / 'manifest.json', {'schema': 1, 'scope': 'UNIT7 source preparation only; this manifest excludes itself.',
                                    'files': files, 'fileCount': len(files), 'totalBytes': sum(row['bytes'] for row in files),
                                    'networkRequests': 0, 'actualSourceCollection': 'NOT_RUN'})
paths = sorted(path for path in target.iterdir() if path.is_file())
oids = git('hash-object', '-w', '--stdin-paths', data=('\n'.join(str(path) for path in paths) + '\n').encode()).decode().splitlines()
assert len(oids) == len(paths)
git('update-index', '--index-info', data=''.join('100644 ' + oid + '\t' + str(path.relative_to(WORK)) + '\n'
                                             for path, oid in zip(paths, oids)).encode())
assert git('diff', '--cached', '--name-only').decode().splitlines() == sorted(str(path.relative_to(WORK)) for path in paths)
git('diff', '--cached', '--check', '--', str((target / 'README.md').relative_to(WORK)),
    str((target / 'plan.json').relative_to(WORK)), str((target / 'collect_readline_source.py').relative_to(WORK)))
git('commit', '-m', 'docs(runtime): prepare exact original readline archive custody')
head = git('rev-parse', 'HEAD').decode().strip()
status = git('status', '--porcelain=v1', '--untracked-files=all').decode()
assert not status.strip() and git('rev-parse', 'HEAD^').decode().strip() == BASE_HEAD
print(json.dumps({'head': head, 'parent': BASE_HEAD, 'status': status, 'prefix': PREFIX,
                  'fileCount': len(paths), 'files': {path.name: identity(path) for path in paths},
                  'unchangedDefinitionCount': len(unchanged), 'changedDefinitions': changed,
                  'referenceDocumentCount': len(docs), 'boundsUnchanged': True,
                  'actualRequests': 0, 'collectorImports': 0, 'archiveParses': 0, 'testsExecuted': 0}, sort_keys=True))
