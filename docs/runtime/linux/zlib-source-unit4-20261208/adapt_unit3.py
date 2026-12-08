"""Source preparation only: reuse the reviewed UNIT3 collector with scoped identity changes."""
from pathlib import Path
import ast
import difflib
import hashlib
import json

p = Path(__file__).parent
old = (p / 'original-collect_apk_tools_source.py').read_text()
assert hashlib.sha256(old.encode()).hexdigest() == '6e817f9b30604416f945ec2343fb94cc6a4d883e5054e7ad59b976f7cb7f5815'
s = old
replacements = {
    "PREFIX = 'docs/runtime/linux/apk-tools-source-unit3-20261208'": "PREFIX = 'docs/runtime/linux/zlib-source-unit4-20261208'",
    "OUTPUT = Path('/Users/m1/builds/hanlin-linux-apk-tools-source-ff770f81-r1')": "OUTPUT = Path('/Users/m1/builds/hanlin-linux-zlib-source-ff770f81-r1')",
    "REFERENCE = 'fe523a7b137c0f84faa3c6e42e0fc3b23a4220a4'": "REFERENCE = '24aa7058009ff57c1d0363cb8846a91b1dff87ae'\nPROPOSAL_REFERENCE = '4dbcbe5d5768fdf8b0b5c0458aa2e01fc280e2d5'",
    "REF_PREFIX = 'docs/runtime/linux/functional-compatibility-source-20261208/cli-references/'": "REF_PREFIX = 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/37-zlib-main/'\nPROPOSAL_PATH = 'docs/runtime/linux/apk-runtime-sbom-20261208/source-recovery-ledger/result/next-unit-proposal.json'",
    "URL = 'https://gitlab.alpinelinux.org/alpine/apk-tools/-/archive/v3.0.11/apk-tools-v3.0.11.tar.gz'": "URL = 'https://zlib.net/fossils/zlib-1.4.tar.gz'",
    "HTTP_PATH = '/alpine/apk-tools/-/archive/v3.0.11/apk-tools-v3.0.11.tar.gz'": "HTTP_PATH = '/fossils/zlib-1.4.tar.gz'",
    "ARCHIVE_NAME = 'apk-tools-v3.0.11.tar.gz'": "ARCHIVE_NAME = 'zlib-1.4.tar.gz'",
    "ROOT_NAME = 'apk-tools-v3.0.11'": "ROOT_NAME = 'zlib-1.4'",
    "ORIGINAL_REVISION = '06d2fcf249ff45257f695d422c00aca108c4fb23'": "ORIGINAL_VERSION = '1.4'",
    "APORTS_REVISION = '2352a603e541c6c9f08c6099c8c101178779fb7d'": "APORTS_REVISION = 'b2950bb0ed4be3c96c018350a4d1848316bf211c'",
    "EXPECTED_SHA512 = '2da8d8057f88363665732ec8091bb76fc4d6f032a1b9d8931e9c9cb18ea447da5ae9be88dfc2be1654639c897b3d5578d4eabdcf4e26baf72f3146798786b99b'": "EXPECTED_SHA512 = '13f02285da85956ff722d814695b96807aff7a511ebf4b6d98cf708c353920666093cc18b6653cd7992c8e75c103f7b4baf2de3a105c2db9dcd62bab2c940859'",
    'COMPRESSED_CAP = 32 * MIB': 'COMPRESSED_CAP = 8 * MIB',
    'EXPANDED_CAP = 128 * MIB': 'EXPANDED_CAP = 64 * MIB',
    'STORAGE_CAP = 192 * MIB': 'STORAGE_CAP = 96 * MIB',
    'MAX_MEMBERS = 20000': 'MAX_MEMBERS = 10000',
    "def inspect_archive(archive, expected_members, receipt):\n    expected = {r['memberPath']: r for r in expected_members}\n    require(len(expected) == len(expected_members) == 21, 'reference member set changed')\n    names, links, matched, notices = set(), set(), set(), []": "def inspect_archive(archive, receipt):\n    names, links, notices = set(), set(), []",
    "prefix='.unit3-expanded-'": "prefix='.unit4-expanded-'",
    "                        is_notice = any(basename == p or basename.startswith(p + '.')\n                                        for p in ('LICENSE', 'COPYING', 'NOTICE'))": "                        is_notice = (any(basename == p or basename.startswith(p + '.')\n                                         for p in ('LICENSE', 'COPYING', 'NOTICE', 'COPYRIGHT'))\n                                     or name in (ROOT_NAME + '/README', ROOT_NAME + '/zlib.h'))",
    "                        if name in expected:\n                            required = expected[name]\n                            require(consumed == required['bytes'] and row['sha256'] == required['sha256'],\n                                    'retained exact-revision source mismatch: ' + name)\n                            matched.add(name)\n                            row['matchesRetainedOriginalSource'] = True\n": '',
    "                comment = tar.pax_headers.get('comment')\n                require(comment is None or comment == ORIGINAL_REVISION, 'archive Git revision comment mismatch')\n                receipt['archiveGlobalPAXCommitComment'] = comment": "                receipt['archiveGlobalPAXCommentObserved'] = tar.pax_headers.get('comment')\n                receipt['archiveGitRevisionAsserted'] = False",
    "        require(matched == set(expected), 'retained original reference members missing from archive')\n        receipt.update({'logicalMemberCount': logical_count, 'retainedOriginalMembersMatched': len(matched),": "        require(notices, 'no original notice/header candidates found in qualified release archive')\n        receipt.update({'logicalMemberCount': logical_count, 'preexistingMemberComparisons': 0,\n                        'noticeInventoryComplete': False,\n                        'noticeSelectionScope': 'LICENSE/COPYING/NOTICE/COPYRIGHT basenames and root README/zlib.h; candidate text, not legal clearance',",
    "    connection = http.client.HTTPSConnection('gitlab.alpinelinux.org', timeout=REQUEST_SECONDS,": "    connection = http.client.HTTPSConnection('zlib.net', timeout=REQUEST_SECONDS,",
    "    inspect_archive(archive, bindings['members'], receipt)": "    inspect_archive(archive, receipt)",
    "    receipt['status'] = 'ORIGINAL_ARCHIVE_RECIPE_SHA512_AND_RETAINED_SOURCE_VERIFIED'": "    receipt['status'] = 'ORIGINAL_ZLIB_RELEASE_ARCHIVE_RECIPE_SHA512_VERIFIED'",
    "'unit': 'UNIT3_APK_TOOLS_ORIGINAL_SOURCE'": "'unit': 'UNIT4_ZLIB_ORIGINAL_SOURCE'",
    "'sourceCustodyQualified': False, 'sourceRevision': ORIGINAL_REVISION,": "'sourceCustodyQualified': False, 'sourceVersion': ORIGINAL_VERSION,\n               'sourceGitRevision': None, 'archiveGitRevisionAsserted': False,",
    "'collect_apk_tools_source.py'": "'collect_zlib_source.py'",
}
for a, b in replacements.items():
    assert a in s, a
    s = s.replace(a, b)

start = s.index('def authenticate_references(bindings):')
end = s.index('\n\ndef collect(', start)
s = s[:start] + '''def authenticate_references(bindings):
    expected_paths = {REF_PREFIX + name for name in
                      ('APKBUILD', 'response.body', 'response-receipt.json',
                       'request.json', 'authenticated-source.json', 'lexical-declarations.json')}
    expected_paths.add(PROPOSAL_PATH)
    require(len(bindings['documents']) == len(expected_paths) and
            {row['path'] for row in bindings['documents']} == expected_paths,
            'fixed original reference document set mismatch')
    docs = {}
    for row in bindings['documents']:
        revision = PROPOSAL_REFERENCE if row['path'] == PROPOSAL_PATH else REFERENCE
        require(row['gitCommit'] == revision, 'fixed reference commit mismatch')
        docs[row['path']] = read_blob(revision, row['path'], row)
    proposal = json.loads(docs[PROPOSAL_PATH])
    require(proposal['url'] == URL and proposal['declaredSHA512'] == EXPECTED_SHA512
            and proposal['aportsCommit'] == APORTS_REVISION
            and proposal['literalExpansion']['pkgver'] == ORIGINAL_VERSION,
            'frozen original zlib proposal identity mismatch')
    recipe = docs[REF_PREFIX + 'APKBUILD']
    api_bytes = docs[REF_PREFIX + 'response.body']
    api = json.loads(api_bytes)
    response = json.loads(docs[REF_PREFIX + 'response-receipt.json'])
    request = json.loads(docs[REF_PREFIX + 'request.json'])
    auth = json.loads(docs[REF_PREFIX + 'authenticated-source.json'])
    lexical = json.loads(docs[REF_PREFIX + 'lexical-declarations.json'])
    require(api['ref'] == api['commit_id'] == APORTS_REVISION, 'aports API revision mismatch')
    require(api['file_path'] == 'main/zlib/APKBUILD' and api['encoding'] == 'base64', 'wrong recipe API')
    require(base64.b64decode(api['content'], validate=True) == recipe, 'recipe API bytes mismatch')
    require(api['content_sha256'] == sha(recipe) and api['blob_id'] == git_blob(recipe)
            and api['size'] == len(recipe), 'recipe API content identity mismatch')
    require(response['httpStatus'] == 200 and response['responseBodyComplete'] is True
            and response['status'] == 'AUTHENTICATED_EXACT_RECIPE_CONTENT'
            and response['responseBodySHA256'] == sha(api_bytes)
            and response['decodedRecipeSHA256'] == sha(recipe)
            and response['decodedRecipeBytes'] == len(recipe), 'retained response binding mismatch')
    require(request['expectedAportsCommit'] == APORTS_REVISION
            and request['expectedPath'] == 'main/zlib/APKBUILD'
            and request['url'] == response['responseURL'], 'original request binding mismatch')
    require(auth['ref'] == auth['commit_id'] == APORTS_REVISION
            and auth['computedGitBlob'] == git_blob(recipe)
            and auth['decodedSHA256'] == sha(recipe), 'original authenticated source receipt mismatch')
    text = recipe.decode('utf-8')
    require(text.splitlines().count('pkgver=1.4') == 1
            and text.splitlines().count('source="https://zlib.net/fossils/zlib-$pkgver.tar.gz"') == 1,
            'exact sole literal version/source statements missing')
    declarations = lexical['declarations']
    require([d['literalValueIfUnambiguous'] for d in declarations if d['name'] == 'pkgver'] == ['1.4'],
            'ambiguous version declaration')
    source = [d for d in declarations if d['name'] == 'source']
    require(len(source) == 1 and source[0]['rawAssignmentOrFirstLine'] ==
            'source="https://zlib.net/fossils/zlib-$pkgver.tar.gz"', 'ambiguous source declaration')
    sums = [d['literalValueIfUnambiguous'] for d in declarations if d['name'] == 'sha512sums']
    require(len(sums) == 1 and sums[0].strip() == EXPECTED_SHA512 + '  ' + ARCHIVE_NAME
            and EXPECTED_SHA512 + '  ' + ARCHIVE_NAME in text, 'exact sole archive checksum mismatch')
    require(proposal['exactRecipe']['sha256'] == sha(recipe)
            and proposal['exactRecipe']['gitBlob'] == git_blob(recipe), 'proposal recipe identity mismatch')
    return {'exactRecipeSHA256': sha(recipe), 'recipeGitBlobID': git_blob(recipe),
            'aportsRevision': APORTS_REVISION, 'sourceVersion': ORIGINAL_VERSION,
            'officialRecipeResponseSHA256': sha(api_bytes), 'referenceDocuments': len(docs),
            'literalSubstitution': {'pkgver': ORIGINAL_VERSION, 'resultURL': URL},
            'shellEvaluated': False, 'sourceGitRevisionAsserted': False,
            'signatureVerificationPerformed': False}
''' + s[end:]
assert 'ORIGINAL_REVISION' not in s
assert 'apk-tools' not in s
newtree = ast.parse(s)
oldtree = ast.parse(old)
defs = lambda tree: {n.name: ast.dump(n, include_attributes=False) for n in tree.body
                     if isinstance(n, (ast.FunctionDef, ast.ClassDef))}
before, after = defs(oldtree), defs(newtree)
unchanged = sorted(name for name in before if before[name] == after.get(name))
changed = sorted(name for name in before if before[name] != after.get(name))
assert changed == ['authenticate_references', 'collect', 'inspect_archive', 'main']
assert len(unchanged) == 13
(p / 'collect_zlib_source.py').write_text(s)
(p / 'collector-delta.patch').write_text(''.join(difflib.unified_diff(
    old.splitlines(keepends=True), s.splitlines(keepends=True),
    fromfile='reviewed-unit3/collect_apk_tools_source.py',
    tofile='proposed-unit4/collect_zlib_source.py')))
(p / 'reuse-analysis.json').write_text(json.dumps({
    'schema': 1,
    'sourceReferenceCommit': '06b029c46b85ee8beb28ff09cbd7e830a134c157',
    'originalCollectorSHA256': hashlib.sha256(old.encode()).hexdigest(),
    'newCollectorSHA256': hashlib.sha256(s.encode()).hexdigest(),
    'unchangedTopLevelDefinitionsAST': unchanged,
    'changedTopLevelDefinitionsAST': changed,
    'newTopLevelDefinitions': sorted(set(after) - set(before)),
    'method': 'Read/AST parse only; neither collector is imported or invoked.',
    'networkRequests': 0, 'testsExecuted': 0,
    'proposedNativeExecutions': 0, 'proposedArchiveMemberExtraction': 0,
}, sort_keys=True, indent=2) + '\n')
print(json.dumps({'bytes': len(s.encode()), 'sha256': hashlib.sha256(s.encode()).hexdigest(),
                  'unchanged': unchanged, 'changed': changed}, sort_keys=True))
