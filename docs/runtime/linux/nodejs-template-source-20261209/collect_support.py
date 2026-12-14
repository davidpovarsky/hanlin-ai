#!/usr/bin/env python3
"""One bounded exact-recipe nodejs-template local-input custody operation; never applies or executes source inputs."""
import argparse
import base64
import datetime
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import signal
import ssl
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

REFERENCE = '24aa7058009ff57c1d0363cb8846a91b1dff87ae'
LEXICAL_PATH = 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/25-nodejs-main/lexical-declarations.json'
LEXICAL_SHA = '5efb982d32b461df1cfaa6ac371cd50099ceed829a2707f653ddba27cc00b460'
AUTHENTICATION_PATH = 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/25-nodejs-main/authenticated-source.json'
AUTHENTICATION_SHA = '9ad7daabac9bc26facca1a3ad2a5f60f66f68057c438240bafcf3877be2d98d6'
RECIPE_PATH = 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/25-nodejs-main/APKBUILD'
RECIPE_SHA = 'e005df019a21702a058973e320c3df792c62d1703ccaa50633b2dbe527aeffaf'
RECIPE_BLOB = '0a0f012237fa82d42fe1a08e99d62cab30355d12'
APORTS_COMMIT = '6bdcbceabf866c50d9253a5294be9cbe946b4288'
PREFIX = 'docs/runtime/linux/nodejs-template-source-20261209'
REPOSITORY = Path('/Users/m1/builds/hanlin-linux-nodejs-template-source-ff770f81')
OUTPUT = Path('/Users/m1/builds/hanlin-linux-nodejs-template-local-inputs-ff770f81-r1')
ORIGIN = 'https://gitlab.alpinelinux.org'
API_PREFIX = '/api/v4/projects/alpine%2Faports/repository/files/'
MAX_RESPONSE = 2 * 1024**2
MAX_DECODED = 1024**2
MAX_AGGREGATE = 16 * 1024**2
MAX_DECODED_AGGREGATE = 8 * 1024**2
CAMPAIGN_SECONDS = 600
WORK_SECONDS = 570
REQUEST_SECONDS = 20
MAX_REQUESTS = 1
WRITER = None
ALLOWED_FILES = frozenset(('nodejs.pc.in',))
SAFE_HEADER_NAMES = {
    'date', 'content-type', 'content-length', 'content-encoding', 'etag', 'last-modified',
    'cache-control', 'retry-after', 'ratelimit-limit', 'ratelimit-name',
    'ratelimit-observed', 'ratelimit-remaining', 'ratelimit-reset', 'x-request-id',
    'x-gitlab-blob-id', 'x-gitlab-commit-id', 'x-gitlab-content-sha256',
    'x-gitlab-encoding', 'x-gitlab-file-name', 'x-gitlab-file-path',
    'x-gitlab-last-commit-id', 'x-gitlab-ref', 'x-gitlab-size', 'x-gitlab-execute-filemode',
}


class StopOperation(Exception):
    pass

class DeadlineExceeded(StopOperation):
    pass

def require(ok, message):
    if not ok:
        raise StopOperation(message)

def sha(data):
    return hashlib.sha256(data).hexdigest()

def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()

def encoded(value):
    return (json.dumps(value, ensure_ascii=False, indent=2, sort_keys=True, allow_nan=False) + '\n').encode()

def unique_json(data):
    def pairs(items):
        result = {}
        for key, value in items:
            require(key not in result, 'Duplicate JSON member: ' + key)
            result[key] = value
        return result
    def invalid(value):
        raise StopOperation('Non-finite JSON value: ' + value)
    return json.loads(data.decode('utf-8'), object_pairs_hook=pairs, parse_constant=invalid)

class EvidenceWriter:
    def __init__(self, root):
        self.root = root
        self.used = 0
        self.maximum = 64 * 1024**2
        self.closure_reserve = 2 * 1024**2

    def charge(self, count, final=False):
        ceiling = self.maximum if final else self.maximum - self.closure_reserve
        require(type(count) is int and count >= 0 and self.used + count <= ceiling,
                'Owned evidence storage budget exhausted')
        self.used += count

    def write(self, path, data, final=False):
        require(path.is_relative_to(self.root), 'Evidence write outside owned root')
        self.charge(len(data), final)
        with path.open('xb') as handle:
            handle.write(data)

def save(path, value, final=False):
    require(WRITER is not None, 'Owned evidence writer is not initialized')
    WRITER.write(path, encoded(value), final)

def url_for(path, revision):
    return ORIGIN + API_PREFIX + urllib.parse.quote(path, safe='') + '?ref=' + revision

class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None

def deadline_signal(signum, frame):
    raise DeadlineExceeded('Owned collector request/campaign deadline reached')

def cancellation_signal(signum, frame):
    raise StopOperation('Owned collector received signal ' + str(signum))

def arm(deadline, request=False):
    remaining = deadline - time.monotonic()
    require(remaining > 0, 'Campaign deadline reached')
    signal.setitimer(signal.ITIMER_REAL, min(REQUEST_SECONDS, remaining) if request else remaining)


def immutable_blob(path, expected, maximum):
    spec = REFERENCE + ':' + path
    command = ['git', 'cat-file', '-s', spec]
    size = int(subprocess.check_output(command, cwd=REPOSITORY, timeout=10))
    require(0 <= size <= maximum, 'Immutable reference size cap')
    data = subprocess.check_output(['git', 'cat-file', 'blob', spec], cwd=REPOSITORY, timeout=10)
    require(len(data) == size and sha(data) == expected, 'Immutable reference digest mismatch')
    return data


def validate_spec(args):
    require(re.fullmatch(r'[0-9a-f]{40}', args.expected_commit), 'Exact frozen controller commit required')
    require(subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=REPOSITORY,
                                    timeout=10).decode().strip() == args.expected_commit, 'Controller HEAD mismatch')
    require(not subprocess.check_output(['git', 'status', '--porcelain'], cwd=REPOSITORY,
                                         timeout=10).strip(), 'Controller worktree must be clean')
    directory = REPOSITORY / PREFIX
    require(Path(__file__).resolve() == directory / 'collect_support.py', 'Controller path identity')
    for name in ('collect_support.py', 'specification.json'):
        actual = (directory / name).read_bytes()
        require(len(actual) <= 256 * 1024, 'Controller input size cap')
        frozen = subprocess.check_output(['git', 'cat-file', 'blob', args.expected_commit + ':' + PREFIX + '/' + name],
                                         cwd=REPOSITORY, timeout=10)
        require(actual == frozen, 'Frozen controller input changed: ' + name)
    raw = (directory / 'specification.json').read_bytes()
    require(sha(raw) == args.expected_spec_sha256, 'Specification digest mismatch')
    spec = unique_json(raw)
    require(spec['purpose'] == 'exact-nodejs-template-local-input-custody-profile' and spec['schema'] == 1, 'Wrong unit')
    require(spec['collector_sha256'] == sha(Path(__file__).read_bytes()), 'Collector digest mismatch')
    lexical = unique_json(immutable_blob(LEXICAL_PATH, LEXICAL_SHA, 256 * 1024))
    recipe = immutable_blob(RECIPE_PATH, RECIPE_SHA, 256 * 1024)
    authentication = unique_json(immutable_blob(AUTHENTICATION_PATH, AUTHENTICATION_SHA, 16 * 1024))
    require(hashlib.sha1(b'blob ' + str(len(recipe)).encode() + b'\0' + recipe).hexdigest() == RECIPE_BLOB,
            'Retained recipe Git blob mismatch')
    require(authentication['ref'] == authentication['commit_id'] == APORTS_COMMIT
            and authentication['file_path'] == 'main/nodejs/APKBUILD'
            and authentication['file_name'] == 'APKBUILD'
            and authentication['content_sha256'] == authentication['decodedSHA256'] == RECIPE_SHA
            and authentication['blob_id'] == authentication['computedGitBlob'] == RECIPE_BLOB
            and authentication['size'] == authentication['decodedBytes'] == len(recipe),
            'Original retained official recipe identity mismatch')
    declarations = lexical['declarations']
    for name, expected in (('pkgname', 'nodejs'), ('pkgver', '26.13.1'), ('pkgrel', '1')):
        values = [d['literalValueIfUnambiguous'] for d in declarations if d['name'] == name]
        require(values == [expected], 'Exact retained literal package identity')
    package_declarations = [d for d in declarations if d['name'] == 'pkgname']
    require(len(package_declarations) == 1
            and package_declarations[0]['rawAssignmentOrFirstLine'] == 'pkgname=nodejs'
            and package_declarations[0]['simpleLexicalCaptureComplete']
            and package_declarations[0]['interpretation'] == 'LITERAL_ONLY_NO_SHELL_EVALUATION'
            and recipe.decode('utf-8').splitlines().count('pkgname=nodejs') == 1,
            'Exact original literal pkgname declaration; no expansion')
    source = [d for d in declarations if d['name'] == 'source']
    require(len(source) == 1 and source[0]['simpleLexicalCaptureComplete'], 'One complete retained source declaration')
    raw_source = source[0]['rawAssignmentOrFirstLine']
    require(raw_source in recipe.decode('utf-8'), 'Retained source declaration differs from raw recipe')
    require(raw_source == 'source="https://nodejs.org/dist/v$pkgver/node-v$pkgver.tar.gz\n\tremove-unused-openssl-config.patch\n\tfix-shared-simdutf.patch\n\tppc64le-adjust-gcc-toc-flags.patch\n\tcrates-auditable.patch\n\tinstall-no-build.patch\n\tv8-riscv-trap-handler.patch\n\tv8-no-static-zlib.patch\n\tv8-disable-trap-handler-on-riscv-sv39.patch\n\tv8-ppc_vsx-inl.patch\n\tv8-x86_mm_cvtsi128_si64.patch\n\tv8-yield-processor.patch\n\tv8-armhf_fixedtag.patch\n\tv8-s390x_mmap.patch\n\tv8-maglev-ir-riscv.patch\n\tv8-temporal-zoneinfo64-length.patch\n\t$pkgname.pc.in\n\t"',
            'Exact complete initial declaration including excluded tokens; no evaluation')
    require(raw_source.splitlines().count('\t$pkgname.pc.in') == 1,
            'Exact original single raw template token line')
    literal_binding = {'literalPackageAssignment': 'pkgname=nodejs', 'rawSourceToken': '$pkgname.pc.in', 'rawTokenLine': '\t$pkgname.pc.in', 'filename': 'nodejs.pc.in', 'path': 'main/nodejs/nodejs.pc.in', 'aportsCommit': '6bdcbceabf866c50d9253a5294be9cbe946b4288', 'expectedSHA512FromExactRecipe': 'f908fa93f6194ec4f6c5e9d76ed7c918721c7f5d46afcc12de1f84683c185401a27a174b7a7c6a76085a4d0826f964e7088bf5596d4e6901a15bf751846299a6', 'recipeEvaluation': False, 'genericExpansion': False}
    require(spec['literal_template_binding'] == literal_binding,
            'One fixed raw-token/name/checksum association; no generic expansion or evaluation')
    source_names = ['nodejs.pc.in']
    require(len(source_names) == MAX_REQUESTS and set(source_names) == ALLOWED_FILES,
            'Exact one fixed template name; no source URL or shell evaluation')
    pairs = re.findall(r'(?m)^([0-9a-f]{128})  ([^\s]+)\s*$', recipe.decode('utf-8'))
    checksums = {}
    for value, filename in pairs:
        require(filename not in checksums, 'Duplicate recipe checksum filename')
        checksums[filename] = value
    require(len(checksums) == 17 and set(checksums) == {'crates-auditable.patch', 'fix-shared-simdutf.patch', 'install-no-build.patch', 'node-v26.13.1.tar.gz', 'nodejs.pc.in', 'ppc64le-adjust-gcc-toc-flags.patch', 'remove-unused-openssl-config.patch', 'v8-armhf_fixedtag.patch', 'v8-disable-trap-handler-on-riscv-sv39.patch', 'v8-maglev-ir-riscv.patch', 'v8-no-static-zlib.patch', 'v8-ppc_vsx-inl.patch', 'v8-riscv-trap-handler.patch', 'v8-s390x_mmap.patch', 'v8-temporal-zoneinfo64-length.patch', 'v8-x86_mm_cvtsi128_si64.patch', 'v8-yield-processor.patch'},
            'Exact original 17 checksum rows; fixed excluded declarations cannot be requested')
    require(checksums['nodejs.pc.in'] == 'f908fa93f6194ec4f6c5e9d76ed7c918721c7f5d46afcc12de1f84683c185401a27a174b7a7c6a76085a4d0826f964e7088bf5596d4e6901a15bf751846299a6',
            'Exact original template checksum identity')
    checksum_declarations = [d for d in declarations if d['name'] == 'sha512sums']
    require(len(checksum_declarations) == 1
            and checksum_declarations[0]['interpretation'] == 'LITERAL_ONLY_NO_SHELL_EVALUATION'
            and re.findall(r'(?m)^([0-9a-f]{128})  ([^\s]+)\s*$',
                           checksum_declarations[0]['literalValueIfUnambiguous']) == pairs,
            'Original lexical checksum ledger differs from raw recipe')
    expected_inputs = [{'filename': name, 'path': 'main/nodejs/' + name,
                        'url': url_for('main/nodejs/' + name, APORTS_COMMIT),
                        'expectedSHA512FromExactRecipe': checksums[name],
                        'expectedBytes': None, 'expectedSHA256': None, 'status': 'NOT_REQUESTED'}
                       for name in source_names]
    excluded_inputs = frozenset(('remove-unused-openssl-config.patch', 'fix-shared-simdutf.patch', 'ppc64le-adjust-gcc-toc-flags.patch', 'crates-auditable.patch', 'install-no-build.patch', 'v8-riscv-trap-handler.patch', 'v8-no-static-zlib.patch', 'v8-disable-trap-handler-on-riscv-sv39.patch', 'v8-ppc_vsx-inl.patch', 'v8-x86_mm_cvtsi128_si64.patch', 'v8-yield-processor.patch', 'v8-armhf_fixedtag.patch', 'v8-s390x_mmap.patch', 'v8-maglev-ir-riscv.patch', 'v8-temporal-zoneinfo64-length.patch', '$pkgname.pc.in', 'https://nodejs.org/dist/v$pkgver/node-v$pkgver.tar.gz', 'node-v26.13.1.tar.gz'))
    require(all(row['filename'] not in excluded_inputs for row in spec['inputs']),
            'Excluded remote/archive/variable tokens or checksum names cannot be requested')
    require(spec['inputs'] == expected_inputs, 'Exact frozen one-template scope, fixed filename and original SHA512')
    seen = set()
    for row in spec['inputs']:
        filename = row['filename']
        require(filename in ALLOWED_FILES and filename not in seen, 'Unsupported/duplicate support filename')
        seen.add(filename)
        require(row['path'] == 'main/nodejs/' + filename and row['url'] == url_for(row['path'], APORTS_COMMIT),
                'Only exact official support-file API paths are allowed')
        require(row['expectedSHA512FromExactRecipe'] == checksums.get(filename), 'Exact recipe SHA512 mismatch')
        require(row['expectedBytes'] is None and row['expectedSHA256'] is None, 'Do not invent uncaptured file hashes')
    require(seen == ALLOWED_FILES, 'Full frozen support set required')
    limits = {'maximum_requests': 1, 'maximum_response_bytes': MAX_RESPONSE,
              'maximum_decoded_bytes': MAX_DECODED, 'maximum_aggregate_response_bytes': MAX_AGGREGATE,
              'maximum_aggregate_decoded_bytes': MAX_DECODED_AGGREGATE, 'request_seconds': REQUEST_SECONDS,
              'campaign_seconds': CAMPAIGN_SECONDS, 'work_seconds': WORK_SECONDS, 'closeout_reserve_seconds': 30,
              'maximum_owned_bytes': 64 * 1024**2, 'minimum_host_free_bytes': 128 * 1024**2}
    require(spec['limits'] == limits and spec['output_root'] == str(OUTPUT), 'Fixed limits or output identity changed')
    require(not OUTPUT.exists() and not OUTPUT.is_symlink(), 'Fresh owned path required; no replay')
    require(OUTPUT.parent.resolve() == OUTPUT.parent and OUTPUT.parent.is_dir(), 'Owned output parent identity')
    require(shutil.disk_usage(OUTPUT.parent).free >= limits['minimum_host_free_bytes'], 'Own storage margin unavailable')
    return spec, raw


def authenticate_api(body, headers, row, candidate, remaining_decoded):
    content = unique_json(body)
    require(type(content) is dict, 'Expected official file API object')
    required = ('file_name', 'file_path', 'size', 'encoding', 'content', 'content_sha256',
                'ref', 'blob_id', 'commit_id', 'last_commit_id', 'execute_filemode')
    require(all(key in content for key in required), 'Missing API identity fields')
    revision, path = APORTS_COMMIT, candidate['path']
    require(content['file_name'] == candidate['filename'] and content['file_path'] == path, 'API file/path identity mismatch')
    require(content['ref'] == revision and content['commit_id'] == revision, 'API exact revision identity mismatch')
    require(content['encoding'] == 'base64' and type(content['content']) is str, 'API encoding mismatch')
    require(type(content['size']) is int and 0 <= content['size'] <= MAX_DECODED, 'Decoded file size invalid/oversize')
    require(type(remaining_decoded) is int and 0 <= remaining_decoded <= MAX_DECODED_AGGREGATE
            and content['size'] <= remaining_decoded, 'Remaining decoded-byte budget exceeded before decode')
    require(type(content['execute_filemode']) is bool, 'API file-mode field')
    for key in ('blob_id', 'commit_id', 'last_commit_id'):
        require(type(content[key]) is str and re.fullmatch(r'[0-9a-f]{40}', content[key]), 'Invalid Git identity field')
    require(type(content['content_sha256']) is str and re.fullmatch(r'[0-9a-f]{64}', content['content_sha256']), 'Invalid API SHA256')
    # GitLab may wrap base64 at newline boundaries; permit only those ASCII
    # separators and retain the original JSON bytes unchanged.
    compact = content['content'].replace('\n', '').replace('\r', '')
    require(len(compact) == 4 * ((content['size'] + 2) // 3), 'Encoded payload does not match declared size')
    padding = (-content['size']) % 3
    require((padding == 0 and '=' not in compact)
            or (padding > 0 and compact.endswith('=' * padding) and '=' not in compact[:-padding]),
            'Base64 padding does not match declared decoded size')
    decoded = base64.b64decode(compact, validate=True)
    require(len(decoded) == content['size'] and sha(decoded) == content['content_sha256'], 'Decoded byte/SHA identity mismatch')
    git_blob = hashlib.sha1(b'blob ' + str(len(decoded)).encode() + b'\0' + decoded).hexdigest()
    require(git_blob == content['blob_id'], 'Git blob identity mismatch')
    require(hashlib.sha512(decoded).hexdigest() == candidate['expectedSHA512FromExactRecipe'],
            'Decoded bytes do not match exact original APKBUILD SHA512')
    text = decoded.decode('utf-8')
    require('\0' not in text, 'NUL in ordinary support text')
    header_bindings = {'x-gitlab-file-name': 'file_name', 'x-gitlab-file-path': 'file_path',
                       'x-gitlab-ref': 'ref', 'x-gitlab-commit-id': 'commit_id',
                       'x-gitlab-last-commit-id': 'last_commit_id', 'x-gitlab-blob-id': 'blob_id',
                       'x-gitlab-content-sha256': 'content_sha256', 'x-gitlab-encoding': 'encoding', 'x-gitlab-size': 'size'}
    compared = {}
    for header, field in header_bindings.items():
        if header in headers:
            require(headers[header] == str(content[field]), 'HTTP/API identity mismatch: ' + header)
            compared[header] = headers[header]
    if 'x-gitlab-execute-filemode' in headers:
        require(headers['x-gitlab-execute-filemode'] == str(content['execute_filemode']).lower(), 'HTTP file-mode mismatch')
    identity = {key: content[key] for key in required if key != 'content'}
    identity.update({'decodedBytes': len(decoded), 'decodedSHA256': sha(decoded), 'computedGitBlob': git_blob,
                     'decodedSHA512': hashlib.sha512(decoded).hexdigest(),
                     'originalRecipeSHA512Verified': True, 'matchedSafeIdentityHeaders': compared,
                     'attestationScope': 'Official HTTPS API byte/content/Git-blob/ref custody; not a signed source attestation or binary reproduction.'})
    return decoded, identity

def request_once(opener, out, number, row, candidate, aggregate, decoded_aggregate, deadline):
    require(number <= MAX_REQUESTS, 'Request count cap')
    arm(deadline, request=True)
    name = str(number).zfill(2) + '-' + candidate['filename']
    target = out / 'requests' / name
    target.mkdir(parents=True, exist_ok=False)
    request_data = {'number': number, 'method': 'GET', 'url': candidate['url'],
                    'origin': row['origin'], 'expectedAportsCommit': APORTS_COMMIT,
                    'expectedPath': candidate['path'], 'expectedRecipeSHA512': candidate['expectedSHA512FromExactRecipe'],
                    'startedAtUTC': now(), 'startedMonotonic': time.monotonic(),
                    'requestDeadlineSeconds': min(REQUEST_SECONDS, max(0.0, deadline - time.monotonic())),
                    'requestHeaders': {'Accept': 'application/json', 'Accept-Encoding': 'identity',
                                       'User-Agent': 'Hanlin-source-custody/1'},
                    'authorizationOrCookiesSent': False, 'redirectsAllowed': False, 'retries': 0}
    save(target / 'request.json', request_data)
    body_path = target / 'response.body'
    state = {'schema': 1, 'status': 'STARTED', 'httpStatus': None, 'safeHeaders': {},
             'responseBodyPath': 'response.body', 'responseBodyBytes': 0,
             'responseBodyComplete': False, 'aggregateResponseBytesBefore': aggregate[0],
             'error': None}
    stream = None
    digest = hashlib.sha256()
    body = bytearray()
    identity = None
    try:
        request = urllib.request.Request(candidate['url'], headers=request_data['requestHeaders'], method='GET')
        try:
            stream = opener.open(request, timeout=min(REQUEST_SECONDS, max(0.001, deadline - time.monotonic())))
        except urllib.error.HTTPError as response:
            stream = response  # capture error-body bytes too, then classify once
        state['httpStatus'] = stream.code
        state['responseURL'] = stream.geturl()
        require(stream.geturl() == candidate['url'], 'Final response URL changed')
        safe_headers = {}
        for key, value in stream.headers.items():
            lower = key.lower()
            if lower in SAFE_HEADER_NAMES:
                require(lower not in safe_headers, 'Duplicate security-relevant response header: ' + lower)
                require(len(value) <= 8192, 'Oversized safe header value')
                safe_headers[lower] = value
        state['safeHeaders'] = safe_headers
        require(len(encoded(safe_headers)) <= 32768, 'Safe response-header capture exceeds32KiB')
        require(safe_headers.get('content-encoding', 'identity').lower() == 'identity', 'Unexpected content encoding')
        length = safe_headers.get('content-length')
        if length is not None:
            require(re.fullmatch(r'[0-9]+', length), 'Ambiguous content length')
            length = int(length)
            require(length <= MAX_RESPONSE and length <= MAX_AGGREGATE - aggregate[0], 'Declared response exceeds byte budget')
        with body_path.open('xb') as handle:
            while True:
                remaining = min(MAX_RESPONSE - len(body), MAX_AGGREGATE - aggregate[0])
                if length is not None:
                    remaining = min(remaining, length - len(body))
                    if remaining == 0 and len(body) == length:
                        state['responseBodyComplete'] = True
                        break
                require(remaining > 0, 'Response byte cap reached without proven EOF')
                chunk = stream.read(min(8192, remaining))
                if not chunk:
                    state['responseBodyComplete'] = True
                    break
                require(len(chunk) <= remaining, 'HTTP reader exceeded requested bound')
                aggregate[0] += len(chunk)
                body.extend(chunk)
                digest.update(chunk)
                WRITER.charge(len(chunk))
                handle.write(chunk)
            if length is not None:
                if len(body) != length:
                    state['responseBodyComplete'] = False
                require(len(body) == length, 'Truncated response body')
        status = state['httpStatus']
        require(status == 200, 'Terminal HTTP status without alternate/retry: ' + str(status))
        content_type = safe_headers.get('content-type', '').split(';', 1)[0].strip().lower()
        require(content_type == 'application/json', 'Expected official JSON content type')
        decoded, identity = authenticate_api(bytes(body), safe_headers, row, candidate,
                                              MAX_DECODED_AGGREGATE - decoded_aggregate[0])
        require(decoded_aggregate[0] + len(decoded) <= MAX_DECODED_AGGREGATE, 'Aggregate decoded-byte cap exceeded')
        WRITER.write(target / 'decoded-source.txt', decoded)
        decoded_aggregate[0] += len(decoded)
        save(target / 'authenticated-source.json', identity)
        state['status'] = 'AUTHENTICATED_EXACT_RECIPE_SUPPORT_CONTENT'
        state['decodedSourceSHA256'] = identity['decodedSHA256']
        state['decodedSourceSHA512'] = identity['decodedSHA512']
        state['decodedSourceBytes'] = identity['decodedBytes']
        state['gitBlob'] = identity['computedGitBlob']
        return state, identity, target.relative_to(out).as_posix()
    except BaseException as error:
        state['status'] = 'FAILED_STOPPED'
        state['error'] = {'type': type(error).__name__, 'message': str(error)}
        raise
    finally:
        # Cancel the request timer before closure and restore only the bounded
        # remaining campaign timer. No child/native process exists to abandon.
        signal.setitimer(signal.ITIMER_REAL, 0)
        if stream is not None:
            stream.close()
        if not body_path.exists():
            WRITER.write(body_path, b'', final=True)
        captured_body = body_path.read_bytes()
        require(len(captured_body) <= MAX_RESPONSE, 'Owned raw capture exceeds response cap')
        state['responseBytesObserved'] = len(body)
        state['responseBodyBytes'] = len(captured_body)
        state['responseBodySHA256'] = sha(captured_body)
        if len(captured_body) != len(body):
            state['responseBodyComplete'] = False
        state['aggregateResponseBytesAfter'] = aggregate[0]
        state['finishedAtUTC'] = now()
        state['durationSeconds'] = time.monotonic() - request_data['startedMonotonic']
        save(target / 'response-receipt.json', state, final=True)
        remaining = deadline - time.monotonic()
        if remaining > 0:
            signal.setitimer(signal.ITIMER_REAL, remaining)


def run(args):
    global WRITER
    require(args.execute_authorized_once, 'Explicit reviewed one-campaign authorization required')
    start_mono = time.monotonic()
    started = now()
    deadline = start_mono + WORK_SECONDS
    closeout_deadline = start_mono + CAMPAIGN_SECONDS
    signal.signal(signal.SIGALRM, deadline_signal)
    signal.signal(signal.SIGTERM, cancellation_signal)
    signal.signal(signal.SIGINT, cancellation_signal)
    arm(deadline)
    spec, spec_raw = validate_spec(args)
    out = OUTPUT
    out.mkdir(mode=0o700, exist_ok=False)
    WRITER = EvidenceWriter(out)
    aggregate, decoded_aggregate = [0], [0]
    rows, count, failure = [], 0, None
    status = 'STARTED'
    header = {'schema': 1, 'purpose': spec['purpose'], 'startedAtUTC': started,
              'controllerCommit': args.expected_commit, 'collectorSHA256': spec['collector_sha256'],
              'specSHA256': args.expected_spec_sha256, 'lexicalDeclarationsSHA256': LEXICAL_SHA,
              'recipeAuthenticationSHA256': AUTHENTICATION_SHA,
              'recipeSHA256': RECIPE_SHA, 'recipeGitBlob': RECIPE_BLOB, 'aportsCommit': APORTS_COMMIT,
              'pythonVersion': sys.version, 'tlsLibrary': ssl.OPENSSL_VERSION,
              'hostFreeBytesAtStart': shutil.disk_usage(out).free,
              'limits': spec['limits'], 'proxyEnvironmentIgnored': True, 'externalCredentialsUsed': False,
              'sourceShellEvaluation': False, 'runtimeOrTestOrArchiveOrSignatureOrIndexExecution': False}
    try:
        save(out / 'one-campaign-marker.json', header)
        WRITER.write(out / 'specification.json', spec_raw)
        WRITER.write(out / 'collector.py', Path(__file__).read_bytes())
        opener = urllib.request.build_opener(urllib.request.ProxyHandler({}), NoRedirect(),
                                             urllib.request.HTTPSHandler(context=ssl.create_default_context()))
        for candidate in spec['inputs']:
            require(time.monotonic() < deadline, 'Campaign work deadline reached before next request')
            count += 1
            row = {'origin': 'nodejs', 'filename': candidate['filename'],
                   'expectedPath': candidate['path'], 'expectedAportsCommit': APORTS_COMMIT,
                   'expectedRecipeSHA512': candidate['expectedSHA512FromExactRecipe'],
                   'requestNumber': count, 'status': 'REQUEST_STARTED',
                   'requestDirectory': 'requests/' + str(count).zfill(2) + '-' + candidate['filename']}
            rows.append(row)
            state, identity, relative = request_once(opener, out, count, row, candidate,
                                                       aggregate, decoded_aggregate, deadline)
            require(time.monotonic() < deadline, 'Campaign deadline reached during request closure')
            require(state['status'] == 'AUTHENTICATED_EXACT_RECIPE_SUPPORT_CONTENT', 'Required support authentication failed')
            row.update({'status': state['status'], 'httpStatus': state['httpStatus'], 'requestDirectory': relative,
                        'decodedSourcePath': relative + '/decoded-source.txt', 'decodedBytes': identity['decodedBytes'],
                        'decodedSHA256': identity['decodedSHA256'], 'decodedSHA512': identity['decodedSHA512'],
                        'gitBlob': identity['computedGitBlob']})
            print(json.dumps({'event': 'support_file_closed', 'filename': row['filename'], 'status': row['status'],
                              'requestsCompleted': count, 'aggregateResponseBytes': aggregate[0],
                              'aggregateDecodedBytes': decoded_aggregate[0]}), flush=True)
        require(count == MAX_REQUESTS and all(r['status'] == 'AUTHENTICATED_EXACT_RECIPE_SUPPORT_CONTENT' for r in rows),
                'Exact 1-file completion required')
        require(time.monotonic() < deadline, 'Campaign deadline reached before acceptance')
        status = 'ALL_1_EXACT_RECIPE_SUPPORT_CONTENTS_AUTHENTICATED'
    except BaseException as error:
        status = 'FAILED_STOPPED_NO_RETRY'
        failure = {'type': type(error).__name__, 'message': str(error)}
        if rows and rows[-1]['status'] == 'REQUEST_STARTED':
            rows[-1]['status'] = 'REQUEST_FAILED_STOPPED_SEE_RESPONSE_RECEIPT'
    finally:
        # No source-input process exists. Reserve the last30s only for closing
        # already received evidence; the outer dispatcher retains its600s limit.
        signal.setitimer(signal.ITIMER_REAL, max(0.001, closeout_deadline - time.monotonic()))
        summary = {'schema': 1, 'status': status, 'failure': failure, 'startedAtUTC': started, 'finishedAtUTC': now(),
                   'durationSeconds': time.monotonic() - start_mono, 'requestsStarted': count,
                   'aggregateResponseBytes': aggregate[0], 'aggregateDecodedBytes': decoded_aggregate[0],
                   'inputs': rows, 'authenticatedInputs': sum(x['status'] == 'AUTHENTICATED_EXACT_RECIPE_SUPPORT_CONTENT' for x in rows),
                   'inputsNotStarted': [x['filename'] for x in spec['inputs'][len(rows):]],
                   'automaticRetries': 0, 'alternateRequests': 0, 'redirectsAllowed': False,
                   'sourceArchivesFetched': 0, 'sourceShellEvaluated': False,
                   'sourcePatchesApplied': False, 'securityBehaviorOrReproducerExecuted': False,
                   'G0Approved': False, 'legalClearance': False, 'securityClearance': False,
                   'productAcceptance': False, 'distributionAllowed': False,
                   'controllerCommit': args.expected_commit, 'specSHA256': args.expected_spec_sha256,
                   'collectorSHA256': spec['collector_sha256']}
        save(out / 'summary.json', summary, final=True)
        files = []
        for path in sorted(out.rglob('*')):
            require(not path.is_symlink(), 'Symlink in owned output')
            if path.is_file():
                require(path.stat().st_size <= MAX_RESPONSE, 'Owned file exceeds fixed per-response bound')
                data = path.read_bytes()
                files.append({'path': path.relative_to(out).as_posix(), 'bytes': len(data), 'sha256': sha(data)})
        require(sum(x['bytes'] for x in files) <= spec['limits']['maximum_owned_bytes'], 'Owned evidence storage cap')
        save(out / 'manifest.json', {'schema': 1, 'files': files,
                                    'scope': 'Exact declared local source text/API custody only; no patch application, behavior test, archive fetch or execution'}, final=True)
        print(json.dumps({'event': 'campaign_closed', 'status': status, 'authenticatedInputs': summary['authenticatedInputs'],
                          'requestsStarted': count, 'aggregateResponseBytes': aggregate[0],
                          'aggregateDecodedBytes': decoded_aggregate[0], 'failure': failure,
                          'summarySHA256': sha((out / 'summary.json').read_bytes())}, sort_keys=True), flush=True)
        signal.setitimer(signal.ITIMER_REAL, 0)
    return 0 if status == 'ALL_1_EXACT_RECIPE_SUPPORT_CONTENTS_AUTHENTICATED' else 1


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--execute-authorized-once', action='store_true', required=True)
    parser.add_argument('--expected-commit', required=True)
    parser.add_argument('--expected-spec-sha256', required=True)
    args = parser.parse_args()
    require(re.fullmatch(r'[0-9a-f]{64}', args.expected_spec_sha256), 'Expected full spec digest')
    os.umask(0o077)
    return run(args)


if __name__ == '__main__':
    sys.exit(main())
