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


REPO = Path('/Users/m1/builds/hanlin-linux-ci-controls-ff770f81')
PREFIX = 'docs/runtime/linux/apk-tools-source-unit3-20261208'
OUTPUT = Path('/Users/m1/builds/hanlin-linux-apk-tools-source-ff770f81-r1')
REFERENCE = 'fe523a7b137c0f84faa3c6e42e0fc3b23a4220a4'
REF_PREFIX = 'docs/runtime/linux/functional-compatibility-source-20261208/cli-references/'
URL = 'https://gitlab.alpinelinux.org/alpine/apk-tools/-/archive/v3.0.11/apk-tools-v3.0.11.tar.gz'
HTTP_PATH = '/alpine/apk-tools/-/archive/v3.0.11/apk-tools-v3.0.11.tar.gz'
ARCHIVE_NAME = 'apk-tools-v3.0.11.tar.gz'
ROOT_NAME = 'apk-tools-v3.0.11'
ORIGINAL_REVISION = '06d2fcf249ff45257f695d422c00aca108c4fb23'
APORTS_REVISION = '2352a603e541c6c9f08c6099c8c101178779fb7d'
EXPECTED_SHA512 = '2da8d8057f88363665732ec8091bb76fc4d6f032a1b9d8931e9c9cb18ea447da5ae9be88dfc2be1654639c897b3d5578d4eabdcf4e26baf72f3146798786b99b'
MIB = 1024 * 1024
COMPRESSED_CAP = 32 * MIB
EXPANDED_CAP = 128 * MIB
STORAGE_CAP = 192 * MIB
METADATA_CAP = 8 * MIB
NOTICE_CAP = 4 * MIB
NOTICE_FILE_CAP = 256 * 1024
MAX_MEMBERS = 20000
MAX_NOTICE_FILES = 32
TOTAL_SECONDS = 600
WORK_SECONDS = 570
REQUEST_SECONDS = 120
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


def inspect_archive(archive, expected_members, receipt):
    expected = {r['memberPath']: r for r in expected_members}
    require(len(expected) == len(expected_members) == 21, 'reference member set changed')
    names, links, matched, notices = set(), set(), set(), []
    notice_total, inventory_bytes, logical_count = 0, 0, 0
    # The only expanded file is anonymous/temporary tar storage; no member is extracted.
    with tempfile.TemporaryFile(prefix='.unit3-expanded-', dir=OUTPUT) as expanded:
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
                        is_notice = any(basename == p or basename.startswith(p + '.')
                                        for p in ('LICENSE', 'COPYING', 'NOTICE'))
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
                        if name in expected:
                            required = expected[name]
                            require(consumed == required['bytes'] and row['sha256'] == required['sha256'],
                                    'retained exact-revision source mismatch: ' + name)
                            matched.add(name)
                            row['matchesRetainedOriginalSource'] = True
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
                comment = tar.pax_headers.get('comment')
                require(comment is None or comment == ORIGINAL_REVISION, 'archive Git revision comment mismatch')
                receipt['archiveGlobalPAXCommitComment'] = comment
        for name in names:
            require(not any(str(parent) in links for parent in PurePosixPath(name).parents),
                    'archive path is nested below a link')
        require(matched == set(expected), 'retained original reference members missing from archive')
        receipt.update({'logicalMemberCount': logical_count, 'retainedOriginalMembersMatched': len(matched),
                        'linksRecordedWithoutFollowing': len(links), 'noticeFiles': notices,
                        'noticeBytes': notice_total, 'inventoryBytes': inventory_bytes,
                        'peakStageStorageObservation': storage_observation(expanded)})


def authenticate_references(bindings):
    docs = {r['path']: read_blob(REFERENCE, r['path'], r) for r in bindings['documents']}
    proposal = json.loads(docs['docs/runtime/linux/apk-source-recovery-proposal-20261208/proposal.json'])
    unit = proposal['thirdKnownArchiveCandidate']
    require(unit['url'] == URL and unit['expectedSHA512FromExactRecipe'] == EXPECTED_SHA512
            and unit['alreadyRetainedOriginalSourceRevision'] == ORIGINAL_REVISION,
            'frozen proposal UNIT3 identity mismatch')
    recipe = docs[REF_PREFIX + 'apk-tools.APKBUILD']
    api = json.loads(docs[REF_PREFIX + 'apk-tools.APKBUILD.api.json'])
    api_receipt = json.loads(docs[REF_PREFIX + 'apk-tools-aports-reference.json'])
    require(api['ref'] == api['commit_id'] == APORTS_REVISION, 'aports API revision mismatch')
    require(api['file_path'] == 'main/apk-tools/APKBUILD' and api['encoding'] == 'base64', 'wrong recipe API')
    require(base64.b64decode(api['content'], validate=True) == recipe, 'recipe API bytes mismatch')
    require(api['content_sha256'] == sha(recipe) and api['blob_id'] == git_blob(recipe)
            and api['size'] == len(recipe), 'recipe API content identity mismatch')
    require(api_receipt['httpStatus'] == 200 and api_receipt['sourceRevision'] == APORTS_REVISION
            and api_receipt['sha256'] == sha(recipe), 'retained recipe receipt mismatch')
    text = recipe.decode('utf-8')
    require('\npkgver=3.0.11\n' in text, 'recipe version mismatch')
    require('source="https://gitlab.alpinelinux.org/alpine/apk-tools/-/archive/v$pkgver/apk-tools-v$pkgver.tar.gz\n' in text,
            'exact recipe archive URL expression missing')
    require(EXPECTED_SHA512 + '  ' + ARCHIVE_NAME in text, 'exact recipe archive SHA512 missing')
    tag_bytes = docs[REF_PREFIX + 'tag.body']
    tag = json.loads(tag_bytes)
    tag_receipt = json.loads(docs[REF_PREFIX + 'tag-receipt.json'])
    require(tag['name'] == 'v3.0.11' and tag['commit']['id'] == ORIGINAL_REVISION, 'retained source tag mismatch')
    require(tag_receipt['status'] == 200 and tag_receipt['sha256'] == sha(tag_bytes)
            and tag_receipt['json'] == tag, 'retained tag receipt mismatch')
    for row in bindings['members']:
        read_blob(REFERENCE, row['canonicalPath'], row)
    return {'exactRecipeSHA256': sha(recipe), 'recipeGitBlobID': git_blob(recipe),
            'aportsRevision': APORTS_REVISION, 'originalRevision': ORIGINAL_REVISION,
            'retainedTagBodySHA256': sha(tag_bytes), 'referenceMembers': len(bindings['members']),
            'signatureVerificationPerformed': False}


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
    inspect_archive(archive, bindings['members'], receipt)
    receipt['sourceCustodyQualified'] = True
    receipt['status'] = 'ORIGINAL_ARCHIVE_RECIPE_SHA512_AND_RETAINED_SOURCE_VERIFIED'


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--execute-authorized-once', action='store_true', required=True)
    parser.add_argument('--expected-commit', required=True)
    parser.add_argument('--expected-plan-sha256', required=True)
    args = parser.parse_args()
    started = time.monotonic()
    deadline = started + WORK_SECONDS
    closeout_deadline = started + TOTAL_SECONDS
    receipt = {'schema': 1, 'unit': 'UNIT3_APK_TOOLS_ORIGINAL_SOURCE', 'startedUTC': utc(),
               'controllerCommit': args.expected_commit, 'status': 'FAILED', 'requestCount': 0,
               'sourceCustodyQualified': False, 'sourceRevision': ORIGINAL_REVISION,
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
        require(script == REPO / PREFIX / 'collect_apk_tools_source.py', 'unexpected controller path')
        for name in ('collect_apk_tools_source.py', 'plan.json', 'reference-bindings.json'):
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
