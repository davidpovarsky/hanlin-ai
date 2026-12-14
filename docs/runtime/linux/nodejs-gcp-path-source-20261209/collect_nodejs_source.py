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


REPO = Path('/mnt/development/projects/hanlin-linux-nodejs-gcp-path-source-ff770f81')
PREFIX = 'docs/runtime/linux/nodejs-gcp-path-source-20261209'
OUTPUT = Path('/mnt/development/projects/hanlin-linux-nodejs-archive-ff770f81-gcp-r1')
REFERENCE = '24aa7058009ff57c1d0363cb8846a91b1dff87ae'
LEDGER_REFERENCE = '4dbcbe5d5768fdf8b0b5c0458aa2e01fc280e2d5'
REF_PREFIX = 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/25-nodejs-main/'
LEDGER_PATH = 'docs/runtime/linux/apk-runtime-sbom-20261208/source-recovery-ledger/result/source-coverage.json'
URL = 'https://nodejs.org/dist/v26.13.1/node-v26.13.1.tar.gz'
HTTP_PATH = '/dist/v26.13.1/node-v26.13.1.tar.gz'
ARCHIVE_NAME = 'node-v26.13.1.tar.gz'
ROOT_NAME = 'node-v26.13.1'
ORIGINAL_VERSION = '26.13.1'
APORTS_REVISION = '6bdcbceabf866c50d9253a5294be9cbe946b4288'
EXPECTED_SHA512 = '0e29dabf41d531efb0f35b751c1afeee1b1a7d5711f6bbc3f482b348287c30f87e6e7cb60864a715751a2e850cdc349571d25795aa48addb82006ca0c329a56d'
MIB = 1024 * 1024
COMPRESSED_CAP = 160 * MIB
EXPANDED_CAP = 1536 * MIB
STORAGE_CAP = 1792 * MIB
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
    origin_rows = [row for row in ledger['originGroups'] if row['originPackage'] == 'nodejs']
    require(len(origin_rows) == 1, 'one original nodejs origin required')
    origin = origin_rows[0]
    require(origin['aportsCommitDeclared'] == APORTS_REVISION,
            'frozen original nodejs ledger identity mismatch')
    package_identity = {(row['name'], row['version'], row['architecture']) for row in origin['packages']}
    require(len(origin['packages']) == 1 and package_identity ==
            {('nodejs', '26.13.1-r1', 'aarch64')}, 'closed installed package identity mismatch')
    recipe = docs[REF_PREFIX + 'APKBUILD']
    api_bytes = docs[REF_PREFIX + 'response.body']
    api = json.loads(api_bytes)
    response = json.loads(docs[REF_PREFIX + 'response-receipt.json'])
    request = json.loads(docs[REF_PREFIX + 'request.json'])
    auth = json.loads(docs[REF_PREFIX + 'authenticated-source.json'])
    lexical = json.loads(docs[REF_PREFIX + 'lexical-declarations.json'])
    require(api['ref'] == api['commit_id'] == APORTS_REVISION, 'aports API revision mismatch')
    require(api['file_path'] == 'main/nodejs/APKBUILD' and api['encoding'] == 'base64', 'wrong recipe API')
    require(base64.b64decode(api['content'], validate=True) == recipe, 'recipe API bytes mismatch')
    require(api['content_sha256'] == sha(recipe) and api['blob_id'] == git_blob(recipe)
            and api['size'] == len(recipe), 'recipe API content identity mismatch')
    require(response['httpStatus'] == 200 and response['responseBodyComplete'] is True
            and response['status'] == 'AUTHENTICATED_EXACT_RECIPE_CONTENT'
            and response['responseBodySHA256'] == sha(api_bytes)
            and response['decodedRecipeSHA256'] == sha(recipe)
            and response['decodedRecipeBytes'] == len(recipe), 'retained response binding mismatch')
    require(request['expectedAportsCommit'] == APORTS_REVISION
            and request['expectedPath'] == 'main/nodejs/APKBUILD'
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
    for name, value in [('pkgname', 'nodejs'), ('pkgver', '26.13.1'), ('pkgrel', '1')]:
        require(text.splitlines().count(name + '=' + value) == 1 and
                [d['literalValueIfUnambiguous'] for d in declarations if d['name'] == name] == [value],
                'ambiguous literal package identity declaration')
    literal_pkgver = '26.13.1'
    require(literal_pkgver == ORIGINAL_VERSION, 'fixed archive version mismatch')
    source_rows = [d for d in declarations if d['name'] == 'source']
    require(len(source_rows) == 1 and source_rows[0]['simpleLexicalCaptureComplete'] is True,
            'one complete retained initial source declaration required')
    source_text = source_rows[0]['rawAssignmentOrFirstLine']
    fixed_source_text = 'source="https://nodejs.org/dist/v$pkgver/node-v$pkgver.tar.gz\n\tremove-unused-openssl-config.patch\n\tfix-shared-simdutf.patch\n\tppc64le-adjust-gcc-toc-flags.patch\n\tcrates-auditable.patch\n\tinstall-no-build.patch\n\tv8-riscv-trap-handler.patch\n\tv8-no-static-zlib.patch\n\tv8-disable-trap-handler-on-riscv-sv39.patch\n\tv8-ppc_vsx-inl.patch\n\tv8-x86_mm_cvtsi128_si64.patch\n\tv8-yield-processor.patch\n\tv8-armhf_fixedtag.patch\n\tv8-s390x_mmap.patch\n\tv8-maglev-ir-riscv.patch\n\tv8-temporal-zoneinfo64-length.patch\n\t$pkgname.pc.in\n\t"'
    require(source_text == fixed_source_text and text.count(source_text) == 1,
            'complete fixed Node source declaration mismatch')
    raw_archive_token = 'https://nodejs.org/dist/v$pkgver/node-v$pkgver.tar.gz'
    require(raw_archive_token.count('$pkgver') == 2 and
            raw_archive_token.replace('$pkgver', literal_pkgver) == URL,
            'two fixed archive URL version substitutions mismatch')
    require(URL.rsplit('/', 1)[1] == ARCHIVE_NAME == 'node-v26.13.1.tar.gz',
            'fixed original archive filename mismatch')
    raw_builddir = 'builddir="$srcdir/node-v$pkgver"'
    require(text.splitlines().count(raw_builddir) == 1 and
            ROOT_NAME == 'node-v26.13.1',
            'fixed original Node build-directory expectation mismatch')
    local_tokens = [line.strip() for line in source_text.splitlines()[1:-1] if line.strip()]
    require(local_tokens == ['remove-unused-openssl-config.patch', 'fix-shared-simdutf.patch', 'ppc64le-adjust-gcc-toc-flags.patch', 'crates-auditable.patch', 'install-no-build.patch', 'v8-riscv-trap-handler.patch', 'v8-no-static-zlib.patch', 'v8-disable-trap-handler-on-riscv-sv39.patch', 'v8-ppc_vsx-inl.patch', 'v8-x86_mm_cvtsi128_si64.patch', 'v8-yield-processor.patch', 'v8-armhf_fixedtag.patch', 'v8-s390x_mmap.patch', 'v8-maglev-ir-riscv.patch', 'v8-temporal-zoneinfo64-length.patch', '$pkgname.pc.in'],
            'complete fixed local-source token list mismatch')
    require(local_tokens[-1] == '$pkgname.pc.in',
            'fixed parameterized support-token mismatch')
    mapped_local_names = local_tokens[:-1] + ['nodejs.pc.in']
    require(mapped_local_names == ['remove-unused-openssl-config.patch', 'fix-shared-simdutf.patch', 'ppc64le-adjust-gcc-toc-flags.patch', 'crates-auditable.patch', 'install-no-build.patch', 'v8-riscv-trap-handler.patch', 'v8-no-static-zlib.patch', 'v8-disable-trap-handler-on-riscv-sv39.patch', 'v8-ppc_vsx-inl.patch', 'v8-x86_mm_cvtsi128_si64.patch', 'v8-yield-processor.patch', 'v8-armhf_fixedtag.patch', 'v8-s390x_mmap.patch', 'v8-maglev-ir-riscv.patch', 'v8-temporal-zoneinfo64-length.patch', 'nodejs.pc.in'],
            'fixed nodejs support-name boundary mismatch')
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
    fixed_checksum_rows = [('node-v26.13.1.tar.gz',
      '0e29dabf41d531efb0f35b751c1afeee1b1a7d5711f6bbc3f482b348287c30f87e6e7cb60864a715751a2e850cdc349571d25795aa48addb82006ca0c329a56d'),
     ('remove-unused-openssl-config.patch',
      'f538042ce7830792c4aeb56e65a81c61a0accbb41794187548da40d654e284526683d920789fe88be4e57e6e61444349f42a617f0def05dd70f2394c1e64ff3b'),
     ('fix-shared-simdutf.patch',
      '6888cacd31c479d4adc219f025bc012f4890d1fdd6a9cc93cc8b3af1bf9211f53eb9d851f621b7f8fe92e94e507358831ab6104b96ff7f8ebfb60e1208a97b47'),
     ('ppc64le-adjust-gcc-toc-flags.patch',
      'c41118cae1f2d0e1ad405e6220b8722b46de2a02641722109d30286a886be39b7d3529c61b04ef42164024e4abbe8a37badd6999f170f7115c64f496e1254890'),
     ('crates-auditable.patch',
      'c0ae4ca099132c6c166a8dc76a80b95300341e6e252990387ba9e6d905351e40e9626fe76a9a004f7eaafb1525772159ac9bc80c6647bf30f25741188ca25293'),
     ('install-no-build.patch',
      '0bfd7cded28cd76cd71d6bbe6949244a3694abbaef910a5c4b1616414979f95ea71bc47018b16794081d26321d2e4e4f0a957ed6170fdf319efa424d909c15e8'),
     ('v8-riscv-trap-handler.patch',
      '4ad794959735ad46653496e6026e6404356237a5b7c1911a5897dea6c9e1b5989e8506f0dcfc2d237f9d8d15938d6a20c05b018ccef78da043b92755b8911d10'),
     ('v8-no-static-zlib.patch',
      '5cf9198a9c391248241aeb681e682d07e47500f30fd41f54970f49acbc096fdc25419f2a07d28bd701d227fd437ad669baa9d80cddf8aa5e69541697cf5b2496'),
     ('v8-disable-trap-handler-on-riscv-sv39.patch',
      'be11f111280f2f8af99dfdd56d23a5929bc77a19575d6166847ef31af9c1c79f65ba591644e15b95a35ff8dc763486d63b64825be71eb455eb0c90830a0c8092'),
     ('v8-ppc_vsx-inl.patch',
      'fb91dfcbc255af41c8a7a7da19f95c8b183b785ab96157940f959a688a36773922596aad789854071c1fa9608f815be8ae8259c58e1763455249038d868530be'),
     ('v8-x86_mm_cvtsi128_si64.patch',
      '080b511466e3b5132c0ccc8b014af94e7535bdf4ee37a1e8618d955f732c5dd170b5672ebdfdfeae6e19befe9002fd586ff44cbbf8dc5b2ecbbd339749cffa03'),
     ('v8-yield-processor.patch',
      '452a0ed29a7449cb7b71e40441e8e0109613740333b3ad2449d45b491a51277bd4353d06b117640faa5fd43763cb3a803d4e163b576cc9ad63baa3f3e1e0625e'),
     ('v8-armhf_fixedtag.patch',
      '3c10cea0a415d68702d2307112c7d2ac683e1f9b2a6080fa816e8bb7db98240efe8f23b2f360372b8d6c0f050f01df1300629bd66e4d6b9a0ed19d6ea38e680c'),
     ('v8-s390x_mmap.patch',
      '3eb297664df47a7ff2e22b73d12889e484f4a0bea27dd79ad3996e1684921e4e5ca06c04fbbdfb3a9e736b125d4233706113304cc78c42c1f72d0cbe686d05f3'),
     ('v8-maglev-ir-riscv.patch',
      '64d27443aea29f2d7a7588e31e1d2721c918f7c55281da7cd0501e92aec17720622f92a4c5921874c115cd9effe5d50fef9c744fb7f10cd251bbed19537bf348'),
     ('v8-temporal-zoneinfo64-length.patch',
      '124b499706553a1f6c5bb1954e67cbe04498a932600e0f27e895235ab4d80b7ff82c27f13cf3cfcafcb214bddfe9fa36b4e65ef8c4efc65d3fea1d6c91f002ae'),
     ('nodejs.pc.in',
      'f908fa93f6194ec4f6c5e9d76ed7c918721c7f5d46afcc12de1f84683c185401a27a174b7a7c6a76085a4d0826f964e7088bf5596d4e6901a15bf751846299a6')]
    require(len(origin['literalChecksumRows']) == len(declared) == 17 and
            list(recorded.items()) == list(declared.items()) == fixed_checksum_rows,
            'complete ordered original 17-row checksum binding mismatch')
    require(declared.get(ARCHIVE_NAME) == EXPECTED_SHA512 and
            list(declared) == [ARCHIVE_NAME, *mapped_local_names],
            'archive/16-support-input declaration boundary mismatch')
    return {'exactRecipeSHA256': sha(recipe), 'recipeGitBlobID': git_blob(recipe),
            'aportsRevision': APORTS_REVISION, 'sourceVersion': ORIGINAL_VERSION,
            'officialRecipeResponseSHA256': sha(api_bytes), 'referenceDocuments': len(docs),
            'installedPackagesInClosedLedger': origin['packages'],
            'literalSubstitution': {'pkgver': literal_pkgver, 'rawArchiveToken': raw_archive_token,
                                    'fixedOccurrences': 2, 'resultURL': URL,
                                    'rawBuilddir': raw_builddir, 'expectedRoot': ROOT_NAME,
                                    'shellEvaluated': False},
            'fixedSupportNameBinding': {'pkgname': 'nodejs', 'rawToken': '$pkgname.pc.in',
                                       'filename': 'nodejs.pc.in', 'genericEvaluator': False},
            'otherDeclaredInputsNotCollected': [{'filename': name, 'declaredSHA512': declared[name]}
                                                for name in mapped_local_names],
            'otherDeclaredInputCount': 16, 'staticLocalInputCount': 15,
            'fixedParameterizedLocalInputCount': 1, 'wholeLiteralChecksumCount': 17,
            'otherInputsNotRecountedByThisOperation': True,
            'appendedSourceLoopEvaluated': False, 'vendorPatchesApplied': False,
            'buildInputCompletenessEstablished': False, 'conditionalRecipeScopeEvaluated': False,
            'shellEvaluated': False, 'sourceGitRevisionAsserted': False,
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
    connection = http.client.HTTPSConnection('nodejs.org', timeout=REQUEST_SECONDS,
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
    receipt['sourceCustodyQualified'] = True
    receipt['status'] = 'ORIGINAL_NODEJS_RELEASE_ARCHIVE_RECIPE_SHA512_VERIFIED'


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--execute-authorized-once', action='store_true', required=True)
    parser.add_argument('--expected-commit', required=True)
    parser.add_argument('--expected-plan-sha256', required=True)
    args = parser.parse_args()
    started = time.monotonic()
    deadline = started + WORK_SECONDS
    closeout_deadline = started + TOTAL_SECONDS
    receipt = {'schema': 1, 'unit': 'UNIT7_NODEJS_ORIGINAL_RELEASE_ARCHIVE_GCP_R1', 'startedUTC': utc(),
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
        require(script == REPO / PREFIX / 'collect_nodejs_source.py', 'unexpected controller path')
        for name in ('collect_nodejs_source.py', 'plan.json', 'reference-bindings.json'):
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
