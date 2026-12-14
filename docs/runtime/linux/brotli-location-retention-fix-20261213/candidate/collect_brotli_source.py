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


REPO = Path('/mnt/development/projects/hanlin-linux-brotli-gcp-source-ff770f81')
PREFIX = 'docs/runtime/linux/brotli-gcp-source-20261209'
OUTPUT = Path('/mnt/development/projects/hanlin-linux-brotli-archive-ff770f81-gcp-r1')
REFERENCE = '24aa7058009ff57c1d0363cb8846a91b1dff87ae'
LEDGER_REFERENCE = '4dbcbe5d5768fdf8b0b5c0458aa2e01fc280e2d5'
REF_PREFIX = 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/06-brotli-main/'
LEDGER_PATH = 'docs/runtime/linux/apk-runtime-sbom-20261208/source-recovery-ledger/result/source-coverage.json'
URL = 'https://github.com/google/brotli/archive/refs/tags/v1.2.1.tar.gz'
HTTP_PATH = '/google/brotli/archive/refs/tags/v1.2.1.tar.gz'
ARCHIVE_NAME = 'brotli-1.2.1.tar.gz'
ROOT_NAME = 'brotli-1.2.1'
ORIGINAL_VERSION = '1.2.1'
APORTS_REVISION = 'e3aa9d35acbcb4c1f595629ed44299f586ccca59'
EXPECTED_SHA512 = '460591287d428c8b5a8a2766b5b424d14501fcda12c7118b8f3cc4bfae44b90ac75ca156557f07b6e22542612724d904533e5f70019be07dbbb604c46f03ab69'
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
    'https://codeload.github.com/google/brotli/tar.gz/refs/tags/v1.2.1':
        '/google/brotli/tar.gz/refs/tags/v1.2.1',
}

SAFE_HEADERS = frozenset(['date', 'content-type', 'content-length', 'content-encoding',
                         'transfer-encoding', 'content-disposition', 'etag',
                         'last-modified', 'cache-control', 'retry-after',
                         'ratelimit-limit', 'ratelimit-remaining',
                         'ratelimit-reset', 'ratelimit-observed', 'x-request-id'])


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
    origin_rows = [row for row in ledger['originGroups'] if row['originPackage'] == 'brotli']
    require(len(origin_rows) == 1, 'one fixed original origin required')
    origin = origin_rows[0]
    require(origin['aportsCommitDeclared'] == APORTS_REVISION,
            'frozen original ledger identity mismatch')
    package_identity = {(row['name'], row['version'], row['architecture']) for row in origin['packages']}
    require(len(origin['packages']) == 1 and package_identity ==
            {('brotli-libs', '1.2.1-r0', 'aarch64')}, 'closed installed package identity mismatch')
    recipe = docs[REF_PREFIX + 'APKBUILD']
    api_bytes = docs[REF_PREFIX + 'response.body']
    api = json.loads(api_bytes)
    response = json.loads(docs[REF_PREFIX + 'response-receipt.json'])
    request = json.loads(docs[REF_PREFIX + 'request.json'])
    auth = json.loads(docs[REF_PREFIX + 'authenticated-source.json'])
    lexical = json.loads(docs[REF_PREFIX + 'lexical-declarations.json'])
    require(api['ref'] == api['commit_id'] == APORTS_REVISION, 'aports API revision mismatch')
    require(api['file_path'] == 'main/brotli/APKBUILD' and api['encoding'] == 'base64', 'wrong recipe API')
    require(base64.b64decode(api['content'], validate=True) == recipe, 'recipe API bytes mismatch')
    require(api['content_sha256'] == sha(recipe) and api['blob_id'] == git_blob(recipe)
            and api['size'] == len(recipe), 'recipe API content identity mismatch')
    require(response['httpStatus'] == 200 and response['responseBodyComplete'] is True
            and response['status'] == 'AUTHENTICATED_EXACT_RECIPE_CONTENT'
            and response['responseBodySHA256'] == sha(api_bytes)
            and response['decodedRecipeSHA256'] == sha(recipe)
            and response['decodedRecipeBytes'] == len(recipe), 'retained response binding mismatch')
    require(request['expectedAportsCommit'] == APORTS_REVISION
            and request['expectedPath'] == 'main/brotli/APKBUILD'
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
    for name, value in [('pkgname', 'brotli'), ('pkgver', '1.2.1'), ('pkgrel', '0')]:
        require(text.splitlines().count(name + '=' + value) == 1 and
                [d['literalValueIfUnambiguous'] for d in declarations if d['name'] == name] == [value],
                'ambiguous literal package identity declaration')
    literal_pkgname = 'brotli'
    literal_pkgver = '1.2.1'
    require(literal_pkgver == ORIGINAL_VERSION == '1.2.1',
            'fixed original source version mismatch')
    builddir_rows = [d for d in declarations if d['name'] == 'builddir']
    require(not builddir_rows and
            not any(line.lstrip().startswith('builddir=') for line in text.splitlines()),
            'unexpected explicit builddir; unobserved fixed root policy no longer applies')
    require(ROOT_NAME == 'brotli-1.2.1' and ARCHIVE_NAME == ROOT_NAME + '.tar.gz',
            'fixed unobserved archive-root policy mismatch')
    source_rows = [d for d in declarations if d['name'] == 'source']
    require(len(source_rows) == 1 and source_rows[0]['simpleLexicalCaptureComplete'] is True,
            'one complete retained initial source declaration required')
    source_text = source_rows[0]['rawAssignmentOrFirstLine']
    require(source_text == 'source="$pkgname-$pkgver.tar.gz::https://github.com/google/brotli/archive/refs/tags/v$pkgver.tar.gz\n\toptimize-mips.patch\n\tfix-lp64.patch\n\t"' and text.count(source_text) == 1,
            'complete original source declaration mismatch')
    source_token = '$pkgname-$pkgver.tar.gz::https://github.com/google/brotli/archive/refs/tags/v$pkgver.tar.gz'
    require(source_token.count('$pkgname') == 1
            and source_token.count('$pkgver') == 2
            and source_token.count('::') == 1,
            'fixed original aliased source token mismatch')
    fixed_token = source_token.replace('$pkgname', literal_pkgname).replace('$pkgver', literal_pkgver)
    require(fixed_token == ARCHIVE_NAME + '::' + URL,
            'fixed literal alias and original URL substitution mismatch')
    expected_checksums = {'brotli-1.2.1.tar.gz': '460591287d428c8b5a8a2766b5b424d14501fcda12c7118b8f3cc4bfae44b90ac75ca156557f07b6e22542612724d904533e5f70019be07dbbb604c46f03ab69', 'optimize-mips.patch': '73b1fc67d7680d9841d90be020d224b158bab047e0641d129ce3f9cafe0d39a375b803ace3b3e0e0dc94b982dc566367b2c1407c120edaa32ab8f3bdf83740d7', 'fix-lp64.patch': '6fa19d521a50ba473be2b2cd6b13c3f9b9b988420b51a515823bd61db1b5142b51d2043c394feb815ba3ddab6e6cdc7b9c49acfe6efab59a58714cf29532fe6d'}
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
    require(declared.get(ARCHIVE_NAME) == EXPECTED_SHA512 and declared == expected_checksums,
            'archive/other-input declaration boundary mismatch')
    return {'exactRecipeSHA256': sha(recipe), 'recipeGitBlobID': git_blob(recipe),
            'aportsRevision': APORTS_REVISION, 'sourceVersion': ORIGINAL_VERSION,
            'officialRecipeResponseSHA256': sha(api_bytes), 'referenceDocuments': len(docs),
            'installedPackagesInClosedLedger': origin['packages'],
            'literalSubstitution': {'pkgname': literal_pkgname, 'pkgver': literal_pkgver,
                                    'sourceToken': source_token, 'resultAliasedToken': fixed_token,
                                    'downloadAlias': ARCHIVE_NAME, 'resultURL': URL,
                                    'pkgnameOccurrences': 1, 'pkgverOccurrences': 2,
                                    'operation': 'Only the fixed literal pkgname=brotli and pkgver=1.2.1 substitutions in the one exact pinned alias/URL token; no shell evaluation, generic source resolver, URL normalization or alternate artifact.',
                                    'shellEvaluated': False},
            'otherDeclaredInputsNotCollected': [{'filename': name, 'declaredSHA512': declared[name]}
                                                for name in declared if name != ARCHIVE_NAME],
            'otherDeclaredInputCount': 2, 'staticLocalInputCount': 2,
            'fixedBuilddirDeclaration': None, 'explicitBuilddirAbsentInPinnedRecipe': True,
            'expectedArchiveRoot': ROOT_NAME, 'archiveRootObserved': False,
            'archiveRootPolicyKind': 'UNOBSERVED_FIXED_SOURCE_POLICY_CANDIDATE',
            'archiveRootPolicyMeaning': 'The pinned recipe has no explicit builddir. The fixed brotli-1.2.1 root is a separately authorized, unobserved root-policy hypothesis from the exact original repository/tag/version semantics; unchanged archive inspection must refuse any other root.',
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
                        hop['privateLocationValueOmittedForPrivacy'] = True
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
    receipt['status'] = 'ORIGINAL_BROTLI_RELEASE_ARCHIVE_RECIPE_SHA512_VERIFIED'


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--execute-authorized-once', action='store_true', required=True)
    parser.add_argument('--expected-commit', required=True)
    parser.add_argument('--expected-plan-sha256', required=True)
    args = parser.parse_args()
    started = time.monotonic()
    deadline = started + WORK_SECONDS
    closeout_deadline = started + TOTAL_SECONDS
    receipt = {'schema': 1, 'unit': 'UNIT7_BROTLI_ORIGINAL_RELEASE_ARCHIVE_GCP_R1', 'startedUTC': utc(),
               'controllerCommit': args.expected_commit, 'status': 'FAILED', 'requestCount': 0,
               'sourceCustodyQualified': False, 'sourceVersion': ORIGINAL_VERSION,
               'sourceGitRevision': None, 'archiveGitRevisionAsserted': False,
               'productAcceptance': False, 'distributionAllowed': False, 'signatureVerified': False,
               'packageInstallations': 0, 'nativeExecutions': 0, 'archiveMembersExtracted': 0,
               'url': URL, 'maximumRequests': MAX_GET_ATTEMPTS, 'maximumRedirects': MAX_REDIRECTS,
               'redirectsFollowed': 0, 'retries': 0, 'substitutions': 0,
               'requestCountSemantics': 'At most two GET attempts and one exact allowed 302 follow; one shared 120-second budget; server receipt is known only if a response arrives'}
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
        require(script == REPO / PREFIX / 'collect_brotli_source.py', 'unexpected controller path')
        for name in ('collect_brotli_source.py', 'plan.json', 'reference-bindings.json'):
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
