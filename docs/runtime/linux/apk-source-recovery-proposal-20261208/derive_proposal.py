#!/usr/bin/env python3
"""Write a source-recovery proposal from the frozen projection; no network path."""
from pathlib import Path
import hashlib
import json
import subprocess
import urllib.parse

ROOT = Path('/Users/m1/builds/hanlin-linux-compatibility-source-ff770f81')
PROJECTION = 'docs/runtime/linux/apk-runtime-sbom-20261208/runtime-apk-sbom.json'
PROJECTION_SHA = 'ad786157f25cc2ee14245daa1e1b349b02361d8ae297cd5088ddb6913d1ce1b4'
OUT = ROOT / 'docs/runtime/linux/apk-source-recovery-proposal-20261208'
BASE = '1b53c301e43987c110c260b2e9bf6f62df1d5130'


def file_api(path, revision):
    return ('https://gitlab.alpinelinux.org/api/v4/projects/alpine%2Faports/repository/files/'
            + urllib.parse.quote(path, safe='') + '?ref=' + revision)


def encoded(value):
    return (json.dumps(value, ensure_ascii=False, sort_keys=True, indent=2) + '\n').encode()


def main():
    assert not OUT.exists()
    raw = (ROOT / PROJECTION).read_bytes()
    assert hashlib.sha256(raw).hexdigest() == PROJECTION_SHA
    assert raw == subprocess.check_output(['git', 'show', BASE + ':' + PROJECTION], cwd=ROOT)
    projection = json.loads(raw)
    by_name = {row['name']: row for row in projection['components']}
    origins = []
    for row in projection['originGroups']:
        if row['exactRecipeEvidence'] is not None:
            continue
        repositories = sorted({by_name[name]['repositoryInFrozenEvidence'] for name in row['packages']})
        binary_repos = [name for name in repositories if name != 'installed-rootfs']
        assert len(binary_repos) <= 1
        candidates = [binary_repos[0]] if binary_repos else ['main', 'community']
        origins.append({
            'origin': row['originPackage'], 'expectedAportsCommit': row['aportsCommitDeclared'],
            'actualInstalledPackages': [{'name': name, 'version': by_name[name]['version'],
                                         'architecture': by_name[name]['architecture'],
                                         'declaredLicenseExpression': by_name[name]['declaredLicenseExpression']}
                                        for name in row['packages']],
            'binaryRepositoriesInEvidence': repositories,
            'recipePathStatus': ('CANDIDATE_DERIVED_FROM_BINARY_REPOSITORY_AND_ORIGIN_NOT_YET_AUTHENTICATED'
                                 if binary_repos else 'APORTS_REPOSITORY_NOT_PRESENT_IN_EMBEDDED_ROOTFS_METADATA'),
            'candidateRecipeRequests': [
                {'candidatePath': repo + '/' + row['originPackage'] + '/APKBUILD',
                 'url': file_api(repo + '/' + row['originPackage'] + '/APKBUILD', row['aportsCommitDeclared']),
                 'expectedDecodedSHA256': None, 'expectedGitBlob': None,
                 'requestOrder': i + 1,
                 'condition': 'first candidate only' if i == 0 else 'only if first candidate returns an explicit authenticated-origin 404; otherwise stop'}
                for i, repo in enumerate(candidates)],
            'sourceArchiveURLsAndChecksums': 'UNKNOWN_UNTIL_EXACT_RECIPE_IS_AUTHENTICATED',
            'sourceArchiveByteSize': None, 'supportInputByteSizes': None,
            'expectedRecipeHashBasis': 'No recipe hash has been captured. Authenticate official API content SHA256 and Git blob against returned bytes at the exact declared commit; this is not a signed source attestation.',
            'status': 'NOT_REQUESTED',
        })
    assert len(origins) == 38
    busy = projection['retainedSourceCoverage']['busybox']
    support = [{'filename': row['declaredFilename'], 'expectedSHA512FromExactRecipe': row['declaredSHA512'],
                'path': 'main/busybox/' + row['declaredFilename'],
                'url': file_api('main/busybox/' + row['declaredFilename'], busy['aportsCommit']),
                'expectedBytes': None, 'expectedSHA256': None, 'status': 'NOT_REQUESTED'}
               for row in busy['notRepresentedInputs']]
    assert len(support) == 30
    apk = projection['retainedSourceCoverage']['apk-tools']
    declared_archive = next(x for x in apk['declaredInputs'] if x['filename'] == 'apk-tools-v3.0.11.tar.gz')
    request_cap = sum(len(x['candidateRecipeRequests']) for x in origins)
    assert request_cap == 45
    proposal = {
        'schema': 'hanlin.apk-source-recovery-proposal/1', 'status': 'PROPOSAL_ONLY_NO_NETWORK_OR_RUNTIME_EXECUTION',
        'basisCommit': BASE, 'basisProjection': {'path': PROJECTION, 'bytes': len(raw), 'sha256': PROJECTION_SHA},
        'goal': 'Close exact recipe and source-retention evidence gaps without changing the runtime, package manager, lockfiles or upstream maintenance workflow.',
        'firstBoundedUnit': {
            'purpose': 'Authenticate exact APKBUILD metadata for the38 unresolved origin groups, then return a concrete archive/support/notice inventory.',
            'origins': origins,
            'maximumHTTPRequests': request_cap, 'maximumSuccessfulRecipeFiles': 38,
            'unknownEmbeddedRepositoryOrigins': sum(len(x['candidateRecipeRequests']) == 2 for x in origins),
            'boundsProposedNotMeasuredSizes': {'maximumDecodedRecipeBytesEach': 262144,
                                             'maximumAPIResponseBytesEach': 524288,
                                             'maximumTotalResponseBytes': 24 * 1024**2,
                                             'concurrentRequests': 1, 'requestDeadlineSeconds': 20,
                                             'campaignDeadlineSeconds': 600,
                                             'maximumOwnedStorageBytes': 64 * 1024**2},
            'qualification': [
                'Use only the fixed official GitLab Alpine aports API URLs and exact40-hex commit arguments in this proposal.',
                'Require the returned ref/file path/content encoding, decoded content SHA256 and Git blob to match the response and expected fixed revision/path.',
                'Retain original HTTP status/headers/timestamp/body and decoded recipe. No success claim on redirects to a different origin, permission denial, rate limit or missing file.',
                'Binary repository names provide candidate source paths, not proof of APKBUILD location. Seven embedded-only origins have two explicitly bounded candidates; an ambiguity or unavailable candidate remains an evidence gap.',
                'Do not execute or source APKBUILD shell. Retain literal declarations and flag computed/conditional values for bounded source review.',
                'Preserve raw license/source/sha512sums/subpackage/makedepends/options declarations; do not normalize legal expressions or resolve dependencies.',
                'Do not download upstream source archives or support payloads during this first unit.',
                'Do not retry rate-limited/unavailable requests or change revisions. Complete independent remaining fixed requests only within the campaign cap.',
            ],
        },
        'secondIndependentKnownInputUnit': {
            'purpose': 'Recover30 already-enumerated BusyBox support/config files, if assigned separately after the recipe unit or independently by the root.',
            'origin': 'busybox', 'aportsCommit': busy['aportsCommit'], 'recipeEvidence': busy['exactRecipe'],
            'inputs': support, 'maximumHTTPRequests': 30,
            'boundsProposedNotMeasuredSizes': {'maximumDecodedBytesEach': 1024**2,
                                             'maximumAPIResponseBytesEach': 2 * 1024**2,
                                             'maximumTotalDecodedBytes': 8 * 1024**2,
                                             'maximumTotalResponseBytes': 16 * 1024**2,
                                             'requestDeadlineSeconds': 20, 'campaignDeadlineSeconds': 600,
                                             'concurrentRequests': 1},
            'qualification': ['Verify decoded source bytes against the already-retained exact APKBUILD SHA512 declarations as well as official API byte/Git-blob identities.',
                              'No patch/advisory/reproducer retrieval is part of this unit. It covers only the30 explicitly enumerated ordinary support/config files.',
                              'The existing2,695,723-byte BusyBox source archive and its authenticated SHA identities are reused; do not redownload or rehash it.',
                              'Per-subpackage applicability and complete build-toolchain/notice closure remain separate questions.'],
        },
        'thirdKnownArchiveCandidate': {
            'purpose': 'Retain the complete original apk-tools source archive already named by its exact authenticated recipe, after separate size/resource approval.',
            'url': 'https://gitlab.alpinelinux.org/alpine/apk-tools/-/archive/v3.0.11/apk-tools-v3.0.11.tar.gz',
            'archiveFilename': declared_archive['filename'],
            'expectedSHA512FromExactRecipe': declared_archive['declaredSHA512'],
            'alreadyRetainedOriginalSourceRevision': '06d2fcf249ff45257f695d422c00aca108c4fb23',
            'expectedArchiveBytes': None, 'expectedArchiveSHA256': None,
            'sizeStatus': 'NOT_CAPTURED; no source-size estimate is substituted from APK binary sizes',
            'boundsProposedNotMeasuredSizes': {'maximumCompressedBytes': 32 * 1024**2,
                                             'maximumExpandedBytesIncludingHeaders': 128 * 1024**2,
                                             'maximumMembers': 20000, 'maximumOwnedStorageBytes': 192 * 1024**2,
                                             'requestDeadlineSeconds': 120, 'campaignDeadlineSeconds': 180},
            'qualification': ['Use exact recipe URL and expected SHA512. A tag move or mismatching archive is retained as failure, not repaired by choosing new bytes.',
                              'Capture the resulting whole SHA256 as a new observation only after exact declared SHA512 passes.',
                              'Bind the existing tag/source revision receipt; do not label gzip archive equality as a deterministic build.',
                              'Bound decompression including tar/PAX headers before optional manifest inspection; reject unsafe/duplicate paths.',
                              'No compilation, package install or runtime execution. Existing vendor patch and selected LICENSE/source references are reused.'],
            'status': 'NOT_REQUESTED',
        },
        'remainingSourcePayloads': {
            'currentStatus': 'UNQUALIFIED_UNTIL_RECIPE_UNIT',
            'reason': 'The retained binary metadata supplies origin/revision, not source URL lists, complete source checksums, support-input lists or compressed archive sizes for38 origins.',
            'nextOutputAfterRecipeUnit': ['Exact declared source URLs and checksum algorithms/values',
                                          'Repository-local support/patch files at the exact aports commit',
                                          'Conditional or computed declaration uncertainties',
                                          'Known sizes or explicit size-unknown status, with a bounded per-archive proposal',
                                          'License/notice source locations and bundled component coverage gaps'],
        },
        'tooling': {
            'existingDatabaseDecoder': 'Scripts/Runtime/linux-poc/compatibility_contract.py:parse_database',
            'existingEvidenceProjection': 'docs/runtime/linux/apk-runtime-sbom-20261208/projection.py',
            'existingCycloneDXGenerator': {'path': 'Scripts/Runtime/verify-swiftpm-update.py', 'fit': 'Yams/CYaml-specific emitted components; not an Alpine recipe collector'},
            'existingGitHubProofReader': {'path': 'Scripts/Runtime/verify-upstream-proof.py', 'sha256': '7ca5d74b148a8aaff20238724b46cfed978ebf8f236281068e89bba51100685f', 'fit': 'Bounded authenticated GitHub artifact members, not Alpine source retrieval'},
            'existingOriginalProducerHelper': {'path': 'Scripts/Runtime/swipterm-source-poc.py', 'sha256': 'c29a615b301bf7a0be78ff183f58e936f435664ab3cbc15ab4de56fd5ffba83c', 'fit': 'Exact original Swipterm producer/source/Go-stage closure; no generic aports operation'},
            'existingRuntimeBundleHelper': {'path': 'Scripts/Runtime/runtime_bundle_source.py', 'sha256': '059f37520387b3cf49d7d08fd22c81e5c9bd4050ca90cd76f2b5989aafcb7038', 'fit': 'Digest-authenticated same-repository GitHub runtime bundles, not upstream aports files'},
            'recommendedImplementationIfAuthorized': 'Reuse established exact-ref API/body/hash/Git-blob receipt format from apk-tools-aports-reference.json in one bounded docs evidence collector. Do not add a runtime manager, resolver, updater service or workflow.',
        },
        'ownershipAndLimits': ['Root assigns one evidence-recovery owner; this proposal launches no work and changes no runtime or shipping dependency.',
                              'Do not repeat any previous signature, native or full-index uniqueness analysis.',
                              'Private archives stay private and root owns copying/archive/publication.',
                              'Do not resume the terminated vulnerability-reproduction lane.',
                              'Recipe/source retention is not legal, security, G0 or distribution clearance.'],
        'networkRequestsMade': 0, 'runtimeOrTestsExecuted': False, 'newSourcePayloadsDownloaded': 0,
    }
    lines = [
        '# Bounded APK source-recovery proposal', '',
        'This proposal follows the immutable56-package projection at `' + BASE + '`. It performs **no network, native, signature, package, test or full-index operation**. It identifies concrete next evidence-recovery units that the root can assign to a single owner.', '',
        '## First unit:38 exact-revision recipes', '',
        'The51 installed binaries without referenced exact recipes belong to38 origin+commit groups. The original metadata already fixes every aports commit.31 groups also have a recorded main/community binary repository; their matching source path is a candidate pending authentication. Seven embedded-only groups have no source-repository field, so the JSON lists at most two fixed main/community candidates. Those candidates are not relabeled as known recipe locations.', '',
        'Use the official Alpine GitLab file API at each full immutable commit. The exact request URLs are in `proposal.json`. At most45 requests can yield38 recipes, one request at a time, with a600-second campaign cap and24MiB total response cap. Capture source bytes, origin/status/headers/timestamp, API content SHA256 and Git blob; fail on mismatched identity, permission/rate-limit errors, oversize or ambiguous content. No shell evaluation and no upstream source-archive download belong to this unit.', '',
        '| Origin | Installed packages | Exact aports revision | Source path basis |',
        '|---|---|---|---|',
    ]
    for row in origins:
        repo = '/'.join(row['binaryRepositoriesInEvidence'])
        lines.append('| ' + row['origin'] + ' | ' + ', '.join(x['name'] for x in row['actualInstalledPackages'])
                     + ' | `' + row['expectedAportsCommit'] + '` | ' + repo + ' candidate |')
    lines += ['', 'Expected APKBUILD hashes and source-payload sizes are **unknown until the exact files are retrieved**. Binary APK byte counts are deliberately not used as source-size estimates. The Git commit supplies the requested revision; it does not by itself prove a successful source retrieval or a signed source attestation.', '',
              '## Second unit:30 already-enumerated BusyBox support inputs', '',
              'The exact retained BusyBox APKBUILD and checksum metadata already identify30 support/config filenames absent from the referenced ordinary-source manifest. `proposal.json` includes all30 exact official file API URLs at commit `' + busy['aportsCommit'] + '` and their expected recipe SHA512 values. A separately assigned bounded recovery can verify those bytes without redownloading the existing source archive or reading vulnerability payloads.', '',
              'Source sizes are not yet captured. Proposed caps are1MiB decoded per file,8MiB decoded total and16MiB API responses,30 requests/600seconds. These are admission bounds, not measured sizes. Some inputs may apply only to sibling subpackages; recovering them does not itself prove per-subpackage source completeness or complete toolchain/notice coverage.', '',
              '## Third candidate:complete apk-tools source archive', '',
              'The exact authenticated recipe declares `apk-tools-v3.0.11.tar.gz` from the official Alpine GitLab archive endpoint. Its expected SHA512 is:', '',
              '`' + declared_archive['declaredSHA512'] + '`', '',
              'The existing source revision is `06d2fcf249ff45257f695d422c00aca108c4fb23`. The compressed archive size and whole SHA256 have not been captured. A separate bounded operation could request the recipe URL, require the exact declared SHA512, then retain its new whole SHA256 and bounded member manifest. Proposed caps are32MiB compressed,128MiB expanded including headers,20,000 members and192MiB owned storage. It must not compile or run anything, substitute an archive after mismatch, or claim a deterministic APK rebuild.', '',
              '## Remaining archives and notices', '',
              'Once the38 recipes are authenticated, the next bounded output is their exact declared source URLs/checksums, repository-local support and patch paths, computed/conditional uncertainties and a per-payload size/resource plan. Node/npm/Python and other APK-level labels do not expand bundled third-party source/notice inventories. Recovery can improve those records; legal and security acceptance remain separate.', '',
              '## Existing tooling and ownership', '',
              'The original pure package-database decoder and the frozen one-off projection can consume additional source-retention references later. The existing CycloneDX producer is Yams/CYaml-specific; the original Swipterm producer helper and GitHub artifact verifiers do not offer a generic aports collector. The smallest implementation is a bounded docs evidence collector using the already-established exact-ref API/body/SHA/Git-blob receipt format, with no new runtime, resolver, manager, updater service or workflow.', '',
              'The root assigns one owner, controls any future network execution and owns private archival/publication. This proposal adds no dependency-manifest basename or shipping pin and does not mutate the frozen projection. All requests and payloads in this proposal remain **NOT_REQUESTED**.', '']
    readme = '\n'.join(lines)
    for a, b in {'immutable56': 'immutable 56', 'unit:38': 'unit: 38', 'The51': 'The 51', 'to38': 'to 38',
                 'commit.31': 'commit. 31', 'most45': 'most 45', 'yield38': 'yield 38', 'a600': 'a 600',
                 'and24MiB': 'and 24 MiB', 'identify30': 'identify 30', 'all30': 'all 30', 'are1MiB': 'are 1 MiB',
                 ',8MiB': ', 8 MiB', 'and16MiB': 'and 16 MiB', ',30 requests/600seconds': ', 30 requests / 600 seconds',
                 'are32MiB': 'are 32 MiB', ',128MiB': ', 128 MiB', ',20,000': ', 20,000', 'and192MiB': 'and 192 MiB',
                 'the38': 'the 38', '30 support/config': '30 support/config', 'unit:30': 'unit: 30'}.items():
        readme = readme.replace(a, b)
    source = Path(__file__).read_bytes()
    files = {'proposal.json': encoded(proposal), 'README.md': readme.encode(), 'derive_proposal.py': source}
    manifest = {'schema': 1, 'basisCommit': BASE, 'files': [
        {'path': name, 'bytes': len(data), 'sha256': hashlib.sha256(data).hexdigest()}
        for name, data in sorted(files.items())]}
    files['manifest.json'] = encoded(manifest)
    OUT.mkdir(parents=True, exist_ok=False)
    for name, data in files.items():
        (OUT / name).write_bytes(data)
    print(json.dumps({'status': proposal['status'], 'originCount': len(origins), 'maximumRecipeRequests': request_cap,
                      'unknownEmbeddedRepositoryOrigins': sum(len(x['candidateRecipeRequests']) == 2 for x in origins),
                      'artifacts': manifest['files'], 'manifestSHA256': hashlib.sha256(files['manifest.json']).hexdigest()}, sort_keys=True))


if __name__ == '__main__':
    main()
