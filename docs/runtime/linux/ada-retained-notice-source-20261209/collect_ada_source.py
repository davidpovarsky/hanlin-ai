#!/usr/bin/env python3
"""One authorized custody operation; at most two fixed GETs, no extracted members."""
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


REPO = Path('/Users/m1/builds/hanlin-linux-ada-retained-notice-source-ff770f81')
PREFIX = 'docs/runtime/linux/ada-retained-notice-source-20261209'
OUTPUT = Path('/Users/m1/builds/hanlin-linux-ada-retained-notice-execution-ff770f81-r1')
REFERENCE = '24aa7058009ff57c1d0363cb8846a91b1dff87ae'
LEDGER_REFERENCE = '4dbcbe5d5768fdf8b0b5c0458aa2e01fc280e2d5'
REF_PREFIX = 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/01-ada-main/'
LEDGER_PATH = 'docs/runtime/linux/apk-runtime-sbom-20261208/source-recovery-ledger/result/source-coverage.json'
URL = 'https://github.com/ada-url/ada/archive/v4.1.1/ada-4.1.1.tar.gz'
HTTP_PATH = '/ada-url/ada/archive/v4.1.1/ada-4.1.1.tar.gz'
ARCHIVE_NAME = 'ada-4.1.1.tar.gz'
ROOT_NAME = 'ada-4.1.1'
ORIGINAL_VERSION = '4.1.1'
APORTS_REVISION = '77a44f3806414a82f5ade93b4541a61572c4dccb'
EXPECTED_SHA512 = 'a755608c8f4be9116365ee73e1154139c5fd93e441310ace19a5974b2f7a6b9923206fa686f9a9a9c9759fbf2b5b726f08bd8bf8606cb076c7ba335672176538'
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
MAX_GET_ATTEMPTS = 2
MAX_REDIRECTS = 1
LOCATION_CAP = 8192
REDIRECT_TARGETS = {
    'https://codeload.github.com/ada-url/ada/tar.gz/refs/tags/v4.1.1':
        '/ada-url/ada/tar.gz/refs/tags/v4.1.1',
}

SAFE_HEADERS = frozenset(['date', 'content-type', 'content-length', 'content-encoding',
                         'transfer-encoding', 'content-disposition', 'etag',
                         'last-modified', 'cache-control', 'retry-after',
                         'ratelimit-limit', 'ratelimit-remaining',
                         'ratelimit-reset', 'ratelimit-observed', 'x-request-id'])


RETAINED_LOCAL_INSPECTION = {'mode': 'SINGLE_FIXED_RETAINED_ARCHIVE_LOCAL_NOTICE_INSPECTION', 'priorReceipt': {'path': '/Users/m1/builds/hanlin-linux-ada-mac-execution-ff770f81-r1/receipt.json', 'bytes': 7562, 'sha256': '434e6a8111ae483aecf29f72123eff9fe7ddca61b36a0a7472bcce4ae865d2c7', 'controllerCommit': '1f30468252461d3b233dd2ecc66a44902c63eeb1', 'controllerSHA256': '9fdca0135c436419100a07270a10bef84e0b809a0d5cdfac1512fce4296709fc', 'planSHA256': '9b8937a778bafe973fba8ecc74a11eb4e693d542e971f4509dd418c35c22bef8', 'unit': 'UNIT7_ADA_ORIGINAL_RELEASE_ARCHIVE_MAC_R1'}, 'priorFailure': {'type': 'Refusal', 'message': 'no original notice/header candidates found in qualified release archive'}, 'archive': {'path': '/Users/m1/builds/hanlin-linux-ada-mac-execution-ff770f81-r1/ada-4.1.1.tar.gz', 'filename': 'ada-4.1.1.tar.gz', 'bytes': 624569, 'sha256': 'ed818cfe260ec063e1f1d93fdafca4d158162ba515369bef085adc366a03a41c', 'sha512': 'a755608c8f4be9116365ee73e1154139c5fd93e441310ace19a5974b2f7a6b9923206fa686f9a9a9c9759fbf2b5b726f08bd8bf8606cb076c7ba335672176538'}, 'fixedRootNotices': [{'archivePath': 'ada-4.1.1/LICENSE-APACHE', 'bytes': 11342, 'sha256': '508d4676d4083e874df706f302d9d42e5e7f9aed3f5a7ea614dc6d2b2252a22f'}, {'archivePath': 'ada-4.1.1/LICENSE-MIT', 'bytes': 1071, 'sha256': 'af0d7d2cef91fc243cf4ad98570b03d1f26f5e0227cad0f5f4a7376e2feb3160'}], 'maximumNewGETAttempts': 0, 'maximumNewRedirects': 0, 'maximumRetries': 0, 'readOnlyOriginalInput': True, 'copyOrRenameOriginalArchive': False, 'originalFailureRemainsUnmodified': True, 'legalClearance': False}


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
                                     or name == ROOT_NAME + '/README'
                                     or name in ('ada-4.1.1/LICENSE-APACHE', 'ada-4.1.1/LICENSE-MIT'))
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
                        'noticeSelectionScope': 'Original LICENSE/COPYING/NOTICE/COPYRIGHT basenames and root README plus exactly ada-4.1.1/LICENSE-APACHE and ada-4.1.1/LICENSE-MIT; candidate text, not legal clearance',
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
    origin_rows = [row for row in ledger['originGroups'] if row['originPackage'] == 'ada']
    require(len(origin_rows) == 1, 'one fixed original origin required')
    origin = origin_rows[0]
    require(origin['aportsCommitDeclared'] == APORTS_REVISION,
            'frozen original ledger identity mismatch')
    package_identity = {(row['name'], row['version'], row['architecture']) for row in origin['packages']}
    require(len(origin['packages']) == 1 and package_identity ==
            {('ada-libs', '4.1.1-r0', 'aarch64')}, 'closed installed package identity mismatch')
    recipe = docs[REF_PREFIX + 'APKBUILD']
    api_bytes = docs[REF_PREFIX + 'response.body']
    api = json.loads(api_bytes)
    response = json.loads(docs[REF_PREFIX + 'response-receipt.json'])
    request = json.loads(docs[REF_PREFIX + 'request.json'])
    auth = json.loads(docs[REF_PREFIX + 'authenticated-source.json'])
    lexical = json.loads(docs[REF_PREFIX + 'lexical-declarations.json'])
    require(api['ref'] == api['commit_id'] == APORTS_REVISION, 'aports API revision mismatch')
    require(api['file_path'] == 'main/ada/APKBUILD' and api['encoding'] == 'base64', 'wrong recipe API')
    require(base64.b64decode(api['content'], validate=True) == recipe, 'recipe API bytes mismatch')
    require(api['content_sha256'] == sha(recipe) and api['blob_id'] == git_blob(recipe)
            and api['size'] == len(recipe), 'recipe API content identity mismatch')
    require(response['httpStatus'] == 200 and response['responseBodyComplete'] is True
            and response['status'] == 'AUTHENTICATED_EXACT_RECIPE_CONTENT'
            and response['responseBodySHA256'] == sha(api_bytes)
            and response['decodedRecipeSHA256'] == sha(recipe)
            and response['decodedRecipeBytes'] == len(recipe), 'retained response binding mismatch')
    require(request['expectedAportsCommit'] == APORTS_REVISION
            and request['expectedPath'] == 'main/ada/APKBUILD'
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
    for name, value in [('pkgname', 'ada'), ('pkgver', '4.1.1'), ('pkgrel', '0')]:
        require(text.splitlines().count(name + '=' + value) == 1 and
                [d['literalValueIfUnambiguous'] for d in declarations if d['name'] == name] == [value],
                'ambiguous literal package identity declaration')
    literal_pkgver = '4.1.1'
    archive_version = literal_pkgver
    require(literal_pkgver == ORIGINAL_VERSION == '4.1.1',
            'fixed original source version mismatch')
    builddir_rows = [d for d in declarations if d['name'] == 'builddir']
    require(not builddir_rows and
            not any(line.lstrip().startswith('builddir=') for line in text.splitlines()),
            'unexpected explicit builddir; unobserved fixed root policy no longer applies')
    require(ROOT_NAME == 'ada-4.1.1' and ARCHIVE_NAME == ROOT_NAME + '.tar.gz',
            'fixed unobserved archive-root policy mismatch')
    source_rows = [d for d in declarations if d['name'] == 'source']
    require(len(source_rows) == 1 and source_rows[0]['simpleLexicalCaptureComplete'] is True,
            'one complete retained initial source declaration required')
    source_text = source_rows[0]['rawAssignmentOrFirstLine']
    require(source_text == 'source="https://github.com/ada-url/ada/archive/v$pkgver/ada-$pkgver.tar.gz\n\tuse-any-simdjson-version.patch\n\t"' and text.count(source_text) == 1,
            'exact original archive URL/source statement mismatch')
    source_url_template = 'https://github.com/ada-url/ada/archive/v$pkgver/ada-$pkgver.tar.gz'
    require(source_url_template.count('$pkgver') == 2
            and source_url_template.replace('$pkgver', archive_version) == URL,
            'fixed literal URL substitution mismatch')
    local_tokens = [line.strip() for line in source_text.splitlines()[1:-1] if line.strip()]
    require(local_tokens == ['use-any-simdjson-version.patch'],
            'static local-input declaration boundary mismatch')
    expected_checksums = {'ada-4.1.1.tar.gz': 'a755608c8f4be9116365ee73e1154139c5fd93e441310ace19a5974b2f7a6b9923206fa686f9a9a9c9759fbf2b5b726f08bd8bf8606cb076c7ba335672176538', 'use-any-simdjson-version.patch': 'fe62c9a1e79be553ef40c59f74aba8f226464cd138efe83fb6a23b553bea9a2a4a9d64ed2d63988673d72de379634b16f1e2bb182d7eceaee3f8a4947902d5b0'}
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
    require(declared.get(ARCHIVE_NAME) == EXPECTED_SHA512 and declared == expected_checksums,
            'archive/other-input declaration boundary mismatch')
    return {'exactRecipeSHA256': sha(recipe), 'recipeGitBlobID': git_blob(recipe),
            'aportsRevision': APORTS_REVISION, 'sourceVersion': ORIGINAL_VERSION,
            'officialRecipeResponseSHA256': sha(api_bytes), 'referenceDocuments': len(docs),
            'installedPackagesInClosedLedger': origin['packages'],
            'literalSubstitution': {'pkgver': literal_pkgver, 'archiveVersion': archive_version,
                                    'sourceURLTemplate': source_url_template, 'resultURL': URL,
                                    'operation': 'Replace exactly two occurrences of the one fixed literal pkgver=4.1.1 in the complete pinned original URL token. No shell evaluation or dynamic source resolver.',
                                    'shellEvaluated': False},
            'otherDeclaredInputsNotCollected': [{'filename': name, 'declaredSHA512': declared[name]}
                                                for name in declared if name != ARCHIVE_NAME],
            'otherDeclaredInputCount': 1, 'staticLocalInputCount': 1,
            'fixedBuilddirDeclaration': None, 'explicitBuilddirAbsentInPinnedRecipe': True,
            'expectedArchiveRoot': ROOT_NAME, 'archiveRootObserved': False,
            'archiveRootPolicyKind': 'UNOBSERVED_FIXED_SOURCE_POLICY_CANDIDATE',
            'archiveRootPolicyMeaning': 'The pinned recipe has no explicit builddir. The fixed ada-4.1.1 root is an unobserved source-policy hypothesis; unchanged archive inspection must refuse any other root.',
            'otherInputsNotCollectedMeansThisProfileOnly': True,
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
               'url': URL, 'maximumRequests': MAX_GET_ATTEMPTS, 'controllerCommit': receipt['controllerCommit']})
    write_json(OUTPUT / 'frozen-plan.json', plan)
    write_json(OUTPUT / 'reference-bindings.json', bindings)
    receipt['freeDiskBytesBefore'] = free
    raw = OUTPUT / 'response-body.bin'
    request_deadline = min(deadline, time.monotonic() + REQUEST_SECONDS)
    hops = []
    connection = None
    request_host, request_path, request_url = 'github.com', HTTP_PATH, URL
    receipt['redirectsFollowed'] = 0
    receipt['maximumRedirects'] = MAX_REDIRECTS
    signal.setitimer(signal.ITIMER_REAL, max(0.001, request_deadline - time.monotonic()))
    try:
        for hop_index in range(MAX_GET_ATTEMPTS):
            require(time.monotonic() < request_deadline, 'shared transport deadline exceeded')
            hop_started = time.monotonic()
            hop = {'index': hop_index, 'requestStartedUTC': utc(),
                   'requestURLSHA256': sha(request_url.encode('ascii')),
                   'decision': 'REQUEST_STARTED', 'responseReceived': False}
            hops.append(hop)
            receipt['requestCount'] = hop_index + 1
            receipt['redirectsFollowed'] = hop_index
            if hop_index == 0:
                receipt['requestStartedUTC'] = hop['requestStartedUTC']
            try:
                connection = http.client.HTTPSConnection(
                    request_host, timeout=max(0.001, request_deadline - time.monotonic()),
                    context=ssl.create_default_context())
                connection.request('GET', request_path, headers={
                    'Accept': 'application/gzip, application/octet-stream',
                    'Accept-Encoding': 'identity', 'User-Agent': 'Hanlin-Source-Custody/1',
                    'Connection': 'close'})
                response = connection.getresponse()
                hop.update({'status': response.status, 'responseReceived': True,
                            'responseReceivedUTC': utc(), 'decision': 'RESPONSE_RECEIVED'})
                require(time.monotonic() < request_deadline, 'shared transport deadline exceeded')
                headers = response.getheaders()
                require(sum(len(k) + len(v) + 4 for k, v in headers) <= 65536,
                        'HTTP header size exceeded')
                hop['headersSHA256'] = sha(json.dumps(headers, ensure_ascii=True,
                                                      separators=(',', ':')).encode())
                locations = [v for k, v in headers if k.lower() == 'location']
                hop['locationFieldCount'] = len(locations)
                hop['locationFieldIdentities'] = [
                    {'bytes': len(value.encode('utf-8')), 'sha256': sha(value.encode('utf-8'))}
                    for value in locations]
                if len(locations) == 1:
                    location_bytes = locations[0].encode('utf-8')
                    hop['locationBytes'] = len(location_bytes)
                    hop['locationSHA256'] = sha(location_bytes)
                    if len(location_bytes) <= LOCATION_CAP:
                        hop['privateLocationValue'] = locations[0]
                    else:
                        hop['privateLocationValueOmittedAboveCap'] = True
                receipt['http'] = {
                    'status': response.status, 'reason': response.reason,
                    'safeHeaders': [[k, v] for k, v in headers if k.lower() in SAFE_HEADERS],
                    'omittedHeaderNames': sorted({k for k, v in headers if k.lower() not in SAFE_HEADERS}),
                    'redirectsFollowed': receipt['redirectsFollowed'],
                    'entityBytesOnlyNotHTTPFraming': True}
                lengths = [v for k, v in headers if k.lower() == 'content-length']
                require(len(lengths) <= 1, 'ambiguous HTTP content length')
                length = int(lengths[0]) if lengths else None
                if response.status == 302:
                    hop['decision'] = 'REFUSE_REDIRECT_BUDGET'
                    require(hop_index == 0 and receipt['redirectsFollowed'] < MAX_REDIRECTS,
                            'second redirect refused')
                    hop['decision'] = 'REFUSE_LOCATION_FIELD_COUNT'
                    require(len(locations) == 1, 'redirect requires exactly one Location field')
                    location = locations[0]
                    hop['decision'] = 'REFUSE_LOCATION_VALUE'
                    require(bool(location) and location.isascii(), 'Location must be nonempty ASCII')
                    require(len(location.encode('ascii')) <= LOCATION_CAP, 'Location exceeds fixed cap')
                    require(location in REDIRECT_TARGETS, 'Location is outside the exact fixed policy')
                    require(time.monotonic() < request_deadline, 'shared transport deadline exceeded')
                    request_host, request_path, request_url = (
                        'codeload.github.com', REDIRECT_TARGETS[location], location)
                    hop['decision'] = 'ALLOW_EXACT_LOCATION_FOR_NEXT_ATTEMPT'
                    hop['redirectBodyDisposition'] = 'NOT_READ'
                    continue
                if response.status != 200:
                    hop['decision'] = 'REFUSE_HTTP_STATUS'
                    with raw.open('xb') as stream:
                        stream.write(response.read(65536))
                    receipt['errorBodyIsBoundedPrefix'] = length is None or raw.stat().st_size < length
                    require(time.monotonic() < request_deadline, 'shared transport deadline exceeded')
                    raise Refusal('HTTP status refused without retry: ' + str(response.status))
                hop['decision'] = 'FINAL_HTTP200_STREAM'
                require(length is None or 0 < length <= COMPRESSED_CAP, 'HTTP archive length outside cap')
                encodings = [v.lower().strip() for k, v in headers if k.lower() == 'content-encoding']
                require(not encodings or encodings == ['identity'], 'unexpected HTTP content encoding')
                count = 0
                with raw.open('xb') as stream:
                    while True:
                        require(time.monotonic() < request_deadline, 'shared transport deadline exceeded')
                        if count == COMPRESSED_CAP:
                            require(length == count, 'compressed cap reached without exact declared completion')
                            break
                        block = response.read(min(65536, COMPRESSED_CAP - count))
                        if block:
                            stream.write(block)
                            count += len(block)
                        require(time.monotonic() < request_deadline, 'shared transport deadline exceeded')
                        if not block:
                            break
                        if count % MIB < 65536:
                            storage_observation()
                require(count > 0 and (length is None or count == length), 'incomplete HTTP archive body')
                receipt['responseBodyComplete'] = True
                receipt['requestFinishedUTC'] = utc()
                hop['decision'] = 'FINAL_HTTP200_BODY_COMPLETE'
                hop['retainedBodyBytes'] = count
                break
            except BaseException as exc:
                hop['failureType'] = type(exc).__name__
                raise
            finally:
                try:
                    if connection is not None:
                        connection.close()
                finally:
                    connection = None
                    hop['finishedUTC'] = utc()
                    hop['elapsedSeconds'] = time.monotonic() - hop_started
        require(receipt.get('responseBodyComplete') is True, 'fixed GET attempt budget exhausted')
    finally:
        if connection is not None:
            connection.close()
        signal.setitimer(signal.ITIMER_REAL, max(0.001, deadline - time.monotonic()))
        trace = {'schema': 1, 'privateOnly': True, 'initialRecipeURLUnchanged': True,
                 'maximumGETAttempts': MAX_GET_ATTEMPTS, 'maximumRedirects': MAX_REDIRECTS,
                 'sharedTransportSeconds': REQUEST_SECONDS, 'maximumLocationBytes': LOCATION_CAP,
                 'requestCount': receipt['requestCount'],
                 'redirectsFollowed': receipt['redirectsFollowed'],
                 'locationValuesAreObservedOnlyInThisNewOperation': True,
                 'priorLocationValueInferred': False, 'hops': hops}
        receipt['httpHopTraceIdentity'] = dict(
            write_json(OUTPUT / 'http-hop-trace.private.json', trace),
            logicalName='http-hop-trace.private.json', privateOnly=True)
        summary_keys = ('index', 'requestStartedUTC', 'responseReceivedUTC', 'finishedUTC',
                        'elapsedSeconds', 'status', 'responseReceived', 'decision', 'failureType',
                        'requestURLSHA256', 'headersSHA256', 'locationFieldCount',
                        'locationBytes', 'locationSHA256', 'retainedBodyBytes')
        receipt['httpHopSummaries'] = [{key: hop[key] for key in summary_keys if key in hop}
                                       for hop in hops]
    identity = digest_file(raw)
    receipt['receivedBodyIdentity'] = identity
    require(identity['sha512'] == EXPECTED_SHA512, 'exact APKBUILD SHA512 mismatch; bytes retained')
    archive = OUTPUT / ARCHIVE_NAME
    raw.rename(archive)
    receipt['qualifiedArchive'] = dict(identity, filename=ARCHIVE_NAME, privatePath=str(archive))
    receipt['recipeArchiveSHA512Verified'] = True
    inspect_archive(archive, receipt)
    receipt['sourceCustodyQualified'] = True
    receipt['status'] = 'ORIGINAL_ADA_RELEASE_ARCHIVE_RECIPE_SHA512_VERIFIED'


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
            and prior['requestCount'] == 2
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
    """Inspect the one fixed original archive locally; the network collector is not called."""
    receipt['referenceAuthentication'] = authenticate_references(bindings)
    binding_before = bind_retained_input()
    require(time.monotonic() <= deadline, 'campaign deadline exceeded before local inspection')
    require(not OUTPUT.exists() and not OUTPUT.is_symlink(), 'one-run output path already exists')
    require(OUTPUT.parent.resolve() == OUTPUT.parent, 'owned output parent is a symlink')
    free = os.statvfs(OUTPUT.parent).f_bavail * os.statvfs(OUTPUT.parent).f_frsize
    require(free >= STORAGE_CAP + 64 * MIB, 'insufficient space for own fixed envelope and64MiB margin')
    OUTPUT.mkdir(mode=0o700)
    receipt['outputCreatedByThisInvocation'] = True
    write_json(OUTPUT / 'one-local-inspection-marker.json',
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
    inspect_archive(archive, receipt)
    selected = [{key: row[key] for key in ('archivePath', 'bytes', 'sha256')}
                for row in receipt['noticeFiles']]
    require(selected == RETAINED_LOCAL_INSPECTION['fixedRootNotices'],
            'fixed root notice identities or order mismatch')
    require(time.monotonic() <= deadline, 'campaign deadline exceeded after local inspection')
    binding_after = bind_retained_input()
    require(binding_after == binding_before, 'retained original input identities changed during inspection')
    receipt['retainedInputAfter'] = binding_after
    receipt['retainedInputBeforeAfterIdentitiesEqual'] = True
    require(receipt['requestCount'] == 0 and receipt['redirectsFollowed'] == 0
            and receipt['retries'] == 0, 'local inspection must have zero requests, follows and retries')
    receipt['sourceCustodyQualified'] = True
    receipt['status'] = 'ORIGINAL_ADA_RETAINED_ARCHIVE_FIXED_NOTICE_INSPECTION_VERIFIED'


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--execute-authorized-once', action='store_true', required=True)
    parser.add_argument('--expected-commit', required=True)
    parser.add_argument('--expected-plan-sha256', required=True)
    args = parser.parse_args()
    started = time.monotonic()
    deadline = started + WORK_SECONDS
    closeout_deadline = started + TOTAL_SECONDS
    receipt = {'schema': 1, 'unit': 'UNIT7_ADA_RETAINED_ARCHIVE_FIXED_NOTICE_INSPECTION_MAC_R1', 'startedUTC': utc(),
               'controllerCommit': args.expected_commit, 'status': 'FAILED', 'requestCount': 0,
               'sourceCustodyQualified': False, 'sourceVersion': ORIGINAL_VERSION,
               'sourceGitRevision': None, 'archiveGitRevisionAsserted': False,
               'productAcceptance': False, 'distributionAllowed': False, 'signatureVerified': False,
               'packageInstallations': 0, 'nativeExecutions': 0, 'archiveMembersExtracted': 0,
               'url': URL, 'maximumRequests': 0, 'maximumRedirects': 0,
               'operationMode': RETAINED_LOCAL_INSPECTION['mode'],
               'urlRole': 'ORIGINAL_RECIPE_PROVENANCE_NO_NEW_REQUEST',
               'redirectsFollowed': 0, 'retries': 0, 'substitutions': 0,
               'requestCountSemantics': 'Zero new GET attempts, redirects and retries. One local inspection of the fixed retained original archive after receipt and whole-file identity verification.'}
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
        require(script == REPO / PREFIX / 'collect_ada_source.py', 'unexpected controller path')
        for name in ('collect_ada_source.py', 'plan.json', 'reference-bindings.json'):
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
        require(plan['redirectPolicy']['initialURL'] == URL
                and plan['redirectPolicy']['allowedRedirectStatus'] == 302
                and plan['redirectPolicy']['maximumGETAttempts'] == MAX_GET_ATTEMPTS
                and plan['redirectPolicy']['maximumRedirects'] == MAX_REDIRECTS
                and plan['redirectPolicy']['maximumLocationBytes'] == LOCATION_CAP
                and plan['redirectPolicy']['sharedTransportSeconds'] == REQUEST_SECONDS
                and plan['redirectPolicy']['allowedNextLocations'] == list(REDIRECT_TARGETS),
                'fixed redirect plan mismatch')
        require(plan['retainedLocalInspection'] == RETAINED_LOCAL_INSPECTION,
                'fixed retained-input mode policy mismatch')
        receipt['controllerSHA256'] = sha(script.read_bytes())
        receipt['planSHA256'] = sha(plan_bytes)
        receipt['pythonVersion'] = sys.version
        receipt['opensslVersion'] = ssl.OPENSSL_VERSION
        collect_retained(plan, bindings, receipt, deadline)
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
