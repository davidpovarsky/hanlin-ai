#!/usr/bin/env python3
"""One bounded official exact-revision APKBUILD custody operation.

Only the first unit of the frozen recovery proposal is accepted. No shell,
package manager, compiler, archive, signature, index or runtime operation exists.
"""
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
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

PROPOSAL_PATH = 'docs/runtime/linux/apk-source-recovery-proposal-20261208/proposal.json'
PROPOSAL_SHA = '0e472eac23bc5784bab858ad645a8a2e23b1b28f18b1d57747ccf3cad14d9abb'
PROJECTION_PATH = 'docs/runtime/linux/apk-runtime-sbom-20261208/runtime-apk-sbom.json'
PROJECTION_SHA = 'ad786157f25cc2ee14245daa1e1b349b02361d8ae297cd5088ddb6913d1ce1b4'
ORIGIN = 'https://gitlab.alpinelinux.org'
API_PREFIX = '/api/v4/projects/alpine%2Faports/repository/files/'
MAX_RESPONSE = 512 * 1024
MAX_DECODED = 256 * 1024
MAX_AGGREGATE = 24 * 1024**2
CAMPAIGN_SECONDS = 600
REQUEST_SECONDS = 20
MAX_REQUESTS = 45
WRITER = None
SOURCE_KEYS = ('pkgname', 'pkgver', 'pkgrel', 'pkgdesc', 'url', 'arch', 'license',
               'source', 'sha512sums', 'makedepends', 'depends', 'checkdepends',
               'subpackages', 'options', 'builddir', 'provides', 'replaces', 'triggers', 'install')
SAFE_HEADER_NAMES = {
    'date', 'content-type', 'content-length', 'content-encoding', 'etag', 'last-modified',
    'cache-control', 'location', 'retry-after', 'ratelimit-limit', 'ratelimit-name',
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


def bounded_input(path, maximum, expected):
    require(path.is_file() and not path.is_symlink(), 'Regular immutable input required: ' + str(path))
    require(path.stat().st_size <= maximum, 'Input exceeds bound')
    data = path.read_bytes()
    require(len(data) <= maximum and sha(data) == expected, 'Input digest/size mismatch: ' + str(path))
    return data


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


def validate_spec(path, expected_sha, repository):
    raw = bounded_input(path, 256 * 1024, expected_sha)
    spec = unique_json(raw)
    require(set(spec) == {'schema', 'purpose', 'collector_sha256', 'repository', 'output_root',
                          'proposal_sha256', 'projection_sha256', 'origins', 'limits'}, 'Specification shape')
    require(spec['schema'] == 1 and spec['purpose'] == 'ordinary-exact-aports-recipe-custody-unit1', 'Specification scope')
    require(Path(spec['repository']).resolve() == repository, 'Repository identity')
    require(spec['collector_sha256'] == sha(Path(__file__).read_bytes()), 'Collector source identity')
    require(spec['proposal_sha256'] == PROPOSAL_SHA and spec['projection_sha256'] == PROJECTION_SHA, 'Evidence basis')
    proposal_raw = bounded_input(repository / PROPOSAL_PATH, 256 * 1024, PROPOSAL_SHA)
    projection_raw = bounded_input(repository / PROJECTION_PATH, 1024**2, PROJECTION_SHA)
    proposal = unique_json(proposal_raw)
    projection = unique_json(projection_raw)
    first = proposal['firstBoundedUnit']
    require(spec['origins'] == first['origins'] and len(spec['origins']) == 38, 'Exact first-unit origin/request plan')
    expected_limits = {'maximum_requests': MAX_REQUESTS, 'maximum_response_bytes': MAX_RESPONSE,
                       'maximum_decoded_bytes': MAX_DECODED, 'maximum_aggregate_response_bytes': MAX_AGGREGATE,
                       'campaign_seconds': CAMPAIGN_SECONDS, 'request_seconds': REQUEST_SECONDS,
                       'minimum_host_free_bytes': 512 * 1024**2, 'maximum_owned_bytes': 64 * 1024**2}
    require(spec['limits'] == expected_limits, 'Fixed limits changed')
    missing = {(x['originPackage'], x['aportsCommitDeclared']): x for x in projection['originGroups']
               if x['exactRecipeEvidence'] is None}
    require(len(missing) == 38, 'Projection missing-origin scope')
    seen = set()
    request_count = 0
    for row in spec['origins']:
        name, revision = row['origin'], row['expectedAportsCommit']
        require(re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9+_.-]*', name) and name not in ('busybox', 'apk-tools'),
                'Only first-unit APKBUILD origins are allowed')
        require(re.fullmatch(r'[0-9a-f]{40}', revision), 'Full immutable aports revision required')
        require((name, revision) in missing and name not in seen, 'Duplicate/unbound origin')
        require(sorted(x['name'] for x in row['actualInstalledPackages']) == missing[(name, revision)]['packages'],
                'Installed package evidence mismatch')
        seen.add(name)
        candidates = row['candidateRecipeRequests']
        require(1 <= len(candidates) <= 2, 'Finite candidate list')
        for index, candidate in enumerate(candidates):
            path = candidate['candidatePath']
            require(path in ('main/' + name + '/APKBUILD', 'community/' + name + '/APKBUILD'), 'Recipe-only path')
            require(candidate['url'] == url_for(path, revision), 'Exact official API URL')
            require(candidate['requestOrder'] == index + 1, 'Candidate order')
            require(candidate['expectedDecodedSHA256'] is None and candidate['expectedGitBlob'] is None,
                    'Do not invent uncaptured source hashes')
        require(len({x['url'] for x in candidates}) == len(candidates), 'Duplicate candidate URL')
        request_count += len(candidates)
    require(request_count == 45 and len(seen) == 38, '38 origins /45 maximum requests required')
    out = Path(spec['output_root'])
    require(out == Path('/Users/m1/builds/hanlin-linux-apk-recipes-ff770f81') and not out.exists(),
            'Exact fresh owned output root required')
    require(out.parent.resolve() == out.parent and out.parent.is_dir(), 'Output parent identity')
    require(shutil.disk_usage(out.parent).free >= expected_limits['minimum_host_free_bytes'], 'Insufficient measured storage')
    return spec, raw, proposal_raw, projection_raw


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


def source_observations(text):
    """Lexical source observations only; never evaluate APKBUILD shell or scope."""
    lines = text.splitlines(keepends=True)
    declarations = []
    for index, line in enumerate(lines):
        match = re.match(r'^([A-Za-z_][A-Za-z0-9_]*)=(.*?)(?:\n)?$', line)
        if not match or match.group(1) not in SOURCE_KEYS:
            continue
        name, value = match.groups()
        raw_assignment = line.rstrip('\n')
        literal = None
        complete = False
        count = 1
        if re.fullmatch(r'[-A-Za-z0-9_./+:]+', value):
            literal, complete = value, True
        elif value.startswith(('"', "'")):
            quote = value[0]
            # Only the simple quoted form is captured. Shell escapes, nested
            # quotes, concatenation or substitutions are never interpreted.
            tail = value + ('\n' if line.endswith('\n') else '') + ''.join(lines[index + 1:])
            expression = r'^' + re.escape(quote) + r'([^' + re.escape(quote) + r'\\]*)' + re.escape(quote) + r'[ \t]*(?:#[^\n]*)?(?:\n|$)'
            found = re.match(expression, tail)
            if found:
                raw_assignment = name + '=' + found.group(0).rstrip('\n')
                count = raw_assignment.count('\n') + 1
                complete = True
                if quote == "'" or not any(x in found.group(1) for x in ('$', '`', '\\')):
                    literal = found.group(1)
        declarations.append({'name': name, 'startLine': index + 1, 'endLine': index + count,
                             'rawAssignmentOrFirstLine': raw_assignment,
                             'simpleLexicalCaptureComplete': complete,
                             'literalValueIfUnambiguous': literal,
                             'interpretation': 'LITERAL_ONLY_NO_SHELL_EVALUATION' if literal is not None else 'COMPUTED_OR_UNRESOLVED_NOT_EVALUATED',
                             'scopeAnalysis': 'NOT_PERFORMED; occurrences are lexical, including any unindented function-local assignment'})
    return {'scope': 'Raw recipe is authoritative; these observations do not resolve shell expressions, dependency selection or source completeness.',
            'declarations': declarations,
            'requestedFieldsWithoutLexicalOccurrence': sorted(set(SOURCE_KEYS) - {x['name'] for x in declarations}),
            'sourceURLsResolved': False, 'shellEvaluated': False, 'legalOrBuildAcceptance': False}


def authenticate_api(body, headers, row, candidate):
    content = unique_json(body)
    require(type(content) is dict, 'Expected official file API object')
    required = ('file_name', 'file_path', 'size', 'encoding', 'content', 'content_sha256',
                'ref', 'blob_id', 'commit_id', 'last_commit_id', 'execute_filemode')
    require(all(key in content for key in required), 'Missing API identity fields')
    revision, path = row['expectedAportsCommit'], candidate['candidatePath']
    require(content['file_name'] == 'APKBUILD' and content['file_path'] == path, 'API file/path identity mismatch')
    require(content['ref'] == revision and content['commit_id'] == revision, 'API exact revision identity mismatch')
    require(content['encoding'] == 'base64' and type(content['content']) is str, 'API encoding mismatch')
    require(type(content['size']) is int and 0 < content['size'] <= MAX_DECODED, 'Decoded file size invalid/oversize')
    require(type(content['execute_filemode']) is bool, 'API file-mode field')
    for key in ('blob_id', 'commit_id', 'last_commit_id'):
        require(type(content[key]) is str and re.fullmatch(r'[0-9a-f]{40}', content[key]), 'Invalid Git identity field')
    require(type(content['content_sha256']) is str and re.fullmatch(r'[0-9a-f]{64}', content['content_sha256']), 'Invalid API SHA256')
    # GitLab may wrap base64 at newline boundaries; permit only those ASCII
    # separators and retain the original JSON bytes unchanged.
    compact = content['content'].replace('\n', '').replace('\r', '')
    require(len(compact) <= 4 * ((MAX_DECODED + 2) // 3), 'Encoded payload exceeds decoded bound')
    decoded = base64.b64decode(compact, validate=True)
    require(len(decoded) == content['size'] and sha(decoded) == content['content_sha256'], 'Decoded byte/SHA identity mismatch')
    git_blob = hashlib.sha1(b'blob ' + str(len(decoded)).encode() + b'\0' + decoded).hexdigest()
    require(git_blob == content['blob_id'], 'Git blob identity mismatch')
    text = decoded.decode('utf-8')
    require('\0' not in text, 'NUL in text recipe')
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
                     'matchedSafeIdentityHeaders': compared,
                     'attestationScope': 'Official HTTPS API byte/content/Git-blob/ref custody; not a signed source attestation or binary reproduction.'})
    return decoded, identity, source_observations(text)


def request_once(opener, out, number, row, candidate, aggregate, deadline):
    require(number <= MAX_REQUESTS, 'Request count cap')
    arm(deadline, request=True)
    name = str(number).zfill(2) + '-' + row['origin'] + '-' + candidate['candidatePath'].split('/')[0]
    target = out / 'requests' / name
    target.mkdir(parents=True, exist_ok=False)
    request_data = {'number': number, 'method': 'GET', 'url': candidate['url'],
                    'origin': row['origin'], 'expectedAportsCommit': row['expectedAportsCommit'],
                    'expectedPath': candidate['candidatePath'], 'candidateOrder': candidate['requestOrder'],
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
        if status == 404:
            state['status'] = 'EXPLICIT_OFFICIAL_ORIGIN_404'
        else:
            require(status == 200, 'Terminal HTTP status ' + str(status))
            content_type = safe_headers.get('content-type', '').split(';', 1)[0].strip().lower()
            require(content_type == 'application/json', 'Expected official JSON content type')
            decoded, identity, observations = authenticate_api(bytes(body), safe_headers, row, candidate)
            require(len(encoded(observations)) <= 512 * 1024, 'Lexical observation size cap')
            WRITER.write(target / 'APKBUILD', decoded)
            save(target / 'authenticated-source.json', identity)
            save(target / 'lexical-declarations.json', observations)
            state['status'] = 'AUTHENTICATED_EXACT_RECIPE_CONTENT'
            state['decodedRecipeSHA256'] = identity['decodedSHA256']
            state['decodedRecipeBytes'] = identity['decodedBytes']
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
    repository = args.repository.resolve()
    spec, spec_raw, proposal_raw, projection_raw = validate_spec(args.spec, args.expected_spec_sha256, repository)
    out = Path(spec['output_root'])
    out.mkdir(exist_ok=False)
    WRITER = EvidenceWriter(out)
    started = now()
    start_mono = time.monotonic()
    deadline = start_mono + CAMPAIGN_SECONDS
    saved_handlers = {sig: signal.getsignal(sig) for sig in (signal.SIGALRM, signal.SIGTERM, signal.SIGINT)}
    signal.signal(signal.SIGALRM, deadline_signal)
    signal.signal(signal.SIGTERM, cancellation_signal)
    signal.signal(signal.SIGINT, cancellation_signal)
    aggregate = [0]
    rows = []
    count = 0
    failure = None
    status = 'STARTED'
    header = {'schema': 1, 'purpose': spec['purpose'], 'startedAtUTC': started,
              'collectorSHA256': spec['collector_sha256'], 'specSHA256': args.expected_spec_sha256,
              'proposalSHA256': PROPOSAL_SHA, 'projectionSHA256': PROJECTION_SHA,
              'pythonVersion': sys.version, 'tlsLibrary': ssl.OPENSSL_VERSION,
              'hostFreeBytesAtStart': shutil.disk_usage(out).free,
              'limits': spec['limits'], 'proxyEnvironmentIgnored': True,
              'externalCredentialsUsed': False, 'sourceShellEvaluation': False,
              'runtimeOrTestOrArchiveOrSignatureOrIndexExecution': False}
    try:
        arm(deadline)
        save(out / 'execution-start.json', header)
        WRITER.write(out / 'specification.json', spec_raw)
        WRITER.write(out / 'collector.py', Path(__file__).read_bytes())
        opener = urllib.request.build_opener(urllib.request.ProxyHandler({}), NoRedirect(),
                                             urllib.request.HTTPSHandler(context=ssl.create_default_context()))
        for origin in spec['origins']:
            row = {'origin': origin['origin'], 'expectedAportsCommit': origin['expectedAportsCommit'],
                   'actualInstalledPackages': origin['actualInstalledPackages'], 'attempts': [],
                   'status': 'NOT_REQUESTED'}
            rows.append(row)
            for candidate in origin['candidateRecipeRequests']:
                count += 1
                attempt = {'requestNumber': count,
                           'path': 'requests/' + str(count).zfill(2) + '-' + origin['origin'] + '-' + candidate['candidatePath'].split('/')[0],
                           'status': 'STARTED', 'responseReceipt': 'response-receipt.json'}
                row['attempts'].append(attempt)
                row['status'] = 'REQUEST_STARTED'
                state, identity, relative = request_once(opener, out, count, origin, candidate, aggregate, deadline)
                require(time.monotonic() < deadline, 'Campaign deadline reached during request closure')
                attempt.update({'path': relative, 'httpStatus': state['httpStatus'], 'status': state['status']})
                if state['status'] == 'AUTHENTICATED_EXACT_RECIPE_CONTENT':
                    row['status'] = state['status']
                    row['recipePath'] = relative + '/APKBUILD'
                    row['decodedSHA256'] = identity['decodedSHA256']
                    row['decodedBytes'] = identity['decodedBytes']
                    row['gitBlob'] = identity['computedGitBlob']
                    break
                require(state['status'] == 'EXPLICIT_OFFICIAL_ORIGIN_404', 'Only explicit404 permits a declared alternate')
                row['status'] = 'NOT_FOUND_AT_FIXED_CANDIDATES'
            print(json.dumps({'event': 'origin_closed', 'origin': row['origin'], 'status': row['status'],
                              'requestsCompleted': count, 'aggregateResponseBytes': aggregate[0]}), flush=True)
        require(time.monotonic() < deadline, 'Campaign deadline reached before completion')
        status = ('ALL_38_EXACT_RECIPE_CONTENTS_AUTHENTICATED'
                  if all(row['status'] == 'AUTHENTICATED_EXACT_RECIPE_CONTENT' for row in rows)
                  else 'COMPLETED_WITH_EXPLICIT_MISSING_RECIPES')
    except BaseException as error:
        status = 'FAILED_STOPPED_NO_RETRY'
        failure = {'type': type(error).__name__, 'message': str(error)}
        if rows and rows[-1]['status'] == 'REQUEST_STARTED':
            rows[-1]['status'] = 'REQUEST_FAILED_STOPPED'
            if rows[-1]['attempts']:
                rows[-1]['attempts'][-1]['status'] = 'FAILED_STOPPED_SEE_RESPONSE_RECEIPT'
    finally:
        signal.setitimer(signal.ITIMER_REAL, 0)
        for sig, previous in saved_handlers.items():
            signal.signal(sig, previous)
        finished = now()
        summary = {'schema': 1, 'status': status, 'failure': failure, 'startedAtUTC': started, 'finishedAtUTC': finished,
                   'durationSeconds': time.monotonic() - start_mono, 'requestsStarted': count,
                   'aggregateResponseBytes': aggregate[0], 'origins': rows,
                   'authenticatedRecipes': sum(x['status'] == 'AUTHENTICATED_EXACT_RECIPE_CONTENT' for x in rows),
                   'originsNotStarted': [x['origin'] for x in spec['origins'][len(rows):]],
                   'automaticRetries': 0, 'alternateRequestsRule': 'Explicit404 at exact URL only; fixed declared candidate only',
                   'sourceArchivesFetched': 0, 'sourceShellEvaluated': False,
                   'G0Approved': False, 'legalClearance': False, 'securityClearance': False,
                   'productAcceptance': False, 'distributionAllowed': False,
                   'specSHA256': args.expected_spec_sha256, 'collectorSHA256': spec['collector_sha256']}
        save(out / 'summary.json', summary, final=True)
        files = []
        for path in sorted(out.rglob('*')):
            if path.is_file():
                data = path.read_bytes()
                files.append({'path': path.relative_to(out).as_posix(), 'bytes': len(data), 'sha256': sha(data)})
        require(sum(x['bytes'] for x in files) <= spec['limits']['maximum_owned_bytes'], 'Owned evidence storage cap')
        save(out / 'manifest.json', {'schema': 1, 'files': files,
                                    'scope': 'Newly captured recipe/text custody only; no prior binaries rehashed'}, final=True)
        print(json.dumps({'event': 'campaign_closed', 'status': status,
                          'authenticatedRecipes': summary['authenticatedRecipes'], 'requestsStarted': count,
                          'aggregateResponseBytes': aggregate[0], 'failure': failure,
                          'summarySHA256': sha((out / 'summary.json').read_bytes())}, sort_keys=True), flush=True)
    return 0 if status == 'ALL_38_EXACT_RECIPE_CONTENTS_AUTHENTICATED' else 1


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--repository', type=Path, required=True)
    parser.add_argument('--spec', type=Path, required=True)
    parser.add_argument('--expected-spec-sha256', required=True)
    args = parser.parse_args()
    require(re.fullmatch(r'[0-9a-f]{64}', args.expected_spec_sha256), 'Expected full spec digest')
    return run(args)


if __name__ == '__main__':
    sys.exit(main())
