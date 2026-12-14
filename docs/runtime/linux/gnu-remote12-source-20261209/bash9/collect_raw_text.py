#!/usr/bin/env python3
'One bounded fixed GNU bash9 raw-text custody operation; never evaluates or applies source patches.'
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
PROFILE = 'bash9'
PACKAGE = 'bash'
PREFIX = 'docs/runtime/linux/gnu-remote12-source-20261209/bash9'
APORTS_COMMIT = '052899da729dfcd14a202ddd63e5d5cc5e2fb533'
RECIPE_PATH = 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/05-bash-main/APKBUILD'
RECIPE_IDENTITY = {'bytes': 4832, 'gitBlobID': 'c4ddab566d6429d00afa2a10a8c9204e3b8977a4', 'gitCommit': '24aa7058009ff57c1d0363cb8846a91b1dff87ae', 'path': 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/05-bash-main/APKBUILD', 'sha256': '12d7db1e062ad4e13c39f22bb0566d09d2c2bca90ed1368105dbac064c5717e1', 'aportsCommit': '052899da729dfcd14a202ddd63e5d5cc5e2fb533', 'upstreamRecipePath': 'main/bash/APKBUILD'}
RECIPE_SHA = '12d7db1e062ad4e13c39f22bb0566d09d2c2bca90ed1368105dbac064c5717e1'
RECIPE_BLOB = 'c4ddab566d6429d00afa2a10a8c9204e3b8977a4'
LEXICAL_SHA = 'e927a6e79737536c9adedd866e5a505ad000a6e0170f6a2a117f0d2c97c00508'
AUTHENTICATION_SHA = 'f522ad96d2eea990f1fa62a1ee8b7a7ad62aa54e83ed914aa8c810190067c40f'
HOST = 'ftp.gnu.org'
HTTP_PATH_PREFIX = '/gnu/bash/bash-5.3-patches/'
RECIPE_API_URL = 'https://gitlab.alpinelinux.org/api/v4/projects/alpine%2Faports/repository/files/main%2Fbash%2FAPKBUILD?ref=052899da729dfcd14a202ddd63e5d5cc5e2fb533'
RAW_SOURCE_DECLARATION = 'source="$pkgname-$_myver-1.tar.gz::https://ftp.gnu.org/gnu/bash/bash-$_myver.tar.gz\n\tbashrc\n\tbash-noinfo.patch\n\tprofile-bashrc.sh\n\t"'
RAW_APPEND_LOOP = '_i=1\n_pad=00\nwhile [ $_i -le $_patchlevel ]; do\n\t[ $_i -ge 10 ] && _pad="0"\n\t[ $_i -ge 100 ] && _pad=\n\tsource="$source https://ftp.gnu.org/gnu/bash/bash-$_myver-patches/bash$_patchbase-$_pad$_i"\n\t_i=$(( _i + 1))\ndone'
VERSION_ASSIGNMENTS = ['pkgname=bash', 'pkgver=5.3.9', '_patchlevel=${pkgver##*.}', '_myver=${pkgver%.*}', '_patchbase=${_myver/./}', 'pkgrel=2']
CHECKSUM_ROWS = [{'filename': 'bash-5.3-1.tar.gz', 'sha512': '426702c8b0fb9e0c9956259973ce5b657890fd47f4f807a64febf20077bb48d0b91474ed6e843d2ef277186b46c5fffa79b808da9b48d4ec027d5e2de1b28ed8'}, {'filename': 'bashrc', 'sha512': 'a9ff38b7a11c7a4935726dddcdde320a0d9616f50bae390f149e23d47bdf07a4c6e09ade2eea2dd9fa8dc449f3d1992a327e19cd57af1b8aad77b39d681c7dff'}, {'filename': 'bash-noinfo.patch', 'sha512': '9d8845491d0fe335bdd8e9a2bd98bda54bfed2ae3c35b2196c6d5a38bdf96c4d97572ba7d6b19ab605ef4e8f001f64cf3312f87dedebb9e37a95ad2c44e33cdb'}, {'filename': 'profile-bashrc.sh', 'sha512': '9b44e2fc4a37fb97bdd75f1563a7b472c3f1260f2da5542f8f063b7647cf751006e70c683c573d0eea4c4bd64863b90997472f5fbc3f9c1ee775cd662b6eab31'}, {'filename': 'bash53-001', 'sha512': '66d0987f1a8951974c3a707a1980ef391a1f2a2938f0fa46adb77fcdcef6a3ca49e67182b9640ece3e59bb289e5b4a17eb870aa2a525a03e829a7be158d020a6'}, {'filename': 'bash53-002', 'sha512': '05caea1c1f5a3d27f2aa351c24f324f9d544ded89db4183ae2872e0283dde62dd6166ca4e780304398935b4aa3fb4db77ecf57acd0f0e295d279ffe40b772158'}, {'filename': 'bash53-003', 'sha512': '3d4004653cb3f2cba984e67b8e7ae54c19351e176b62bb415f88fdd482ae04be063dacf6303c8343ab6c8bf4f2388026c1742ac603a5cd5c330db22a4b76f4cb'}, {'filename': 'bash53-004', 'sha512': 'd3c7c83ae0742f2a4e1bc96e8fdb3f05c8c0a7e631d3473922ac245f83194925ae443e761269fa6a519298b1123ee4008bcbcdaf9180dff0a0df7fbe5e029bbb'}, {'filename': 'bash53-005', 'sha512': 'e81b43b084c1e9d59acd174d0792a93053780bdef61e7f4072d90b425d99a3fb7d35ef4c0ab79c4fb24bb6b38a8d9e99aad2fceac6efddf723a2cd123b32f0ea'}, {'filename': 'bash53-006', 'sha512': 'f7e303405571635e20c26507c46f9ae0a61ea1328fa0492f2eba2095d398f799e62c1dbf0c07b440c290244f2c54186691ef4aaa2d65f2de101f9888386e2391'}, {'filename': 'bash53-007', 'sha512': '5f9419b34c759b92a29f25d97e5da3f02603b3138afc11523c7bd304139db0cd02ff82a093cf78a338a7f9d88cb50a880fa6a105be83f8ca85ea8ff7d5c5d80b'}, {'filename': 'bash53-008', 'sha512': '094b7dc2abe6fc41c62494c6b69640fbd8c6bd93e7cde0618504bb8589fc51fec2fb1686b2729c37e430d336d93ec174233d78f23c82026aca49a240a00477c1'}, {'filename': 'bash53-009', 'sha512': '07f37cee118e510ae58ea408f9d97b942017e1378532d4e3cd5a4d7405994ddadaba5d3ddb4bbda6b375760967faa51add7f46914ba919a27c14e7036f64f3be'}]
EXCLUDED_NAMES = ['bash-5.3-1.tar.gz', 'bashrc', 'bash-noinfo.patch', 'profile-bashrc.sh']
FIXED_INPUTS = [{'filename': 'bash53-001', 'url': 'https://ftp.gnu.org/gnu/bash/bash-5.3-patches/bash53-001', 'path': '/gnu/bash/bash-5.3-patches/bash53-001', 'expectedSHA512FromExactRecipe': '66d0987f1a8951974c3a707a1980ef391a1f2a2938f0fa46adb77fcdcef6a3ca49e67182b9640ece3e59bb289e5b4a17eb870aa2a525a03e829a7be158d020a6', 'expectedBytes': None, 'expectedSHA256': None, 'status': 'NOT_REQUESTED'}, {'filename': 'bash53-002', 'url': 'https://ftp.gnu.org/gnu/bash/bash-5.3-patches/bash53-002', 'path': '/gnu/bash/bash-5.3-patches/bash53-002', 'expectedSHA512FromExactRecipe': '05caea1c1f5a3d27f2aa351c24f324f9d544ded89db4183ae2872e0283dde62dd6166ca4e780304398935b4aa3fb4db77ecf57acd0f0e295d279ffe40b772158', 'expectedBytes': None, 'expectedSHA256': None, 'status': 'NOT_REQUESTED'}, {'filename': 'bash53-003', 'url': 'https://ftp.gnu.org/gnu/bash/bash-5.3-patches/bash53-003', 'path': '/gnu/bash/bash-5.3-patches/bash53-003', 'expectedSHA512FromExactRecipe': '3d4004653cb3f2cba984e67b8e7ae54c19351e176b62bb415f88fdd482ae04be063dacf6303c8343ab6c8bf4f2388026c1742ac603a5cd5c330db22a4b76f4cb', 'expectedBytes': None, 'expectedSHA256': None, 'status': 'NOT_REQUESTED'}, {'filename': 'bash53-004', 'url': 'https://ftp.gnu.org/gnu/bash/bash-5.3-patches/bash53-004', 'path': '/gnu/bash/bash-5.3-patches/bash53-004', 'expectedSHA512FromExactRecipe': 'd3c7c83ae0742f2a4e1bc96e8fdb3f05c8c0a7e631d3473922ac245f83194925ae443e761269fa6a519298b1123ee4008bcbcdaf9180dff0a0df7fbe5e029bbb', 'expectedBytes': None, 'expectedSHA256': None, 'status': 'NOT_REQUESTED'}, {'filename': 'bash53-005', 'url': 'https://ftp.gnu.org/gnu/bash/bash-5.3-patches/bash53-005', 'path': '/gnu/bash/bash-5.3-patches/bash53-005', 'expectedSHA512FromExactRecipe': 'e81b43b084c1e9d59acd174d0792a93053780bdef61e7f4072d90b425d99a3fb7d35ef4c0ab79c4fb24bb6b38a8d9e99aad2fceac6efddf723a2cd123b32f0ea', 'expectedBytes': None, 'expectedSHA256': None, 'status': 'NOT_REQUESTED'}, {'filename': 'bash53-006', 'url': 'https://ftp.gnu.org/gnu/bash/bash-5.3-patches/bash53-006', 'path': '/gnu/bash/bash-5.3-patches/bash53-006', 'expectedSHA512FromExactRecipe': 'f7e303405571635e20c26507c46f9ae0a61ea1328fa0492f2eba2095d398f799e62c1dbf0c07b440c290244f2c54186691ef4aaa2d65f2de101f9888386e2391', 'expectedBytes': None, 'expectedSHA256': None, 'status': 'NOT_REQUESTED'}, {'filename': 'bash53-007', 'url': 'https://ftp.gnu.org/gnu/bash/bash-5.3-patches/bash53-007', 'path': '/gnu/bash/bash-5.3-patches/bash53-007', 'expectedSHA512FromExactRecipe': '5f9419b34c759b92a29f25d97e5da3f02603b3138afc11523c7bd304139db0cd02ff82a093cf78a338a7f9d88cb50a880fa6a105be83f8ca85ea8ff7d5c5d80b', 'expectedBytes': None, 'expectedSHA256': None, 'status': 'NOT_REQUESTED'}, {'filename': 'bash53-008', 'url': 'https://ftp.gnu.org/gnu/bash/bash-5.3-patches/bash53-008', 'path': '/gnu/bash/bash-5.3-patches/bash53-008', 'expectedSHA512FromExactRecipe': '094b7dc2abe6fc41c62494c6b69640fbd8c6bd93e7cde0618504bb8589fc51fec2fb1686b2729c37e430d336d93ec174233d78f23c82026aca49a240a00477c1', 'expectedBytes': None, 'expectedSHA256': None, 'status': 'NOT_REQUESTED'}, {'filename': 'bash53-009', 'url': 'https://ftp.gnu.org/gnu/bash/bash-5.3-patches/bash53-009', 'path': '/gnu/bash/bash-5.3-patches/bash53-009', 'expectedSHA512FromExactRecipe': '07f37cee118e510ae58ea408f9d97b942017e1378532d4e3cd5a4d7405994ddadaba5d3ddb4bbda6b375760967faa51add7f46914ba919a27c14e7036f64f3be', 'expectedBytes': None, 'expectedSHA256': None, 'status': 'NOT_REQUESTED'}]
INSTALLED = {'apkControlChecksum': 'Q1qSqGTv5237WXCuw+tr0GAdBIYl0=', 'aportsCommitDeclared': '052899da729dfcd14a202ddd63e5d5cc5e2fb533', 'architecture': 'aarch64', 'authenticatedIndexRecordSHA256Inherited': 'e0c6068ffe0077e9474f948982a10ad5a4d7f837c9af0f143e08a95b05b993c5', 'binaryReadOrRehashByThisTask': False, 'componentID': 'apk:aarch64/bash@5.3.9-r2', 'controlChecksumIsWholeAPKHash': False, 'declaredLicenseExpression': 'GPL-3.0-or-later', 'historicalSBOMSourceCoverage': {'completeCorrespondingSource': 'NOT_ESTABLISHED', 'declaredOriginAndCommitAreNotSourceRetrievalProof': True, 'exactRecipeEvidence': 'NOT_ESTABLISHED_IN_REFERENCED_EVIDENCE', 'originCoverageKey': None}, 'historicalSourceCoverageRewritten': False, 'installedSBOM': {'bytes': 321447, 'gitBlobID': '5ddb51051af3b680ad55125c864d165d0dbb2283', 'gitCommit': '20ae47d8fdddb1935ce3de84bf7d7a0c2d294293', 'path': 'docs/runtime/linux/apk-runtime-sbom-20261208/runtime-apk-sbom.json', 'sha256': 'ad786157f25cc2ee14245daa1e1b349b02361d8ae297cd5088ddb6913d1ce1b4'}, 'installedStatus': ['installed'], 'name': 'bash', 'originPackage': 'bash', 'version': '5.3.9-r2', 'wholeAPKIdentityInherited': {'authenticatedPayloadReceipt': {'bytes': 8723, 'gitBlob': '8d026378bf9907af32721a084806021e1ab82a6f', 'path': 'docs/runtime/linux/functional-compatibility-run-r6-20261208/receipts/authenticated-package-payloads.json', 'sha256': '49ea442001c4762644620c4572b32776baa28c6c6f25ab07b28a5af6e0717aa3'}, 'bytes': 542094, 'filename': 'bash-5.3.9-r2.apk', 'sha256': 'f66ab988732e7c6bcf2c109515be8ea88b36fa78b496a1b84aa014a2da774569'}}
REFERENCES = [{'gitCommit': '24aa7058009ff57c1d0363cb8846a91b1dff87ae', 'path': 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/05-bash-main/APKBUILD', 'bytes': 4832, 'sha256': '12d7db1e062ad4e13c39f22bb0566d09d2c2bca90ed1368105dbac064c5717e1', 'gitBlobID': 'c4ddab566d6429d00afa2a10a8c9204e3b8977a4', 'role': 'recipe', 'maximumBytes': 4832}, {'gitCommit': '24aa7058009ff57c1d0363cb8846a91b1dff87ae', 'path': 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/05-bash-main/response.body', 'bytes': 6872, 'sha256': 'e58ad2f751c151f7cb3192370c77df9c02660dae2ff7a2421a16cf45580c8524', 'gitBlobID': 'ade6c84cc56ce820579731f5cffaad7d157dd5ac', 'role': 'recipeAPI', 'maximumBytes': 6872}, {'gitCommit': '24aa7058009ff57c1d0363cb8846a91b1dff87ae', 'path': 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/05-bash-main/response-receipt.json', 'bytes': 1913, 'sha256': '6e7171f6fcfad8c8a749d91393cd769446d5cb4598bee3ec02b4fabe8ef5fc66', 'gitBlobID': '4338196825556f35b0cc6627ba58955af1f0b105', 'role': 'recipeResponse', 'maximumBytes': 1913}, {'gitCommit': '24aa7058009ff57c1d0363cb8846a91b1dff87ae', 'path': 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/05-bash-main/request.json', 'bytes': 694, 'sha256': '6ce2f8acc405e3093c044056291beb9cba5dad854c98483d04f3fee87307ebcc', 'gitBlobID': '2b66c147ef382bbcbc3f9a9cdc5de03a683a5fb8', 'role': 'recipeRequest', 'maximumBytes': 694}, {'gitCommit': '24aa7058009ff57c1d0363cb8846a91b1dff87ae', 'path': 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/05-bash-main/authenticated-source.json', 'bytes': 1332, 'sha256': 'f522ad96d2eea990f1fa62a1ee8b7a7ad62aa54e83ed914aa8c810190067c40f', 'gitBlobID': '688835aa74d43360e6de8783c6cd067348111c28', 'role': 'recipeAuthentication', 'maximumBytes': 1332}, {'gitCommit': '24aa7058009ff57c1d0363cb8846a91b1dff87ae', 'path': 'docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/05-bash-main/lexical-declarations.json', 'bytes': 9325, 'sha256': 'e927a6e79737536c9adedd866e5a505ad000a6e0170f6a2a117f0d2c97c00508', 'gitBlobID': '4ea0f4107a789ed17568c866e32d85c1ffb0e260', 'role': 'recipeLexical', 'maximumBytes': 9325}, {'gitCommit': '20ae47d8fdddb1935ce3de84bf7d7a0c2d294293', 'path': 'docs/runtime/linux/apk-runtime-sbom-20261208/runtime-apk-sbom.json', 'bytes': 321447, 'sha256': 'ad786157f25cc2ee14245daa1e1b349b02361d8ae297cd5088ddb6913d1ce1b4', 'gitBlobID': '5ddb51051af3b680ad55125c864d165d0dbb2283', 'role': 'installedSBOM', 'maximumBytes': 321447}, {'gitCommit': 'c72fa741fe2cc56d751c397896116cc0a60536b1', 'path': 'docs/runtime/linux/netbase-raw-text-results-20261209/ledger-delta.json', 'bytes': 16546, 'sha256': 'e950aeef11ac77c2032180f8289f67f22dfb959e5be2c5c0588badc07ab0330f', 'gitBlobID': '799f183d30f68d7f28b9b1ad7e0a542efb50f3f5', 'role': 'currentLedger', 'maximumBytes': 16546}, {'gitCommit': 'c72fa741fe2cc56d751c397896116cc0a60536b1', 'path': 'docs/runtime/linux/netbase-raw-text-results-20261209/root-intake.json', 'bytes': 11724, 'sha256': '0836fd661e5831d57036638f114eade6d552a3643c935f1ec220f65a52c6dc5d', 'gitBlobID': 'e9f0ed9d9297033de4f0ff526682487da4f76bf3', 'role': 'currentIntake', 'maximumBytes': 11724}]
QUALIFICATION = {'reportPath': '/Users/m1/builds/hanlin-linux-gnu-remote12-source-qualification-ff770f81/public/qualification.json', 'reportBytes': 11165, 'reportSHA256': 'fd47d33851e09d1ad9c40eaa3931d71695b9f7ee1a4b5a7f2ee5a18a43f09aad', 'manifestPath': '/Users/m1/builds/hanlin-linux-gnu-remote12-source-qualification-ff770f81/public/manifest.json', 'manifestBytes': 1446, 'manifestSHA256': '09df1219e51abe8bef48b57201d80684b996bfcc4b6ae63ee47a9c17c83e20e2', 'historicalAcceptedCustodyAtQualification': 202}
HISTORICAL_LEDGER_SCOPE = {'schema': 1, 'type': 'two_additive_original_netbase_raw_text_custody_rows', 'acceptedSourceTimeBaseline': {'acceptedCount': 201, 'acceptedRoot': '3c4e2c73e03fa31a4d90dbbd5a127808184492b3', 'authority': 'Root acceptance handoff04:28UTC; exact existing Git bytes verified here.', 'currentCustodyDelta': 0, 'ledger': {'bytes': 76192, 'gitBlobID': '90065fcc20eb0cacbec7728fa200f2975f443b1f', 'gitCommit': '3c4e2c73e03fa31a4d90dbbd5a127808184492b3', 'path': 'docs/runtime/linux/remaining53-local-results-20261209/ledger-delta.json', 'sha256': '8603514093b190fdbbe70df9bb1231c0ab1e861e1d929aa845e7edefcbf7f43d'}, 'newResultVerificationPerformed': False, 'nodeTemplateNotCounted': True, 'schema': 1, 'total': 266}, 'literalChecksumRowAccountingOnly': {'acceptedAtSourceFreeze': 201, 'conditionalAfterNetbaseAcceptance': 203, 'conditionalIfRootSeparatelyAcceptsNode1AndNetbase': 204, 'conditionalUnresolvedAfterNetbaseAcceptance': 63, 'conditionalUnresolvedIfBothSeparatelyAccepted': 62, 'currentRootAcceptedTotalNotAsserted': True, 'netbaseAdditionalRows': 2, 'separateNode1AddedHere': 0, 'total': 266, 'withoutReferencedCustodyAtSourceFreeze': 65}, 'newDistinctRows': 2, 'rootAcceptance': 'PENDING', 'priorSnapshotModified': False, 'G0Approved': False, 'G1Approved': False}
REPOSITORY = Path('/Users/m1/builds/hanlin-linux-gnu-remote12-source-ff770f81')
OUTPUT = Path('/Users/m1/builds/hanlin-linux-gnu-bash9-raw-text-ff770f81-r1')
MAX_RESPONSE = 1024**2
MAX_AGGREGATE = 8 * 1024**2
CAMPAIGN_SECONDS = 600
WORK_SECONDS = 570
REQUEST_SECONDS = 20
MAX_REQUESTS = 14
EXPECTED_REQUESTS = 9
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
