"""Source preparation only; neither original nor proposed collector is imported."""
from pathlib import Path
import ast
import difflib
import hashlib
import json

p = Path(__file__).parent
old_path = p.parent / 'zlib-unit4-source-preparation/collect_zlib_source.py'
old = old_path.read_text()
assert hashlib.sha256(old.encode()).hexdigest() == '5c864cc069743013c236289a466452d7e0c1bc855bbf057adfa74faf931a08c5'
s = old
changes = {
    "PREFIX = 'docs/runtime/linux/zlib-source-unit4-20261208'": "PREFIX = 'docs/runtime/linux/musl-source-unit5-20261208'",
    "OUTPUT = Path('/Users/m1/builds/hanlin-linux-zlib-source-ff770f81-r1')": "OUTPUT = Path('/Users/m1/builds/hanlin-linux-musl-source-ff770f81-r1')",
    "PROPOSAL_REFERENCE = '4dbcbe5d5768fdf8b0b5c0458aa2e01fc280e2d5'": "LEDGER_REFERENCE = '4dbcbe5d5768fdf8b0b5c0458aa2e01fc280e2d5'",
    "REF_PREFIX = 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/37-zlib-main/'": "REF_PREFIX = 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/22-musl-main/'",
    "PROPOSAL_PATH = 'docs/runtime/linux/apk-runtime-sbom-20261208/source-recovery-ledger/result/next-unit-proposal.json'": "LEDGER_PATH = 'docs/runtime/linux/apk-runtime-sbom-20261208/source-recovery-ledger/result/source-coverage.json'",
    "URL = 'https://zlib.net/fossils/zlib-1.4.tar.gz'": "URL = 'https://musl.libc.org/releases/musl-1.2.6.tar.gz'",
    "HTTP_PATH = '/fossils/zlib-1.4.tar.gz'": "HTTP_PATH = '/releases/musl-1.2.6.tar.gz'",
    "ARCHIVE_NAME = 'zlib-1.4.tar.gz'": "ARCHIVE_NAME = 'musl-1.2.6.tar.gz'",
    "ROOT_NAME = 'zlib-1.4'": "ROOT_NAME = 'musl-1.2.6'",
    "ORIGINAL_VERSION = '1.4'": "ORIGINAL_VERSION = '1.2.6'",
    "APORTS_REVISION = 'b2950bb0ed4be3c96c018350a4d1848316bf211c'": "APORTS_REVISION = '68e3a21a1aa6cc7d2b493f6dcf2e3489d85bccac'",
    "EXPECTED_SHA512 = '13f02285da85956ff722d814695b96807aff7a511ebf4b6d98cf708c353920666093cc18b6653cd7992c8e75c103f7b4baf2de3a105c2db9dcd62bab2c940859'": "EXPECTED_SHA512 = '1adad96eddb3a2eb0cacb3e363b0046568925fcdd75cf8b0503f2139df1f693d64730779ca0ce8131b7624ab2d37f4247bb1d3393c523de6e30d2b1d7732555c'",
    "prefix='.unit4-expanded-'": "prefix='.unit5-expanded-'",
    "or name in (ROOT_NAME + '/README', ROOT_NAME + '/zlib.h'))": "or name == ROOT_NAME + '/README')",
    "LICENSE/COPYING/NOTICE/COPYRIGHT basenames and root README/zlib.h; candidate text, not legal clearance": "LICENSE/COPYING/NOTICE/COPYRIGHT basenames and root README; candidate text, not legal clearance",
    "http.client.HTTPSConnection('zlib.net'": "http.client.HTTPSConnection('musl.libc.org'",
    "'ORIGINAL_ZLIB_RELEASE_ARCHIVE_RECIPE_SHA512_VERIFIED'": "'ORIGINAL_MUSL_RELEASE_ARCHIVE_RECIPE_SHA512_VERIFIED'",
    "'UNIT4_ZLIB_ORIGINAL_SOURCE'": "'UNIT5_MUSL_ORIGINAL_SOURCE'",
    "'collect_zlib_source.py'": "'collect_musl_source.py'",
}
for a, b in changes.items():
    assert a in s, a
    s = s.replace(a, b)
start = s.index('def authenticate_references(bindings):')
end = s.index('\n\ndef collect(', start)
s = s[:start] + '''def authenticate_references(bindings):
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
    origin_rows = [row for row in ledger['originGroups'] if row['originPackage'] == 'musl']
    require(len(origin_rows) == 1, 'one original musl origin required')
    origin = origin_rows[0]
    require(origin['aportsCommitDeclared'] == APORTS_REVISION,
            'frozen original musl ledger identity mismatch')
    package_identity = {(row['name'], row['version'], row['architecture']) for row in origin['packages']}
    require(len(origin['packages']) == 2 and package_identity ==
            {('musl', '1.2.6-r7', 'aarch64'), ('musl-utils', '1.2.6-r7', 'aarch64')},
            'closed installed package identity mismatch')
    recipe = docs[REF_PREFIX + 'APKBUILD']
    api_bytes = docs[REF_PREFIX + 'response.body']
    api = json.loads(api_bytes)
    response = json.loads(docs[REF_PREFIX + 'response-receipt.json'])
    request = json.loads(docs[REF_PREFIX + 'request.json'])
    auth = json.loads(docs[REF_PREFIX + 'authenticated-source.json'])
    lexical = json.loads(docs[REF_PREFIX + 'lexical-declarations.json'])
    require(api['ref'] == api['commit_id'] == APORTS_REVISION, 'aports API revision mismatch')
    require(api['file_path'] == 'main/musl/APKBUILD' and api['encoding'] == 'base64', 'wrong recipe API')
    require(base64.b64decode(api['content'], validate=True) == recipe, 'recipe API bytes mismatch')
    require(api['content_sha256'] == sha(recipe) and api['blob_id'] == git_blob(recipe)
            and api['size'] == len(recipe), 'recipe API content identity mismatch')
    require(response['httpStatus'] == 200 and response['responseBodyComplete'] is True
            and response['status'] == 'AUTHENTICATED_EXACT_RECIPE_CONTENT'
            and response['responseBodySHA256'] == sha(api_bytes)
            and response['decodedRecipeSHA256'] == sha(recipe)
            and response['decodedRecipeBytes'] == len(recipe), 'retained response binding mismatch')
    require(request['expectedAportsCommit'] == APORTS_REVISION
            and request['expectedPath'] == 'main/musl/APKBUILD'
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
    require(text.splitlines().count('pkgver=1.2.6') == 1
            and [d['literalValueIfUnambiguous'] for d in declarations if d['name'] == 'pkgver'] == ['1.2.6'],
            'ambiguous literal version declaration')
    source_rows = [d for d in declarations if d['name'] == 'source']
    require(len(source_rows) == 1 and source_rows[0]['simpleLexicalCaptureComplete'] is True,
            'one complete retained source declaration required')
    source_text = source_rows[0]['rawAssignmentOrFirstLine']
    require(source_text.startswith('source="https://musl.libc.org/releases/musl-$pkgver.tar.gz\\n')
            and text.count(source_text) == 1, 'original archive URL/source statement mismatch')
    local_tokens = [line.strip() for line in source_text.splitlines()[1:-1] if line.strip()]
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
    require(len(origin['literalChecksumRows']) == len(declared) == 15 and recorded == declared,
            'complete retained declaration-table parity mismatch')
    require(declared.get(ARCHIVE_NAME) == EXPECTED_SHA512
            and len(local_tokens) == len(set(local_tokens)) == 14
            and set(local_tokens) == set(declared) - {ARCHIVE_NAME},
            'archive/local-input declaration boundary mismatch')
    return {'exactRecipeSHA256': sha(recipe), 'recipeGitBlobID': git_blob(recipe),
            'aportsRevision': APORTS_REVISION, 'sourceVersion': ORIGINAL_VERSION,
            'officialRecipeResponseSHA256': sha(api_bytes), 'referenceDocuments': len(docs),
            'installedPackagesInClosedLedger': origin['packages'],
            'literalSubstitution': {'pkgver': ORIGINAL_VERSION, 'resultURL': URL},
            'otherDeclaredInputsNotCollected': [{'filename': name, 'declaredSHA512': declared[name]}
                                                for name in local_tokens],
            'otherDeclaredInputCount': 14, 'vendorPatchesApplied': False,
            'buildInputCompletenessEstablished': False, 'conditionalRecipeScopeEvaluated': False,
            'shellEvaluated': False, 'sourceGitRevisionAsserted': False,
            'signatureVerificationPerformed': False}
''' + s[end:]
assert 'zlib' not in s and 'ZLIB' not in s and 'PROPOSAL_' not in s
oldtree, newtree = ast.parse(old), ast.parse(s)
defs = lambda tree: {n.name: ast.dump(n, include_attributes=False) for n in tree.body
                     if isinstance(n, (ast.FunctionDef, ast.ClassDef))}
before, after = defs(oldtree), defs(newtree)
unchanged = sorted(name for name in before if before[name] == after.get(name))
changed = sorted(name for name in before if before[name] != after.get(name))
assert len(unchanged) == 13
assert changed == ['authenticate_references', 'collect', 'inspect_archive', 'main']
(p / 'collect_musl_source.py').write_text(s)
(p / 'collector-delta.patch').write_text(''.join(difflib.unified_diff(
    old.splitlines(keepends=True), s.splitlines(keepends=True),
    fromfile='reviewed-unit4/collect_zlib_source.py', tofile='proposed-unit5/collect_musl_source.py')))
(p / 'reuse-analysis.json').write_text(json.dumps({
    'schema': 1,
    'sourceReferenceCommit': 'f9ab15731ffd625e7737b189b7d3df91827077f8',
    'originalCollectorSHA256': hashlib.sha256(old.encode()).hexdigest(),
    'newCollectorSHA256': hashlib.sha256(s.encode()).hexdigest(),
    'unchangedTopLevelDefinitionsAST': unchanged,
    'changedTopLevelDefinitionsAST': changed,
    'newTopLevelDefinitions': sorted(set(after) - set(before)),
    'method': 'Read/AST parse only; neither collector is imported or invoked.',
    'networkRequests': 0, 'testsExecuted': 0,
    'proposedNativeExecutions': 0, 'proposedArchiveMemberExtraction': 0,
    'localRecipeInputsNotFetched': 14,
}, sort_keys=True, indent=2) + '\n')
print(json.dumps({'bytes': len(s.encode()), 'sha256': hashlib.sha256(s.encode()).hexdigest(),
                  'unchanged': unchanged, 'changed': changed}, sort_keys=True))
