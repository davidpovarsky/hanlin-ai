#!/usr/bin/env python3
"""One explicitly authorized original source-custody request; never extracts files."""
import argparse
import base64
import datetime
import lzma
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


REPO = Path('/home/runner/work/hanlin-ai/hanlin-ai')
PREFIX = 'docs/runtime/linux/ca-certificates-source-ci-20261211'
OUTPUT = Path('/home/runner/work/hanlin-ai/hanlin-linux-ca-certificates-ci-execution-ff770f81-r1')
REFERENCE = '24aa7058009ff57c1d0363cb8846a91b1dff87ae'
LEDGER_REFERENCE = '4dbcbe5d5768fdf8b0b5c0458aa2e01fc280e2d5'
REF_PREFIX = 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/09-ca-certificates-main/'
LEDGER_PATH = 'docs/runtime/linux/apk-runtime-sbom-20261208/source-recovery-ledger/result/source-coverage.json'
URL = 'https://gitlab.alpinelinux.org/alpine/ca-certificates/-/archive/20261020/ca-certificates-20261020.tar.bz2'
HTTP_PATH = '/alpine/ca-certificates/-/archive/20261020/ca-certificates-20261020.tar.bz2'
ARCHIVE_NAME = 'ca-certificates-20261020.tar.bz2'
ROOT_NAME = 'ca-certificates-20261020'
ORIGINAL_VERSION = '20261020'
APORTS_REVISION = '1c5642bff0a86736a8ae3a78f13977867add64ff'
EXPECTED_SHA512 = 'd28eb01751b1a914ffb5d8cb99e662f0a35a95148c21dcf98de1ab3108b54db9714a99472d07715023867f4f76a21f2a79a2bc1c7e9876ce5167fdd865ad2dd7'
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
XZ_DECODER_MEMORY_CAP = 64 * MIB
XZ_CODEC_POLICY = {'allowedIntegrityChecks': ['CRC32', 'CRC64', 'SHA256'],
 'alternateCodecOrAutomaticFallback': False,
 'anyTrailingBytesAllowed': False,
 'checkNoneAllowed': False,
 'codecActualAndControls': 'NOT_RUN',
 'concatenatedStreamsAllowed': False,
 'decoder': 'lzma.LZMADecompressor',
 'decoderMemoryLimitBytes': 67108864,
 'decoderMemoryLimitIsProcessRSSQuota': False,
 'expandedOverflowProbeBytes': 1,
 'format': 'FORMAT_XZ',
 'inputChunkBytes': 65536,
 'integrityCheckMustBeSupportedByRuntime': True,
 'maximumCompressedBytes': 8388608,
 'maximumExpandedBytes': 67108864,
 'maximumOutputChunkBytes': 65536,
 'originalSignalsAndDeadlineEnvelopeUnchanged': True,
 'rawXZHeaderParser': False,
 'schemaVersion': 1,
 'singleStreamRequired': True,
 'truncationAllowed': False,
 'unknownOrUnsupportedChecksAllowed': False}
BZIP2_CODEC_POLICY = {'allowedHeaderBytes': ['BZh1', 'BZh2', 'BZh3', 'BZh4', 'BZh5', 'BZh6', 'BZh7', 'BZh8', 'BZh9'],
 'alternateCodecOrAutomaticFallback': False,
 'authorship': 'NEW_BZIP2_CODEC_IMPLEMENTATION_IN_ORIGINAL_COLLECTOR_INFRASTRUCTURE',
 'bufferedTrailingBytesAllowed': False,
 'codecActualAndControls': 'NOT_RUN',
 'compressedOverflowProbeBytes': 1,
 'concatenatedStreamsAllowed': False,
 'decoder': 'bz2.BZ2Decompressor',
 'decoderMemoryLimitBytes': None,
 'decoderMemoryLimitImplemented': False,
 'decoderWorkingMemoryQualification': 'The new BZh1..BZh9 gate corresponds to the BZIP2 '
                                      'format100000..900000-byte block range. Root-read primary '
                                      'libbzip2 documentation estimates normal decoder algorithm '
                                      'memory as100000+4*blockSize (approximately3.7MB at '
                                      'maximum). This is not a hard allocator limit, Python/native '
                                      'total-RSS guarantee, selected-runtime observation, OS '
                                      'quota, or inherited64MiB XZ memlimit. Independent source '
                                      'peer and separate runtime admission remain required.',
 'existingAuthenticationHTTPDeadlineTarPathLinkPaddingAndNoticeCodeChanged': False,
 'expandedOverflowProbeBytes': 1,
 'format': 'BZIP2',
 'hardProcessRAMQuotaImplemented': False,
 'integrity': 'Standard-library BZIP2 format/integrity checks must finish at EOF; not a '
              'cryptographic signature or distribution clearance.',
 'invalidFormatOrIntegrity': 'REFUSE',
 'marginBytesUnchanged': 67108864,
 'maximumCompressedBytesAccepted': 8388608,
 'maximumExpandedBytesAccepted': 67108864,
 'maximumInputChunkBytes': 65536,
 'maximumOutputChunkBytes': 65536,
 'maximumOwnedStorageBytesUnchanged': 100663296,
 'originalXZImplementationChanged': False,
 'packageEntryStatus': 'UNBOUND',
 'rootRAMForecastBytesUnchanged': 1073741824,
 'rootRetainedPrimaryDocumentation': {'headerBlockBytesMaximum': 900000,
                                      'headerBlockBytesMinimum': 100000,
                                      'libbzip2': 'https://sourceware.org/bzip2/manual/manual.html',
                                      'noInheritedXZMemlimit': True,
                                      'normalDecoderMemoryAlgorithmEstimate': '100000 + 4 * '
                                                                              'blockSize bytes; '
                                                                              'approximately3700000 '
                                                                              'at the maximum '
                                                                              'format block size',
                                      'notAPythonRSSGuaranteeOrOSQuota': True,
                                      'observationBasis': 'Root message; this author performed no '
                                                          'web call',
                                      'python': 'https://docs.python.org/3/library/bz2.html',
                                      'section': '2.5'},
 'schemaVersion': 1,
 'singleStreamRequired': True,
 'truncationAllowed': False,
 'unreadTrailingBytesAllowed': False}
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


def expand_fixed_bzip2(archive, expanded, receipt):
    """New BZIP2 boundary for this source POC; no archive member is extracted here."""
    # Keep this dependency local so the original XZ path has no new import requirement.
    import bz2

    observed = {'format': 'BZIP2', 'decoder': 'bz2.BZ2Decompressor',
                'decoderMemoryLimitBytes': None, 'decoderMemoryLimitImplemented': False,
                'headerLevel': None, 'compressedBytesRead': 0, 'expandedBytes': 0,
                'streamEOF': False, 'formatIntegrityCompleted': False,
                'singleStreamVerified': False, 'trailingDataCheckCompleted': False,
                'stage': 'DECODER_INITIALIZATION'}
    receipt['bzip2Codec'] = observed
    decoder = bz2.BZ2Decompressor()
    count, compressed = 0, 0
    with archive.open('rb') as raw:
        while not decoder.eof:
            if decoder.needs_input:
                # One byte beyond the accepted input limit can only cause refusal.
                data = raw.read(min(65536, COMPRESSED_CAP - compressed + 1))
                require(data, 'truncated BZIP2 stream before complete EOF')
                compressed += len(data)
                observed['compressedBytesRead'] = compressed
                require(compressed <= COMPRESSED_CAP, 'BZIP2 compressed input exceeds original cap')
                if observed['headerLevel'] is None:
                    observed['stage'] = 'FIXED_BZIP2_HEADER_CHECK'
                    require(len(data) >= 4 and data[:3] == b'BZh'
                            and data[3:4] in (b'1', b'2', b'3', b'4', b'5',
                                             b'6', b'7', b'8', b'9'),
                            'BZIP2 header is incomplete or outside BZh1 through BZh9')
                    observed['headerLevel'] = data[3] - ord('0')
            else:
                data = b''
            observed['stage'] = 'BOUNDED_BZIP2_DECODE'
            try:
                block = decoder.decompress(data, max_length=min(65536, EXPANDED_CAP - count + 1))
            except OSError as exc:
                raise Refusal('BZIP2 format or integrity check failed') from exc
            observed['streamEOF'] = decoder.eof
            require(count + len(block) <= EXPANDED_CAP, 'expanded bytes including headers exceed cap')
            if block:
                expanded.write(block)
                count += len(block)
                observed['expandedBytes'] = count
                if count % MIB < 65536:
                    storage_observation(expanded)
            require(data or block or decoder.eof or decoder.needs_input,
                    'BZIP2 decoder made no bounded progress')
        observed['stage'] = 'SINGLE_STREAM_TERMINATION_CHECK'
        require(decoder.eof, 'BZIP2 stream lacks complete EOF')
        observed['formatIntegrityCompleted'] = True
        require(decoder.unused_data == b'', 'concatenated BZIP2 stream or trailing compressed bytes refused')
        require(raw.read(1) == b'', 'unread trailing bytes after the single BZIP2 stream refused')
        observed['trailingDataCheckCompleted'] = True
        observed['singleStreamVerified'] = True
        observed['stage'] = 'COMPLETE'
    return count


def expand_fixed_xz(archive, expanded, receipt):
    """Decode exactly one bounded XZ stream; the original tar inspector handles the result."""
    allowed_checks = {lzma.CHECK_CRC32: 'CRC32', lzma.CHECK_CRC64: 'CRC64',
                      lzma.CHECK_SHA256: 'SHA256'}
    observed = {'format': 'FORMAT_XZ', 'decoderMemoryLimitBytes': XZ_DECODER_MEMORY_CAP,
                'compressedBytesRead': 0, 'expandedBytes': 0, 'streamEOF': False,
                'integrityCheckID': None, 'integrityCheckName': None,
                'integrityCheckSupported': False, 'singleStreamVerified': False,
                'trailingDataCheckCompleted': False, 'stage': 'DECODER_INITIALIZATION'}
    receipt['xzCodec'] = observed
    decoder = lzma.LZMADecompressor(format=lzma.FORMAT_XZ, memlimit=XZ_DECODER_MEMORY_CAP)
    count, compressed = 0, 0
    with archive.open('rb') as raw:
        while not decoder.eof:
            if decoder.needs_input:
                data = raw.read(65536)
                require(data, 'truncated XZ stream before complete EOF')
                compressed += len(data)
                observed['compressedBytesRead'] = compressed
                require(compressed <= COMPRESSED_CAP, 'XZ compressed input exceeds original cap')
            else:
                data = b''
            observed['stage'] = 'BOUNDED_XZ_DECODE'
            block = decoder.decompress(data, max_length=min(65536, EXPANDED_CAP - count + 1))
            check = decoder.check
            observed['integrityCheckID'] = check
            observed['streamEOF'] = decoder.eof
            if check != lzma.CHECK_UNKNOWN:
                require(check in allowed_checks, 'XZ integrity check is outside the fixed allowed set')
                observed['integrityCheckName'] = allowed_checks[check]
                observed['integrityCheckSupported'] = lzma.is_check_supported(check)
                require(observed['integrityCheckSupported'], 'XZ integrity check is unsupported by this runtime')
            require(not block or check in allowed_checks,
                    'XZ output arrived before an allowed integrity check was established')
            require(count + len(block) <= EXPANDED_CAP, 'expanded bytes including headers exceed cap')
            if block:
                expanded.write(block)
                count += len(block)
                observed['expandedBytes'] = count
                if count % MIB < 65536:
                    storage_observation(expanded)
            require(data or block or decoder.eof or decoder.needs_input, 'XZ decoder made no bounded progress')
        observed['stage'] = 'SINGLE_STREAM_TERMINATION_CHECK'
        require(decoder.eof and decoder.check in allowed_checks
                and lzma.is_check_supported(decoder.check),
                'XZ stream lacks supported integrity and complete EOF')
        require(decoder.unused_data == b'', 'concatenated XZ stream or trailing compressed bytes refused')
        require(raw.read(1) == b'', 'unread trailing bytes after the single XZ stream refused')
        observed['trailingDataCheckCompleted'] = True
        observed['singleStreamVerified'] = True
        observed['stage'] = 'COMPLETE'
    return count


def inspect_archive(archive, receipt):
    names, links, notices = set(), set(), []
    notice_total, inventory_bytes, logical_count = 0, 0, 0
    # The only expanded file is anonymous/temporary tar storage; no member is extracted.
    with tempfile.TemporaryFile(prefix='.unit5-expanded-', dir=OUTPUT) as expanded:
        count = expand_fixed_bzip2(archive, expanded, receipt)
        expanded.flush()
        receipt['expandedBytesIncludingHeadersAndPadding'] = count
        receipt['bzip2StreamIntegrityAndTerminationChecked'] = True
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
    origin_rows = [row for row in ledger['originGroups'] if row['originPackage'] == 'ca-certificates']
    require(len(origin_rows) == 1, 'one fixed original origin required')
    origin = origin_rows[0]
    require(origin['aportsCommitDeclared'] == APORTS_REVISION,
            'frozen original ledger identity mismatch')
    package_identity = {(row['name'], row['version'], row['architecture']) for row in origin['packages']}
    require(len(origin['packages']) == 2 and package_identity ==
            {('ca-certificates', '20261020-r0', 'aarch64'),
             ('ca-certificates-bundle', '20261020-r0', 'aarch64')},
            'closed installed package identity mismatch')
    recipe = docs[REF_PREFIX + 'APKBUILD']
    api_bytes = docs[REF_PREFIX + 'response.body']
    api = json.loads(api_bytes)
    response = json.loads(docs[REF_PREFIX + 'response-receipt.json'])
    request = json.loads(docs[REF_PREFIX + 'request.json'])
    auth = json.loads(docs[REF_PREFIX + 'authenticated-source.json'])
    lexical = json.loads(docs[REF_PREFIX + 'lexical-declarations.json'])
    require(api['ref'] == api['commit_id'] == APORTS_REVISION, 'aports API revision mismatch')
    require(api['file_path'] == 'main/ca-certificates/APKBUILD' and api['encoding'] == 'base64', 'wrong recipe API')
    require(base64.b64decode(api['content'], validate=True) == recipe, 'recipe API bytes mismatch')
    require(api['content_sha256'] == sha(recipe) and api['blob_id'] == git_blob(recipe)
            and api['size'] == len(recipe), 'recipe API content identity mismatch')
    require(response['httpStatus'] == 200 and response['responseBodyComplete'] is True
            and response['status'] == 'AUTHENTICATED_EXACT_RECIPE_CONTENT'
            and response['responseBodySHA256'] == sha(api_bytes)
            and response['decodedRecipeSHA256'] == sha(recipe)
            and response['decodedRecipeBytes'] == len(recipe), 'retained response binding mismatch')
    require(request['expectedAportsCommit'] == APORTS_REVISION
            and request['expectedPath'] == 'main/ca-certificates/APKBUILD'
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
    for name, value in [('pkgname', 'ca-certificates'), ('pkgver', '20261020'), ('pkgrel', '0')]:
        require(text.splitlines().count(name + '=' + value) == 1 and
                [d['literalValueIfUnambiguous'] for d in declarations if d['name'] == name] == [value],
                'ambiguous literal package identity declaration')
    literal_pkgver = '20261020'
    archive_version = literal_pkgver
    require(literal_pkgver == ORIGINAL_VERSION == '20261020', 'fixed original version mismatch')
    # No retained builddir exists. This is a fixed filename-derived fail-closed policy,
    # not a recipe builddir, observed root, or assertion of the release asset contents.
    require([d for d in declarations if d['name'] == 'builddir'] == []
            and not any(line.startswith('builddir=') for line in text.splitlines()),
            'unexpected retained builddir declaration')
    require(ROOT_NAME == 'ca-certificates-20261020' and ARCHIVE_NAME == ROOT_NAME + '.tar.bz2',
            'fixed filename-derived unobserved root policy mismatch')
    source_rows = [d for d in declarations if d['name'] == 'source']
    require(len(source_rows) == 1 and source_rows[0]['simpleLexicalCaptureComplete'] is True,
            'one complete retained initial source declaration required')
    source_text = source_rows[0]['rawAssignmentOrFirstLine']
    require(source_text == 'source="https://gitlab.alpinelinux.org/alpine/ca-certificates/-/archive/$pkgver/ca-certificates-$pkgver.tar.bz2\n\t"' and text.count(source_text) == 1,
            'exact original archive URL/source statement mismatch')
    source_url_template = 'https://gitlab.alpinelinux.org/alpine/ca-certificates/-/archive/$pkgver/ca-certificates-$pkgver.tar.bz2'
    require(source_url_template.count('$pkgver') == 2
            and source_url_template.replace('$pkgver', archive_version) == URL,
            'fixed literal URL substitution mismatch')
    source_continuation_tokens = [line.strip() for line in source_text.splitlines()[1:-1] if line.strip()]
    require(source_continuation_tokens == [],
            'complete unselected source-token boundary mismatch')
    local_tokens = source_continuation_tokens[0:]
    require(local_tokens == [], 'static local-input declaration boundary mismatch')
    expected_checksums = {'ca-certificates-20261020.tar.bz2': 'd28eb01751b1a914ffb5d8cb99e662f0a35a95148c21dcf98de1ab3108b54db9714a99472d07715023867f4f76a21f2a79a2bc1c7e9876ce5167fdd865ad2dd7'}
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
    require(len(origin['literalChecksumRows']) == len(declared) == 1 and recorded == declared,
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
                                    'operation': 'Exactly two fixed pkgver substitutions in the complete original ca-certificates source URL token; no generic resolver or shell evaluation.', 'shellEvaluated': False},
            'otherDeclaredInputsNotCollected': [{'filename': name, 'declaredSHA512': declared[name]}
                                                for name in declared if name != ARCHIVE_NAME],
            'otherDeclaredInputCount': 0, 'staticLocalInputCount': 0,
            'fixedBuilddirDeclaration': None, 'recipeBuilddirDeclared': False,
            'expectedRootPolicyBasis': 'EXACT_FILENAME_DERIVED_EXPECTATION',
            'expectedArchiveRoot': ROOT_NAME, 'archiveRootObserved': False,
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
    connection = http.client.HTTPSConnection('gitlab.alpinelinux.org', timeout=REQUEST_SECONDS,
                                            context=ssl.create_default_context())
    request_deadline = min(deadline, time.monotonic() + REQUEST_SECONDS)
    signal.setitimer(signal.ITIMER_REAL, max(0.001, request_deadline - time.monotonic()))
    try:
        receipt['requestCount'] = 1
        receipt['requestStartedUTC'] = utc()
        connection.request('GET', HTTP_PATH, headers={'Accept': 'application/x-bzip2, application/octet-stream',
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
    receipt['sourceCustodyQualified'] = True
    receipt['status'] = 'ORIGINAL_CA_CERTIFICATES_SOURCE_ARCHIVE_RECIPE_SHA512_VERIFIED'


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--execute-authorized-once', action='store_true', required=True)
    parser.add_argument('--expected-commit', required=True)
    parser.add_argument('--expected-plan-sha256', required=True)
    args = parser.parse_args()
    started = time.monotonic()
    deadline = started + WORK_SECONDS
    closeout_deadline = started + TOTAL_SECONDS
    receipt = {'schema': 1, 'unit': 'UNIT7_CA_CERTIFICATES_ORIGINAL_BZIP2_SOURCE_ARCHIVE_HOSTED_R1', 'startedUTC': utc(),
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
        require(script == REPO / PREFIX / 'collect_ca_certificates_source.py', 'unexpected controller path')
        for name in ('collect_ca_certificates_source.py', 'plan.json', 'reference-bindings.json'):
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
        require(plan['bzip2CodecPolicy'] == BZIP2_CODEC_POLICY
                and XZ_DECODER_MEMORY_CAP == 64 * MIB,
                'fixed BZIP2 codec policy mismatch')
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
