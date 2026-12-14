#!/usr/bin/env python3
"""One explicitly authorized original source-custody request; never extracts files."""
import argparse
import base64
import datetime
import gzip
import hashlib
import http.client
import json
import os
from pathlib import Path, PurePosixPath
import posixpath
import signal
import ssl
import stat
import subprocess
import sys
import tarfile
import tempfile
import time


REPO = Path('/Users/m1/builds/hanlin-linux-openssl-saved-target-source-ff770f81')
PREFIX = 'docs/runtime/linux/openssl-saved-target-source-20261209'
OUTPUT = Path('/Users/m1/builds/hanlin-linux-openssl-saved-target-ff770f81-r1')
REFERENCE = '24aa7058009ff57c1d0363cb8846a91b1dff87ae'
LEDGER_REFERENCE = '4dbcbe5d5768fdf8b0b5c0458aa2e01fc280e2d5'
REF_PREFIX = 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/27-openssl-main/'
LEDGER_PATH = 'docs/runtime/linux/apk-runtime-sbom-20261208/source-recovery-ledger/result/source-coverage.json'
URL = 'https://github.com/openssl/openssl/releases/download/openssl-3.5.10/openssl-3.5.10.tar.gz'
HTTP_PATH = '/openssl/openssl/releases/download/openssl-3.5.10/openssl-3.5.10.tar.gz'
ARCHIVE_NAME = 'openssl-3.5.10.tar.gz'
ROOT_NAME = 'openssl-3.5.10'
ORIGINAL_VERSION = '3.5.10'
APORTS_REVISION = '50ad5d792191f346db948d0ca6614c561e3d3b4b'
EXPECTED_SHA512 = '49493c3a39e46275140dba404d6f0130a5c9a55523284ac2982954fb4797eeb04ae5bccd01efc86f97444cff2416b3a1f684a664be8d7ca098455d9a741987dd'
MIB = 1024 * 1024
COMPRESSED_CAP = 64 * MIB
EXPANDED_CAP = 512 * MIB
STORAGE_CAP = 768 * MIB
METADATA_CAP = 8 * MIB
NOTICE_CAP = 4 * MIB
NOTICE_FILE_CAP = 256 * 1024
MAX_MEMBERS = 10000
MAX_NOTICE_FILES = 32
TOTAL_SECONDS = 600
WORK_SECONDS = 570
REQUEST_SECONDS = 120
LOCATION_CAP = 8 * 1024
SAFE_HEADERS = frozenset(['date', 'content-type', 'content-length', 'content-encoding',
                         'transfer-encoding', 'content-disposition', 'etag',
                         'last-modified', 'cache-control', 'retry-after',
                         'ratelimit-limit', 'ratelimit-remaining',
                         'ratelimit-reset', 'ratelimit-observed', 'x-request-id'])

# These are closed private text identities, not authorization or a live URL lookup.
SAVED_SOURCE_COMMIT = '5cac28f1b25ff42db2c3cb0a4fab93401720def5'
SAVED_SOURCE_SHA256 = '6f01a10bdc822a067bdbc2d1d66e104b3c0d1fb0683f3a93137c127da5717c8d'
SAVED_PLAN_SHA256 = '1716513d40b1b9749f1bde6cb6faa45fefc6332bd8673e9d5705f6e1188a2ea1'
SAVED_TARGET_HOST = 'release-assets.githubusercontent.com'
SAVED_TARGET_PREFIX = 'https://release-assets.githubusercontent.com'
SAVED_TARGET_BYTES = 918
SAVED_TARGET_SHA256 = 'f71f88ca3d431ec5a077306d02e496b32d216f191d2567f19b8e56eb2d15acab'
SAVED_REQUEST_PATH_BYTES = 874
SAVED_REQUEST_PATH_SHA256 = '361a54331e4d4ae70fcae85dec2b20bac1a3f8214d63d6eb57849e5cdfc2b26e'
SAVED_BINDING_RECORDS = {
    'proposal': {
        'path': '/Users/m1/builds/hanlin-linux-openssl-observed-location-assessment-ff770f81/private/03-exact-target-continuation-proposal.private.json',
        'bytes': 2787,
        'sha256': 'dcffed401260c70f7f0656fa6b821d37d4cfc95db52339304c58943538e93188'},
    'trace': {
        'path': '/Users/m1/builds/hanlin-linux-openssl-location-retention-ff770f81-r1/location-evidence.private.json',
        'bytes': 1543,
        'sha256': '5a2b9fe8d9a764423c5421c0e309cbaacbebea4b1cabee5cbe3717f01991f9d8'},
    'receipt': {
        'path': '/Users/m1/builds/hanlin-linux-openssl-location-retention-ff770f81-r1/receipt.json',
        'bytes': 5526,
        'sha256': '9430c16f8cf6cbc6e39d5c307fbc989ea2cfab7582c13cd21026c7e3142baf52'},
    'closeout': {
        'path': '/Users/m1/builds/hanlin-linux-openssl-location-retention-dispatch-ff770f81/root-closeout.json',
        'bytes': 2754,
        'sha256': '371b87ec03eed39814639c7232771b2bca62c0ac0c2516c978e1291249bae9d0'}}



class Refusal(Exception):
    pass


def require(condition, message):
    if not condition:
        raise Refusal(message)


def utc():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def sha(data):
    return hashlib.sha256(data).hexdigest()


def git_blob(data):
    return hashlib.sha1(b'blob ' + str(len(data)).encode() + b'\0' + data).hexdigest()


def git(*args):
    result = subprocess.run(['git', *args], cwd=REPO, stdout=subprocess.PIPE,
                            stderr=subprocess.PIPE, timeout=10, check=False)
    require(result.returncode == 0, 'git reference read failed: ' + ' '.join(args[:2]))
    return result.stdout


def read_blob(revision, path, expected):
    spec = revision + ':' + path
    size = int(git('cat-file', '-s', spec).decode())
    require(0 <= size <= MIB and size == expected['bytes'], 'reference size mismatch: ' + path)
    data = git('cat-file', 'blob', spec)
    require(len(data) == size and sha(data) == expected['sha256'], 'reference digest mismatch: ' + path)
    require(git_blob(data) == expected['gitBlobID'], 'reference Git object mismatch: ' + path)
    return data


def digest_file(path):
    h256, h512, total = hashlib.sha256(), hashlib.sha512(), 0
    with path.open('rb') as stream:
        for block in iter(lambda: stream.read(65536), b''):
            total += len(block)
            require(total <= COMPRESSED_CAP, 'received file exceeds compressed cap')
            h256.update(block)
            h512.update(block)
    return {'bytes': total, 'sha256': h256.hexdigest(), 'sha512': h512.hexdigest()}


def write_json(path, value):
    data = (json.dumps(value, indent=2, sort_keys=True, allow_nan=False) + '\n').encode()
    require(len(data) <= METADATA_CAP, 'metadata output cap exceeded')
    with path.open('xb') as stream:
        stream.write(data)
    return {'bytes': len(data), 'sha256': sha(data)}


def storage_observation(temporary=None):
    logical, allocated = 0, 0
    paths = list(OUTPUT.rglob('*'))
    require(len(paths) <= 100, 'unexpected owned output path count')
    for path in paths:
        st = path.lstat()
        require(not stat.S_ISLNK(st.st_mode), 'symlink in owned output')
        if stat.S_ISREG(st.st_mode):
            logical += st.st_size
            allocated += st.st_blocks * 512
        else:
            require(stat.S_ISDIR(st.st_mode), 'unexpected owned output object')
    if temporary is not None:
        st = os.fstat(temporary.fileno())
        logical += st.st_size
        allocated += st.st_blocks * 512
    require(logical <= STORAGE_CAP and allocated <= STORAGE_CAP, 'owned storage cap exceeded')
    return {'logicalBytes': logical, 'allocatedBytes': allocated}


def safe_name(name):
    require(isinstance(name, str) and 0 < len(name.encode('utf-8')) <= 4096,
            'invalid or excessive archive path')
    require(not any(ord(c) < 32 or ord(c) == 127 for c in name) and '\\' not in name,
            'control character or backslash in archive path')
    name = name.rstrip('/')
    parts = name.split('/')
    require(parts[0] == ROOT_NAME and all(p not in ('', '.', '..') for p in parts),
            'archive path is not safely inside expected source root')
    return name


def safe_link(name, target, hard):
    require(target and len(target.encode('utf-8')) <= 4096 and not target.startswith('/'),
            'absolute or excessive link target')
    require(not any(ord(c) < 32 or ord(c) == 127 for c in target) and '\\' not in target,
            'unsafe link target characters')
    resolved = posixpath.normpath(target if hard else posixpath.join(posixpath.dirname(name), target))
    safe_name(resolved)
    return resolved


def physical_tar_inventory(stream, expanded_bytes):
    """Count every physical header, including PAX/GNU metadata, before tarfile resolves it."""
    stream.seek(0)
    count, special = 0, 0
    allowed = {b'0', b'\0', b'1', b'2', b'5', b'x', b'g', b'L', b'K'}
    while True:
        header = stream.read(512)
        require(len(header) == 512, 'missing complete tar end marker')
        if header == bytes(512):
            require(stream.read(512) == bytes(512), 'missing second tar end marker')
            while True:
                padding = stream.read(65536)
                if not padding:
                    break
                require(not padding.strip(b'\0'), 'nonzero data after tar end marker')
            break
        count += 1
        require(count <= MAX_MEMBERS, 'physical tar member/header count exceeded')
        member = tarfile.TarInfo.frombuf(header, 'utf-8', 'strict')
        require(member.type in allowed and member.sparse is None, 'unsupported tar member format')
        require(0 <= member.size <= EXPANDED_CAP, 'invalid physical tar member size')
        if member.type in {b'x', b'g', b'L', b'K'}:
            special += 1
            require(member.size <= MIB, 'excessive tar extension header payload')
        require(stream.tell() + ((member.size + 511) // 512) * 512 <= expanded_bytes,
                'tar member extends past expanded bytes')
        stream.seek(member.size, 1)
        padding = stream.read((-member.size) % 512)
        require(not padding.strip(b'\0'), 'nonzero tar member padding')
    require(stream.tell() == expanded_bytes, 'expanded tar end mismatch')
    return {'physicalHeaderCountIncludingExtensions': count, 'extensionHeaderCount': special}


def inspect_archive(archive, receipt):
    names, links, notices = set(), set(), []
    notice_total, inventory_bytes, logical_count = 0, 0, 0
    # The only expanded file is anonymous/temporary tar storage; no member is extracted.
    with tempfile.TemporaryFile(prefix='.unit5-expanded-', dir=OUTPUT) as expanded:
        count = 0
        with archive.open('rb') as raw, gzip.GzipFile(fileobj=raw, mode='rb') as zipped:
            while True:
                block = zipped.read(min(65536, EXPANDED_CAP - count + 1))
                if not block:
                    break
                require(count + len(block) <= EXPANDED_CAP, 'expanded bytes including headers exceed cap')
                expanded.write(block)
                count += len(block)
                if count % MIB < 65536:
                    storage_observation(expanded)
        expanded.flush()
        receipt['expandedBytesIncludingHeadersAndPadding'] = count
        receipt['gzipStreamCRCAndLengthChecked'] = True
        receipt['physicalTar'] = physical_tar_inventory(expanded, count)
        storage_observation(expanded)
        expanded.seek(0)
        (OUTPUT / 'notice-text').mkdir()
        with (OUTPUT / 'members.jsonl').open('xb') as inventory:
            with tarfile.open(fileobj=expanded, mode='r:', encoding='utf-8', errors='strict') as tar:
                for member in tar:
                    logical_count += 1
                    require(logical_count <= MAX_MEMBERS, 'logical member count exceeded')
                    name = safe_name(member.name)
                    require(name not in names, 'duplicate archive path: ' + name)
                    names.add(name)
                    require(member.sparse is None and not any('sparse' in key.lower() for key in member.pax_headers),
                            'sparse tar member refused')
                    row = {'path': name, 'bytes': member.size, 'mode': member.mode,
                           'type': member.type.decode('ascii'), 'offset': member.offset,
                           'payloadOffset': member.offset_data}
                    if member.isfile():
                        h, consumed = hashlib.sha256(), 0
                        basename = PurePosixPath(name).name.upper()
                        is_notice = (any(basename == p or basename.startswith(p + '.')
                                         for p in ('LICENSE', 'COPYING', 'NOTICE', 'COPYRIGHT'))
                                     or name == ROOT_NAME + '/README')
                        require(not is_notice or member.size <= NOTICE_FILE_CAP, 'notice per-file cap exceeded')
                        notice = bytearray() if is_notice else None
                        with tar.extractfile(member) as payload:
                            while True:
                                block = payload.read(65536)
                                if not block:
                                    break
                                consumed += len(block)
                                require(consumed <= member.size, 'member payload exceeds declared size')
                                h.update(block)
                                if notice is not None:
                                    notice.extend(block)
                        require(consumed == member.size, 'member payload length mismatch')
                        row['sha256'] = h.hexdigest()
                        if notice is not None:
                            require(len(notices) < MAX_NOTICE_FILES and notice_total + len(notice) <= NOTICE_CAP,
                                    'aggregate notice retention cap exceeded')
                            notice.decode('utf-8', errors='strict')
                            relative = 'notice-text/%04d.txt' % len(notices)
                            with (OUTPUT / relative).open('xb') as text:
                                text.write(notice)
                            notices.append({'archivePath': name, 'retainedPath': relative,
                                            'bytes': len(notice), 'sha256': sha(notice)})
                            notice_total += len(notice)
                    elif member.isdir():
                        require(member.size == 0, 'directory with payload refused')
                    elif member.issym() or member.islnk():
                        require(member.size == 0, 'link with payload refused')
                        row['linkTarget'] = member.linkname
                        row['normalizedLinkTarget'] = safe_link(name, member.linkname, member.islnk())
                        row['followed'] = False
                        links.add(name)
                    else:
                        raise Refusal('unsupported logical tar member type')
                    line = (json.dumps(row, sort_keys=True, allow_nan=False) + '\n').encode()
                    require(inventory_bytes + len(line) <= METADATA_CAP, 'inventory output cap exceeded')
                    inventory.write(line)
                    inventory_bytes += len(line)
                receipt['archiveGlobalPAXCommentObserved'] = tar.pax_headers.get('comment')
                receipt['archiveGitRevisionAsserted'] = False
        for name in names:
            require(not any(str(parent) in links for parent in PurePosixPath(name).parents),
                    'archive path is nested below a link')
        require(notices, 'no original notice/header candidates found in qualified release archive')
        receipt.update({'logicalMemberCount': logical_count, 'preexistingMemberComparisons': 0,
                        'noticeInventoryComplete': False,
                        'noticeSelectionScope': 'LICENSE/COPYING/NOTICE/COPYRIGHT basenames and root README; candidate text, not legal clearance',
                        'linksRecordedWithoutFollowing': len(links), 'noticeFiles': notices,
                        'noticeBytes': notice_total, 'inventoryBytes': inventory_bytes,
                        'peakStageStorageObservation': storage_observation(expanded)})


def authenticate_references(bindings):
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
    origin_rows = [row for row in ledger['originGroups'] if row['originPackage'] == 'openssl']
    require(len(origin_rows) == 1, 'one fixed original origin required')
    origin = origin_rows[0]
    require(origin['aportsCommitDeclared'] == APORTS_REVISION,
            'frozen original ledger identity mismatch')
    package_identity = {(row['name'], row['version'], row['architecture']) for row in origin['packages']}
    require(len(origin['packages']) == 2 and package_identity ==
            {('libcrypto3', '3.5.10-r0', 'aarch64'), ('libssl3', '3.5.10-r0', 'aarch64')}, 'closed installed package identity mismatch')
    recipe = docs[REF_PREFIX + 'APKBUILD']
    api_bytes = docs[REF_PREFIX + 'response.body']
    api = json.loads(api_bytes)
    response = json.loads(docs[REF_PREFIX + 'response-receipt.json'])
    request = json.loads(docs[REF_PREFIX + 'request.json'])
    auth = json.loads(docs[REF_PREFIX + 'authenticated-source.json'])
    lexical = json.loads(docs[REF_PREFIX + 'lexical-declarations.json'])
    require(api['ref'] == api['commit_id'] == APORTS_REVISION, 'aports API revision mismatch')
    require(api['file_path'] == 'main/openssl/APKBUILD' and api['encoding'] == 'base64', 'wrong recipe API')
    require(base64.b64decode(api['content'], validate=True) == recipe, 'recipe API bytes mismatch')
    require(api['content_sha256'] == sha(recipe) and api['blob_id'] == git_blob(recipe)
            and api['size'] == len(recipe), 'recipe API content identity mismatch')
    require(response['httpStatus'] == 200 and response['responseBodyComplete'] is True
            and response['status'] == 'AUTHENTICATED_EXACT_RECIPE_CONTENT'
            and response['responseBodySHA256'] == sha(api_bytes)
            and response['decodedRecipeSHA256'] == sha(recipe)
            and response['decodedRecipeBytes'] == len(recipe), 'retained response binding mismatch')
    require(request['expectedAportsCommit'] == APORTS_REVISION
            and request['expectedPath'] == 'main/openssl/APKBUILD'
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
    for name, value in [('pkgname', 'openssl'), ('pkgver', '3.5.10'), ('pkgrel', '0')]:
        require(text.splitlines().count(name + '=' + value) == 1 and
                [d['literalValueIfUnambiguous'] for d in declarations if d['name'] == name] == [value],
                'ambiguous literal package identity declaration')
    literal_pkgver = '3.5.10'
    archive_version = literal_pkgver
    require(literal_pkgver == ORIGINAL_VERSION == '3.5.10',
            'fixed original source version mismatch')
    raw_builddir = 'builddir="$srcdir/openssl-$pkgver"'
    require(text.splitlines().count(raw_builddir) == 1 and
            ROOT_NAME == 'openssl-' + archive_version and ARCHIVE_NAME == ROOT_NAME + '.tar.gz',
            'fixed original builddir/root expectation mismatch')
    source_rows = [d for d in declarations if d['name'] == 'source']
    require(len(source_rows) == 1 and source_rows[0]['simpleLexicalCaptureComplete'] is True,
            'one complete retained initial source declaration required')
    source_text = source_rows[0]['rawAssignmentOrFirstLine']
    require(source_text == 'source="https://github.com/openssl/openssl/releases/download/openssl-$pkgver/openssl-$pkgver.tar.gz\n\tauxv.patch\n\t"' and text.count(source_text) == 1,
            'exact original archive URL/source statement mismatch')
    source_url_template = 'https://github.com/openssl/openssl/releases/download/openssl-$pkgver/openssl-$pkgver.tar.gz'
    require(source_url_template.count('$pkgver') == 2
            and source_url_template.replace('$pkgver', archive_version) == URL,
            'fixed literal URL substitution mismatch')
    local_tokens = [line.strip() for line in source_text.splitlines()[1:-1] if line.strip()]
    require(local_tokens == ['auxv.patch'], 'static local-input declaration boundary mismatch')
    expected_checksums = {'openssl-3.5.10.tar.gz': '49493c3a39e46275140dba404d6f0130a5c9a55523284ac2982954fb4797eeb04ae5bccd01efc86f97444cff2416b3a1f684a664be8d7ca098455d9a741987dd', 'auxv.patch': 'b2541075148fd5af4552d34158deb1a325f5adced90626dc03fd126f47323cde949b15b2657523c34b26530b322312a43bd42ada7295b4f2dd1d3b5d11892c62'}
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
    require(len(origin['literalChecksumRows']) == len(declared) == 2 and recorded == declared,
            'complete retained declaration-table parity mismatch')
    require(declared.get(ARCHIVE_NAME) == EXPECTED_SHA512 and
            declared == expected_checksums,
            'archive/other-input declaration boundary mismatch')
    return {'exactRecipeSHA256': sha(recipe), 'recipeGitBlobID': git_blob(recipe),
            'aportsRevision': APORTS_REVISION, 'sourceVersion': ORIGINAL_VERSION,
            'officialRecipeResponseSHA256': sha(api_bytes), 'referenceDocuments': len(docs),
            'installedPackagesInClosedLedger': origin['packages'],
            'literalSubstitution': {'pkgver': literal_pkgver, 'archiveVersion': archive_version,
                                    'sourceURLTemplate': source_url_template, 'resultURL': URL,
                                    'operation': 'Exactly two occurrences of the sole fixed literal pkgver=3.5.10 in the pinned original URL token. No shell evaluation, auxiliary-variable calculation or dynamic resolver.', 'shellEvaluated': False},
            'otherDeclaredInputsNotCollected': [{'filename': name, 'declaredSHA512': declared[name]}
                                                for name in declared if name != ARCHIVE_NAME],
            'otherDeclaredInputCount': 1, 'staticLocalInputCount': 1,
            'fixedBuilddirDeclaration': raw_builddir, 'expectedArchiveRoot': ROOT_NAME,
            'archiveRootObserved': False, 'otherInputsNotCollectedMeansThisProfileOnly': True,
            'auxiliaryABIVariableEvaluated': False, 'alreadyAcceptedLocalInputRecounted': False,
            'vendorPatchesApplied': False, 'buildInputCompletenessEstablished': False,
            'conditionalRecipeScopeEvaluated': False, 'shellEvaluated': False,
            'sourceGitRevisionAsserted': False, 'signatureVerificationPerformed': False}


def read_saved_binding_record(role):
    identity = SAVED_BINDING_RECORDS[role]
    path = Path(identity['path'])
    require(stat.S_ISREG(path.lstat().st_mode), 'saved binding is not a regular nonsymlink file: ' + role)
    with path.open('rb') as stream:
        require(stat.S_ISREG(os.fstat(stream.fileno()).st_mode), 'saved binding opened a nonregular file: ' + role)
        raw = stream.read(identity['bytes'] + 1)
    require(len(raw) == identity['bytes'] and sha(raw) == identity['sha256'],
            'saved binding exact byte identity mismatch: ' + role)
    value = json.loads(raw)
    require(type(value) is dict, 'saved binding JSON object required: ' + role)
    return value


def require_saved_target_window(target):
    now = time.time()
    require(type(now) in (int, float) and 0 <= now < target['declaredExpiryEpoch'] - REQUEST_SECONDS,
            'saved target declared expiry cannot cover the full request window')
    # The hash-bound time is an unverified saved claim, not a signature validation
    # or evidence that the remote service will presently accept this target.


def qualify_saved_target():
    proposal = read_saved_binding_record('proposal')
    trace = read_saved_binding_record('trace')
    previous = read_saved_binding_record('receipt')
    closed = read_saved_binding_record('closeout')
    require(proposal['schema'] == 1 and proposal['sourceCommit'] == SAVED_SOURCE_COMMIT
            and proposal['actualAuthorization'] is False
            and proposal['status'] == 'PROPOSAL_ONLY_ROOT_DECISION_REQUIRED',
            'saved proposal identity/stage mismatch')
    require(proposal['provenanceOriginalDeclaredURL'] == URL
            and proposal['originalRecipeSHA512'] == EXPECTED_SHA512
            and proposal['newDistinctOperationMaximumGETs'] == 1
            and proposal['newFiniteRequestBudgetSeconds'] == REQUEST_SECONDS
            and proposal['redirects'] == 0 and proposal['retries'] == 0
            and proposal['targetFallbackAllowed'] is False
            and proposal['targetReserializationOrNormalizationAllowed'] is False
            and proposal['expirySignatureVerified'] is False
            and proposal['oldClosedOperationDeadlineNotExtended'] is True
            and proposal['initialRequestWouldNotBeReplayed'] is True
            and proposal['savedTrace'] == SAVED_BINDING_RECORDS['trace'],
            'saved proposal fixed target policy mismatch')
    require(trace['schema'] == 1 and trace['privateOnly'] is True
            and trace['responseStatus'] == 302 and trace['locationFieldCount'] == 1
            and trace['completeValueRetained'] is True
            and trace['maximumLocationValueBytes'] == LOCATION_CAP
            and trace['outcome'] == 'SINGLE_COMPLETE_LOCATION_VALUE_RETAINED'
            and trace['redirectsFollowed'] == 0
            and trace['destinationParsedNormalizedOrContacted'] is False
            and trace['priorLocationValueInferred'] is False,
            'saved single complete Location trace mismatch')
    expected_field = {'index': 0, 'bytes': SAVED_TARGET_BYTES, 'sha256': SAVED_TARGET_SHA256}
    require(trace['fieldIdentities'] == [expected_field]
            and proposal['exactLocationBytes'] == SAVED_TARGET_BYTES
            and proposal['exactLocationSHA256'] == SAVED_TARGET_SHA256
            and proposal['exactTargetField'] == '/privateLocationValue',
            'saved target field identity mismatch')
    expected_trace = {key: SAVED_BINDING_RECORDS['trace'][key] for key in ('bytes', 'sha256')}
    expected_receipt = {key: SAVED_BINDING_RECORDS['receipt'][key] for key in ('bytes', 'sha256')}
    expected_summary = {
        'responseStatus': 302, 'locationFieldCount': 1,
        'maximumLocationValueBytes': LOCATION_CAP,
        'outcome': 'SINGLE_COMPLETE_LOCATION_VALUE_RETAINED',
        'completeValueRetained': True, 'singleFieldIdentity': expected_field}
    require(previous['controllerCommit'] == SAVED_SOURCE_COMMIT
            and previous['controllerSHA256'] == SAVED_SOURCE_SHA256
            and previous['planSHA256'] == SAVED_PLAN_SHA256
            and previous['status'] == 'FAILED' and previous['url'] == URL
            and previous['requestCount'] == 1 and previous['maximumRequests'] == 1
            and previous['retries'] == 0 and previous['sourceCustodyQualified'] is False
            and previous['http']['status'] == 302 and previous['http']['redirectsFollowed'] == 0
            and previous['locationEvidenceIdentity'] == dict(expected_trace,
                logicalName='location-evidence.private.json', privateOnly=True)
            and previous['locationEvidenceSummary'] == expected_summary,
            'saved receipt to trace/source chain mismatch')
    require(closed['status'] == 'ORIGINAL_FAILED_OPERATION_CLOSED_WITH_PRIVATE_LOCATION_EVIDENCE'
            and closed['sourceCommit'] == SAVED_SOURCE_COMMIT
            and closed['originalStatus'] == 'FAILED'
            and closed['httpStatus'] == 302 and closed['requestCount'] == 1
            and closed['newCustodyRows'] == 0
            and closed['originalSourceAndPlanUnchanged'] is True
            and closed['originalLeaderExited'] is True
            and closed['rootObservedLeaderAbsent'] is True
            and closed['fullDescendantClearanceClaimed'] is False
            and closed['receiptIdentity'] == expected_receipt
            and closed['privateLocationIdentity'] == expected_trace
            and closed['locationEvidenceSummary'] == expected_summary,
            'saved closed-operation chain mismatch')
    target_url = trace['privateLocationValue']
    require(type(target_url) is str and target_url == proposal['exactPrivateLocation'],
            'saved target value correspondence mismatch')
    target_bytes = target_url.encode('utf-8')
    require(len(target_bytes) == SAVED_TARGET_BYTES and sha(target_bytes) == SAVED_TARGET_SHA256,
            'saved complete target identity mismatch')
    require(target_url.startswith(SAVED_TARGET_PREFIX + '/')
            and all(33 <= ord(character) <= 126 for character in target_url)
            and '#' not in target_url and target_url.count('?') == 1,
            'saved fixed HTTPS target form mismatch')
    request_path = target_url[len(SAVED_TARGET_PREFIX):]
    require(len(request_path.encode('ascii')) == SAVED_REQUEST_PATH_BYTES
            and sha(request_path.encode('ascii')) == SAVED_REQUEST_PATH_SHA256,
            'saved exact request path/query mismatch')
    try:
        declared_expiry = datetime.datetime.fromisoformat(proposal['savedEarliestDeclaredExpiryUTC'])
    except (TypeError, ValueError, OverflowError):
        raise Refusal('saved declared expiry is not a valid fixed timestamp')
    require(declared_expiry.tzinfo is not None
            and declared_expiry.utcoffset() == datetime.timedelta(0),
            'saved declared expiry must be UTC')
    target = {
        'url': target_url, 'requestPath': request_path,
        'declaredExpiryEpoch': declared_expiry.timestamp(),
        'safeIdentity': {
            'mode': 'ONE_NEW_GET_TO_COMPLETE_PREVIOUSLY_SAVED_TARGET',
            'host': SAVED_TARGET_HOST,
            'completeTargetUTF8Bytes': SAVED_TARGET_BYTES,
            'completeTargetSHA256': SAVED_TARGET_SHA256,
            'exactRequestPathAndQueryBytes': SAVED_REQUEST_PATH_BYTES,
            'exactRequestPathAndQuerySHA256': SAVED_REQUEST_PATH_SHA256,
            'privateInputIdentities': {
                role: {key: identity[key] for key in ('bytes', 'sha256')}
                for role, identity in SAVED_BINDING_RECORDS.items()},
            'originalRecipeURLIsProvenanceOnly': True,
            'originalRequestReplayed': False,
            'redirects': 0, 'retries': 0, 'fallbacks': 0,
            'timeClaimsCryptographicallyVerified': False,
            'remotePresentValidityEstablished': False,
            'full120SecondWindowRequiredAtQualificationAndBeforeRequest': True}}
    require_saved_target_window(target)
    return target


def collect(plan, bindings, receipt, deadline):
    receipt['referenceAuthentication'] = authenticate_references(bindings)
    target = qualify_saved_target()
    receipt['savedTargetBinding'] = target['safeIdentity']
    require(not OUTPUT.exists() and not OUTPUT.is_symlink(), 'one-run output path already exists')
    require(OUTPUT.parent.resolve() == OUTPUT.parent, 'owned output parent is a symlink')
    free = os.statvfs(OUTPUT.parent).f_bavail * os.statvfs(OUTPUT.parent).f_frsize
    require(free >= STORAGE_CAP + 64 * MIB, 'insufficient space for own fixed envelope and64MiB margin')
    OUTPUT.mkdir(mode=0o700)
    receipt['outputCreatedByThisInvocation'] = True
    write_json(OUTPUT / 'one-request-marker.json', {'startedUTC': receipt['startedUTC'],
               'url': URL, 'originalRecipeURL': URL,
               'actualRequestURL': target['url'], 'privateOnly': True,
               'actualTargetSHA256': SAVED_TARGET_SHA256,
               'maximumRequests': 1, 'controllerCommit': receipt['controllerCommit']})
    write_json(OUTPUT / 'frozen-plan.json', plan)
    write_json(OUTPUT / 'reference-bindings.json', bindings)
    receipt['freeDiskBytesBefore'] = free
    raw = OUTPUT / 'response-body.bin'
    connection = http.client.HTTPSConnection(SAVED_TARGET_HOST, timeout=REQUEST_SECONDS,
                                            context=ssl.create_default_context())
    request_deadline = min(deadline, time.monotonic() + REQUEST_SECONDS)
    signal.setitimer(signal.ITIMER_REAL, max(0.001, request_deadline - time.monotonic()))
    try:
        require_saved_target_window(target)
        receipt['requestCount'] = 1
        receipt['requestStartedUTC'] = utc()
        connection.request('GET', target['requestPath'], headers={'Accept': 'application/gzip, application/octet-stream',
                           'Accept-Encoding': 'identity', 'User-Agent': 'Hanlin-Source-Custody/1', 'Connection': 'close'})
        response = connection.getresponse()
        headers = response.getheaders()
        require(sum(len(k) + len(v) + 4 for k, v in headers) <= 65536, 'HTTP header size exceeded')
        receipt['http'] = {'status': response.status, 'reason': response.reason,
                           'safeHeaders': [[k, v] for k, v in headers if k.lower() in SAFE_HEADERS],
                           'omittedHeaderNames': sorted({k for k, v in headers if k.lower() not in SAFE_HEADERS}),
                           'redirectsFollowed': 0, 'entityBytesOnlyNotHTTPFraming': True}
        # Retain Location evidence privately; it never selects a request target.
        location_values = [v for k, v in headers if k.lower() == 'location']
        location_bytes = [value.encode('utf-8') for value in location_values]
        location_identities = [
            {'index': index, 'bytes': len(value), 'sha256': sha(value)}
            for index, value in enumerate(location_bytes)]
        location_trace = {
            'schema': 1, 'privateOnly': True, 'responseStatus': response.status,
            'locationFieldCount': len(location_values),
            'maximumLocationValueBytes': LOCATION_CAP,
            'valueEncoding': 'UTF-8 of each unchanged HTTPResponse.getheaders() value; not HTTP wire bytes',
            'fieldIdentities': location_identities, 'completeValueRetained': False,
            'destinationParsedNormalizedOrContacted': False,
            'redirectsFollowed': 0, 'priorLocationValueInferred': False}
        if not location_values:
            location_trace['outcome'] = 'NO_LOCATION_FIELD'
        elif len(location_values) != 1:
            location_trace['outcome'] = 'MULTIPLE_LOCATION_FIELDS_VALUES_NOT_RETAINED'
        elif len(location_bytes[0]) > LOCATION_CAP:
            location_trace['outcome'] = 'SINGLE_LOCATION_EXCEEDS_CAP_VALUE_NOT_RETAINED'
        else:
            location_trace['outcome'] = 'SINGLE_COMPLETE_LOCATION_VALUE_RETAINED'
            location_trace['completeValueRetained'] = True
            location_trace['privateLocationValue'] = location_values[0]
        receipt['locationEvidenceIdentity'] = dict(
            write_json(OUTPUT / 'location-evidence.private.json', location_trace),
            logicalName='location-evidence.private.json', privateOnly=True)
        receipt['locationEvidenceSummary'] = {
            key: location_trace[key]
            for key in ('responseStatus', 'locationFieldCount', 'maximumLocationValueBytes',
                        'outcome', 'completeValueRetained')}
        if len(location_identities) == 1:
            receipt['locationEvidenceSummary']['singleFieldIdentity'] = location_identities[0]
        lengths = [v for k, v in headers if k.lower() == 'content-length']
        require(len(lengths) <= 1, 'ambiguous HTTP content length')
        length = int(lengths[0]) if lengths else None
        if response.status != 200:
            with raw.open('xb') as stream:
                stream.write(response.read(65536))
            receipt['errorBodyIsBoundedPrefix'] = length is None or raw.stat().st_size < length
            raise Refusal('HTTP status refused without retry: ' + str(response.status))
        require(length is None or 0 < length <= COMPRESSED_CAP, 'HTTP archive length outside cap')
        encodings = [v.lower().strip() for k, v in headers if k.lower() == 'content-encoding']
        require(not encodings or encodings == ['identity'], 'unexpected HTTP content encoding')
        count = 0
        with raw.open('xb') as stream:
            while True:
                require(time.monotonic() < request_deadline, 'single request deadline exceeded')
                if count == COMPRESSED_CAP:
                    require(length == count, 'compressed cap reached without exact declared completion')
                    break
                block = response.read(min(65536, COMPRESSED_CAP - count))
                if not block:
                    break
                stream.write(block)
                count += len(block)
                if count % MIB < 65536:
                    storage_observation()
        require(count > 0 and (length is None or count == length), 'incomplete HTTP archive body')
        receipt['responseBodyComplete'] = True
        receipt['requestFinishedUTC'] = utc()
    finally:
        connection.close()
        signal.setitimer(signal.ITIMER_REAL, max(0.001, deadline - time.monotonic()))
    identity = digest_file(raw)
    receipt['receivedBodyIdentity'] = identity
    require(identity['sha512'] == EXPECTED_SHA512, 'exact APKBUILD SHA512 mismatch; bytes retained')
    archive = OUTPUT / ARCHIVE_NAME
    raw.rename(archive)
    receipt['qualifiedArchive'] = dict(identity, filename=ARCHIVE_NAME, privatePath=str(archive))
    receipt['recipeArchiveSHA512Verified'] = True
    inspect_archive(archive, receipt)
    receipt['sourceCustodyQualified'] = True
    receipt['status'] = 'ORIGINAL_OPENSSL_RELEASE_ARCHIVE_RECIPE_SHA512_VERIFIED'


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--execute-authorized-once', action='store_true', required=True)
    parser.add_argument('--expected-commit', required=True)
    parser.add_argument('--expected-plan-sha256', required=True)
    args = parser.parse_args()
    started = time.monotonic()
    deadline = started + WORK_SECONDS
    closeout_deadline = started + TOTAL_SECONDS
    receipt = {'schema': 1, 'unit': 'UNIT7_OPENSSL_EXACT_SAVED_TARGET_SOURCE', 'startedUTC': utc(),
               'controllerCommit': args.expected_commit, 'status': 'FAILED', 'requestCount': 0,
               'sourceCustodyQualified': False, 'sourceVersion': ORIGINAL_VERSION,
               'sourceGitRevision': None, 'archiveGitRevisionAsserted': False,
               'productAcceptance': False, 'distributionAllowed': False, 'signatureVerified': False,
               'packageInstallations': 0, 'nativeExecutions': 0, 'archiveMembersExtracted': 0,
               'url': URL, 'maximumRequests': 1, 'retries': 0, 'substitutions': 0,
               'requestCountSemantics': 'One connection/request attempt; server receipt is known only if a response arrives'}
    def interrupted(signum, frame):
        raise Refusal('bounded deadline or cancellation signal: ' + str(signum))
    signal.signal(signal.SIGALRM, interrupted)
    signal.signal(signal.SIGTERM, interrupted)
    signal.setitimer(signal.ITIMER_REAL, WORK_SECONDS)
    os.umask(0o077)
    ok = False
    try:
        require(len(args.expected_commit) == 40 and git('rev-parse', 'HEAD').decode().strip() == args.expected_commit,
                'controller HEAD mismatch')
        require(not git('status', '--porcelain').strip(), 'controller worktree is not clean')
        script = Path(__file__).resolve()
        require(script == REPO / PREFIX / 'collect_openssl_source.py', 'unexpected controller path')
        for name in ('collect_openssl_source.py', 'plan.json', 'reference-bindings.json'):
            actual = (script.parent / name).read_bytes()
            committed = git('cat-file', 'blob', args.expected_commit + ':' + PREFIX + '/' + name)
            require(actual == committed, 'frozen controller input changed: ' + name)
        plan_bytes = (script.parent / 'plan.json').read_bytes()
        require(sha(plan_bytes) == args.expected_plan_sha256, 'plan SHA256 mismatch')
        plan = json.loads(plan_bytes)
        bindings_bytes = (script.parent / 'reference-bindings.json').read_bytes()
        require(sha(bindings_bytes) == plan['referenceBindingsSHA256'], 'reference binding SHA256 mismatch')
        bindings = json.loads(bindings_bytes)
        require(plan['url'] == URL and plan['expectedSHA512'] == EXPECTED_SHA512
                and plan['outputDirectory'] == str(OUTPUT), 'plan identity mismatch')
        receipt['controllerSHA256'] = sha(script.read_bytes())
        receipt['planSHA256'] = sha(plan_bytes)
        receipt['pythonVersion'] = sys.version
        receipt['opensslVersion'] = ssl.OPENSSL_VERSION
        collect(plan, bindings, receipt, deadline)
        require(time.monotonic() <= deadline, 'campaign deadline exceeded')
        ok = True
    except BaseException as exc:
        ok = False
        receipt['status'] = 'FAILED'
        receipt['failure'] = {'type': type(exc).__name__, 'message': str(exc)[:2048]}
    finally:
        # Reserve a distinct bounded closeout interval after work stops. The outer
        # dispatch also has a600s ceiling; an interrupted closeout cannot yield PASS.
        signal.setitimer(signal.ITIMER_REAL, max(0.001, closeout_deadline - time.monotonic()))
        receipt['workFinishedUTC'] = utc()
        receipt['workElapsedSeconds'] = time.monotonic() - started
        if receipt.get('outputCreatedByThisInvocation'):
            raw = OUTPUT / 'response-body.bin'
            if raw.is_file():
                receipt['retainedResponseBody'] = digest_file(raw)
            receipt['finalStorageObservation'] = storage_observation()
            receipt['finishedUTC'] = utc()
            receipt['elapsedSeconds'] = time.monotonic() - started
            receipt['receiptIdentity'] = write_json(OUTPUT / 'receipt.json', receipt)
        else:
            receipt['finishedUTC'] = utc()
            receipt['elapsedSeconds'] = time.monotonic() - started
        print(json.dumps(receipt, sort_keys=True, allow_nan=False))
        signal.setitimer(signal.ITIMER_REAL, 0)
    return 0 if ok else 1


if __name__ == '__main__':
    sys.exit(main())
