#!/usr/bin/env python3
'One bounded fixed GNU readline3 raw-text custody operation; never evaluates or applies source patches.'
import argparse
import base64
import datetime
import hashlib
import http.client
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

REFERENCE = '24aa7058009ff57c1d0363cb8846a91b1dff87ae'
PROFILE = 'readline3'
PACKAGE = 'readline'
PREFIX = 'docs/runtime/linux/gnu-remote12-source-20261209/readline3'
APORTS_COMMIT = 'a854c03acdac188901fb012f7acbee70a36e8041'
RECIPE_PATH = 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/32-readline-main/APKBUILD'
RECIPE_IDENTITY = {'bytes': 2415, 'gitBlobID': '4e3e8299678264484b5650e7fd2fc18d0f83e2de', 'gitCommit': '24aa7058009ff57c1d0363cb8846a91b1dff87ae', 'path': 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/32-readline-main/APKBUILD', 'sha256': 'd6ea7771ae1475b0f0843ed543664beba1beea893a99000dbb34ef20878cf4e9', 'aportsCommit': 'a854c03acdac188901fb012f7acbee70a36e8041', 'upstreamRecipePath': 'main/readline/APKBUILD'}
RECIPE_SHA = 'd6ea7771ae1475b0f0843ed543664beba1beea893a99000dbb34ef20878cf4e9'
RECIPE_BLOB = '4e3e8299678264484b5650e7fd2fc18d0f83e2de'
LEXICAL_SHA = 'cfd0bee9047697e392204607316484cbd226db627d60dcfd7401a895b4a85f90'
AUTHENTICATION_SHA = '8df6f150be82e3bb577cee7150403e71a53239f22bebfc80bfaf68af4968d2cc'
HOST = 'ftp.gnu.org'
HTTP_PATH_PREFIX = '/gnu/readline/readline-8.3-patches/'
RECIPE_API_URL = 'https://gitlab.alpinelinux.org/api/v4/projects/alpine%2Faports/repository/files/main%2Freadline%2FAPKBUILD?ref=a854c03acdac188901fb012f7acbee70a36e8041'
RAW_SOURCE_DECLARATION = 'source="https://ftp.gnu.org/gnu/readline/readline-$_myver.tar.gz\n\tfix-ncurses-underlinking.patch\n\tinputrc\n\t"'
RAW_APPEND_LOOP = '_i=1\nwhile [ $_i -le ${pkgver##*.} ]; do\n\t_patch=$(printf "%03d" $_i)\n\t_name=$pkgname${_myver//./}-$_patch\n\tsource="$source\n\t\t$_name.patch::https://ftp.gnu.org/gnu/readline/readline-$_myver-patches/$_name"\n\t_i=$((_i+1))\ndone'
VERSION_ASSIGNMENTS = ['pkgname=readline', 'pkgver=8.3.3', 'pkgrel=1', '_myver=${pkgver%.*}']
CHECKSUM_ROWS = [{'filename': 'readline-8.3.tar.gz', 'sha512': '513002753dcf5db9213dbbb61d51217245f6a40d33b1dd45238e8062dfa8eef0c890b87a5548e11db959e842724fb572c4d3d7fb433773762a63c30efe808344'}, {'filename': 'fix-ncurses-underlinking.patch', 'sha512': '3fa096385feee5f6c01866ef220a92ba646dcebf59c6bba701bc5a3d234df899c37c8f7954b900aa2738c70697b7444da2c9b76dc64ba33c68dec02ac2244371'}, {'filename': 'inputrc', 'sha512': '5dbe872e94166aaed7ca2edec5a34ef9b13b254381e252cc6d851877b461579903cbb5b5dc588eabececcf1ebe636f6cb4da406cd01b64757f8c7e7f62e9a276'}, {'filename': 'readline83-001.patch', 'sha512': 'ced50af353ed527f6ec0eac5f65261f2ed208825ec72fe2acf5f0217f34f84f33dcbf01b895325f6b33664b5a426bac99506193e2ddb6eea8c79ccad37364b89'}, {'filename': 'readline83-002.patch', 'sha512': 'e45ad6443bd4e271ec8e8ab883de561b6420aec362b0b7f0256086cb5a023d946df55994ed99c76ceb191e8a25e8059ae9b553ef1d546626d671b80af292f04d'}, {'filename': 'readline83-003.patch', 'sha512': '6b3ebffe994d0cd4d3466b15e3aee9a73613109283a4442f3bf10e28edcd1204df824c71356d66d01ac21014a806023a101fedf94526a19f6f590d9ffdc864cd'}]
EXCLUDED_NAMES = ['readline-8.3.tar.gz', 'fix-ncurses-underlinking.patch', 'inputrc']
FIXED_INPUTS = [{'filename': 'readline83-001.patch', 'url': 'https://ftp.gnu.org/gnu/readline/readline-8.3-patches/readline83-001', 'path': '/gnu/readline/readline-8.3-patches/readline83-001', 'expectedSHA512FromExactRecipe': 'ced50af353ed527f6ec0eac5f65261f2ed208825ec72fe2acf5f0217f34f84f33dcbf01b895325f6b33664b5a426bac99506193e2ddb6eea8c79ccad37364b89', 'expectedBytes': None, 'expectedSHA256': None, 'status': 'NOT_REQUESTED'}, {'filename': 'readline83-002.patch', 'url': 'https://ftp.gnu.org/gnu/readline/readline-8.3-patches/readline83-002', 'path': '/gnu/readline/readline-8.3-patches/readline83-002', 'expectedSHA512FromExactRecipe': 'e45ad6443bd4e271ec8e8ab883de561b6420aec362b0b7f0256086cb5a023d946df55994ed99c76ceb191e8a25e8059ae9b553ef1d546626d671b80af292f04d', 'expectedBytes': None, 'expectedSHA256': None, 'status': 'NOT_REQUESTED'}, {'filename': 'readline83-003.patch', 'url': 'https://ftp.gnu.org/gnu/readline/readline-8.3-patches/readline83-003', 'path': '/gnu/readline/readline-8.3-patches/readline83-003', 'expectedSHA512FromExactRecipe': '6b3ebffe994d0cd4d3466b15e3aee9a73613109283a4442f3bf10e28edcd1204df824c71356d66d01ac21014a806023a101fedf94526a19f6f590d9ffdc864cd', 'expectedBytes': None, 'expectedSHA256': None, 'status': 'NOT_REQUESTED'}]
INSTALLED = {'apkControlChecksum': 'Q1QXpUotkNNmRE755xRYKAX+nZQMs=', 'aportsCommitDeclared': 'a854c03acdac188901fb012f7acbee70a36e8041', 'architecture': 'aarch64', 'authenticatedIndexRecordSHA256Inherited': '9f6f9ae23d52bfcef0a0b8945ded29e2bf392b30c7744def65afa86558777326', 'binaryReadOrRehashByThisTask': False, 'componentID': 'apk:aarch64/readline@8.3.3-r1', 'controlChecksumIsWholeAPKHash': False, 'declaredLicenseExpression': 'GPL-3.0-or-later', 'historicalSBOMSourceCoverage': {'completeCorrespondingSource': 'NOT_ESTABLISHED', 'declaredOriginAndCommitAreNotSourceRetrievalProof': True, 'exactRecipeEvidence': 'NOT_ESTABLISHED_IN_REFERENCED_EVIDENCE', 'originCoverageKey': None}, 'historicalSourceCoverageRewritten': False, 'installedSBOM': {'bytes': 321447, 'gitBlobID': '5ddb51051af3b680ad55125c864d165d0dbb2283', 'gitCommit': '20ae47d8fdddb1935ce3de84bf7d7a0c2d294293', 'path': 'docs/runtime/linux/apk-runtime-sbom-20261208/runtime-apk-sbom.json', 'sha256': 'ad786157f25cc2ee14245daa1e1b349b02361d8ae297cd5088ddb6913d1ce1b4'}, 'installedStatus': ['installed'], 'name': 'readline', 'originPackage': 'readline', 'version': '8.3.3-r1', 'wholeAPKIdentityInherited': {'authenticatedPayloadReceipt': {'bytes': 8723, 'gitBlob': '8d026378bf9907af32721a084806021e1ab82a6f', 'path': 'docs/runtime/linux/functional-compatibility-run-r6-20261208/receipts/authenticated-package-payloads.json', 'sha256': '49ea442001c4762644620c4572b32776baa28c6c6f25ab07b28a5af6e0717aa3'}, 'bytes': 129706, 'filename': 'readline-8.3.3-r1.apk', 'sha256': 'cb6835c250e155df7dc6a183e676a01c7e8858c08119769c167dd64a397e79da'}}
REFERENCES = [{'gitCommit': '24aa7058009ff57c1d0363cb8846a91b1dff87ae', 'path': 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/32-readline-main/APKBUILD', 'bytes': 2415, 'sha256': 'd6ea7771ae1475b0f0843ed543664beba1beea893a99000dbb34ef20878cf4e9', 'gitBlobID': '4e3e8299678264484b5650e7fd2fc18d0f83e2de', 'role': 'recipe', 'maximumBytes': 2415}, {'gitCommit': '24aa7058009ff57c1d0363cb8846a91b1dff87ae', 'path': 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/32-readline-main/response.body', 'bytes': 3652, 'sha256': '6c871902c64d0c74f896481e9c5dffd629216f17391904a59f8a9a916bc9584b', 'gitBlobID': 'a9a04770a64356b53676e4f7f2de829d25303240', 'role': 'recipeAPI', 'maximumBytes': 3652}, {'gitCommit': '24aa7058009ff57c1d0363cb8846a91b1dff87ae', 'path': 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/32-readline-main/response-receipt.json', 'bytes': 1924, 'sha256': 'ea97c52f888aae5b6996e829cc992befc0cce98b9c7bf43b7ed76bb3ee0b5819', 'gitBlobID': 'b309869bc5104a3c2cb4009de131191d52fd71a6', 'role': 'recipeResponse', 'maximumBytes': 1924}, {'gitCommit': '24aa7058009ff57c1d0363cb8846a91b1dff87ae', 'path': 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/32-readline-main/request.json', 'bytes': 707, 'sha256': 'df97f686b5d97d3906b14d83652e54994d996fac1f656d195f63f0c40e087a04', 'gitBlobID': '96cadcd6dc7b5233b0f94fbc7b510faabf2864c8', 'role': 'recipeRequest', 'maximumBytes': 707}, {'gitCommit': '24aa7058009ff57c1d0363cb8846a91b1dff87ae', 'path': 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/32-readline-main/authenticated-source.json', 'bytes': 1340, 'sha256': '8df6f150be82e3bb577cee7150403e71a53239f22bebfc80bfaf68af4968d2cc', 'gitBlobID': '2467a19d7c31ebd9fc5726013a970b0f46aa0a01', 'role': 'recipeAuthentication', 'maximumBytes': 1340}, {'gitCommit': '24aa7058009ff57c1d0363cb8846a91b1dff87ae', 'path': 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/32-readline-main/lexical-declarations.json', 'bytes': 7367, 'sha256': 'cfd0bee9047697e392204607316484cbd226db627d60dcfd7401a895b4a85f90', 'gitBlobID': 'e29a177c0352105c8c913cc81501d2a993dc80ec', 'role': 'recipeLexical', 'maximumBytes': 7367}, {'gitCommit': '20ae47d8fdddb1935ce3de84bf7d7a0c2d294293', 'path': 'docs/runtime/linux/apk-runtime-sbom-20261208/runtime-apk-sbom.json', 'bytes': 321447, 'sha256': 'ad786157f25cc2ee14245daa1e1b349b02361d8ae297cd5088ddb6913d1ce1b4', 'gitBlobID': '5ddb51051af3b680ad55125c864d165d0dbb2283', 'role': 'installedSBOM', 'maximumBytes': 321447}, {'gitCommit': 'c72fa741fe2cc56d751c397896116cc0a60536b1', 'path': 'docs/runtime/linux/netbase-raw-text-results-20261209/ledger-delta.json', 'bytes': 16546, 'sha256': 'e950aeef11ac77c2032180f8289f67f22dfb959e5be2c5c0588badc07ab0330f', 'gitBlobID': '799f183d30f68d7f28b9b1ad7e0a542efb50f3f5', 'role': 'currentLedger', 'maximumBytes': 16546}, {'gitCommit': 'c72fa741fe2cc56d751c397896116cc0a60536b1', 'path': 'docs/runtime/linux/netbase-raw-text-results-20261209/root-intake.json', 'bytes': 11724, 'sha256': '0836fd661e5831d57036638f114eade6d552a3643c935f1ec220f65a52c6dc5d', 'gitBlobID': 'e9f0ed9d9297033de4f0ff526682487da4f76bf3', 'role': 'currentIntake', 'maximumBytes': 11724}]
QUALIFICATION = {'reportPath': '/Users/m1/builds/hanlin-linux-gnu-remote12-source-qualification-ff770f81/public/qualification.json', 'reportBytes': 11165, 'reportSHA256': 'fd47d33851e09d1ad9c40eaa3931d71695b9f7ee1a4b5a7f2ee5a18a43f09aad', 'manifestPath': '/Users/m1/builds/hanlin-linux-gnu-remote12-source-qualification-ff770f81/public/manifest.json', 'manifestBytes': 1446, 'manifestSHA256': '09df1219e51abe8bef48b57201d80684b996bfcc4b6ae63ee47a9c17c83e20e2', 'historicalAcceptedCustodyAtQualification': 202}
HISTORICAL_LEDGER_SCOPE = {'schema': 1, 'type': 'two_additive_original_netbase_raw_text_custody_rows', 'acceptedSourceTimeBaseline': {'acceptedCount': 201, 'acceptedRoot': '3c4e2c73e03fa31a4d90dbbd5a127808184492b3', 'authority': 'Root acceptance handoff04:28UTC; exact existing Git bytes verified here.', 'currentCustodyDelta': 0, 'ledger': {'bytes': 76192, 'gitBlobID': '90065fcc20eb0cacbec7728fa200f2975f443b1f', 'gitCommit': '3c4e2c73e03fa31a4d90dbbd5a127808184492b3', 'path': 'docs/runtime/linux/remaining53-local-results-20261209/ledger-delta.json', 'sha256': '8603514093b190fdbbe70df9bb1231c0ab1e861e1d929aa845e7edefcbf7f43d'}, 'newResultVerificationPerformed': False, 'nodeTemplateNotCounted': True, 'schema': 1, 'total': 266}, 'literalChecksumRowAccountingOnly': {'acceptedAtSourceFreeze': 201, 'conditionalAfterNetbaseAcceptance': 203, 'conditionalIfRootSeparatelyAcceptsNode1AndNetbase': 204, 'conditionalUnresolvedAfterNetbaseAcceptance': 63, 'conditionalUnresolvedIfBothSeparatelyAccepted': 62, 'currentRootAcceptedTotalNotAsserted': True, 'netbaseAdditionalRows': 2, 'separateNode1AddedHere': 0, 'total': 266, 'withoutReferencedCustodyAtSourceFreeze': 65}, 'newDistinctRows': 2, 'rootAcceptance': 'PENDING', 'priorSnapshotModified': False, 'G0Approved': False, 'G1Approved': False}
REPOSITORY = Path('/Users/m1/builds/hanlin-linux-gnu-remote12-source-ff770f81')
OUTPUT = Path('/Users/m1/builds/hanlin-linux-gnu-readline3-raw-text-ff770f81-r1')
MAX_RESPONSE = 1024**2
MAX_AGGREGATE = 8 * 1024**2
CAMPAIGN_SECONDS = 600
WORK_SECONDS = 570
REQUEST_SECONDS = 20
MAX_REQUESTS = 14
EXPECTED_REQUESTS = 3
WRITER = None
SAFE_HEADER_NAMES = {'content-encoding', 'cache-control', 'content-disposition', 'ratelimit-observed', 'etag', 'content-length', 'last-modified', 'transfer-encoding', 'date', 'retry-after', 'ratelimit-remaining', 'ratelimit-limit', 'content-type', 'ratelimit-reset', 'x-request-id'}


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

def deadline_signal(signum, frame):
    raise DeadlineExceeded('Owned collector request/campaign deadline reached')

def cancellation_signal(signum, frame):
    raise StopOperation('Owned collector received signal ' + str(signum))

def arm(deadline, request=False):
    remaining = deadline - time.monotonic()
    require(remaining > 0, 'Campaign deadline reached')
    signal.setitimer(signal.ITIMER_REAL, min(REQUEST_SECONDS, remaining) if request else remaining)


def immutable_blob(path, expected, maximum, revision=REFERENCE):
    spec = revision + ':' + path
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
    require(not subprocess.check_output(['git', 'status', '--porcelain', '--untracked-files=all'],
                                        cwd=REPOSITORY, timeout=10).strip(), 'Controller worktree must be clean')
    directory = REPOSITORY / PREFIX
    require(Path(__file__).resolve() == directory / 'collect_raw_text.py', 'Controller path identity')
    for name in ('collect_raw_text.py', 'specification.json'):
        actual = (directory / name).read_bytes()
        require(len(actual) <= 256 * 1024, 'Controller input size cap')
        frozen = subprocess.check_output(['git', 'cat-file', 'blob',
                                          args.expected_commit + ':' + PREFIX + '/' + name],
                                         cwd=REPOSITORY, timeout=10)
        require(actual == frozen, 'Frozen controller input changed: ' + name)
    raw = (directory / 'specification.json').read_bytes()
    require(sha(raw) == args.expected_spec_sha256, 'Specification digest mismatch')
    spec = unique_json(raw)
    require(spec['schema'] == 1 and spec['purpose'] == 'exact-gnu-remote12-raw-text-custody'
            and spec['profile'] == PROFILE, 'Wrong fixed GNU profile')
    require(spec['collector_sha256'] == sha(Path(__file__).read_bytes()), 'Collector digest mismatch')
    require(spec['references'] == REFERENCES and spec['source_qualification'] == QUALIFICATION,
            'Frozen references or source qualification changed')
    require(spec['recipe'] == RECIPE_IDENTITY and spec['installed_component'] == INSTALLED,
            'Exact recipe or installed identity changed')
    require(spec['initial_source_declaration'] == RAW_SOURCE_DECLARATION
            and spec['append_loop'] == RAW_APPEND_LOOP
            and spec['version_assignments'] == VERSION_ASSIGNMENTS
            and spec['checksum_universe'] == CHECKSUM_ROWS
            and spec['excluded_checksum_names'] == EXCLUDED_NAMES,
            'Complete original literal declarations/checksum universe changed')
    retained, admissions = {}, []
    for reference in REFERENCES:
        value = immutable_blob(reference['path'], reference['sha256'], reference['bytes'],
                               revision=reference['gitCommit'])
        blob = hashlib.sha1(b'blob ' + str(len(value)).encode() + b'\0' + value).hexdigest()
        require(len(value) == reference['bytes'] and blob == reference['gitBlobID'],
                'Exact retained reference size/Git blob mismatch')
        require(reference['role'] not in retained, 'Duplicate fixed reference role')
        retained[reference['role']] = value
        admissions.append(dict(reference, actualBytes=len(value), actualSHA256=sha(value),
                               actualGitBlobID=blob))
    recipe = retained['recipe']
    text = recipe.decode('utf-8', errors='strict')
    api = unique_json(retained['recipeAPI'])
    authentication = unique_json(retained['recipeAuthentication'])
    request = unique_json(retained['recipeRequest'])
    response = unique_json(retained['recipeResponse'])
    lexical = unique_json(retained['recipeLexical'])
    require(api['encoding'] == 'base64' and type(api['size']) is int
            and api['size'] == len(recipe)
            and base64.b64decode(api['content'], validate=True) == recipe,
            'Saved official API content differs from exact recipe')
    require(api['file_name'] == 'APKBUILD' and api['file_path'] == 'main/' + PACKAGE + '/APKBUILD'
            and api['ref'] == api['commit_id'] == APORTS_COMMIT
            and api['content_sha256'] == RECIPE_SHA and api['blob_id'] == RECIPE_BLOB,
            'Saved official API recipe identity mismatch')
    require(authentication['ref'] == authentication['commit_id'] == APORTS_COMMIT
            and authentication['file_path'] == api['file_path']
            and authentication['file_name'] == 'APKBUILD'
            and authentication['content_sha256'] == authentication['decodedSHA256'] == RECIPE_SHA
            and authentication['blob_id'] == authentication['computedGitBlob'] == RECIPE_BLOB
            and type(authentication['size']) is int
            and authentication['size'] == authentication['decodedBytes'] == len(recipe),
            'Original retained authentication mismatch')
    require(request['url'] == RECIPE_API_URL and request['expectedPath'] == api['file_path']
            and request['expectedAportsCommit'] == APORTS_COMMIT and request['method'] == 'GET'
            and request['retries'] == 0 and request['redirectsAllowed'] is False,
            'Original saved recipe request mismatch')
    require(response['httpStatus'] == 200 and response['responseBodyComplete'] is True
            and response['error'] is None and response['responseURL'] == RECIPE_API_URL
            and response['responseBodySHA256'] == sha(retained['recipeAPI'])
            and response['decodedRecipeSHA256'] == RECIPE_SHA
            and response['status'] == 'AUTHENTICATED_EXACT_RECIPE_CONTENT',
            'Original saved recipe response mismatch')
    require(lexical['shellEvaluated'] is False and lexical['sourceURLsResolved'] is False,
            'Retained lexical scope mismatch')
    for assignment in VERSION_ASSIGNMENTS:
        require(text.splitlines().count(assignment) == 1, 'Exact version assignment changed')
    require(text.count(RAW_SOURCE_DECLARATION) == 1 and text.count(RAW_APPEND_LOOP) == 1
            and len(re.findall(r'(?m)^source=', text)) == 1,
            'Full literal initial declaration or patch-appending loop mismatch')
    matches = list(re.finditer(r'(?ms)^sha512sums="\n(.*?)"\n\Z', text))
    require(len(matches) == 1, 'One complete terminal literal checksum block required')
    checksums = []
    for line in matches[0].group(1).splitlines():
        pair = re.fullmatch(r'([0-9a-f]{128})  ([A-Za-z0-9_.+-]+)', line)
        require(pair is not None, 'Nonliteral checksum row')
        checksums.append({'filename': pair.group(2), 'sha512': pair.group(1)})
    require(checksums == CHECKSUM_ROWS
            and len({x['filename'] for x in checksums}) == len(checksums),
            'Complete ordered checksum universe mismatch')
    require({x['filename'] for x in checksums}
            == {x['filename'] for x in FIXED_INPUTS} | set(EXCLUDED_NAMES),
            'Selected/excluded checksum scope mismatch')
    sbom = unique_json(retained['installedSBOM'])
    components = [x for x in sbom['components'] if x['name'] == PACKAGE]
    require(len(components) == 1, 'One exact installed component required')
    component = components[0]
    for field in ('name', 'originPackage', 'version', 'architecture', 'aportsCommitDeclared',
                  'componentID', 'apkControlChecksum', 'authenticatedIndexRecordSHA256Inherited'):
        require(component[field] == INSTALLED[field], 'Installed component identity mismatch: ' + field)
    require(component['installedStatus'] == ['installed'], 'Original installed status mismatch')
    payload = component['artifactProvenance']
    require(payload['archiveSHA256'] == INSTALLED['wholeAPKIdentityInherited']['sha256']
            and payload['archiveBytesActual'] == INSTALLED['wholeAPKIdentityInherited']['bytes'],
            'Inherited whole APK identity differs; no binary reread')
    current = unique_json(retained['currentIntake'])
    require(current['custodyBefore'] == 202 and current['custodyAfter'] == 204
            and current['unresolvedAfter'] == 62 and current['totalRows'] == 266
            and current['newDistinctRows'] == 2 and current['G0Approved'] is False
            and current['G1Approved'] is False,
            'Frozen current204 custody intake mismatch')
    ledger = unique_json(retained['currentLedger'])
    require(spec['historical_ledger_scope'] == HISTORICAL_LEDGER_SCOPE,
            'Frozen historical ledger scope specification mismatch')
    require({'schema': ledger['schema'], 'type': ledger['type'],
             'acceptedSourceTimeBaseline': ledger['acceptedSourceTimeBaseline'],
             'literalChecksumRowAccountingOnly': ledger['literalChecksumRowAccountingOnly'],
             'newDistinctRows': ledger['newDistinctRows'],
             'rootAcceptance': ledger['rootAcceptance'],
             'priorSnapshotModified': ledger['priorSnapshotModified'],
             'G0Approved': ledger['G0Approved'], 'G1Approved': ledger['G1Approved']}
            == HISTORICAL_LEDGER_SCOPE,
            'Exact frozen historical ledger object/schema mismatch')
    require(spec['inputs'] == FIXED_INPUTS and len(FIXED_INPUTS) == EXPECTED_REQUESTS
            and 0 < EXPECTED_REQUESTS <= MAX_REQUESTS == 14,
            'Exact ordered fixed raw inputs or ceiling changed')
    sums = {x['filename']: x['sha512'] for x in CHECKSUM_ROWS}
    seen = set()
    for candidate in FIXED_INPUTS:
        name = candidate['filename']
        require(re.fullmatch(r'[A-Za-z0-9_.+-]+', name) and name not in seen,
                'Unsafe or duplicate fixed alias')
        seen.add(name)
        require(candidate['url'] == 'https://' + HOST + candidate['path']
                and candidate['path'].startswith(HTTP_PATH_PREFIX)
                and '?' not in candidate['path'] and '#' not in candidate['path']
                and '..' not in candidate['path'], 'Only exact frozen GNU HTTPS paths')
        remote_name = candidate['path'].rsplit('/', 1)[1]
        require(name == remote_name if PACKAGE == 'bash' else name == remote_name + '.patch',
                'Readline .patch suffix belongs only to the local alias')
        require(candidate['expectedSHA512FromExactRecipe'] == sums[name]
                and candidate['expectedBytes'] is None and candidate['expectedSHA256'] is None
                and candidate['status'] == 'NOT_REQUESTED', 'Fixed recipe checksum or unknown payload status changed')
    limits = {'maximum_requests': MAX_REQUESTS, 'expected_requests': EXPECTED_REQUESTS,
              'maximum_response_bytes': MAX_RESPONSE, 'maximum_aggregate_response_bytes': MAX_AGGREGATE,
              'maximum_owned_bytes': 64 * 1024**2, 'minimum_host_free_bytes': 128 * 1024**2,
              'request_seconds': REQUEST_SECONDS, 'work_seconds': WORK_SECONDS,
              'closeout_reserve_seconds': 30, 'campaign_seconds': CAMPAIGN_SECONDS,
              'maximum_header_bytes': 65536, 'maximum_error_prefix_bytes': 65536}
    require(spec['limits'] == limits and spec['output_root'] == str(OUTPUT),
            'Fixed byte/time/output bounds changed')
    require(spec['execution_envelope'] == {'outer_process_seconds': 600, 'sentinel_seconds': 660}
            and spec['status'] == 'SOURCE_ONLY_NOT_RUN',
            'Frozen outer envelope or historical source-only status changed')
    require(not OUTPUT.exists() and not OUTPUT.is_symlink(), 'Fresh owned path required; no replay')
    require(OUTPUT.parent.resolve() == OUTPUT.parent and OUTPUT.parent.is_dir(), 'Owned output parent identity')
    require(shutil.disk_usage(OUTPUT.parent).free >= limits['minimum_host_free_bytes'],
            'Own storage margin unavailable')
    return spec, raw, admissions


def authenticate_raw_body(body, candidate):
    require(0 < len(body) <= MAX_RESPONSE, 'Empty or oversized raw text')
    digest512 = hashlib.sha512(body).hexdigest()
    require(digest512 == candidate['expectedSHA512FromExactRecipe'],
            'Raw bytes differ from exact original APKBUILD SHA512; capture retained')
    body.decode('utf-8', errors='strict')
    require(b'\x00' not in body, 'NUL is not accepted in these fixed text inputs')
    return {'filename': candidate['filename'], 'requestURL': candidate['url'],
            'rawBytes': len(body), 'rawSHA256': sha(body), 'rawSHA512': digest512,
            'recipeAportsCommit': APORTS_COMMIT, 'recipeSHA256': RECIPE_SHA,
            'originalRecipeSHA512Verified': True, 'textUTF8ValidatedAfterChecksum': True,
            'bytesNormalizedOrRewritten': False, 'archiveParsingPerformed': False,
            'sourceOrPatchExecuted': False, 'remoteCommitVerified': False,
            'attestationScope': 'Exact raw HTTPS entity bytes and retained recipe SHA512 custody only; no upstream Git identity, build correspondence or legal acceptance.'}


def request_once(out, number, row, candidate, aggregate, authenticated_aggregate, deadline):
    require(number <= MAX_REQUESTS and number <= EXPECTED_REQUESTS, 'Request count cap')
    request_deadline = min(deadline, time.monotonic() + REQUEST_SECONDS)
    arm(request_deadline)
    name = str(number).zfill(2) + '-' + candidate['filename']
    target = out / 'requests' / name
    target.mkdir(parents=True, exist_ok=False)
    request_data = {'number': number, 'method': 'GET', 'url': candidate['url'],
                    'origin': PACKAGE, 'recipeAportsCommit': APORTS_COMMIT,
                    'localAlias': candidate['filename'], 'httpPath': candidate['path'],
                    'expectedRecipeSHA512': candidate['expectedSHA512FromExactRecipe'],
                    'startedAtUTC': now(), 'startedMonotonic': time.monotonic(),
                    'requestDeadlineSeconds': max(0.0, request_deadline - time.monotonic()),
                    'requestHeaders': {'Accept': 'text/plain, application/octet-stream',
                                       'Accept-Encoding': 'identity', 'Connection': 'close',
                                       'User-Agent': 'Hanlin-Source-Custody/1'},
                    'authorizationOrCookiesSent': False, 'redirectsAllowed': False, 'retries': 0}
    save(target / 'request.json', request_data)
    capture_path = target / 'response.body'
    state = {'schema': 1, 'status': 'STARTED', 'httpStatus': None, 'safeHeaders': {},
             'responseBodyPath': 'response.body', 'responseBodyBytes': 0,
             'responseBodyComplete': False, 'aggregateResponseBytesBefore': aggregate[0],
             'errorBodyIsBoundedPrefix': False, 'entityBytesOnlyNotHTTPFraming': True,
             'redirectsFollowed': 0, 'error': None}
    connection, stream = None, None
    body = bytearray()
    identity = None
    try:
        require(time.monotonic() < request_deadline, 'Request deadline before connection')
        connection = http.client.HTTPSConnection(HOST,
                        timeout=min(REQUEST_SECONDS, max(0.001, request_deadline - time.monotonic())),
                        context=ssl.create_default_context())
        connection.request('GET', candidate['path'], headers=request_data['requestHeaders'])
        stream = connection.getresponse()
        state['httpStatus'] = stream.status
        state['responseRequestedURL'] = candidate['url']
        headers = stream.getheaders()
        require(sum(len(k) + len(v) + 4 for k, v in headers) <= 65536, 'HTTP header size exceeded')
        safe_headers = {}
        for key, value in headers:
            lower = key.lower()
            if lower in SAFE_HEADER_NAMES:
                require(lower not in safe_headers, 'Duplicate relevant response header: ' + lower)
                require(len(value) <= 8192, 'Oversized retained header value')
                safe_headers[lower] = value
        state['safeHeaders'] = safe_headers
        require(len(encoded(safe_headers)) <= 32768, 'Retained header capture exceeds32KiB')
        require(safe_headers.get('content-encoding', 'identity').strip().lower() == 'identity',
                'Unexpected HTTP content encoding')
        transfer = safe_headers.get('transfer-encoding')
        require(transfer is None or transfer.strip().lower() == 'chunked', 'Unsupported HTTP transfer encoding')
        length = safe_headers.get('content-length')
        require(length is None or transfer is None, 'Ambiguous length and transfer encoding')
        if length is not None:
            require(re.fullmatch(r'[0-9]+', length), 'Ambiguous content length')
            length = int(length)
        successful_http = state['httpStatus'] == 200
        capture_cap = MAX_RESPONSE if successful_http else 65536
        if successful_http and length is not None:
            require(0 < length <= MAX_RESPONSE and length <= MAX_AGGREGATE - aggregate[0],
                    'Declared raw response exceeds per-file or remaining aggregate cap')
        with capture_path.open('xb') as handle:
            while True:
                require(time.monotonic() < request_deadline, 'Request deadline during raw body')
                remaining = min(capture_cap - len(body), MAX_AGGREGATE - aggregate[0])
                if length is not None:
                    remaining = min(remaining, length - len(body))
                    if remaining == 0 and len(body) == length:
                        state['responseBodyComplete'] = True
                        break
                if remaining <= 0 and not successful_http:
                    state['errorBodyIsBoundedPrefix'] = True
                    break
                require(remaining > 0, 'Raw byte cap reached without proven EOF')
                read_error = None
                try:
                    chunk = stream.read(min(65536, remaining))
                except http.client.IncompleteRead as error:
                    chunk, read_error = error.partial, error
                require(isinstance(chunk, bytes) and len(chunk) <= remaining,
                        'HTTP reader exceeded requested byte bound')
                if chunk:
                    aggregate[0] += len(chunk)
                    body.extend(chunk)
                    WRITER.charge(len(chunk))
                    handle.write(chunk)
                if read_error is not None:
                    raise read_error
                if not chunk:
                    state['responseBodyComplete'] = True
                    break
            if length is not None and len(body) != length:
                state['responseBodyComplete'] = False
                if successful_http:
                    raise StopOperation('Truncated raw response body')
                state['errorBodyIsBoundedPrefix'] = True
        require(successful_http, 'Terminal HTTP status without retry/redirect/fallback: ' + str(state['httpStatus']))
        require(state['responseBodyComplete'], 'Complete raw HTTP entity required')
        require(time.monotonic() < request_deadline, 'Request deadline before raw authentication')
        identity = authenticate_raw_body(bytes(body), candidate)
        require(authenticated_aggregate[0] + len(body) <= MAX_AGGREGATE, 'Authenticated raw aggregate cap')
        payload_path = target / candidate['filename']
        require(not payload_path.exists() and not payload_path.is_symlink(), 'Raw alias path must be fresh')
        capture_path.rename(payload_path)
        capture_path = payload_path
        state['responseBodyPath'] = candidate['filename']
        authenticated_aggregate[0] += len(body)
        save(target / 'authenticated-source.json', identity)
        require(time.monotonic() < request_deadline, 'Request deadline during raw authentication closure')
        state.update({'status': 'AUTHENTICATED_EXACT_RECIPE_RAW_TEXT',
                      'rawSHA256': identity['rawSHA256'], 'rawSHA512': identity['rawSHA512'],
                      'rawBytes': identity['rawBytes'], 'remoteCommitVerified': False})
        return state, identity, target.relative_to(out).as_posix()
    except BaseException as error:
        state['status'] = 'FAILED_STOPPED'
        state['error'] = {'type': type(error).__name__, 'message': str(error)}
        raise
    finally:
        # Original bounded closure pattern, with the30-second campaign reserve
        # still armed while closing a partial raw response. No child process.
        signal.setitimer(signal.ITIMER_REAL, max(0.001, deadline + 30 - time.monotonic()))
        if stream is not None:
            stream.close()
        if connection is not None:
            connection.close()
        if not capture_path.exists():
            WRITER.write(capture_path, b'', final=True)
        captured_body = capture_path.read_bytes()
        require(len(captured_body) <= MAX_RESPONSE, 'Owned raw capture exceeds per-file cap')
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
    spec, spec_raw, admissions = validate_spec(args)
    out = OUTPUT
    out.mkdir(mode=0o700, exist_ok=False)
    WRITER = EvidenceWriter(out)
    aggregate, authenticated_aggregate = [0], [0]
    rows, count, failure = [], 0, None
    status = 'STARTED'
    header = {'schema': 1, 'purpose': spec['purpose'], 'profile': PROFILE, 'startedAtUTC': started,
              'controllerCommit': args.expected_commit, 'collectorSHA256': spec['collector_sha256'],
              'specSHA256': args.expected_spec_sha256, 'lexicalDeclarationsSHA256': LEXICAL_SHA,
              'recipeAuthenticationSHA256': AUTHENTICATION_SHA,
              'recipeSHA256': RECIPE_SHA, 'recipeGitBlob': RECIPE_BLOB, 'recipeAportsCommit': APORTS_COMMIT,
              'pythonVersion': sys.version, 'tlsLibrary': ssl.OPENSSL_VERSION,
              'hostFreeBytesAtStart': shutil.disk_usage(out).free,
              'limits': spec['limits'], 'proxyEnvironmentIgnored': True, 'externalCredentialsUsed': False,
              'sourceShellEvaluation': False, 'runtimeOrTestOrArchiveOrSignatureOrIndexExecution': False}
    try:
        save(out / 'one-campaign-marker.json', header)
        WRITER.write(out / 'specification.json', spec_raw)
        WRITER.write(out / 'collector.py', Path(__file__).read_bytes())
        save(out / 'reference-admission.json', {'schema': 1, 'references': admissions,
                                               'acceptedCustodyAtFrozenSource': 204,
                                               'newCustodyFromSourcePreparation': 0})
        for candidate in spec['inputs']:
            require(time.monotonic() < deadline, 'Campaign work deadline reached before next request')
            count += 1
            row = {'origin': PACKAGE, 'filename': candidate['filename'],
                   'httpPath': candidate['path'], 'recipeAportsCommit': APORTS_COMMIT,
                   'expectedRecipeSHA512': candidate['expectedSHA512FromExactRecipe'],
                   'requestNumber': count, 'status': 'REQUEST_STARTED',
                   'requestDirectory': 'requests/' + str(count).zfill(2) + '-' + candidate['filename']}
            rows.append(row)
            state, identity, relative = request_once(out, count, row, candidate,
                                                       aggregate, authenticated_aggregate, deadline)
            require(time.monotonic() < deadline, 'Campaign deadline reached during request closure')
            require(state['status'] == 'AUTHENTICATED_EXACT_RECIPE_RAW_TEXT', 'Required raw-text authentication failed')
            row.update({'status': state['status'], 'httpStatus': state['httpStatus'], 'requestDirectory': relative,
                        'rawPayloadPath': relative + '/' + candidate['filename'], 'rawBytes': identity['rawBytes'],
                        'rawSHA256': identity['rawSHA256'], 'rawSHA512': identity['rawSHA512'],
                        'remoteCommitVerified': False})
            print(json.dumps({'event': 'raw_text_closed', 'filename': row['filename'], 'status': row['status'],
                              'requestsCompleted': count, 'aggregateResponseBytes': aggregate[0],
                              'aggregateAuthenticatedRawBytes': authenticated_aggregate[0]}), flush=True)
        require(count == EXPECTED_REQUESTS and all(r['status'] == 'AUTHENTICATED_EXACT_RECIPE_RAW_TEXT' for r in rows),
                'Exact fixed-profile completion required')
        require(time.monotonic() < deadline, 'Campaign deadline reached before acceptance')
        status = 'ALL_FIXED_GNU_RAW_TEXTS_AUTHENTICATED'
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
                   'aggregateResponseBytes': aggregate[0], 'aggregateAuthenticatedRawBytes': authenticated_aggregate[0],
                   'inputs': rows, 'authenticatedInputs': sum(x['status'] == 'AUTHENTICATED_EXACT_RECIPE_RAW_TEXT' for x in rows),
                   'inputsNotStarted': [x['filename'] for x in spec['inputs'][len(rows):]],
                   'automaticRetries': 0, 'alternateRequests': 0, 'redirectsAllowed': False,
                   'sourceArchivesFetched': 0, 'sourceShellEvaluated': False,
                   'sourcePatchesApplied': False, 'securityBehaviorOrReproducerExecuted': False,
                   'G0Approved': False, 'legalClearance': False, 'securityClearance': False,
                   'productAcceptance': False, 'distributionAllowed': False,
                   'controllerCommit': args.expected_commit, 'specSHA256': args.expected_spec_sha256,
                   'collectorSHA256': spec['collector_sha256'], 'profile': PROFILE,
                   'remoteCommitVerified': False, 'acceptedCustodyAtFrozenSource': 204}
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
                                    'scope': 'Exact fixed GNU raw-text/recipe checksum custody only; no upstream Git identity, patch application, behavior test, archive fetch or execution'}, final=True)
        print(json.dumps({'event': 'campaign_closed', 'status': status, 'authenticatedInputs': summary['authenticatedInputs'],
                          'requestsStarted': count, 'aggregateResponseBytes': aggregate[0],
                          'aggregateAuthenticatedRawBytes': authenticated_aggregate[0], 'failure': failure,
                          'summarySHA256': sha((out / 'summary.json').read_bytes())}, sort_keys=True), flush=True)
        signal.setitimer(signal.ITIMER_REAL, 0)
    return 0 if status == 'ALL_FIXED_GNU_RAW_TEXTS_AUTHENTICATED' else 1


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
