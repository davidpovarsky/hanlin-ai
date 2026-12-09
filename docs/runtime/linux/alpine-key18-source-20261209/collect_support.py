#!/usr/bin/env python3
"""One bounded original alpine-keys public-source custody profile; never parses, imports or trusts keys."""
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
LEXICAL_PATH = 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/04-alpine-keys-main/lexical-declarations.json'
LEXICAL_SHA = '7fd1e74696437ce8d677b214e9b1d8666df488eb34b539f08b1ba2993600147a'
AUTHENTICATION_PATH = 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/04-alpine-keys-main/authenticated-source.json'
AUTHENTICATION_SHA = '60488abe7f2b8684f5fb1f4dd4989ac5753f44a271ecff14737efc185480af60'
RECIPE_PATH = 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/04-alpine-keys-main/APKBUILD'
RECIPE_SHA = 'cb352e13b9e481b424763bd36d3afdb81ac308e508abed15eb7175530050bd3f'
RECIPE_BLOB = 'ce73c58e12d1687ca50e27c962c159aaf99e6180'
APORTS_COMMIT = 'b9f23becced4d7b3ccc0fa0f28530243ccd314a0'
PREFIX = 'docs/runtime/linux/alpine-key18-source-20261209'
REPOSITORY = Path('/Users/m1/builds/hanlin-linux-alpine-key18-source-ff770f81')
OUTPUT = Path('/Users/m1/builds/hanlin-linux-alpine-key18-local-inputs-ff770f81-r1')
ORIGIN = 'https://gitlab.alpinelinux.org'
API_PREFIX = '/api/v4/projects/alpine%2Faports/repository/files/'
MAX_RESPONSE = 2 * 1024**2
MAX_DECODED = 1024**2
MAX_AGGREGATE = 16 * 1024**2
MAX_DECODED_AGGREGATE = 8 * 1024**2
CAMPAIGN_SECONDS = 600
WORK_SECONDS = 570
REQUEST_SECONDS = 20
MAX_REQUESTS = 18
WRITER = None
ALLOWED_FILES = frozenset(('alpine-devel@lists.alpinelinux.org-58199dcc.rsa.pub', 'alpine-devel@lists.alpinelinux.org-616ae350.rsa.pub', 'alpine-devel@lists.alpinelinux.org-524d27bb.rsa.pub', 'alpine-devel@lists.alpinelinux.org-616adfeb.rsa.pub', 'alpine-devel@lists.alpinelinux.org-616a9724.rsa.pub', 'alpine-devel@lists.alpinelinux.org-5243ef4b.rsa.pub', 'alpine-devel@lists.alpinelinux.org-61666e3f.rsa.pub', 'alpine-devel@lists.alpinelinux.org-4a6a0840.rsa.pub', 'alpine-devel@lists.alpinelinux.org-5261cecb.rsa.pub', 'alpine-devel@lists.alpinelinux.org-6165ee59.rsa.pub', 'alpine-devel@lists.alpinelinux.org-58cbb476.rsa.pub', 'alpine-devel@lists.alpinelinux.org-616abc23.rsa.pub', 'alpine-devel@lists.alpinelinux.org-58e4f17d.rsa.pub', 'alpine-devel@lists.alpinelinux.org-616ac3bc.rsa.pub', 'alpine-devel@lists.alpinelinux.org-5e69ca50.rsa.pub', 'alpine-devel@lists.alpinelinux.org-60ac2099.rsa.pub', 'alpine-devel@lists.alpinelinux.org-616db30d.rsa.pub', 'alpine-devel@lists.alpinelinux.org-66ba20fe.rsa.pub'))
SELECTED_FILES = ('alpine-devel@lists.alpinelinux.org-58199dcc.rsa.pub', 'alpine-devel@lists.alpinelinux.org-616ae350.rsa.pub', 'alpine-devel@lists.alpinelinux.org-524d27bb.rsa.pub', 'alpine-devel@lists.alpinelinux.org-616adfeb.rsa.pub', 'alpine-devel@lists.alpinelinux.org-616a9724.rsa.pub', 'alpine-devel@lists.alpinelinux.org-5243ef4b.rsa.pub', 'alpine-devel@lists.alpinelinux.org-61666e3f.rsa.pub', 'alpine-devel@lists.alpinelinux.org-4a6a0840.rsa.pub', 'alpine-devel@lists.alpinelinux.org-5261cecb.rsa.pub', 'alpine-devel@lists.alpinelinux.org-6165ee59.rsa.pub', 'alpine-devel@lists.alpinelinux.org-58cbb476.rsa.pub', 'alpine-devel@lists.alpinelinux.org-616abc23.rsa.pub', 'alpine-devel@lists.alpinelinux.org-58e4f17d.rsa.pub', 'alpine-devel@lists.alpinelinux.org-616ac3bc.rsa.pub', 'alpine-devel@lists.alpinelinux.org-5e69ca50.rsa.pub', 'alpine-devel@lists.alpinelinux.org-60ac2099.rsa.pub', 'alpine-devel@lists.alpinelinux.org-616db30d.rsa.pub', 'alpine-devel@lists.alpinelinux.org-66ba20fe.rsa.pub')
EXPECTED_RAW_ARCH_TABLE = '_arch_keys="\n\taarch64:alpine-devel@lists.alpinelinux.org-58199dcc.rsa.pub\n\taarch64:alpine-devel@lists.alpinelinux.org-616ae350.rsa.pub\n\tarmhf,armv7:alpine-devel@lists.alpinelinux.org-524d27bb.rsa.pub\n\tarmv7:alpine-devel@lists.alpinelinux.org-616adfeb.rsa.pub\n\tarmhf:alpine-devel@lists.alpinelinux.org-616a9724.rsa.pub\n\n\tx86:alpine-devel@lists.alpinelinux.org-5243ef4b.rsa.pub\n\tx86:alpine-devel@lists.alpinelinux.org-61666e3f.rsa.pub\n\tx86,x86_64:alpine-devel@lists.alpinelinux.org-4a6a0840.rsa.pub\n\tx86_64:alpine-devel@lists.alpinelinux.org-5261cecb.rsa.pub\n\tx86_64:alpine-devel@lists.alpinelinux.org-6165ee59.rsa.pub\n\n\tppc64le:alpine-devel@lists.alpinelinux.org-58cbb476.rsa.pub\n\tppc64le:alpine-devel@lists.alpinelinux.org-616abc23.rsa.pub\n\n\ts390x:alpine-devel@lists.alpinelinux.org-58e4f17d.rsa.pub\n\ts390x:alpine-devel@lists.alpinelinux.org-616ac3bc.rsa.pub\n\n\tmips64:alpine-devel@lists.alpinelinux.org-5e69ca50.rsa.pub\n\n\triscv64:alpine-devel@lists.alpinelinux.org-60ac2099.rsa.pub\n\triscv64:alpine-devel@lists.alpinelinux.org-616db30d.rsa.pub\n\n\tloongarch64:alpine-devel@lists.alpinelinux.org-66ba20fe.rsa.pub\n\t"'
EXPECTED_SOURCE_APPEND_LOOP = 'for _i in $_arch_keys; do\n\tsource="$source ${_i#*:}"\ndone'
EXPECTED_SOURCE_APPEND_LINE = '\tsource="$source ${_i#*:}"'
EXPECTED_LEXICAL_SOURCE_DECLARATIONS = []
EXPECTED_ARCH_KEY_ROWS = (('aarch64', 'alpine-devel@lists.alpinelinux.org-58199dcc.rsa.pub'), ('aarch64', 'alpine-devel@lists.alpinelinux.org-616ae350.rsa.pub'), ('armhf,armv7', 'alpine-devel@lists.alpinelinux.org-524d27bb.rsa.pub'), ('armv7', 'alpine-devel@lists.alpinelinux.org-616adfeb.rsa.pub'), ('armhf', 'alpine-devel@lists.alpinelinux.org-616a9724.rsa.pub'), ('x86', 'alpine-devel@lists.alpinelinux.org-5243ef4b.rsa.pub'), ('x86', 'alpine-devel@lists.alpinelinux.org-61666e3f.rsa.pub'), ('x86,x86_64', 'alpine-devel@lists.alpinelinux.org-4a6a0840.rsa.pub'), ('x86_64', 'alpine-devel@lists.alpinelinux.org-5261cecb.rsa.pub'), ('x86_64', 'alpine-devel@lists.alpinelinux.org-6165ee59.rsa.pub'), ('ppc64le', 'alpine-devel@lists.alpinelinux.org-58cbb476.rsa.pub'), ('ppc64le', 'alpine-devel@lists.alpinelinux.org-616abc23.rsa.pub'), ('s390x', 'alpine-devel@lists.alpinelinux.org-58e4f17d.rsa.pub'), ('s390x', 'alpine-devel@lists.alpinelinux.org-616ac3bc.rsa.pub'), ('mips64', 'alpine-devel@lists.alpinelinux.org-5e69ca50.rsa.pub'), ('riscv64', 'alpine-devel@lists.alpinelinux.org-60ac2099.rsa.pub'), ('riscv64', 'alpine-devel@lists.alpinelinux.org-616db30d.rsa.pub'), ('loongarch64', 'alpine-devel@lists.alpinelinux.org-66ba20fe.rsa.pub'))
EXPECTED_CHECKSUM_PAIRS = [('e4f9e314f8e506fba2cb3e599c6412a036ec37ce3a54990fc7d80a821d8728f40ee3b4aa8a15218d50341fa785d9ddf7c7471f45018c6a2065ab13664a1aa9e9', 'alpine-devel@lists.alpinelinux.org-58199dcc.rsa.pub'), ('51a5ec21283fe218809b2325202e1f8c9b2551705db48254b9d48a04f4ed0075de51e9886c4704647ffb309fd32d9850d14013848a53038039e85011251fe1cc', 'alpine-devel@lists.alpinelinux.org-616ae350.rsa.pub'), ('698fda502f70365a852de3c10636eadfc4f70a7a00f096581119aef665e248b787004ceef63f4c8cb18c6f88d18b8b1bd6b3c5d260e79e6d73a3cc09537b196e', 'alpine-devel@lists.alpinelinux.org-524d27bb.rsa.pub'), ('a98095a626f2dcbda73ffd8873ba2d609ee1d881f5da13b0eb3469ddd58b06440b4b0b2f791b037c88073e9a17c6dfc62dc1a4c8491bed871524d772ef04ad24', 'alpine-devel@lists.alpinelinux.org-616adfeb.rsa.pub'), ('7aa5526a88519ae91f997bf914a9bd3d230b21c011587f155ce22c4bb94b70181b28590027eb555d96d1122dffb8242c1fb044228e99b4e9b7650fcf6f5121c7', 'alpine-devel@lists.alpinelinux.org-616a9724.rsa.pub'), ('e18e65ee911eb1f8ea869f758e8f2c94cf2ac254ee7ab90a3de1d47b94a547c2066214abf710da21910ebedc0153d05fd4fe579cc5ce24f46e0cfd29a02b1a68', 'alpine-devel@lists.alpinelinux.org-5243ef4b.rsa.pub'), ('b89d825e6af73687339848817791b294e2404162e2e069d9212d76d4ee53d6216eb75421a07b02f9778ef57dbb27962b2436247264eea1a1d882967ca0c18724', 'alpine-devel@lists.alpinelinux.org-61666e3f.rsa.pub'), ('2d4064cbe09ff958493ec86bcb925af9b7517825d1d9d8d00f2986201ad5952f986fea83d1e2c177e92130700bafa8c0bff61411b3cdb59a41e460ed719580a6', 'alpine-devel@lists.alpinelinux.org-4a6a0840.rsa.pub'), ('721134f289ab1e7dde9158359906017daee40983199fe55f28206c8cdc46b8fcf177a36f270ce374b0eba5dbe01f68cbb3e385ae78a54bb0a2ed1e83a4d820a5', 'alpine-devel@lists.alpinelinux.org-5261cecb.rsa.pub'), ('8b9c2208c904c9f34d9d01d3d68b224208530e684265df214deb8c9e6b4b19633aa48a405e673249c9e93a8ee194a336e951cd82a4e27e5e66e85fdc5e0d495e', 'alpine-devel@lists.alpinelinux.org-6165ee59.rsa.pub'), ('bb5a3df8fac14a62d5936fb3722873fa6a121219b703cba955eb77de38c4384aeaf378fb9321a655e255f0be761e894e309b3789867279c1524dab6300cd8ef1', 'alpine-devel@lists.alpinelinux.org-58cbb476.rsa.pub'), ('bad4da65221150a5d4cc6f63981e4dd203d40844d32e82c17f346eee5350e460e32d28f0e231a2b78d326ec32b898eec597d3787dae47dcacc9a9776d19fb4a1', 'alpine-devel@lists.alpinelinux.org-616abc23.rsa.pub'), ('0666389ca53121453578cd4bef5fd06e159e291164b3e3233e7d6521604f8bebd30caeef1663adcd5309e07278833402c8a92c33294ec0c5cada24dc47c8cc98', 'alpine-devel@lists.alpinelinux.org-58e4f17d.rsa.pub'), ('83fc29066f6073418ecf01176ce24c1c0e788508f3083a97691706e2c78323e53448060fb0d2abb8118a759570f1f0db9d39953c63fe26fe06da2be05dff393c', 'alpine-devel@lists.alpinelinux.org-616ac3bc.rsa.pub'), ('66ce9677e9c2a7961d5d7bc5b162ed3114a7aef6d01181073c1f42a9934966eecded2ec09deb210f5a389d434d1641ba35fe3abdd5246b2e97d5a5b26a945c5c', 'alpine-devel@lists.alpinelinux.org-5e69ca50.rsa.pub'), ('34514100e502f449dcabe0aa550232c3330ed2f0b789b977eb228d4ac86afc93479474ac005914992a3b47c18ee3eb32ca27ccd0d392700a8f11f47d64a78969', 'alpine-devel@lists.alpinelinux.org-60ac2099.rsa.pub'), ('7cea57204a50d72bddff201c509ccbf06773d87062a3ead0a206cc6e4a00e0960f52d21f7cee7aaec6a4abba7a697e2e2e7f630fa1ccef7ee2c33908fca18998', 'alpine-devel@lists.alpinelinux.org-616db30d.rsa.pub'), ('383ee8cdd7be983289ac7c31b3d6e8f11dd07008ec615503abad69ff69c96047434ec812a3778b6fe393ed59ff3ac3961a660b29a87febe85667c58493cb9e4b', 'alpine-devel@lists.alpinelinux.org-66ba20fe.rsa.pub')]
EXPECTED_SELECTED_PACKAGE = {'architecture': 'aarch64', 'declaredLicenseExpression': 'MIT', 'name': 'alpine-keys', 'version': '2.6-r0'}
ORIGINAL_LEDGER_REFERENCE = '4dbcbe5d5768fdf8b0b5c0458aa2e01fc280e2d5'
ORIGINAL_LEDGER_PATH = 'docs/runtime/linux/apk-runtime-sbom-20261208/source-recovery-ledger/result/source-coverage.json'
ORIGINAL_LEDGER_SHA = 'daba8e818b02fe6f0e61bd12fbe91337372347451574bd7cd9a3637d6117349b'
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
    require(spec['purpose'] == 'exact-alpine-key18-local-input-custody-profile' and spec['schema'] == 1, 'Wrong unit')
    require(spec['collector_sha256'] == sha(Path(__file__).read_bytes()), 'Collector digest mismatch')
    lexical = unique_json(immutable_blob(LEXICAL_PATH, LEXICAL_SHA, 256 * 1024))
    recipe = immutable_blob(RECIPE_PATH, RECIPE_SHA, 256 * 1024)
    authentication = unique_json(immutable_blob(AUTHENTICATION_PATH, AUTHENTICATION_SHA, 16 * 1024))
    require(hashlib.sha1(b'blob ' + str(len(recipe)).encode() + b'\0' + recipe).hexdigest() == RECIPE_BLOB,
            'Retained recipe Git blob mismatch')
    require(authentication['ref'] == authentication['commit_id'] == APORTS_COMMIT
            and authentication['file_path'] == 'main/alpine-keys/APKBUILD'
            and authentication['file_name'] == 'APKBUILD'
            and authentication['content_sha256'] == authentication['decodedSHA256'] == RECIPE_SHA
            and authentication['blob_id'] == authentication['computedGitBlob'] == RECIPE_BLOB
            and authentication['size'] == authentication['decodedBytes'] == len(recipe),
            'Original retained official recipe identity mismatch')
    declarations = lexical['declarations']
    for name, expected in (('pkgname', 'alpine-keys'), ('pkgver', '2.6'), ('pkgrel', '0')):
        values = [d['literalValueIfUnambiguous'] for d in declarations if d['name'] == name]
        require(values == [expected], 'Exact retained literal package identity')
    recipe_text = recipe.decode('utf-8')
    require([d for d in declarations if d['name'] == 'source'] == EXPECTED_LEXICAL_SOURCE_DECLARATIONS,
            'Exact retained lexical source occurrences; no silently ignored declaration')
    require(recipe_text.count(EXPECTED_RAW_ARCH_TABLE) == 1
            and recipe_text.splitlines().count('_arch_keys="') == 1,
            'One exact whole original architecture-key table')
    require(recipe_text.count(EXPECTED_SOURCE_APPEND_LOOP) == 1,
            'Exact sole original source-append loop; never evaluated')
    require([line for line in recipe_text.splitlines() if re.match(r'^[ \\t]*source[+]?=', line)]
            == [EXPECTED_SOURCE_APPEND_LINE], 'No additional source assignment')
    source_names = list(SELECTED_FILES)
    require(len(source_names) == MAX_REQUESTS == 18 and set(source_names) == ALLOWED_FILES,
            'Exact eighteen fixed public-key filenames; no shell expansion')
    require(tuple(name for _, name in EXPECTED_ARCH_KEY_ROWS) == SELECTED_FILES,
            'Fixed table order and selected filenames differ')
    require(spec['architecture_key_source_binding'] == {
        'rawArchitectureTable': EXPECTED_RAW_ARCH_TABLE,
        'rawSoleSourceAppendLoop': EXPECTED_SOURCE_APPEND_LOOP,
        'fixedArchitectureAndFilenameRows': [{'architecturesLiteral': arches, 'filename': name}
                                             for arches, name in EXPECTED_ARCH_KEY_ROWS],
        'sourceLoopEvaluated': False, 'architectureSelectionExecuted': False,
        'keyImportParsingOrTrustChange': False}, 'Full fixed table and no-execution binding')
    pairs = re.findall(r'(?m)^([0-9a-f]{128})  ([^\s]+)\s*$', recipe.decode('utf-8'))
    checksums = {}
    for value, filename in pairs:
        require(filename not in checksums, 'Duplicate recipe checksum filename')
        checksums[filename] = value
    require(len(checksums) == 18 and set(checksums) == ALLOWED_FILES and pairs == EXPECTED_CHECKSUM_PAIRS,
            'Exact complete original eighteen-checksum universe and order')
    checksum_declarations = [d for d in declarations if d['name'] == 'sha512sums']
    require(len(checksum_declarations) == 1
            and checksum_declarations[0]['interpretation'] == 'LITERAL_ONLY_NO_SHELL_EVALUATION'
            and re.findall(r'(?m)^([0-9a-f]{128})  ([^\s]+)\s*$',
                           checksum_declarations[0]['literalValueIfUnambiguous']) == pairs,
            'Original lexical checksum ledger differs from raw recipe')
    ledger_object = ORIGINAL_LEDGER_REFERENCE + ':' + ORIGINAL_LEDGER_PATH
    ledger_size = int(subprocess.check_output(['git', 'cat-file', '-s', ledger_object],
                                             cwd=REPOSITORY, timeout=10).decode().strip())
    require(0 < ledger_size <= 2 * 1024**2, 'Original selected-package ledger size bound')
    ledger_raw = subprocess.check_output(['git', 'cat-file', 'blob', ledger_object],
                                         cwd=REPOSITORY, timeout=10)
    require(len(ledger_raw) == ledger_size and sha(ledger_raw) == ORIGINAL_LEDGER_SHA,
            'Exact original selected-package source ledger')
    groups = [g for g in unique_json(ledger_raw)['originGroups'] if g['originPackage'] == 'alpine-keys']
    require(len(groups) == 1, 'Exactly one selected alpine-keys origin')
    group = groups[0]
    require(group['packages'] == [EXPECTED_SELECTED_PACKAGE]
            and spec['selected_package_identity'] == EXPECTED_SELECTED_PACKAGE,
            'Exact original installed alpine-keys2.6-r0/aarch64 identity')
    recorded_recipe = group['exactRecipe']
    require(group['aportsCommitDeclared'] == APORTS_COMMIT
            and recorded_recipe['gitCommit'] == REFERENCE and recorded_recipe['path'] == RECIPE_PATH
            and recorded_recipe['sha256'] == RECIPE_SHA and recorded_recipe['gitBlob'] == RECIPE_BLOB
            and recorded_recipe['bytes'] == len(recipe), 'Selected package and exact recipe correspondence')
    require([(r['declaredSHA512'], r['filename']) for r in group['literalChecksumRows']]
            == EXPECTED_CHECKSUM_PAIRS, 'Original selected-package checksum universe')
    expected_inputs = [{'filename': name, 'path': 'main/alpine-keys/' + name,
                        'url': url_for('main/alpine-keys/' + name, APORTS_COMMIT),
                        'expectedSHA512FromExactRecipe': checksums[name],
                        'expectedBytes': None, 'expectedSHA256': None, 'status': 'NOT_REQUESTED'}
                       for name in source_names]
    require(spec['inputs'] == expected_inputs, 'Exact frozen18-input scope, table order and original SHA512')
    seen = set()
    for row in spec['inputs']:
        filename = row['filename']
        require(filename in ALLOWED_FILES and filename not in seen, 'Unsupported/duplicate support filename')
        seen.add(filename)
        require(row['path'] == 'main/alpine-keys/' + filename and row['url'] == url_for(row['path'], APORTS_COMMIT),
                'Only exact official support-file API paths are allowed')
        require(row['expectedSHA512FromExactRecipe'] == checksums.get(filename), 'Exact recipe SHA512 mismatch')
        require(row['expectedBytes'] is None and row['expectedSHA256'] is None, 'Do not invent uncaptured file hashes')
    require(seen == ALLOWED_FILES, 'Full frozen support set required')
    limits = {'maximum_requests': 18, 'maximum_response_bytes': MAX_RESPONSE,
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
            row = {'origin': 'alpine-keys', 'filename': candidate['filename'],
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
                'Exact18-file completion required')
        require(time.monotonic() < deadline, 'Campaign deadline reached before acceptance')
        status = 'ALL_18_EXACT_RECIPE_SUPPORT_CONTENTS_AUTHENTICATED'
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
    return 0 if status == 'ALL_18_EXACT_RECIPE_SUPPORT_CONTENTS_AUTHENTICATED' else 1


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
