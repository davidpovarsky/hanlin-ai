# Official upstream 0804 build and attestation review

## Result

The official **Release #40**, run **48064828297**, attempt **1**, successfully built and published the native framework archives for package **0.2.2026120804**. GitHub's run/job metadata and the retained official logs bind the run to producer commit **3e36254af48c34214e739f5b5a0c09ae220a49ca**, tree **12ca369dac7053cf02a4e3cf8c4b7869a688b09f**, and the package release commit **12384d711b95fce50da5ec43acba78e3be45c0b6**. Both expected archive SHA-256 values appear in the official publication log and match the already authenticated asset receipt.

This is official build/publication evidence. It does **not** establish deterministic reproduction, a cryptographically verified build attestation, complete per-object compiler provenance, security clearance, or permission to distribute.

## Exact official execution

| Evidence | Observation |
| --- | --- |
| Run | [48064828297](https://github.com/swipt-automation/SwiptermKit/actions/runs/48064828297), Release #40, attempt 1, workflow_dispatch, success |
| Workflow at producer | [.github/workflows/release.yml](https://github.com/swipt-automation/SwiptermKit/blob/3e36254af48c34214e739f5b5a0c09ae220a49ca/.github/workflows/release.yml), SHA-256 bb496f627d8838a23cbd696e28af6e81c9dbaede57140f0990c037aa9ac4fd1b |
| Resolve job | 147471999742, success, Ubuntu 24.04 ARM; log records Go 1.26.8 linux/arm64 |
| Native release job | [147472243817](https://github.com/swipt-automation/SwiptermKit/actions/runs/48064828297/job/147472243817), success, 13:07:03–13:08:46 UTC |
| Native runtime/toolchain | Log records macOS 26.7.2 (25G332), runner image macos-26-arm64 20261130.0538.1, Go 1.26.8 darwin/arm64 |
| Xcode qualification | The exact image README linked by the log lists Xcode 26.6, build 17F113, as default. The producer resolves clang/libtool/SDK through xcrun. The retained job log contains no explicit xcodebuild -version or clang --version capture. Default Xcode selection is therefore a supported inference, not a per-object compiler measurement. |
| Kernel/guest jobs | 147472247304 and 147472247351 were skipped. The native job consumed existing release tags kernel.72b4d3a7325d and guest.919cf88c6f1b. This run did not rebuild those stages. |
| Native cache | Requested binary.b5c4478e10b3; actually restored prior native cache key libswipterm-macOS-ARM64-binary.b3c675738a10. The original producer supports object reuse based on stored dependency/signature digests. |
| Package checks | SwiftPM macOS build and generic iOS/iOS Simulator package builds succeeded. These upstream steps are compile checks, not functional guest tests. |
| Publication | Binary release binary.b5c4478e10b3 was published; the log records the new package commit 12384d7 and both exact SHA values below. |

| Archive | Asset ID | Bytes | SHA-256 |
| --- | ---: | ---: | --- |
| LibSwipterm.xcframework.zip | 850511066 | 24422555 | 696058db22d4052f45a321d1fd4cdb937f4539b414ef519f2e9b09d4167a61e8 |
| LibSwiptermKernel.xcframework.zip | 850511068 | 30842714 | b257c5e38fc9f3b4650fcdaede7ef918ab527837d01e2dd4d1153e166cec104b |

The existing asset receipt, copied byte for byte as existing-authenticated-assets.json, has SHA-256 **7a3ba00d34c5f0f12ab663fa5e06186732ebb464736fae21fa54be7638ea34b2**. This review did not redownload or re-execute either archive.

## Exact-digest attestation queries

On 2026-12-08 at 15:05–15:06 UTC, both documented repository-attestation endpoints were queried for the complete SHA-256 subjects above. Existing gh CLI authentication returned **HTTP 404** for each subject. One bounded public-resource control, which GitHub documents as supported without authentication, also returned **HTTP 404** for each subject. The exact request metadata, raw authenticated response headers/body, public response headers/body, and stderr are retained.

**No attestation bundle was returned or cryptographically verified.** The result is recorded as *not observed in these responses and in the reviewed workflow*. A 404 is not promoted to a universal claim that no attestation exists, nor to a claim that authenticated attestation access was conclusively available. No token was requested, printed, replaced or granted additional permissions.

The exact upstream workflow contains no attestation-generation step. Its declared permission is contents: write; the job log lists Contents: write and Metadata: read. This establishes the reviewed workflow contents, not the absence of attestations issued elsewhere.

The generic GitHub connector initially rejected the individual job URL with connector-level 400 INVALID_ARGUMENT. That endpoint-capability rejection is retained separately. The existing gh CLI subsequently read the same job from GitHub with HTTP 200. The connector rejection is not an upstream HTTP 400, an unavailable job, or an authentication failure.

Official API reference: [repository attestations](https://docs.github.com/en/rest/repos/attestations). Any eventual returned bundle still requires signature, timestamp and signer verification.

## Reproduction limits

The image README supports the expected hosted Xcode 26.6 default, while the separate local continuation used its recorded local Xcode 27 installation. The upstream build also restored a previous native-object cache. The job log does not enumerate each reused object or give its original compiler identity. Those facts limit any explanation of the observed local-versus-published archive differences.

This audit does not reclassify the local comparison. The separately retained genuine kernel runtime section/relocation differences and LibSwipterm parser limitation remain. Compiler/image differences may be relevant, but this evidence does not prove that compiler version is their sole cause or that the resulting archives are equivalent.

## Evidence and scope

official-producer-provenance.json contains the structured assessment. manifest.json binds every evidence file except itself. Original official logs, run and job metadata, pinned image README, exact workflow/producer source and original license are retained. The connector supplied decoded log text and a normalized job list; the later individual-job HTTP response preserves GitHub's full job metadata.

Only official public GitHub metadata/logs and already retained immutable local evidence were read. No workflow was dispatched, no code was compiled, no guest or scanner was run, no artifact was downloaded again, and no archive was uploaded. All product, physical-device, security, distribution and source-to-binary equivalence gates remain unchanged.
