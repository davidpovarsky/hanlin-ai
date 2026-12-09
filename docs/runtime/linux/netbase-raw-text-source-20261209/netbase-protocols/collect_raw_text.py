#!/usr/bin/env python3
"""One exact-recipe netbase raw-text custody profile using the original finite HTTPS lineage."""
import argparse
import base64
import datetime
import hashlib
import http.client
import json
import os
from pathlib import Path
import signal
import ssl
import stat
import subprocess
import sys
import time


REPO = Path('/Users/m1/builds/hanlin-linux-netbase-raw-source-ff770f81')
PREFIX = 'docs/runtime/linux/netbase-raw-text-source-20261209/netbase-protocols'
OUTPUT = Path('/Users/m1/builds/hanlin-linux-netbase-protocols-raw-text-ff770f81-r1')
REFERENCE = '24aa7058009ff57c1d0363cb8846a91b1dff87ae'
LEDGER_REFERENCE = '4dbcbe5d5768fdf8b0b5c0458aa2e01fc280e2d5'
REF_PREFIX = 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/03-alpine-baselayout-main/'
LEDGER_PATH = 'docs/runtime/linux/apk-runtime-sbom-20261208/source-recovery-ledger/result/source-coverage.json'
URL = 'https://salsa.debian.org/md/netbase/-/raw/v6.4/etc/protocols'
HTTP_PATH = '/md/netbase/-/raw/v6.4/etc/protocols'
PAYLOAD_NAME = 'protocols-6.4'
ORIGINAL_VERSION = '6.4'
APORTS_REVISION = '5b1304f9d08f9bd7f8780f7d0cf47f99518b6a65'
EXPECTED_SHA512 = '3a00083bcdf5a9e884c9d07877d52311e3d99e79cbee656e236ba06e08ba0dddb7ba76494fdc9dd1a826c48e197a790a69e6bb458e9df64832d6b5e904e9fd15'
RAW_SOURCE_TOKEN = 'protocols-$_nbver::https://salsa.debian.org/md/netbase/-/raw/v$_nbver/etc/protocols'
RAW_SOURCE_DECLARATION = 'source="crontab\n\tcolor_prompt.sh.disabled\n\t20locale.sh\n\tusr_merge_nag.sh\n\n\taliases.conf\n\tblacklist.conf\n\ti386.conf\n\n\tgroup\n\tinittab\n\tpasswd\n\tprofile\n\tprotocols-$_nbver::https://salsa.debian.org/md/netbase/-/raw/v$_nbver/etc/protocols\n\tservices-$_nbver::https://salsa.debian.org/md/netbase/-/raw/v$_nbver/etc/services\n\thier.7\n\t"'
CHECKSUM_NAMES = frozenset(('20locale.sh', 'aliases.conf', 'blacklist.conf', 'color_prompt.sh.disabled', 'crontab', 'group', 'hier.7', 'i386.conf', 'inittab', 'passwd', 'profile', 'protocols-6.4', 'services-6.4', 'usr_merge_nag.sh'))
MIB = 1024 * 1024
BODY_CAP = MIB
STORAGE_CAP = 64 * MIB
METADATA_CAP = 8 * MIB
TOTAL_SECONDS = 600
WORK_SECONDS = 570
REQUEST_SECONDS = 20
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
            require(total <= BODY_CAP, 'received file exceeds raw-body cap')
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
    origin_rows = [row for row in ledger['originGroups'] if row['originPackage'] == 'alpine-baselayout']
    require(len(origin_rows) == 1, 'one original alpine-baselayout origin required')
    origin = origin_rows[0]
    require(origin['aportsCommitDeclared'] == APORTS_REVISION,
            'frozen original alpine-baselayout ledger identity mismatch')
    package_identity = {(row['name'], row['version'], row['architecture']) for row in origin['packages']}
    require(len(origin['packages']) == 2 and package_identity ==
            {('alpine-baselayout', '3.8.0-r0', 'aarch64'),
             ('alpine-baselayout-data', '3.8.0-r0', 'aarch64')}, 'closed installed package identity mismatch')
    recipe = docs[REF_PREFIX + 'APKBUILD']
    api_bytes = docs[REF_PREFIX + 'response.body']
    api = json.loads(api_bytes)
    response = json.loads(docs[REF_PREFIX + 'response-receipt.json'])
    request = json.loads(docs[REF_PREFIX + 'request.json'])
    auth = json.loads(docs[REF_PREFIX + 'authenticated-source.json'])
    lexical = json.loads(docs[REF_PREFIX + 'lexical-declarations.json'])
    require(api['ref'] == api['commit_id'] == APORTS_REVISION, 'aports API revision mismatch')
    require(api['file_path'] == 'main/alpine-baselayout/APKBUILD' and api['encoding'] == 'base64', 'wrong recipe API')
    require(base64.b64decode(api['content'], validate=True) == recipe, 'recipe API bytes mismatch')
    require(api['content_sha256'] == sha(recipe) and api['blob_id'] == git_blob(recipe)
            and api['size'] == len(recipe), 'recipe API content identity mismatch')
    require(response['httpStatus'] == 200 and response['responseBodyComplete'] is True
            and response['status'] == 'AUTHENTICATED_EXACT_RECIPE_CONTENT'
            and response['responseBodySHA256'] == sha(api_bytes)
            and response['decodedRecipeSHA256'] == sha(recipe)
            and response['decodedRecipeBytes'] == len(recipe), 'retained response binding mismatch')
    require(request['expectedAportsCommit'] == APORTS_REVISION
            and request['expectedPath'] == 'main/alpine-baselayout/APKBUILD'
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
    for name, value in [('pkgname', 'alpine-baselayout'), ('pkgver', '3.8.0'), ('pkgrel', '0')]:
        require(text.splitlines().count(name + '=' + value) == 1 and
                [d['literalValueIfUnambiguous'] for d in declarations if d['name'] == name] == [value],
                'ambiguous literal package identity declaration')
    require([line for line in text.splitlines() if line.startswith('_nbver=')] == ['_nbver=6.4'],
            'one exact raw netbase version declaration required; no evaluation')
    source_rows = [d for d in declarations if d['name'] == 'source']
    require(len(source_rows) == 1 and source_rows[0]['simpleLexicalCaptureComplete'] is True,
            'one complete retained initial source declaration required')
    source_text = source_rows[0]['rawAssignmentOrFirstLine']
    require(source_text == RAW_SOURCE_DECLARATION and text.count(source_text) == 1,
            'complete original source declaration mismatch')
    require(source_text.splitlines().count('\t' + RAW_SOURCE_TOKEN) == 1,
            'one exact original aliased source token required')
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
    require(len(origin['literalChecksumRows']) == len(declared) == 14 and recorded == declared
            and set(declared) == CHECKSUM_NAMES,
            'complete original14 checksum universe mismatch')
    require(declared.get(PAYLOAD_NAME) == EXPECTED_SHA512,
            'one fixed alias original recipe checksum mismatch')
    require(PAYLOAD_NAME == 'protocols-6.4' and URL == 'https://salsa.debian.org/md/netbase/-/raw/v6.4/etc/protocols'
            and HTTP_PATH == '/md/netbase/-/raw/v6.4/etc/protocols' and RAW_SOURCE_TOKEN == 'protocols-$_nbver::https://salsa.debian.org/md/netbase/-/raw/v$_nbver/etc/protocols',
            'fixed literal alias/URL/path mapping changed')
    return {'exactRecipeSHA256': sha(recipe), 'recipeGitBlobID': git_blob(recipe),
            'aportsRevision': APORTS_REVISION, 'sourceVersion': ORIGINAL_VERSION,
            'officialRecipeResponseSHA256': sha(api_bytes), 'referenceDocuments': len(docs),
            'installedPackagesInClosedLedger': origin['packages'],
            'fixedAliasMapping': {'rawVersionAssignment': '_nbver=6.4',
                                 'rawSourceToken': RAW_SOURCE_TOKEN, 'alias': PAYLOAD_NAME,
                                 'resultURL': URL, 'genericExpansion': False, 'shellEvaluated': False},
            'remoteNamedRef': 'v6.4', 'remoteCommitVerified': False,
            'otherDeclaredInputsExcludedFromThisOperation':
                [{'filename': name, 'declaredSHA512': declared[name]}
                 for name in declared if name != PAYLOAD_NAME],
            'otherDeclaredInputCount': 13, 'totalOriginalChecksumRows': 14,
            'sourceOrPatchExecuted': False, 'archiveParsingPerformed': False,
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
    connection = http.client.HTTPSConnection('salsa.debian.org', timeout=REQUEST_SECONDS,
                                            context=ssl.create_default_context())
    request_deadline = min(deadline, time.monotonic() + REQUEST_SECONDS)
    signal.setitimer(signal.ITIMER_REAL, max(0.001, request_deadline - time.monotonic()))
    try:
        receipt['requestCount'] = 1
        receipt['requestStartedUTC'] = utc()
        connection.request('GET', HTTP_PATH, headers={'Accept': 'text/plain, application/octet-stream',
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
        require(length is None or 0 < length <= BODY_CAP, 'HTTP raw-text length outside cap')
        encodings = [v.lower().strip() for k, v in headers if k.lower() == 'content-encoding']
        require(not encodings or encodings == ['identity'], 'unexpected HTTP content encoding')
        count = 0
        with raw.open('xb') as stream:
            while True:
                require(time.monotonic() < request_deadline, 'single request deadline exceeded')
                if count == BODY_CAP:
                    require(length == count, 'raw-body cap reached without exact declared completion')
                    break
                block = response.read(min(65536, BODY_CAP - count))
                if not block:
                    break
                stream.write(block)
                count += len(block)
                if count % MIB < 65536:
                    storage_observation()
        require(count > 0 and (length is None or count == length), 'incomplete HTTP raw-text body')
        receipt['responseBodyComplete'] = True
        receipt['requestFinishedUTC'] = utc()
    finally:
        connection.close()
        signal.setitimer(signal.ITIMER_REAL, max(0.001, deadline - time.monotonic()))
    identity = digest_file(raw)
    receipt['receivedBodyIdentity'] = identity
    require(identity['sha512'] == EXPECTED_SHA512, 'exact APKBUILD SHA512 mismatch; bytes retained')
    body = raw.read_bytes()
    require(len(body) == identity['bytes'] and 0 < len(body) <= BODY_CAP,
            'bounded received raw-text identity mismatch')
    body.decode('utf-8', errors='strict')
    require(b'\x00' not in body, 'NUL is not accepted in these fixed text inputs')
    payload = OUTPUT / PAYLOAD_NAME
    raw.rename(payload)
    receipt['qualifiedRawText'] = dict(identity, filename=PAYLOAD_NAME, privatePath=str(payload))
    receipt['recipePayloadSHA512Verified'] = True
    receipt['textUTF8ValidatedAfterChecksum'] = True
    receipt['bytesNormalizedOrRewritten'] = False
    receipt['archiveParsingPerformed'] = False
    receipt['sourceOrPatchExecuted'] = False
    receipt['remoteCommitVerified'] = False
    receipt['sourceCustodyQualified'] = True
    receipt['status'] = 'ORIGINAL_NETBASE_PROTOCOLS_RAW_TEXT_RECIPE_SHA512_VERIFIED'


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--execute-authorized-once', action='store_true', required=True)
    parser.add_argument('--expected-commit', required=True)
    parser.add_argument('--expected-plan-sha256', required=True)
    args = parser.parse_args()
    started = time.monotonic()
    deadline = started + WORK_SECONDS
    closeout_deadline = started + TOTAL_SECONDS
    receipt = {'schema': 1, 'unit': 'NETBASE_PROTOCOLS_ORIGINAL_RAW_TEXT', 'startedUTC': utc(),
               'controllerCommit': args.expected_commit, 'status': 'FAILED', 'requestCount': 0,
               'sourceCustodyQualified': False, 'sourceVersion': ORIGINAL_VERSION,
               'sourceInputKind': 'RAW_TEXT', 'sourceGitRevision': None,
               'remoteNamedRef': 'v6.4', 'remoteCommitVerified': False,
               'productAcceptance': False, 'distributionAllowed': False, 'signatureVerified': False,
               'packageInstallations': 0, 'nativeExecutions': 0, 'archiveParsingPerformed': False,
               'sourceOrPatchExecuted': False, 'url': URL, 'alias': PAYLOAD_NAME,
               'maximumRequests': 1, 'retries': 0, 'substitutions': 0,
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
        require(script == REPO / PREFIX / 'collect_raw_text.py', 'unexpected controller path')
        for name in ('collect_raw_text.py', 'plan.json', 'reference-bindings.json'):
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
        require(plan['sourceInputKind'] == 'RAW_TEXT' and plan['payloadFilename'] == PAYLOAD_NAME
                and plan['expectedPayloadBytes'] is None and plan['expectedPayloadSHA256'] is None,
                'raw-text profile or unobserved-payload identity mismatch')
        require(plan['collectorSHA256'] == sha(script.read_bytes()), 'collector digest mismatch')
        require(plan['literalAliasMapping'] == {'rawVersionAssignment': '_nbver=6.4', 'rawSourceToken': 'protocols-$_nbver::https://salsa.debian.org/md/netbase/-/raw/v$_nbver/etc/protocols', 'alias': 'protocols-6.4', 'url': 'https://salsa.debian.org/md/netbase/-/raw/v6.4/etc/protocols', 'httpPath': '/md/netbase/-/raw/v6.4/etc/protocols', 'expectedSHA512': '3a00083bcdf5a9e884c9d07877d52311e3d99e79cbee656e236ba06e08ba0dddb7ba76494fdc9dd1a826c48e197a790a69e6bb458e9df64832d6b5e904e9fd15', 'remoteNamedRef': 'v6.4', 'remoteCommitVerified': False, 'genericExpansion': False},
                'fixed original alias association mismatch')
        require(plan['bounds'] == {'maximumHTTPRequests': 1, 'requestDeadlineSeconds': 20, 'workDeadlineSeconds': 570, 'closeoutReserveSeconds': 30, 'outerTotalDeadlineSeconds': 600, 'maximumRawBodyBytes': 1048576, 'maximumHTTPHeaderBytes': 65536, 'errorResponsePrefixBytes': 65536, 'maximumMetadataBytes': 8388608, 'maximumOwnedStorageBytes': 67108864, 'redirects': 0, 'retries': 0, 'alternateURLs': 0},
                'fixed original-or-tighter transport bounds mismatch')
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
