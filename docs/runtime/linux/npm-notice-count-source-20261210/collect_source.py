#!/usr/bin/env python3
"""One authorized zero-GET retained NPM candidate-count diagnostic; never accepts custody."""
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


REPO = Path('/Users/m1/builds/hanlin-linux-npm-notice-count-source-ff770f81')
PREFIX = 'docs/runtime/linux/npm-notice-count-source-20261210'
OUTPUT = Path('/Users/m1/builds/hanlin-linux-npm-notice-count-execution-ff770f81-r1')
REFERENCE = '24aa7058009ff57c1d0363cb8846a91b1dff87ae'
LEDGER_REFERENCE = '4dbcbe5d5768fdf8b0b5c0458aa2e01fc280e2d5'
REF_PREFIX = 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/26-npm-community/'
LEDGER_PATH = 'docs/runtime/linux/apk-runtime-sbom-20261208/source-recovery-ledger/result/source-coverage.json'
URL = 'https://registry.npmjs.org/npm/-/npm-12.2.3.tgz'
HTTP_PATH = '/npm/-/npm-12.2.3.tgz'
ARCHIVE_NAME = 'npm-12.2.3.tgz'
ROOT_NAME = 'package'
ORIGINAL_VERSION = '12.2.3'
APORTS_REVISION = '1f81e150c97ef27dfe07a8739fc128dc3bdab4c9'
EXPECTED_SHA512 = 'a2f98d4517bbe89bdca7513a88e78f43a1fd66be1730eaea81f69e18d86d46f3f75d29762e8fdaf42d4de7f8d194b2ebb2a09e9bfa268067591e96796baca7d5'
MIB = 1024 * 1024
COMPRESSED_CAP = 8 * MIB
EXPANDED_CAP = 64 * MIB
STORAGE_CAP = 96 * MIB
METADATA_CAP = 8 * MIB
NOTICE_CAP = 4 * MIB
NOTICE_FILE_CAP = 256 * 1024
MAX_MEMBERS = 10000
MAX_NOTICE_FILES = 32
TOTAL_SECONDS = 600
WORK_SECONDS = 570
REQUEST_SECONDS = 120
SAFE_HEADERS = frozenset(['date', 'content-type', 'content-length', 'content-encoding',
                         'transfer-encoding', 'content-disposition', 'etag',
                         'last-modified', 'cache-control', 'retry-after',
                         'ratelimit-limit', 'ratelimit-remaining',
                         'ratelimit-reset', 'ratelimit-observed', 'x-request-id'])


RETAINED_LOCAL_INSPECTION = {'archive': {'bytes': 3072353,
             'filename': 'npm-12.2.3.tgz',
             'path': '/Users/m1/builds/hanlin-linux-npm-archive-ff770f81-r1/npm-12.2.3.tgz',
             'sha256': 'fa0711dd513fa1386bbad3962a292cb813461cb57dedf07d6eb7efe76dffe897',
             'sha512': 'a2f98d4517bbe89bdca7513a88e78f43a1fd66be1730eaea81f69e18d86d46f3f75d29762e8fdaf42d4de7f8d194b2ebb2a09e9bfa268067591e96796baca7d5'},
 'copyOrRenameOriginalArchive': False,
 'legalClearance': False,
 'maximumNewGETAttempts': 0,
 'maximumNewRedirects': 0,
 'maximumRetries': 0,
 'mode': 'SINGLE_FIXED_RETAINED_NPM_ARCHIVE_NOTICE_CANDIDATE_COUNT_ONLY',
 'newCustodyRows': 0,
 'originalFailureRemainsUnmodified': True,
 'priorFailure': {'message': 'aggregate notice retention cap exceeded', 'type': 'Refusal'},
 'priorReceipt': {'bytes': 5230,
                  'controllerCommit': 'b54f5613428022e24e0e7e80e4c987b63d719162',
                  'controllerSHA256': '2acf85476333203911ede437bad4e67b249c11606ee37f05f4e467ed6738245a',
                  'path': '/Users/m1/builds/hanlin-linux-npm-archive-ff770f81-r1/receipt.json',
                  'planSHA256': 'fd74487bfa3a19274927cc1f514a79374ad6deeaae3e711aea4e440788349a25',
                  'sha256': 'eae19fd1146d5c8f7407d3c5b8356a65eb15a3d663ef8f8889ba38fcc2c2eace',
                  'unit': 'NPM_ORIGINAL_REGISTRY_SOURCE'},
 'readOnlyOriginalInput': True,
 'sourceCustodyQualified': False}
NOTICE_CANDIDATE_COUNT_POLICY = {'activeModeDecodesLicenseText': False,
 'activeModeRetainsNoticePayload': False,
 'byteBound': 'The original physical/decompression and payload-length guards bound declared member '
              'sizes; this is not an acceptance allowance.',
 'countBound': 'The unchanged 10000 logical-member cap bounds candidate metadata rows.',
 'diagnosticCallsRequireExplicitCountOnlyTrue': True,
 'legalClearance': False,
 'memberPayloadStreamsStillReadAndHashedByOriginalLengthGuards': True,
 'mode': 'METADATA_ONLY_FILENAME_SELECTED_CANDIDATE_COUNT_AND_DECLARED_SIZE_SUM',
 'newCustodyRows': 0,
 'normalInspectionDefaultCountOnly': False,
 'noticeInventoryComplete': False,
 'originalAcceptanceLimits': {'noticeAggregateBytes': 4194304,
                              'noticeFiles': 32,
                              'noticePerFileBytes': 262144},
 'originalAcceptanceLimitsChanged': False,
 'originalPhysicalLogicalMemberGzipPathLinkSparseDuplicateAndStorageGuardsPreserved': True,
 'reportedBytesAreSumOfDeclaredMemberSizes': True,
 'selector': 'The exact original NPM filename selector, including package/README.',
 'sourceCustodyQualified': False}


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


def inspect_archive(archive, receipt, *, count_candidates_only=False):
    names, links, notices = set(), set(), []
    notice_total, inventory_bytes, logical_count = 0, 0, 0
    candidate_count, candidate_declared_bytes = 0, 0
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
        if not count_candidates_only:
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
                        if not count_candidates_only:
                            require(not is_notice or member.size <= NOTICE_FILE_CAP, 'notice per-file cap exceeded')
                        notice = bytearray() if is_notice and not count_candidates_only else None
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
                        if count_candidates_only:
                            row['filenameSelectedNoticeCandidate'] = is_notice
                            if is_notice:
                                candidate_count += 1
                                candidate_declared_bytes += member.size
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
        if count_candidates_only:
            require(candidate_count > 0, 'no filename-selected notice candidates found in qualified release archive')
        else:
            require(notices, 'no original notice/header candidates found in qualified release archive')
        receipt.update({'logicalMemberCount': logical_count, 'preexistingMemberComparisons': 0,
                        'noticeInventoryComplete': False,
                        'noticeSelectionScope': ('Original filename selector; candidate count and declared-size metadata only; no notice text retained'
                                                 if count_candidates_only else
                                                 'LICENSE/COPYING/NOTICE/COPYRIGHT basenames and root README; candidate text, not legal clearance'),
                        'linksRecordedWithoutFollowing': len(links), 'noticeFiles': notices,
                        'noticeBytes': notice_total, 'inventoryBytes': inventory_bytes,
                        'peakStageStorageObservation': storage_observation(expanded)})
        if count_candidates_only:
            receipt['noticeCandidateCensus'] = {
                'filenameSelectedTraversalComplete': True,
                'candidateCount': candidate_count,
                'sumDeclaredMemberBytes': candidate_declared_bytes,
                'byteMeaning': 'SUM_OF_DECLARED_MEMBER_SIZES_NOT_RETAINED_LICENSE_BYTES',
                'noticePayloadFilesRetained': 0, 'noticePayloadBytesRetained': 0,
                'noticePayloadsDecodedAsUTF8': 0, 'noticeContentAccepted': False,
                'normalAcceptanceNoticeFileCap': MAX_NOTICE_FILES,
                'normalAcceptancePerFileCapBytes': NOTICE_FILE_CAP,
                'normalAcceptanceAggregateCapBytes': NOTICE_CAP,
                'normalAcceptanceLimitsChanged': False}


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
    origin_rows = [row for row in ledger['originGroups'] if row['originPackage'] == 'npm']
    require(len(origin_rows) == 1, 'one fixed original origin required')
    origin = origin_rows[0]
    require(origin['aportsCommitDeclared'] == APORTS_REVISION,
            'frozen original ledger identity mismatch')
    package_identity = {(row['name'], row['version'], row['architecture']) for row in origin['packages']}
    require(len(origin['packages']) == 1 and package_identity ==
            {('npm', '12.2.3-r0', 'aarch64')}, 'closed installed package identity mismatch')
    recipe = docs[REF_PREFIX + 'APKBUILD']
    api_bytes = docs[REF_PREFIX + 'response.body']
    api = json.loads(api_bytes)
    response = json.loads(docs[REF_PREFIX + 'response-receipt.json'])
    request = json.loads(docs[REF_PREFIX + 'request.json'])
    auth = json.loads(docs[REF_PREFIX + 'authenticated-source.json'])
    lexical = json.loads(docs[REF_PREFIX + 'lexical-declarations.json'])
    require(api['ref'] == api['commit_id'] == APORTS_REVISION, 'aports API revision mismatch')
    require(api['file_path'] == 'community/npm/APKBUILD' and api['encoding'] == 'base64', 'wrong recipe API')
    require(base64.b64decode(api['content'], validate=True) == recipe, 'recipe API bytes mismatch')
    require(api['content_sha256'] == sha(recipe) and api['blob_id'] == git_blob(recipe)
            and api['size'] == len(recipe), 'recipe API content identity mismatch')
    require(response['httpStatus'] == 200 and response['responseBodyComplete'] is True
            and response['status'] == 'AUTHENTICATED_EXACT_RECIPE_CONTENT'
            and response['responseBodySHA256'] == sha(api_bytes)
            and response['decodedRecipeSHA256'] == sha(recipe)
            and response['decodedRecipeBytes'] == len(recipe), 'retained response binding mismatch')
    require(request['expectedAportsCommit'] == APORTS_REVISION
            and request['expectedPath'] == 'community/npm/APKBUILD'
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
    for name, value in [('pkgname', 'npm'), ('pkgver', '12.2.3'), ('pkgrel', '0')]:
        require(text.splitlines().count(name + '=' + value) == 1 and
                [d['literalValueIfUnambiguous'] for d in declarations if d['name'] == name] == [value],
                'ambiguous literal package identity declaration')
    literal_pkgver = '12.2.3'
    archive_version = literal_pkgver
    require(archive_version == ORIGINAL_VERSION == '12.2.3',
            'fixed literal archive version mismatch')
    require(text.splitlines().count('builddir="$srcdir/package"') == 1,
            'fixed original archive-root expectation mismatch')
    require(text.splitlines().count('\tmv "$destdir"/LICENSE usr/share/licenses/$pkgname/') == 1,
            'fixed original root license installation statement mismatch')
    source_rows = [d for d in declarations if d['name'] == 'source']
    require(len(source_rows) == 1 and source_rows[0]['simpleLexicalCaptureComplete'] is True,
            'one complete retained initial source declaration required')
    source_text = source_rows[0]['rawAssignmentOrFirstLine']
    require(source_text == 'source="https://registry.npmjs.org/npm/-/npm-$pkgver.tgz\n\tdont-check-for-last-version.patch\n\tnpmrc\n\t"' and text.count(source_text) == 1,
            'exact original archive URL/source statement mismatch')
    source_url_template = 'https://registry.npmjs.org/npm/-/npm-$pkgver.tgz'
    require(source_url_template.count('$pkgver') == 1
            and source_url_template.replace('$pkgver', archive_version) == URL,
            'fixed literal URL substitution mismatch')
    local_tokens = [line.strip() for line in source_text.splitlines()[1:-1] if line.strip()]
    require(local_tokens == ['dont-check-for-last-version.patch', 'npmrc'], 'static local-input declaration boundary mismatch')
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
    require(len(origin['literalChecksumRows']) == len(declared) == 3 and recorded == declared,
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
                                    'operation': 'Replace the one literal $pkgver token with retained literal 12.2.3; no shell evaluation.', 'shellEvaluated': False},
            'otherDeclaredInputsNotCollected': [{'filename': name, 'declaredSHA512': declared[name]}
                                                for name in declared if name != ARCHIVE_NAME],
            'otherDeclaredInputCount': 2, 'staticLocalInputCount': 2,
            'vendorPatchesApplied': False, 'buildInputCompletenessEstablished': False,
            'conditionalRecipeScopeEvaluated': False, 'shellEvaluated': False,
            'sourceGitRevisionAsserted': False, 'signatureVerificationPerformed': False}


def collect(plan, bindings, receipt, deadline):
    receipt['referenceAuthentication'] = authenticate_references(bindings)
    require(not OUTPUT.exists() and not OUTPUT.is_symlink(), 'one-run output path already exists')
    require(OUTPUT.parent.resolve() == OUTPUT.parent, 'owned output parent is a symlink')
    free = os.statvfs(OUTPUT.parent).f_bavail * os.statvfs(OUTPUT.parent).f_frsize
    require(free >= STORAGE_CAP + 64 * MIB, 'insufficient space for own fixed envelope and64MiB margin')
    OUTPUT.mkdir(mode=0o700)
    receipt['outputCreatedByThisInvocation'] = True
    write_json(OUTPUT / 'one-request-marker.json', {'startedUTC': receipt['startedUTC'],
               'url': URL, 'maximumRequests': 1, 'controllerCommit': receipt['controllerCommit']})
    write_json(OUTPUT / 'frozen-plan.json', plan)
    write_json(OUTPUT / 'reference-bindings.json', bindings)
    receipt['freeDiskBytesBefore'] = free
    raw = OUTPUT / 'response-body.bin'
    connection = http.client.HTTPSConnection('registry.npmjs.org', timeout=REQUEST_SECONDS,
                                            context=ssl.create_default_context())
    request_deadline = min(deadline, time.monotonic() + REQUEST_SECONDS)
    signal.setitimer(signal.ITIMER_REAL, max(0.001, request_deadline - time.monotonic()))
    try:
        receipt['requestCount'] = 1
        receipt['requestStartedUTC'] = utc()
        connection.request('GET', HTTP_PATH, headers={'Accept': 'application/gzip, application/octet-stream',
                           'Accept-Encoding': 'identity', 'User-Agent': 'Hanlin-Source-Custody/1', 'Connection': 'close'})
        response = connection.getresponse()
        headers = response.getheaders()
        require(sum(len(k) + len(v) + 4 for k, v in headers) <= 65536, 'HTTP header size exceeded')
        receipt['http'] = {'status': response.status, 'reason': response.reason,
                           'safeHeaders': [[k, v] for k, v in headers if k.lower() in SAFE_HEADERS],
                           'omittedHeaderNames': sorted({k for k, v in headers if k.lower() not in SAFE_HEADERS}),
                           'redirectsFollowed': 0, 'entityBytesOnlyNotHTTPFraming': True}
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
    require(sum(row['archivePath'] == 'package/LICENSE' for row in receipt['noticeFiles']) == 1,
            'exact original npm root LICENSE was not retained')
    receipt['expectedRootLicenseRetained'] = True
    receipt['sourceCustodyQualified'] = True
    receipt['status'] = 'ORIGINAL_NPM_REGISTRY_ARCHIVE_RECIPE_SHA512_VERIFIED'


def bind_retained_input():
    """Verify only the two fixed, read-only original files; never request a URL."""
    def stable_fields(value):
        return {'device': value.st_dev, 'inode': value.st_ino, 'mode': value.st_mode,
                'bytes': value.st_size, 'mtimeNS': value.st_mtime_ns, 'ctimeNS': value.st_ctime_ns}

    prior_policy = RETAINED_LOCAL_INSPECTION['priorReceipt']
    prior_path = Path(prior_policy['path'])
    require(prior_path.parent.resolve() == prior_path.parent, 'retained receipt parent is a symlink')
    prior_before = prior_path.lstat()
    require(stat.S_ISREG(prior_before.st_mode) and prior_before.st_size == prior_policy['bytes'],
            'retained receipt must be the exact fixed regular file')
    with prior_path.open('rb') as stream:
        prior_bytes = stream.read(prior_policy['bytes'] + 1)
    prior_after = prior_path.lstat()
    require(stable_fields(prior_before) == stable_fields(prior_after),
            'retained receipt metadata changed while reading')
    require(len(prior_bytes) == prior_policy['bytes'] and sha(prior_bytes) == prior_policy['sha256'],
            'retained receipt exact identity mismatch')
    prior = json.loads(prior_bytes)
    require(prior['controllerCommit'] == prior_policy['controllerCommit']
            and prior['controllerSHA256'] == prior_policy['controllerSHA256']
            and prior['planSHA256'] == prior_policy['planSHA256']
            and prior['unit'] == prior_policy['unit']
            and prior['status'] == 'FAILED'
            and prior['failure'] == RETAINED_LOCAL_INSPECTION['priorFailure']
            and prior['requestCount'] == 1
            and prior['recipeArchiveSHA512Verified'] is True
            and prior['sourceCustodyQualified'] is False,
            'retained original failure and verification chain mismatch')

    archive_policy = RETAINED_LOCAL_INSPECTION['archive']
    archive = Path(archive_policy['path'])
    require(archive.parent.resolve() == archive.parent, 'retained archive parent is a symlink')
    archive_before = archive.lstat()
    require(stat.S_ISREG(archive_before.st_mode)
            and archive_before.st_size == archive_policy['bytes']
            and archive_before.st_size <= COMPRESSED_CAP,
            'retained archive must be the exact fixed regular file within the original cap')
    identity = digest_file(archive)
    archive_after = archive.lstat()
    require(stable_fields(archive_before) == stable_fields(archive_after),
            'retained archive metadata changed while reading')
    expected_identity = {key: archive_policy[key] for key in ('bytes', 'sha256', 'sha512')}
    require(identity == expected_identity and identity['sha512'] == EXPECTED_SHA512,
            'retained archive whole-file identities or original recipe SHA512 mismatch')
    require(prior['receivedBodyIdentity'] == identity
            and prior['qualifiedArchive'] == dict(identity, filename=ARCHIVE_NAME, privatePath=str(archive)),
            'retained archive does not match the original failed receipt')
    return {'priorReceiptIdentity': {'bytes': len(prior_bytes), 'sha256': sha(prior_bytes)},
            'priorReceiptFileObservation': stable_fields(prior_after),
            'archiveIdentity': identity,
            'archiveFileObservation': stable_fields(archive_after)}


def collect_retained(plan, bindings, receipt, deadline):
    """Count filename-selected candidates in the fixed retained NPM archive; never accept custody."""
    receipt['referenceAuthentication'] = authenticate_references(bindings)
    binding_before = bind_retained_input()
    require(time.monotonic() <= deadline, 'campaign deadline exceeded before local inspection')
    require(not OUTPUT.exists() and not OUTPUT.is_symlink(), 'one-run output path already exists')
    require(OUTPUT.parent.resolve() == OUTPUT.parent, 'owned output parent is a symlink')
    free = os.statvfs(OUTPUT.parent).f_bavail * os.statvfs(OUTPUT.parent).f_frsize
    require(free >= STORAGE_CAP + 64 * MIB, 'insufficient space for own fixed envelope and64MiB margin')
    OUTPUT.mkdir(mode=0o700)
    receipt['outputCreatedByThisInvocation'] = True
    write_json(OUTPUT / 'one-local-count-census-marker.json',
               {'startedUTC': receipt['startedUTC'], 'operationMode': RETAINED_LOCAL_INSPECTION['mode'],
                'maximumRequests': 0, 'controllerCommit': receipt['controllerCommit'],
                'priorReceiptIdentity': binding_before['priorReceiptIdentity']})
    write_json(OUTPUT / 'frozen-plan.json', plan)
    write_json(OUTPUT / 'reference-bindings.json', bindings)
    receipt['freeDiskBytesBefore'] = free
    archive = Path(RETAINED_LOCAL_INSPECTION['archive']['path'])
    receipt['retainedInputBefore'] = binding_before
    receipt['priorAttemptStatusPreserved'] = 'FAILED'
    receipt['originalArchiveStorageDisposition'] = 'READ_ONLY_ORIGINAL_FILE_NOT_COPIED_OR_RENAMED'
    receipt['networkCollectorInvoked'] = False
    receipt['qualifiedArchive'] = dict(binding_before['archiveIdentity'],
                                       filename=ARCHIVE_NAME, privatePath=str(archive))
    receipt['recipeArchiveSHA512Verified'] = True
    inspect_archive(archive, receipt, count_candidates_only=True)
    require(time.monotonic() <= deadline, 'campaign deadline exceeded after local inspection')
    binding_after = bind_retained_input()
    require(binding_after == binding_before, 'retained original input identities changed during inspection')
    receipt['retainedInputAfter'] = binding_after
    receipt['retainedInputBeforeAfterIdentitiesEqual'] = True
    require(receipt['requestCount'] == 0 and receipt['redirectsFollowed'] == 0
            and receipt['retries'] == 0, 'local inspection must have zero requests, follows and retries')
    receipt['sourceCustodyQualified'] = False
    receipt['newCustodyRows'] = 0
    receipt['status'] = 'ORIGINAL_NPM_RETAINED_NOTICE_CANDIDATE_COUNT_DIAGNOSTIC_COMPLETE'


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--execute-authorized-once', action='store_true', required=True)
    parser.add_argument('--expected-commit', required=True)
    parser.add_argument('--expected-plan-sha256', required=True)
    args = parser.parse_args()
    started = time.monotonic()
    deadline = started + WORK_SECONDS
    closeout_deadline = started + TOTAL_SECONDS
    receipt = {'schema': 1, 'unit': 'UNIT7_NPM_RETAINED_NOTICE_CANDIDATE_COUNT_DIAGNOSTIC_MAC_R1', 'startedUTC': utc(),
               'controllerCommit': args.expected_commit, 'status': 'FAILED', 'requestCount': 0,
               'sourceCustodyQualified': False, 'newCustodyRows': 0, 'diagnosticComplete': False,
               'sourceVersion': ORIGINAL_VERSION,
               'sourceGitRevision': None, 'archiveGitRevisionAsserted': False,
               'productAcceptance': False, 'distributionAllowed': False, 'signatureVerified': False,
               'packageInstallations': 0, 'nativeExecutions': 0, 'archiveMembersExtracted': 0,
               'url': URL, 'maximumRequests': 0, 'maximumRedirects': 0,
               'operationMode': RETAINED_LOCAL_INSPECTION['mode'],
               'urlRole': 'ORIGINAL_RECIPE_PROVENANCE_NO_NEW_REQUEST',
               'redirectsFollowed': 0, 'retries': 0, 'substitutions': 0,
               'requestCountSemantics': 'Zero new GET attempts, redirects and retries; count-only diagnostic of the exact retained original archive.'}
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
        require(script == REPO / PREFIX / 'collect_source.py', 'unexpected controller path')
        for name in ('collect_source.py', 'plan.json', 'reference-bindings.json'):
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
        require(plan['retainedLocalInspection'] == RETAINED_LOCAL_INSPECTION
                and plan['noticeCandidateCountPolicy'] == NOTICE_CANDIDATE_COUNT_POLICY,
                'fixed retained-input or count-only policy mismatch')
        receipt['controllerSHA256'] = sha(script.read_bytes())
        receipt['planSHA256'] = sha(plan_bytes)
        receipt['pythonVersion'] = sys.version
        receipt['opensslVersion'] = ssl.OPENSSL_VERSION
        collect_retained(plan, bindings, receipt, deadline)
        require(time.monotonic() <= deadline, 'campaign deadline exceeded')
        receipt['diagnosticComplete'] = True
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
