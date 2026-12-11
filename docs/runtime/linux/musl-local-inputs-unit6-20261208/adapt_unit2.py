"""Author UNIT6 from reviewed UNIT2 bytes; parse source ASTs without importing either collector."""
import ast
import datetime
import difflib
import hashlib
import json
from pathlib import Path
import re
import urllib.parse

ROOT = Path(__file__).resolve().parent
BASE_SHA = '3b852f8217528f157f383b3537ca27d2a6a78f9690a264026fe396d81e4204d4'
BASE_COMMIT = 'e36af9fa5cba6bcd6560e8eab0341b7a1b30ce05'
OWN_BASE = '43b7d71862120b3a7bfcb1f510f710a5bca437dd'
ORIGINAL_COMMIT = '24aa7058009ff57c1d0363cb8846a91b1dff87ae'
APORTS = '68e3a21a1aa6cc7d2b493f6dcf2e3489d85bccac'
RECIPE_PREFIX = 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/22-musl-main/'
PREFIX = 'docs/runtime/linux/musl-local-inputs-unit6-20261208'
OUTPUT = '/Users/m1/builds/hanlin-linux-musl-local-inputs-ff770f81-r1'


def sha(b):
    return hashlib.sha256(b).hexdigest()


def dump(path, data):
    path.write_text(json.dumps(data, indent=2, sort_keys=True) + '\n')


def exact_replace(text, old, new):
    assert text.count(old) == 1, old
    return text.replace(old, new)


base_bytes = (ROOT / 'original-collect-support.py').read_bytes()
assert sha(base_bytes) == BASE_SHA
text = base_bytes.decode()
recipe = (ROOT / 'original-APKBUILD').read_bytes()
assert sha(recipe) == '51df115a8622098ea4123f83bed5738ca62254e149acedb8f1a1095599ccdc06'
lexical = json.loads((ROOT / 'original-lexical-declarations.json').read_bytes())
scope_bytes = (ROOT / 'musl-source-scope.json').read_bytes()
assert sha(scope_bytes) == 'c483e9e7c3482c09a0d0dbb59b8681e2bb130b49ead13e2ceff697a107d2fc16'
scope = json.loads(scope_bytes)
local_rows = scope['remainingRecipeInputsNotFetched']
names = [r['filename'] for r in local_rows]
assert len(names) == len(set(names)) == 14
assert sum(n.endswith('.patch') for n in names) == 9
pairs = re.findall(r'(?m)^([0-9a-f]{128})  ([^\s]+)\s*$', recipe.decode())
checksums = {name: checksum for checksum, name in pairs}
assert len(pairs) == len(checksums) == 15
assert set(checksums) == set(names) | {'musl-1.2.6.tar.gz'}
assert all(checksums[r['filename']] == r['declaredSHA512'] for r in local_rows)
source_declarations = [d for d in lexical['declarations'] if d['name'] == 'source']
assert len(source_declarations) == 1
raw_source = source_declarations[0]['rawAssignmentOrFirstLine']
assert raw_source in recipe.decode()
assert [s.strip() for s in raw_source.splitlines()[1:-1] if s.strip()] == names

replacements = {
    'One bounded exact-recipe BusyBox support-file custody operation; never executes source inputs.':
        'One bounded exact-recipe musl local-input custody operation; never applies or executes source inputs.',
    "REFERENCE = 'fe523a7b137c0f84faa3c6e42e0fc3b23a4220a4'": "REFERENCE = '" + ORIGINAL_COMMIT + "'",
    "PROPOSAL_PATH = 'docs/runtime/linux/apk-source-recovery-proposal-20261208/proposal.json'":
        "LEXICAL_PATH = '" + RECIPE_PREFIX + "lexical-declarations.json'",
    "PROPOSAL_SHA = '0e472eac23bc5784bab858ad645a8a2e23b1b28f18b1d57747ccf3cad14d9abb'":
        "LEXICAL_SHA = 'd75b09a758aa874289447684a65376b0ebca8a0da4e3649b27266168d68e9298'\n"
        "AUTHENTICATION_PATH = '" + RECIPE_PREFIX + "authenticated-source.json'\n"
        "AUTHENTICATION_SHA = 'fe84e2687d7b94031c56dcb6efb9c48d49f411217935d9f36492ff6f26c0ed7a'",
    "RECIPE_PATH = 'docs/runtime/linux/busybox-disposition-20261208/inputs/APKBUILD'":
        "RECIPE_PATH = '" + RECIPE_PREFIX + "APKBUILD'",
    "RECIPE_SHA = 'cb3b747181db45907d3cbff3f58b7496386f9df92199ae14884cbb884837b0ff'":
        "RECIPE_SHA = '51df115a8622098ea4123f83bed5738ca62254e149acedb8f1a1095599ccdc06'",
    "RECIPE_BLOB = '3f293eaee4a0dd8af2c30242f17fd08c6985d2a1'":
        "RECIPE_BLOB = '797dcb613e7adfcb0536edf7c5f84585f8bf0d81'",
    "APORTS_COMMIT = '670c4c332e98ff2e88db95867c088c82161d1cf5'": "APORTS_COMMIT = '" + APORTS + "'",
    "PREFIX = 'docs/runtime/linux/busybox-support-unit2-20261208'": "PREFIX = '" + PREFIX + "'",
    "OUTPUT = Path('/Users/m1/builds/hanlin-linux-busybox-support-ff770f81-r1')": "OUTPUT = Path('" + OUTPUT + "')",
    'MAX_REQUESTS = 30': 'MAX_REQUESTS = 14',
}
for old, new in replacements.items():
    text = exact_replace(text, old, new)
start = text.index('ALLOWED_FILES = frozenset(')
end = text.index('SAFE_HEADER_NAMES = {', start)
allowed_text = 'ALLOWED_FILES = frozenset((\n' + ''.join('    ' + repr(n) + ',\n' for n in names) + '))\n'
text = text[:start] + allowed_text + text[end:]
text = exact_replace(text, "'ordinary-exact-busybox-support-custody-unit2'", "'exact-musl-local-input-custody-unit6'")
old_block = """    proposal = unique_json(immutable_blob(PROPOSAL_PATH, PROPOSAL_SHA, 256 * 1024))
    recipe = immutable_blob(RECIPE_PATH, RECIPE_SHA, 256 * 1024)
    require(hashlib.sha1(b'blob ' + str(len(recipe)).encode() + b'\\0' + recipe).hexdigest() == RECIPE_BLOB,
            'Retained recipe Git blob mismatch')
    unit = proposal['secondIndependentKnownInputUnit']
    require(unit['aportsCommit'] == APORTS_COMMIT and unit['origin'] == 'busybox', 'Original source identity')
    require(spec['inputs'] == unit['inputs'] and len(spec['inputs']) == MAX_REQUESTS, 'Exact frozen30-input scope')
    checksums = {}
    for value, filename in re.findall(r'(?m)^([0-9a-f]{128})  ([^\\s]+)\\s*$', recipe.decode('utf-8')):
        require(filename not in checksums, 'Duplicate recipe checksum filename')
        checksums[filename] = value
"""
new_block = """    lexical = unique_json(immutable_blob(LEXICAL_PATH, LEXICAL_SHA, 256 * 1024))
    recipe = immutable_blob(RECIPE_PATH, RECIPE_SHA, 256 * 1024)
    authentication = unique_json(immutable_blob(AUTHENTICATION_PATH, AUTHENTICATION_SHA, 16 * 1024))
    require(hashlib.sha1(b'blob ' + str(len(recipe)).encode() + b'\\0' + recipe).hexdigest() == RECIPE_BLOB,
            'Retained recipe Git blob mismatch')
    require(authentication['ref'] == authentication['commit_id'] == APORTS_COMMIT
            and authentication['file_path'] == 'main/musl/APKBUILD'
            and authentication['file_name'] == 'APKBUILD'
            and authentication['content_sha256'] == authentication['decodedSHA256'] == RECIPE_SHA
            and authentication['blob_id'] == authentication['computedGitBlob'] == RECIPE_BLOB
            and authentication['size'] == authentication['decodedBytes'] == len(recipe),
            'Original retained official recipe identity mismatch')
    declarations = lexical['declarations']
    for name, expected in (('pkgname', 'musl'), ('pkgver', '1.2.6'), ('pkgrel', '7')):
        values = [d['literalValueIfUnambiguous'] for d in declarations if d['name'] == name]
        require(values == [expected], 'Exact retained literal package identity')
    source = [d for d in declarations if d['name'] == 'source']
    require(len(source) == 1 and source[0]['simpleLexicalCaptureComplete'], 'One complete retained source declaration')
    raw_source = source[0]['rawAssignmentOrFirstLine']
    require(raw_source in recipe.decode('utf-8'), 'Retained source declaration differs from raw recipe')
    lines = raw_source.splitlines()
    require(lines[0] == 'source="https://musl.libc.org/releases/musl-$pkgver.tar.gz'
            and lines[-1].strip() == '"', 'Original literal declaration boundaries')
    source_names = [line.strip() for line in lines[1:-1] if line.strip()]
    require(len(source_names) == MAX_REQUESTS and set(source_names) == ALLOWED_FILES,
            'Exact14 declared local names; no source URL or shell evaluation')
    pairs = re.findall(r'(?m)^([0-9a-f]{128})  ([^\\s]+)\\s*$', recipe.decode('utf-8'))
    checksums = {}
    for value, filename in pairs:
        require(filename not in checksums, 'Duplicate recipe checksum filename')
        checksums[filename] = value
    require(len(checksums) == 15 and set(checksums) == ALLOWED_FILES | {'musl-1.2.6.tar.gz'},
            'Exact original15 checksum rows; archive is excluded from this unit')
    checksum_declarations = [d for d in declarations if d['name'] == 'sha512sums']
    require(len(checksum_declarations) == 1
            and checksum_declarations[0]['interpretation'] == 'LITERAL_ONLY_NO_SHELL_EVALUATION'
            and re.findall(r'(?m)^([0-9a-f]{128})  ([^\\s]+)\\s*$',
                           checksum_declarations[0]['literalValueIfUnambiguous']) == pairs,
            'Original lexical checksum ledger differs from raw recipe')
    expected_inputs = [{'filename': name, 'path': 'main/musl/' + name,
                        'url': url_for('main/musl/' + name, APORTS_COMMIT),
                        'expectedSHA512FromExactRecipe': checksums[name],
                        'expectedBytes': None, 'expectedSHA256': None, 'status': 'NOT_REQUESTED'}
                       for name in source_names]
    require(spec['inputs'] == expected_inputs, 'Exact frozen14-input scope, recipe order and original SHA512')
"""
text = exact_replace(text, old_block, new_block)
text = exact_replace(text, "row['path'] == 'main/busybox/' + filename", "row['path'] == 'main/musl/' + filename")
text = exact_replace(text, "limits = {'maximum_requests': 30,", "limits = {'maximum_requests': 14,")
text = exact_replace(text, "'specSHA256': args.expected_spec_sha256, 'proposalSHA256': PROPOSAL_SHA,",
    "'specSHA256': args.expected_spec_sha256, 'lexicalDeclarationsSHA256': LEXICAL_SHA,\n"
    "              'recipeAuthenticationSHA256': AUTHENTICATION_SHA,")
text = exact_replace(text, "row = {'origin': 'busybox',", "row = {'origin': 'musl',")
text = exact_replace(text, "'Exact30-file completion required'", "'Exact14-file completion required'")
assert text.count('ALL_30_EXACT_RECIPE_SUPPORT_CONTENTS_AUTHENTICATED') == 2
text = text.replace('ALL_30_EXACT_RECIPE_SUPPORT_CONTENTS_AUTHENTICATED', 'ALL_14_EXACT_RECIPE_SUPPORT_CONTENTS_AUTHENTICATED')
text = exact_replace(text, "'sourceArchivesFetched': 0, 'sourceShellEvaluated': False,",
    "'sourceArchivesFetched': 0, 'sourceShellEvaluated': False,\n"
    "                   'sourcePatchesApplied': False, 'securityBehaviorOrReproducerExecuted': False,")
text = exact_replace(text, "'scope': 'New ordinary support text/API custody only; no original archive rehash or execution'",
    "'scope': 'Exact declared local source text/API custody only; no patch application, behavior test, archive fetch or execution'")
collector_bytes = text.encode()
(ROOT / 'collect_support.py').write_bytes(collector_bytes)

base_tree, new_tree = ast.parse(base_bytes), ast.parse(collector_bytes)
def nodes(tree):
    return {n.name: ast.dump(n, include_attributes=False) for n in tree.body if isinstance(n, (ast.FunctionDef, ast.ClassDef))}
base_nodes, new_nodes = nodes(base_tree), nodes(new_tree)
assert base_nodes.keys() == new_nodes.keys()
changed = [name for name in base_nodes if base_nodes[name] != new_nodes[name]]
unchanged = [name for name in base_nodes if base_nodes[name] == new_nodes[name]]
assert changed == ['validate_spec', 'run']
diff = ''.join(difflib.unified_diff(base_bytes.decode().splitlines(True), text.splitlines(True),
    fromfile='UNIT2-reviewed/collect_support.py', tofile='UNIT6-source-only/collect_support.py'))
(ROOT / 'collector-delta.patch').write_text(diff)
inputs = [{'filename': name, 'path': 'main/musl/' + name,
           'url': 'https://gitlab.alpinelinux.org/api/v4/projects/alpine%2Faports/repository/files/'
               + urllib.parse.quote('main/musl/' + name, safe='') + '?ref=' + APORTS,
           'expectedSHA512FromExactRecipe': checksums[name], 'expectedBytes': None,
           'expectedSHA256': None, 'status': 'NOT_REQUESTED'} for name in names]
old_spec = json.loads((ROOT / 'unit2-specification.json').read_bytes())
limits = dict(old_spec['limits'])
limits['maximum_requests'] = 14
spec = {'schema': 1, 'purpose': 'exact-musl-local-input-custody-unit6',
        'collector_sha256': sha(collector_bytes), 'output_root': OUTPUT, 'limits': limits, 'inputs': inputs}
dump(ROOT / 'specification.json', spec)
reference_names = [('APKBUILD', 'original-APKBUILD'), ('lexical-declarations.json', 'original-lexical-declarations.json'),
                   ('authenticated-source.json', 'original-authenticated-source.json'), ('request.json', 'original-request.json')]
refs = []
for original_name, local_name in reference_names:
    b = (ROOT / local_name).read_bytes()
    refs.append({'gitCommit': ORIGINAL_COMMIT, 'path': RECIPE_PREFIX + original_name,
                 'bytes': len(b), 'sha256': sha(b),
                 'gitBlobID': hashlib.sha1(b'blob ' + str(len(b)).encode() + b'\0' + b).hexdigest()})
refs.append({'gitCommit': OWN_BASE, 'path': 'docs/runtime/linux/musl-source-unit5-20261208/source-scope.json',
             'bytes': len(scope_bytes), 'sha256': sha(scope_bytes),
             'gitBlobID': hashlib.sha1(b'blob ' + str(len(scope_bytes)).encode() + b'\0' + scope_bytes).hexdigest()})
dump(ROOT / 'reference-bindings.json', {'schema': 1, 'documents': refs,
    'collectorRechecks': ['APKBUILD', 'lexical-declarations.json', 'authenticated-source.json'],
    'preparationAlsoCompared': ['request.json', 'UNIT5/source-scope.json'],
    'scope': 'Exact retained original recipe and lexical checksum ledger; no source download or recipe evaluation.'})
dump(ROOT / 'reuse-analysis.json', {'schema': 1, 'baselineCommit': BASE_COMMIT,
    'baselinePath': 'docs/runtime/linux/busybox-support-unit2-20261208/collect_support.py',
    'baselineSHA256': BASE_SHA, 'collectorSHA256': sha(collector_bytes),
    'unchangedTopLevelDefinitionCount': len(unchanged), 'unchangedDefinitions': unchanged,
    'changedDefinitions': changed, 'addedOrRemovedDefinitions': [],
    'changeScope': ['Exact original musl ref/path/SHA and14-name allowlist instead of BusyBox30.',
        'Validate retained recipe authentication, literal package/source declaration and15 original checksum rows; exclude the archive.',
        'Preserve original request/authentication/byte caps, timers, credentials policy, failure closure and main dispatch.',
        'Change only unit/origin/count/receipt labels and metadata within run.'],
    'collectorImportedOrExecuted': False, 'testsExecuted': 0,
    'proofMethod': 'Read-only Python AST parse/comparison; neither collector imported or invoked.'})
dump(ROOT / 'plan.json', {'schema': 1, 'unit': 'UNIT6_MUSL_ORIGINAL_LOCAL_INPUTS',
    'state': 'FROZEN_SOURCE_PENDING_INDEPENDENT_REVIEW_AND_ROOT_DISPATCH',
    'owner': '/root/mac2_inventory', 'conversationID': 'conv-ff770f81be75451e8b0afb40f1d7e7da',
    'sourceBase': OWN_BASE, 'aportsRevision': APORTS, 'recipeReferenceCommit': ORIGINAL_COMMIT,
    'recipeSHA256': sha(recipe), 'originalVersion': 'musl1.2.6-r7',
    'originalSourceArchiveAlreadyClosed': {'unit': 'UNIT5', 'resultCommit': OWN_BASE,
        'archiveSHA256': 'd585fd3b613c66151fc3249e8ed44f77020cb5e6c1e635a616d3f9f82460512a', 'refetch': False},
    'collectorSHA256': sha(collector_bytes), 'specificationSHA256': sha((ROOT / 'specification.json').read_bytes()),
    'collectorDeltaSHA256': sha(diff.encode()), 'inputCount': 14, 'patchFilenameCount': 9, 'otherSupportFilenameCount': 5,
    'countsAreFilenameClassificationsOnly': True, 'limits': limits,
    'expectedDownloadedByteSizes': None, 'declaredLimitsAreCapsNotPredictedMeasurements': True,
    'requestsMadeDuringPreparation': 0, 'outputRoot': OUTPUT,
    'transport': 'Fourteen sequential original HTTPS GitLab file-API URLs at one immutable aports revision; no redirects, proxies, credentials, cookies, retries, alternate refs or sources.',
    'qualification': 'Require exact API ref/commit/path/base64/contentSHA256/Git-blob, original APKBUILD SHA512, declared/raw/decoded sizes and all original aggregate bounds before each row qualifies.',
    'inputs': inputs,
    'failureDisposition': 'Stop on the first access/rate/hash/path/size/format/deadline failure and retain received raw evidence; no retry or remaining-input dispatch.',
    'dispatch': 'Root alone may authorize one clean exact reviewed controller HEAD/spec and absent output via the existing UNIT2 dispatcher with identity substitutions only, credential-free allowlisted environment, nice19 and600s child bound;570s work plus30s closure.',
    'reuseBaseline': {'gitCommit': BASE_COMMIT, 'path': 'docs/runtime/linux/busybox-support-unit2-20261208/collect_support.py', 'sha256': BASE_SHA},
    'ownedStorageBytes': 67108864, 'minimumHostFreeBytes': 134217728,
    'noLoadIdleOrOtherJobGate': True, 'cleanupScope': 'Original in-process connection/context and owned evidence closure only; no source child or peer process action.',
    'noSourceTextEvaluation': True, 'patchApplication': False, 'vulnerabilityReproduction': False,
    'securityBehaviorTests': False, 'archiveRequests': 0, 'archiveParsing': False,
    'nativeBuildsOrGuestExecutions': 0, 'signatureOperations': 0, 'testsExecuted': 0,
    'unresolvedAfterPotentialCustody': ['Conditional BOOTSTRAP/subpackage/architecture selection remains unevaluated.',
        'A complete source-input count does not establish notice/license, corresponding-source delivery, toolchain or binary reproducibility obligations.',
        'All received original source text remains private until root separately decides public retention; no redistribution clearance follows from checksum custody.'],
    'originalUNIT5FilesChanged': False, 'rootOwnsArchiveReplicationAndPublication': True,
    'completeCorrespondingSource': False, 'G0Approved': False, 'legalClearance': False,
    'securityClearance': False, 'productAcceptance': False, 'distributionAllowed': False})
(ROOT / 'README.md').write_text('''# UNIT6: original musl local-input source custody preparation

This source-only unit proposes one bounded acquisition of the fourteen local files declared by the exact retained Alpine musl 1.2.6-r7 recipe at aports `68e3a21a1aa6cc7d2b493f6dcf2e3489d85bccac`. The list consists of nine patch filenames and five support filenames. UNIT5's qualified upstream musl archive and all of its evidence remain unchanged; this unit cannot request that archive.

`collect_support.py` is a narrowly adapted copy of the reviewed and actually completed UNIT2 collector. Its original HTTPS, no-redirect, proxy/credential exclusion, bounded base64 decoding, SHA256/Git-blob/SHA512 authentication, request closeout, owned writer and main dispatch are unchanged. `reuse-analysis.json` records exact AST equality and the two changed definitions: `validate_spec` and `run`. The static authoring script never imports or invokes either collector.

The preflight binds three exact original Git text blobs: APKBUILD, its prior official API authentication receipt, and the original lexical declaration/checksum projection. It requires the literal musl/1.2.6/r7 identity, the complete original fourteen-name declaration in recipe order, all fifteen checksum rows including the excluded base archive, and the same exact fourteen per-file SHA512 values. The prepared specification also matches UNIT5's previously retained unresolved-input list. No shell expression or conditional recipe branch is evaluated.

Only the fourteen fully specified original GitLab file-API URLs are eligible, at one immutable aports revision. The original limits are retained: at most 2 MiB raw response and 1 MiB decoded text per file; 16 MiB raw and 8 MiB decoded aggregate; 64 MiB owned evidence, 128 MiB minimum host-free margin, 20 seconds per request, and 570 seconds of work plus 30 seconds of closure. These are upper bounds, not observed or predicted sizes. The request count is reduced from thirty to fourteen. The first access/rate, identity, checksum, format, size or deadline failure stops the campaign, without retry, substitution or continuation.

The existing generic `AUTHENTICATED_EXACT_RECIPE_SUPPORT_CONTENT` row label continues to mean byte custody only, including declared local patch files. No patch is applied, interpreted for security behavior, compiled or executed. No archive, index, signature, runtime, device, build, test or vulnerability-reproduction operation is included. Source contents, license headers and notices are future custody evidence only; no complete notice or legal conclusion is asserted.

No request has been made by this preparation. Root alone dispatches after independent review, using one clean exact controller HEAD and specification with the existing UNIT2 dispatcher and a fresh private output directory. Original source text stays private until root separately authorizes retention. Full source obligations, conditional build selection, toolchains, reproducibility, security, G0, product and distribution gates remain open. No automatic cleanup or operation against other owners is introduced.
''')
dump(ROOT / 'preparation.json', {'schema': 1, 'preparedUTC': datetime.datetime.now(datetime.timezone.utc).isoformat(),
    'sourceBase': OWN_BASE, 'state': 'SOURCE_ONLY_NO_COLLECTION', 'collectorSHA256': sha(collector_bytes),
    'specificationSHA256': sha((ROOT / 'specification.json').read_bytes()),
    'planSHA256': sha((ROOT / 'plan.json').read_bytes()), 'collectorDeltaSHA256': sha(diff.encode()),
    'originalLiteralRecipeChecksumCount': len(checksums), 'originalLocalInputCount': len(names),
    'same14NamesOrderAndSHA512AsFrozenUNIT5': True, 'oldUnit2TransportAndAuthenticationASTUnchanged': True,
    'collectorImports': 0, 'collectorInvocations': 0, 'HTTPRequests': 0, 'tests': 0,
    'staticASTComparisonOnly': True, 'sourceInputsAppliedOrExecuted': False})
print(json.dumps({'collectorBytes': len(collector_bytes), 'collectorSHA256': sha(collector_bytes),
    'specificationSHA256': sha((ROOT / 'specification.json').read_bytes()),
    'planSHA256': sha((ROOT / 'plan.json').read_bytes()), 'changedDefinitions': changed,
    'unchangedDefinitions': unchanged, 'inputCount': len(inputs), 'HTTPRequests': 0, 'collectorInvocations': 0}))
