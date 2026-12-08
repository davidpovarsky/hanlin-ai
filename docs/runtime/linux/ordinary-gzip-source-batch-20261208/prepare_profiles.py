"""Prepare four fixed original source profiles from retained Git text only.

This authoring helper neither imports collectors nor makes network requests.
It is not an execution or batch-dispatch mechanism.
"""
import ast
import copy
import datetime
import difflib
import hashlib
import json
from pathlib import Path
import subprocess
from urllib.parse import urlsplit

WORK = Path('/Users/m1/builds/hanlin-linux-ci-controls-ff770f81')
BASE_HEAD = '2e8158935368738ae91c80e6e504ed0c61aa917c'
BASE_COMMIT = '579a452ef1b8d75661f8226527f3373d410ff212'
BASE_PREFIX = 'docs/runtime/linux/readline-source-unit7-20261208'
PREFIX = 'docs/runtime/linux/ordinary-gzip-source-batch-20261208'
REFERENCE = '24aa7058009ff57c1d0363cb8846a91b1dff87ae'
LEDGER_REFERENCE = '4dbcbe5d5768fdf8b0b5c0458aa2e01fc280e2d5'
LEDGER_PATH = 'docs/runtime/linux/apk-runtime-sbom-20261208/source-recovery-ledger/result/source-coverage.json'
LATEST_DELTA_PATH = BASE_PREFIX + '/execution/ledger-delta.json'
OLD_SHA = 'b7a4fcc314dcccd6f15a73fbb82a9fd874bc796cdbf5c2bcbde8823bc8517a70'
OLD_ARCHIVE_SUM = '513002753dcf5db9213dbbb61d51217245f6a40d33b1dd45238e8062dfa8eef0c890b87a5548e11db959e842724fb572c4d3d7fb433773762a63c30efe808344'
PROFILES = [
    {
        'origin': 'libidn2', 'pkgver': '2.3.8', 'pkgrel': '0', 'archiveVersion': '2.3.8',
        'request': '17-libidn2-main', 'aports': '8240e09aa2fdd8f9979b2016be082273965aff0c',
        'recipeBytes': 1132, 'recipeSHA256': 'b10c820249ffdf9eea4864bee27618a56163a297f06708362203d553de54a34a',
        'recipeGitBlob': 'f83f454aa58d2c05fefb0b55f6fe65d5a6765b45',
        'sourceURLTemplate': 'https://ftp.gnu.org/gnu/libidn/libidn2-$pkgver.tar.gz',
        'url': 'https://ftp.gnu.org/gnu/libidn/libidn2-2.3.8.tar.gz',
        'archive': 'libidn2-2.3.8.tar.gz', 'root': 'libidn2-2.3.8',
        'sha512': '4d8427c0f115268132f7544e80a808c883ab1406338f6c529b1a586b016d57aedb0857f66166eb8d9f37d70efc9dccf907b673b43b17bcf258c8797db1e829ce',
        'packages': [('libidn2', '2.3.8-r0', 'aarch64')], 'otherInputs': [],
    },
    {
        'origin': 'mpdecimal', 'pkgver': '4.0.1', 'pkgrel': '0', 'archiveVersion': '4.0.1',
        'request': '21-mpdecimal-main', 'aports': 'c0519b85456e9b838e3142e1d233aab0b433b476',
        'recipeBytes': 947, 'recipeSHA256': '3838e02aad7a5984e8c1296c3741ac4f82e643d24bbc1aade02288b600d62bb7',
        'recipeGitBlob': 'b6ccc73cf45463586ec9e1cd63352f50886de1fc',
        'sourceURLTemplate': 'https://www.bytereef.org/software/mpdecimal/releases/mpdecimal-$pkgver.tar.gz',
        'url': 'https://www.bytereef.org/software/mpdecimal/releases/mpdecimal-4.0.1.tar.gz',
        'archive': 'mpdecimal-4.0.1.tar.gz', 'root': 'mpdecimal-4.0.1',
        'sha512': '431fa8ab90d6b8cdecc38b1618fd89d040185dec3c1150203e20f40f10a16160058f6b8abddd000f6ecb74f4dc42d9fef8111444f1496ab34c34f6b814ed32b7',
        'packages': [('mpdecimal', '4.0.1-r0', 'aarch64')], 'otherInputs': [],
    },
    {
        'origin': 'bzip2', 'pkgver': '1.0.8', 'pkgrel': '6', 'archiveVersion': '1.0.8',
        'request': '07-bzip2-main', 'aports': '33283848034c9885d984c8e8697c645c57324938',
        'recipeBytes': 2540, 'recipeSHA256': '7e046e9c4b1c265af9791a790049ed864c361c0949b9cd68564a48bc0f672de2',
        'recipeGitBlob': '6e5ba04a7413a8b300d0c40d3528496181c219b6',
        'sourceURLTemplate': 'https://sourceware.org/pub/bzip2/bzip2-$pkgver.tar.gz',
        'url': 'https://sourceware.org/pub/bzip2/bzip2-1.0.8.tar.gz',
        'archive': 'bzip2-1.0.8.tar.gz', 'root': 'bzip2-1.0.8',
        'sha512': '083f5e675d73f3233c7930ebe20425a533feedeaaa9d8cc86831312a6581cefbe6ed0d08d2fa89be81082f2a5abdabca8b3c080bf97218a1bd59dc118a30b9f3',
        'packages': [('libbz2', '1.0.8-r6', 'aarch64')],
        'otherInputs': ['bzip2-1.0.4-makefile-CFLAGS.patch', 'bzip2-1.0.4-man-links.patch',
                        'bzip2-1.0.2-progress.patch', 'bzip2-1.0.3-no-test.patch', 'saneso.patch', 'bzip2.pc.in'],
    },
    {
        'origin': 'ncurses', 'pkgver': '6.6_p20261114', 'pkgrel': '0', 'archiveVersion': '6.6-20261114',
        'request': '23-ncurses-main', 'aports': 'ab3642382454a22a21319ef99ee271d18233b069',
        'recipeBytes': 4624, 'recipeSHA256': 'e1b6ab22668312d3c41b55155a581e52590a6dece0cef5d823cdabfaf114e022',
        'recipeGitBlob': '22040a534041560838810d4cc04f37d09e280666',
        'sourceURLTemplate': 'https://invisible-mirror.net/archives/ncurses/current/ncurses-$_pkgver.tgz',
        'url': 'https://invisible-mirror.net/archives/ncurses/current/ncurses-6.6-20261114.tgz',
        'archive': 'ncurses-6.6-20261114.tgz', 'root': 'ncurses-6.6-20261114',
        'sha512': '5bb8693961b049a3287d7b422f2021e6b754356507d024a7efd638b7ff46009551cc0d29bb5dcabb87cdd5521d44be9acdef99a0cd616358d3ce82561fa78cd8',
        'packages': [('libncursesw', '6.6_p20261114-r0', 'aarch64'),
                     ('libpanelw', '6.6_p20261114-r0', 'aarch64'),
                     ('ncurses-terminfo-base', '6.6_p20261114-r0', 'aarch64')],
        'otherInputs': ['cleanup-pkgconfig-ldflags.patch'],
    },
]


def git(*args, data=None):
    return subprocess.run(['git', '--no-optional-locks', '-C', str(WORK), *args],
                          input=data, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                          check=True, timeout=12).stdout


def sha(data):
    return hashlib.sha256(data).hexdigest()


def blob(revision, path):
    return git('show', revision + ':' + path)


def blob_identity(revision, path, data):
    return {'path': path, 'gitCommit': revision, 'bytes': len(data), 'sha256': sha(data),
            'gitBlobID': git('rev-parse', revision + ':' + path).decode().strip()}


def identity(path):
    data = path.read_bytes()
    return {'bytes': len(data), 'sha256': sha(data)}


def write_json(path, obj):
    with path.open('x') as stream:
        json.dump(obj, stream, indent=2, sort_keys=True, allow_nan=False)
        stream.write('\n')


AUTH_TEMPLATE = '''def authenticate_references(bindings):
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
    origin_rows = [row for row in ledger['originGroups'] if row['originPackage'] == @ORIGIN@]
    require(len(origin_rows) == 1, 'one fixed original origin required')
    origin = origin_rows[0]
    require(origin['aportsCommitDeclared'] == APORTS_REVISION,
            'frozen original ledger identity mismatch')
    package_identity = {(row['name'], row['version'], row['architecture']) for row in origin['packages']}
    require(len(origin['packages']) == @PACKAGE_COUNT@ and package_identity ==
            @PACKAGES@, 'closed installed package identity mismatch')
    recipe = docs[REF_PREFIX + 'APKBUILD']
    api_bytes = docs[REF_PREFIX + 'response.body']
    api = json.loads(api_bytes)
    response = json.loads(docs[REF_PREFIX + 'response-receipt.json'])
    request = json.loads(docs[REF_PREFIX + 'request.json'])
    auth = json.loads(docs[REF_PREFIX + 'authenticated-source.json'])
    lexical = json.loads(docs[REF_PREFIX + 'lexical-declarations.json'])
    require(api['ref'] == api['commit_id'] == APORTS_REVISION, 'aports API revision mismatch')
    require(api['file_path'] == @RECIPE_PATH@ and api['encoding'] == 'base64', 'wrong recipe API')
    require(base64.b64decode(api['content'], validate=True) == recipe, 'recipe API bytes mismatch')
    require(api['content_sha256'] == sha(recipe) and api['blob_id'] == git_blob(recipe)
            and api['size'] == len(recipe), 'recipe API content identity mismatch')
    require(response['httpStatus'] == 200 and response['responseBodyComplete'] is True
            and response['status'] == 'AUTHENTICATED_EXACT_RECIPE_CONTENT'
            and response['responseBodySHA256'] == sha(api_bytes)
            and response['decodedRecipeSHA256'] == sha(recipe)
            and response['decodedRecipeBytes'] == len(recipe), 'retained response binding mismatch')
    require(request['expectedAportsCommit'] == APORTS_REVISION
            and request['expectedPath'] == @RECIPE_PATH@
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
    for name, value in [('pkgname', @ORIGIN@), ('pkgver', @PKGVER@), ('pkgrel', @PKGREL@)]:
        require(text.splitlines().count(name + '=' + value) == 1 and
                [d['literalValueIfUnambiguous'] for d in declarations if d['name'] == name] == [value],
                'ambiguous literal package identity declaration')
    literal_pkgver = @PKGVER@
@DERIVATION@
    source_rows = [d for d in declarations if d['name'] == 'source']
    require(len(source_rows) == 1 and source_rows[0]['simpleLexicalCaptureComplete'] is True,
            'one complete retained initial source declaration required')
    source_text = source_rows[0]['rawAssignmentOrFirstLine']
    require(source_text == @SOURCE_TEXT@ and text.count(source_text) == 1,
            'exact original archive URL/source statement mismatch')
    source_url_template = @SOURCE_TEMPLATE@
    require(source_url_template.count(@SOURCE_TOKEN@) == 1
            and source_url_template.replace(@SOURCE_TOKEN@, archive_version) == URL,
            'fixed literal URL substitution mismatch')
    local_tokens = [line.strip() for line in source_text.splitlines()[1:-1] if line.strip()]
    require(local_tokens == @OTHER_NAMES@, 'static local-input declaration boundary mismatch')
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
    require(len(origin['literalChecksumRows']) == len(declared) == @CHECKSUM_COUNT@ and recorded == declared,
            'complete retained declaration-table parity mismatch')
    require(declared.get(ARCHIVE_NAME) == EXPECTED_SHA512 and
            set(declared) == {ARCHIVE_NAME, *local_tokens},
            'archive/other-input declaration boundary mismatch')
    return {'exactRecipeSHA256': sha(recipe), 'recipeGitBlobID': git_blob(recipe),
            'aportsRevision': APORTS_REVISION, 'sourceVersion': ORIGINAL_VERSION,
            'officialRecipeResponseSHA256': sha(api_bytes), 'referenceDocuments': len(docs),
            'installedPackagesInClosedLedger': origin['packages'],
            'literalSubstitution': {'pkgver': literal_pkgver, 'archiveVersion': archive_version,
                                    'sourceURLTemplate': source_url_template, 'resultURL': URL,
                                    'operation': @OPERATION@, 'shellEvaluated': False},
            'otherDeclaredInputsNotCollected': [{'filename': name, 'declaredSHA512': declared[name]}
                                                for name in declared if name != ARCHIVE_NAME],
            'otherDeclaredInputCount': @OTHER_COUNT@, 'staticLocalInputCount': @OTHER_COUNT@,
            'vendorPatchesApplied': False, 'buildInputCompletenessEstablished': False,
            'conditionalRecipeScopeEvaluated': False, 'shellEvaluated': False,
            'sourceGitRevisionAsserted': False, 'signatureVerificationPerformed': False}'''


assert git('rev-parse', 'HEAD').decode().strip() == BASE_HEAD
assert not git('status', '--porcelain=v1', '--untracked-files=all').strip()
target = WORK / PREFIX
assert not target.exists()
old = blob(BASE_COMMIT, BASE_PREFIX + '/collect_readline_source.py')
assert len(old) == 30028 and sha(old) == OLD_SHA
old_text = old.decode('utf-8')
old_tree = ast.parse(old_text)
old_defs = {node.name: node for node in old_tree.body if isinstance(node, (ast.FunctionDef, ast.ClassDef))}
old_auth = ast.get_source_segment(old_text, old_defs['authenticate_references'])
old_plan = json.loads(blob(BASE_COMMIT, BASE_PREFIX + '/plan.json'))
ledger_bytes = blob(LEDGER_REFERENCE, LEDGER_PATH)
assert len(ledger_bytes) == 613061 and sha(ledger_bytes) == 'daba8e818b02fe6f0e61bd12fbe91337372347451574bd7cd9a3637d6117349b'
ledger = json.loads(ledger_bytes)
ledger_identity = blob_identity(LEDGER_REFERENCE, LEDGER_PATH, ledger_bytes)
delta_bytes = blob(BASE_HEAD, LATEST_DELTA_PATH)
assert sha(delta_bytes) == 'da57744376c892e9cd98a45eaccd503a8209b020f4c7507a6b607bf62853b37d'
delta_identity = blob_identity(BASE_HEAD, LATEST_DELTA_PATH, delta_bytes)
target.mkdir(parents=True)
profile_records = []
excluded_inputs = []
all_unchanged = []
for number, profile in enumerate(PROFILES, 1):
    origin_name = profile['origin']
    profile_prefix = PREFIX + '/' + origin_name
    directory = target / origin_name
    output = '/Users/m1/builds/hanlin-linux-' + origin_name + '-source-ff770f81-r1'
    assert not Path(output).exists() and not Path(output).is_symlink()
    directory.mkdir()
    ref_prefix = 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/' + profile['request'] + '/'
    docs = []
    raw = {}
    for name in ('APKBUILD', 'response.body', 'response-receipt.json', 'request.json',
                 'authenticated-source.json', 'lexical-declarations.json'):
        path = ref_prefix + name
        data = blob(REFERENCE, path)
        raw[name] = data
        docs.append(blob_identity(REFERENCE, path, data))
    docs.append(copy.deepcopy(ledger_identity))
    origins = [row for row in ledger['originGroups'] if row['originPackage'] == origin_name]
    assert len(origins) == 1
    origin = origins[0]
    assert origin['aportsCommitDeclared'] == profile['aports']
    assert len(raw['APKBUILD']) == profile['recipeBytes']
    assert sha(raw['APKBUILD']) == origin['exactRecipe']['sha256'] == profile['recipeSHA256']
    assert docs[0]['gitBlobID'] == origin['exactRecipe']['gitBlob'] == profile['recipeGitBlob']
    packages = {(row['name'], row['version'], row['architecture']) for row in origin['packages']}
    assert len(origin['packages']) == len(profile['packages']) and packages == set(profile['packages'])
    declarations = json.loads(raw['lexical-declarations.json'])['declarations']
    assert declarations == origin['rawRecipeDeclarations']
    recipe_lines = raw['APKBUILD'].decode('utf-8').splitlines()
    for name, value in [('pkgname', origin_name), ('pkgver', profile['pkgver']), ('pkgrel', profile['pkgrel'])]:
        assert recipe_lines.count(name + '=' + value) == 1
        assert [d['literalValueIfUnambiguous'] for d in declarations if d['name'] == name] == [value]
    source_rows = [d for d in declarations if d['name'] == 'source']
    assert len(source_rows) == 1 and source_rows[0]['simpleLexicalCaptureComplete'] is True
    source_text = source_rows[0]['rawAssignmentOrFirstLine']
    expected_source = 'source="' + profile['sourceURLTemplate']
    if profile['otherInputs']:
        expected_source += '\n' + ''.join('\t' + name + '\n' for name in profile['otherInputs']) + '\t"'
    else:
        expected_source += '"'
    assert source_text == expected_source
    sums = {row['filename']: row['declaredSHA512'] for row in origin['literalChecksumRows']}
    assert len(origin['literalChecksumRows']) == len(sums) == len(profile['otherInputs']) + 1
    assert set(sums) == {profile['archive'], *profile['otherInputs']}
    assert sums[profile['archive']] == profile['sha512']
    archive_row = next(row for row in origin['literalChecksumRows'] if row['filename'] == profile['archive'])
    assert archive_row['custody'] == 'NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE'
    remaining = [row for row in origin['literalChecksumRows'] if row['filename'] != profile['archive']]
    excluded_inputs.extend({'origin': origin_name, **row} for row in remaining)
    if origin_name == 'ncurses':
        assert recipe_lines.count('_pkgver=${pkgver/_p/-}') == 1
        assert recipe_lines.count('builddir="$srcdir/$pkgname-$_pkgver"') == 1
        assert profile['pkgver'].count('_p') == 1
        archive_version = profile['pkgver'].replace('_p', '-', 1)
        source_token = '$_pkgver'
        operation = 'Apply the exact retained _pkgver=${pkgver/_p/-} to the one fixed literal, replacing its single _p with -.'
        derivation = "    require(text.splitlines().count('_pkgver=${pkgver/_p/-}') == 1\n            and text.splitlines().count('builddir=\"$srcdir/$pkgname-$_pkgver\"') == 1,\n            'original archive-version/build-directory statement mismatch')\n    require(literal_pkgver.count('_p') == 1, 'fixed literal archive-version boundary mismatch')\n    archive_version = literal_pkgver.replace('_p', '-', 1)\n    require(archive_version == ORIGINAL_VERSION == '6.6-20261114',\n            'fixed original archive-version derivation mismatch')"
    else:
        archive_version = profile['pkgver']
        source_token = '$pkgver'
        operation = 'Substitute the one retained literal pkgver into the exact original archive URL.'
        derivation = "    archive_version = literal_pkgver\n    require(archive_version == ORIGINAL_VERSION == " + repr(profile['archiveVersion']) + ",\n            'fixed original archive-version identity mismatch')"
    assert archive_version == profile['archiveVersion']
    assert profile['sourceURLTemplate'].count(source_token) == 1
    assert profile['sourceURLTemplate'].replace(source_token, archive_version) == profile['url']
    expansion = {'pkgverLiteral': profile['pkgver'], 'archiveVersion': archive_version,
                 'sourceURLTemplate': profile['sourceURLTemplate'], 'sourceToken': source_token,
                 'operation': operation, 'resultURL': profile['url'], 'shellEvaluated': False,
                 'alternateURL': False, 'conditionalRecipeScopeEvaluated': False}
    if origin_name == 'ncurses':
        expansion['originalAssignment'] = '_pkgver=${pkgver/_p/-}'
        expansion['originalBuildDirectoryStatement'] = 'builddir="$srcdir/$pkgname-$_pkgver"'
    tokens = {
        '@ORIGIN@': repr(origin_name), '@PACKAGE_COUNT@': str(len(profile['packages'])),
        '@PACKAGES@': '{' + ', '.join(repr(item) for item in profile['packages']) + '}',
        '@RECIPE_PATH@': repr('main/' + origin_name + '/APKBUILD'),
        '@PKGVER@': repr(profile['pkgver']), '@PKGREL@': repr(profile['pkgrel']),
        '@DERIVATION@': derivation, '@SOURCE_TEXT@': repr(source_text),
        '@SOURCE_TEMPLATE@': repr(profile['sourceURLTemplate']), '@SOURCE_TOKEN@': repr(source_token),
        '@OTHER_NAMES@': repr(profile['otherInputs']), '@OTHER_COUNT@': str(len(profile['otherInputs'])),
        '@CHECKSUM_COUNT@': str(len(sums)), '@OPERATION@': repr(operation),
    }
    auth = AUTH_TEMPLATE
    for token, replacement in tokens.items():
        assert token in auth
        auth = auth.replace(token, replacement)
    assert '@' not in auth
    new_text = old_text.replace(old_auth, auth)
    endpoint = urlsplit(profile['url'])
    assert endpoint.scheme == 'https' and endpoint.hostname and not endpoint.query and not endpoint.fragment
    status = 'ORIGINAL_' + origin_name.upper() + '_RELEASE_ARCHIVE_RECIPE_SHA512_VERIFIED'
    unit = 'ORDINARY_' + origin_name.upper() + '_ORIGINAL_SOURCE'
    replacements = [
        (BASE_PREFIX, profile_prefix),
        ('/Users/m1/builds/hanlin-linux-readline-source-ff770f81-r1', output),
        ('requests/32-readline-main/', 'requests/' + profile['request'] + '/'),
        ("URL = 'https://ftp.gnu.org/gnu/readline/readline-8.3.tar.gz'", 'URL = ' + repr(profile['url'])),
        ("HTTP_PATH = '/gnu/readline/readline-8.3.tar.gz'", 'HTTP_PATH = ' + repr(endpoint.path)),
        ("ARCHIVE_NAME = 'readline-8.3.tar.gz'", 'ARCHIVE_NAME = ' + repr(profile['archive'])),
        ("ROOT_NAME = 'readline-8.3'", 'ROOT_NAME = ' + repr(profile['root'])),
        ("ORIGINAL_VERSION = '8.3'", 'ORIGINAL_VERSION = ' + repr(profile['archiveVersion'])),
        ('a854c03acdac188901fb012f7acbee70a36e8041', profile['aports']),
        (OLD_ARCHIVE_SUM, profile['sha512']),
        ("http.client.HTTPSConnection('ftp.gnu.org'", "http.client.HTTPSConnection(" + repr(endpoint.hostname)),
        ('ORIGINAL_READLINE_RELEASE_ARCHIVE_RECIPE_SHA512_VERIFIED', status),
        ('UNIT7_READLINE_ORIGINAL_SOURCE', unit),
        ('collect_readline_source.py', 'collect_source.py'),
    ]
    replacement_records = []
    for before, after in replacements:
        count = new_text.count(before)
        assert count >= 1, (origin_name, before)
        new_text = new_text.replace(before, after)
        replacement_records.append({'before': before, 'after': after, 'occurrences': count})
    assert 'readline' not in new_text.lower()
    new_tree = ast.parse(new_text)
    new_defs = {node.name: node for node in new_tree.body if isinstance(node, (ast.FunctionDef, ast.ClassDef))}
    assert set(new_defs) == set(old_defs)
    unchanged = [name for name in old_defs if ast.dump(old_defs[name]) == ast.dump(new_defs[name])]
    changed = [name for name in old_defs if name not in unchanged]
    assert len(unchanged) == 14 and set(changed) == {'authenticate_references', 'collect', 'main'}
    for name in unchanged:
        assert ast.get_source_segment(old_text, old_defs[name]) == ast.get_source_segment(new_text, new_defs[name])
    expected_collect = ast.get_source_segment(old_text, old_defs['collect']).replace(
        "HTTPSConnection('ftp.gnu.org'", 'HTTPSConnection(' + repr(endpoint.hostname)).replace(
            'ORIGINAL_READLINE_RELEASE_ARCHIVE_RECIPE_SHA512_VERIFIED', status)
    assert expected_collect == ast.get_source_segment(new_text, new_defs['collect'])
    expected_main = ast.get_source_segment(old_text, old_defs['main']).replace(
        'UNIT7_READLINE_ORIGINAL_SOURCE', unit).replace('collect_readline_source.py', 'collect_source.py')
    assert expected_main == ast.get_source_segment(new_text, new_defs['main'])
    # Normalizing the complete original identity list plus the authentication
    # function must reconstruct the exact baseline, including top-level controls.
    normalized = new_text.replace(auth, old_auth)
    for before, after in reversed(replacements):
        if before != after:
            normalized = normalized.replace(after, before)
    assert normalized == old_text, origin_name
    all_unchanged.append(unchanged)
    new_bytes = new_text.encode('utf-8')
    (directory / 'collect_source.py').write_bytes(new_bytes)
    bindings = {'schema': 1, 'scope': 'Seven exact retained official recipe/API and original source-ledger Git blobs; no new metadata request.',
                'documents': docs, 'archiveMemberComparisons': 0, 'upstreamGitRevisionAsserted': False}
    write_json(directory / 'reference-bindings.json', bindings)
    scope = {
        'schema': 1, 'originPackage': origin_name, 'aportsRevision': profile['aports'],
        'exactRecipe': docs[0], 'installedPackagesInClosedLedger': origin['packages'],
        'sourceVersionExpansion': expansion, 'rawInitialSourceDeclaration': source_text,
        'rawControlFlowHints': origin['controlFlowLexicalHintsNotEvaluated'],
        'archiveDeclaration': archive_row, 'remainingRecipeInputsNotFetched': remaining,
        'remainingRecipeInputCount': len(remaining), 'staticLocalInputsNotFetched': profile['otherInputs'],
        'retainedDependencyDeclarationsNotEvaluated': [d for d in declarations if 'depends' in d['name']],
        'noticeSelection': 'Original bounded LICENSE/COPYING/NOTICE/COPYRIGHT basename and exact root README rules, at least one candidate; actual names/contents/hashes unknown before collection.',
        'expectedRootDirectoryIsAdmissionConstraintNotObservation': profile['root'],
        'limits': ['Literal checksum-row coverage does not prove selected build inputs or complete corresponding source.',
                   'All other declared local inputs, build/toolchain/transitive dependencies and complete notice obligations remain open.',
                   'Recipe, shell, source, patches and control flow are not evaluated or executed.'],
        'networkRequests': 0, 'sourceExecuted': False, 'testsExecuted': 0,
        'conditionalRecipeScopeEvaluated': False, 'completeCorrespondingSource': False,
    }
    write_json(directory / 'source-scope.json', scope)
    plan = copy.deepcopy(old_plan)
    plan.update({
        'unit': unit, 'profile': origin_name, 'fixedSerialPosition': number,
        'originalSourceVersion': archive_version, 'aportsRevision': profile['aports'],
        'aportsRecipeSHA256': sha(raw['APKBUILD']), 'url': profile['url'],
        'archiveFilename': profile['archive'], 'expectedRootDirectory': profile['root'],
        'expectedRootDirectoryIsAdmissionConstraintNotObservation': True,
        'expectedSHA512': profile['sha512'], 'outputDirectory': output,
        'collectorSHA256': sha(new_bytes),
        'referenceBindingsSHA256': identity(directory / 'reference-bindings.json')['sha256'],
        'sourceScopeSHA256': identity(directory / 'source-scope.json')['sha256'],
        'installedPackagesInClosedLedger': origin['packages'],
        'rawRecipeSourceDeclaration': source_text, 'literalVersionExpansion': expansion,
        'remainingRecipeInputsNotCollected': len(remaining),
        'staticLocalRecipeInputsNotCollected': len(remaining),
        'originalReviewedCollector': {'gitCommit': BASE_COMMIT, 'path': BASE_PREFIX + '/collect_readline_source.py', 'sha256': sha(old)},
        'originalCustodyLineage': 'Reviewed UNIT7 inherited UNIT5/UNIT4/UNIT3. Fourteen entire definitions and all transport/parser/size/time controls remain exact; collect/main change fixed identities only.',
        'excluded': ['All other original recipe inputs listed with exact original SHA512 in source-scope.json.',
                     'Patch/source evaluation, application or execution; all vulnerability/reproducer/security-behavior work.',
                     'Other source archives, source-discovery and metadata requests.',
                     'Simulator/native/package/runtime execution, managers, locks, CI and product changes.'],
        'sourceQualification': [
            'Re-read seven fixed retained Git blobs and bind existing original API/base64/ref/path/Git-blob/SHA receipts to exact recipe and original ledger.',
            'Require fixed literal pkgname/pkgver/pkgrel and installed package identities; apply only the exact documented literal version/URL substitution without shell evaluation.',
            'Bind every literal checksum row. Request only this one original archive; all other checksum inputs remain explicitly excluded.',
            *old_plan['sourceQualification'][3:],
        ],
        'futureDispatch': 'Root separately reviews this exact fixed profile, then invokes the original approved UNIT7/UNIT5 outer with identity/path changes only, explicit clean controller HEAD and plan SHA. One child, nice19, credential-free allowlisted environment, 600s outer deadline. Fixed profile order; stop on first nonaccepting result. No batch runner or automatic next dispatch.',
        'batchPolicyEnforcementOwner': '/root; source plan only, no newly implemented scheduler or batch dispatcher',
        'resourceAdmission': 'Original per-operation admission remains 96 MiB own envelope plus 64 MiB margin. Before the first operation root must reserve a conservative four-profile total of 384 MiB plus 64 MiB margin, and recheck actual remaining capacity before each serial dispatch. No idle or job-count gate.',
    })
    plan.pop('upstreamPatchChecksumRowsNotCollected', None)
    assert plan['bounds'] == old_plan['bounds']
    assert plan['expectedArchiveBytes'] is None and plan['expectedArchiveSHA256'] is None
    assert plan['expectedExpandedBytes'] is None and plan['networkRequestsExecuted'] == 0
    assert plan['originalSourceGitRevision'] is None and plan['archiveGitPAXRevisionAssertion'] is False
    write_json(directory / 'plan.json', plan)
    patch = ''.join(difflib.unified_diff(old_text.splitlines(True), new_text.splitlines(True),
                    fromfile=BASE_PREFIX + '/collect_readline_source.py',
                    tofile=profile_prefix + '/collect_source.py'))
    (directory / 'collector-delta.patch').write_text(patch)
    reuse = {
        'schema': 1, 'baseline': {'gitCommit': BASE_COMMIT, 'path': BASE_PREFIX + '/collect_readline_source.py', 'bytes': len(old), 'sha256': sha(old)},
        'successor': {'path': profile_prefix + '/collect_source.py', 'bytes': len(new_bytes), 'sha256': sha(new_bytes)},
        'unchangedDefinitions': unchanged, 'unchangedDefinitionCount': 14, 'changedDefinitions': changed,
        'unchangedDefinitionsExactTextAndAST': True, 'completeSourceAfterIdentityAndAuthNormalizationEqualsBaseline': True,
        'collectOnlyEndpointAndStatusIdentityChanged': True, 'mainOnlyUnitAndFilenameIdentityChanged': True,
        'transportParserSizeTimeControlsUnchanged': True, 'identityReplacements': replacement_records,
        'archiveParserOrCollectorImportedOrExecuted': False, 'testsExecuted': 0, 'newRequests': 0,
        'analysisMethod': 'Static AST and exact source-text comparison only; no collector import or call.',
    }
    write_json(directory / 'reuse-analysis.json', reuse)
    profile_files = [{'path': p.name, **identity(p)} for p in sorted(directory.iterdir()) if p.is_file()]
    write_json(directory / 'manifest.json', {'schema': 1, 'scope': 'Fixed source-only profile; excludes this manifest.',
               'files': profile_files, 'fileCount': len(profile_files),
               'totalBytes': sum(row['bytes'] for row in profile_files), 'actualSourceCollection': 'NOT_RUN'})
    profile_records.append({
        'position': number, 'profile': origin_name, 'unit': unit,
        'collector': {'path': profile_prefix + '/collect_source.py', **identity(directory / 'collect_source.py')},
        'plan': {'path': profile_prefix + '/plan.json', **identity(directory / 'plan.json')},
        'manifest': {'path': profile_prefix + '/manifest.json', **identity(directory / 'manifest.json')},
        'delta': {'path': profile_prefix + '/collector-delta.patch', **identity(directory / 'collector-delta.patch')},
        'url': profile['url'], 'archive': profile['archive'], 'expectedSHA512': profile['sha512'],
        'aportsRevision': profile['aports'], 'recipeSHA256': profile['recipeSHA256'],
        'outputDirectory': output, 'futureOuterDirectory': '/Users/m1/builds/hanlin-linux-' + origin_name + '-profile-dispatch-ff770f81',
        'installedPackages': origin['packages'], 'excludedDeclaredInputs': len(remaining),
        'state': 'NOT_RUN',
    })

assert len(excluded_inputs) == 7
assert sum(len(p['packages']) for p in PROFILES) == 6
assert all(names == all_unchanged[0] for names in all_unchanged)
batch = {
    'schema': 1, 'state': 'FROZEN_SOURCE_PENDING_INDEPENDENT_REVIEW_AND_ROOT_AUTHORIZATION',
    'baseHEAD': BASE_HEAD, 'conversation': 'conv-ff770f81be75451e8b0afb40f1d7e7da',
    'owner': '/root/mac2_inventory', 'dispatchOwner': '/root', 'profiles': profile_records,
    'executionPolicy': {'fixedOrder': [p['origin'] for p in PROFILES], 'serialOnly': True,
        'stopAtFirstFailure': True, 'noAutomaticContinuation': True,
        'originalOuterOnly': True, 'newBatchRunner': False, 'maximumRequestsIfAllPrecedingPass': 4,
        'perOperationBounds': old_plan['bounds'], 'maximumSumOfFourOuterDeadlinesSeconds': 2400,
        'maximumSumOfFourOwnedEnvelopesBytes': 4 * 96 * 1024 * 1024,
        'initialConservativeDiskReservationIncludingExistingMarginBytes': (4 * 96 + 64) * 1024 * 1024,
        'retries': 0, 'alternateURLs': 0, 'redirects': 0},
    'archiveSizesAndFormats': 'Unmeasured; original gzip/tar admission and existing caps can refuse a future first attempt. No discovery request or alternative source is authorized.',
    'installedPackageCount': 6, 'excludedDeclaredInputs': excluded_inputs, 'excludedInputCount': 7,
    'originalLedger': ledger_identity, 'latestAdditiveCoverage': delta_identity,
    'coverage': {'originalFrozenRows': 266, 'rowsWithReferencedEvidenceBefore': 93,
        'rowsWithoutReferencedEvidenceBefore': 173, 'hypotheticalMaximumNewRowsIfAllFourActuallyQualify': 4,
        'rowsWithReferencedEvidenceNow': 93, 'actualCoverageDelta': 0,
        'scope': 'Literal checksum-row evidence only; does not establish complete corresponding source or selected build obligations.'},
    'sourcePreparation': {'collectorImports': 0, 'collectorExecutions': 0, 'archiveParses': 0,
        'HTTPRequests': 0, 'sourceEvaluations': 0, 'testsExecuted': 0, 'nativeExecutions': 0},
    'noticeScope': 'Unchanged bounded candidate selection per profile; future exact raw text/hash attribution, never a complete license clearance claim.',
    'productAcceptance': False, 'G0Approved': False, 'licenseClearance': False,
    'securityClearance': False, 'distributionAllowed': False, 'completeCorrespondingSource': False,
    'rawArchivesRemainPrivate': True, 'rootOwnsArchivalAndPublication': True,
}
write_json(target / 'batch-plan.json', batch)
write_json(target / 'preparation-observation.json', {
    'schema': 1, 'createdUTC': datetime.datetime.now(datetime.timezone.utc).isoformat(),
    'baseHEAD': BASE_HEAD, 'sourceState': 'SOURCE_ONLY_NOT_RUN',
    'profileCount': 4, 'installedPackageCount': 6, 'excludedInputCount': 7,
    'allFutureOutputsAbsent': all(not Path(row['outputDirectory']).exists() for row in profile_records),
    'unchangedDefinitionsPerProfile': all_unchanged[0], 'unchangedDefinitionCountPerProfile': 14,
    'actualRequests': 0, 'collectorImports': 0, 'archiveParses': 0, 'testsExecuted': 0,
    'analysis': 'Immutable Git text reads, literal metadata binding, static AST and exact text comparison only.',
})
(target / 'prepare_profiles.py').write_bytes(Path(__file__).read_bytes())
(target / 'README.md').write_text('''# Four fixed original source archive profiles

This is source preparation only. The four original-collector profiles are reviewable code and immutable specifications, not an executed batch. No collector import, request, archive parse, test, source evaluation or native operation occurred. Root alone may authorize and invoke the existing reviewed outer for each fixed profile. There is no new batch runner, downloader, parser, package manager or queue.

## Fixed sequence and installed scope

| Position | Original archive | Installed packages in the closed ledger | Other declared inputs excluded |
| --- | --- | --- | ---: |
| 1 | libidn2 2.3.8 | libidn2 2.3.8-r0 | 0 |
| 2 | mpdecimal 4.0.1 | mpdecimal 4.0.1-r0 | 0 |
| 3 | bzip2 1.0.8 | libbz2 1.0.8-r6 | 6 |
| 4 | ncurses 6.6-20261114 | libncursesw, libpanelw, ncurses-terminfo-base 6.6_p20261114-r0 | 1 |

All installed entries are aarch64. Each plan binds the exact retained official Alpine recipe/API response at its original aports commit, six recipe provenance documents plus the original source ledger, every literal checksum row and the sole original archive URL. The first three substitute only the retained literal pkgver. The ncurses recipe explicitly assigns `_pkgver=${pkgver/_p/-}`; the fixed literal becomes 6.6-20261114, also matching its original build-directory declaration. No recipe or shell is evaluated. Expected root names are future admission constraints, not observed archive contents.

The six excluded bzip2 inputs are bzip2-1.0.4-makefile-CFLAGS.patch, bzip2-1.0.4-man-links.patch, bzip2-1.0.2-progress.patch, bzip2-1.0.3-no-test.patch, saneso.patch and bzip2.pc.in. The excluded ncurses input is cleanup-pkgconfig-ldflags.patch. Their exact original SHA512 statements remain in the scope records. No patch is fetched, applied or analyzed for behavior. Raw build/control-flow and dependency declarations are retained without claiming complete build obligations; libidn2's libunistring-dev/diffutils and ncurses' own build dependency remain outside this acquisition scope.

## Original controls and one-operation custody

Every profile adapts the exact reviewed UNIT7 collector. Fourteen definitions remain text- and AST-identical, including all gzip, physical/logical tar, path, link, regular-member and notice inspection. Only fixed reference authentication and endpoint/status/unit/path identities change; exact normalization reconstructs the complete baseline. All original transport/parser/size/time controls are unchanged. Deltas and mechanical source-reuse receipts are included per profile.

Each operation retains one direct TLS-verified HTTPS request with identity encoding, no credentials, redirects, retry or alternate URL. Original recipe SHA512 must pass before archive parsing. Limits remain 8 MiB compressed, 64 MiB expanded including all headers and padding, 96 MiB own storage, 10,000 physical headers and logical members each, 8 MiB inventory, 4 MiB aggregate notices, 256 KiB per notice and 32 notice candidates. The request is bounded to 120 seconds; work is 570 seconds plus 30 seconds closeout, within the original 600-second outer. No archive member is extracted and no link is followed. No source Git identity is invented from release-tarball PAX metadata.

The root-controlled policy is the fixed order above, strictly serial and stop at the first nonaccepting outcome. The original outer is invoked separately for each explicitly reviewed profile, with exact clean controller HEAD and plan hash. No automatic continuation or replay is implemented or authorized. Per-operation limits remain unchanged; conservative initial storage admission reserves four 96 MiB envelopes plus the original 64 MiB margin (448 MiB), and actual remaining capacity is checked before each dispatch. The sum of four possible outer deadlines is 2,400 seconds, not an authorization to run them concurrently.

Actual archive sizes, format details, member names, SHA256 and notice text are unknown. Existing format/cap rules may refuse a first attempt; this does not permit a replacement URL, format or expanded cap. Notice selection uses the unchanged bounded LICENSE/COPYING/NOTICE/COPYRIGHT basename rules and exact root README, requiring at least one candidate. Such candidates are evidence for later review, not a complete notice or license finding. Original recipe license declarations are retained attribution only.

The frozen coverage remains 93 of 266 literal checksum rows with referenced custody evidence; four future successes could add at most four rows, but the current delta is zero. All seven other inputs, selected patch applicability, build/toolchain/transitive source requirements, complete corresponding source and legal/distribution decisions remain unresolved. Raw archives stay private. Product, G0, licensing, security and distribution acceptance remain false. UNIT7 and all previous actual receipts remain immutable; this source prefix changes no runtime, lock, updater, workflow, Simulator or other-owner source.
''')
all_files = sorted(path for path in target.rglob('*') if path.is_file())
entries = [{'path': str(path.relative_to(target)), **identity(path)} for path in all_files]
write_json(target / 'manifest.json', {'schema': 1, 'scope': 'Four fixed source-only profiles; excludes this manifest.',
    'files': entries, 'fileCount': len(entries), 'totalBytes': sum(row['bytes'] for row in entries),
    'actualSourceCollection': 'NOT_RUN', 'actualRequests': 0})
all_files = sorted(path for path in target.rglob('*') if path.is_file())
oids = git('hash-object', '-w', '--stdin-paths', data=('\n'.join(str(path) for path in all_files) + '\n').encode()).decode().splitlines()
assert len(oids) == len(all_files)
git('update-index', '--index-info', data=''.join('100644 ' + oid + '\t' + str(path.relative_to(WORK)) + '\n'
    for path, oid in zip(all_files, oids)).encode())
assert git('diff', '--cached', '--name-only').decode().splitlines() == sorted(str(path.relative_to(WORK)) for path in all_files)
check_paths = [str(path.relative_to(WORK)) for path in all_files if path.suffix in ('.py', '.json', '.md')]
git('diff', '--cached', '--check', '--', *check_paths)
git('commit', '-m', 'docs(runtime): prepare four fixed original source custody profiles')
head = git('rev-parse', 'HEAD').decode().strip()
status = git('status', '--porcelain=v1', '--untracked-files=all').decode()
assert not status.strip() and git('rev-parse', 'HEAD^').decode().strip() == BASE_HEAD
print(json.dumps({'head': head, 'parent': BASE_HEAD, 'status': status, 'prefix': PREFIX,
    'files': len(all_files), 'manifest': identity(target / 'manifest.json'),
    'batchPlan': identity(target / 'batch-plan.json'), 'profiles': profile_records,
    'unchangedDefinitionCountPerProfile': 14, 'actualRequests': 0,
    'collectorImports': 0, 'archiveParses': 0, 'testsExecuted': 0}, sort_keys=True))
