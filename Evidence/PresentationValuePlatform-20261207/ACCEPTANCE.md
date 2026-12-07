# PresentationValue platform boundary — native acceptance

## Result and exact scope

**PASS: 11 original Swift Testing methods, 20 expanded cases, zero failures or skips**, on source `d427ff3fe8572df79c884618a88fc0c6cd0e5606`. The complete original HanlinPlatformContracts and HanlinPresentationKit source targets compiled together with the complete existing HanlinPresentationKitTests target. Only PresentationValuePlatformTests executed. This is acceptance of the pure native value conversion boundary. The AI application callback, mounted UI, Share extension, Shortcuts, and physical devices were not executed by this gate.

The original conversion bug was first reproduced with the original, already compiled production objects. Two byte-distinct JSON keys, `é` (C3 A9) and `e + combining acute` (65 CC 81), remain distinct in HanlinObject but collapse when the original inline conversion decodes to PresentationValue.object's Swift Dictionary. Both root and nested object probes observed native member count 2 becoming presentation member count 1. Distinct ASCII keys and one decomposed key survive; the original unsafe-integer rejection remains effective.

The candidate reuses the original canonical JSON validation and binary64 destination checks. It rejects a dictionary-key collision before the original JSONDecoder creates the destination dictionary. Existing Codable behavior stays intact. HanlinApplicationAgentHome replaces the previous two inline conversion calls with this shared original-library helper; it still obtains the original host operation's result before conversion. This test did not invoke that AI host operation.

## Source identity and review

| Source | SHA-256 |
| --- | --- |
| Original pre-change PresentationValue | 6f3965430583bc63f1df64c6d5cd0ae5c61ad6c730814adf9878bcbae3ca881a |
| Candidate PresentationValue | e557f79456a909eb39801cc02a2072e6f93aaaab38a6d2182dc8193677e3748a |
| Candidate PresentationValuePlatformTests | e80cd1b751696fe48f00d72c0c808a08cd970e521e05f7c5a496e911035723a5 |
| AI host caller after reuse | 90423f7979c23b054aeb539a5e9dc06fd3a3763e8bf5083dd61080b41b1b83f7 |
| Complete source manifest | f0ef0b8117fd98f6d300caaf38c75d4d422a4126433817133d0b0f094807fb3d |
| Source-faithful private package manifest | a67942494b44ccb7957a36b280e48d7ef809997cfaa6a98110259ab3055d597e |

Root authored and published the product/test changes. This lane independently reviewed the exact source and strengthened one test before publication: the limit-ordering test now requires the specific original depthLimitExceeded(maximum: 1, path: "/0/0") result. A broad HanlinContractError match would also have accepted an earlier integer error.

The admission manifest records every original Git path, byte count, Git source commit and SHA-256. It covers 64 files: 34 Contracts Swift sources and its original schema resource; 16 PresentationKit Swift sources; 11 original test Swift files and two existing fixture JSON files. Total source bytes are 689,627. All 64 were unchanged after execution. No dependency stub, substituted parser, new codec, additional package dependency or generated lock was used.

The private SwiftPM manifest preserves the original target names, source modules, Contracts resource processing, macOS 26 minimum and Swift 6 mode. Its only dependency edge is the existing PresentationKit → Contracts edge. There are no external package roots to resolve. All other test files compile as part of the original target, but their accepted suites are not replayed.

## Actual cases

| Method | Executed cases | Main invariant |
| --- | ---: | --- |
| preservesNestedFormJSONAndExactText | 1 | Nested bool/null/fraction values and Hebrew/decomposed UTF-8 text survive. |
| preservesJavaScriptSafeIntegers | 5 | Both safe bounds, -1, 0 and 1 remain exact. |
| rejectsUnsafeIntegersBeforeDoubleDecode | 4 | Int64 limits and both immediate unsafe bounds retain the original nested error path. |
| rejectsNonfiniteNumbers | 3 | NaN and both infinities are rejected. |
| rejectsDistinctUTF8KeysThatTheDestinationWouldMerge | 1 | The native object retains both byte-distinct keys; conversion rejects the collision. |
| rejectsNestedKeyCollisionWithOriginalPointerEscaping | 1 | Array/object collision errors preserve JSON-pointer escaping. |
| preservesOneDecomposedKeyAndDistinctSiblingFields | 1 | A single decomposed key remains byte-exact alongside ordinary fields. |
| appliesTheOriginalPlainJSONBudgets | 1 | Seven internal assertions exercise depth, members, array items, string bytes, key bytes, payload bytes and nodes. |
| plainJSONBudgetDoesNotCountASecondTaggedEnvelope | 1 | A six-byte plain JSON string fits a six-byte budget. |
| checksLimitsBeforeTraversingInvalidDestinationValues | 1 | Original depth validation wins before unsafe destination conversion. |
| preservesNegativeZeroAndFiniteFractions | 1 | Negative zero retains its bit pattern and a finite fraction remains exact. |

The raw Swift Testing log contains all eleven started and passed method names, all twelve explicit numeric argument values and parameterized completion counts 5/4/3. CASE_REVIEW.json reconciles them to twenty executions. The runtime summary reports eleven methods in one suite; that is not confused with the expanded case count.

The installed SwiftPM/Swift Testing route wrote the original report to test-results-swift-testing.xml, with eleven method records and zero errors, failures or skips (SHA-256 0a5400c7e075334d1a9b3066a02b3b347f928159cf0270b6cec65c0f76c0b2e7). The exact requested test-results.xml path is absent. Both the actual suffixed XML and the named raw runtime output reconcile the result; parameterized expansion is established by the raw argument values and completion counts. Root identified the suffix during independent review before publication. The initial metadata packet, which checked only the exact requested path, is retained; no native source, test, XML or runtime was changed or rerun.

## Native environment and command

Xcode 27.0 build 27A266a, Apple Swift 6.4 (swiftlang-6.4.0.34.1), native arm64 on macOS 27.0 build 26A428. Original build command metadata records the macOS 27 SDK path. The resulting bundle's LC_BUILD_VERSION separately records minOS 26.0 and SDK 26.0; both the actual compiler arguments and binary metadata are retained without rewriting them. No macOS 26 machine execution is inferred.

The original supported command was:

```text
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcrun swift test
  --package-path <candidate01>/harness
  --scratch-path <candidate01>/spm
  --cache-path <candidate01>/package-cache
  --jobs 1
  -Xswiftc -module-cache-path
  -Xswiftc <owned-baseline01>/module-cache
  --filter PresentationValuePlatformTests
  --xunit-output <candidate01>/test-results.xml
```

Execution ran from 19:55:54 to 19:56:29 UTC on 2026-12-07. Total process time was 35.098 seconds, including the original source build; the suite took 0.002 seconds. Maximum child RSS was 528,138,240 bytes. The aggregate private namespace finished at 289,521,664 bytes, below its 1 GiB cap. Available disk remained above the separate 4 GiB OS/peer margin. Swap usage stayed at 2,709.50 MB, and the owned process group 18618 was verified empty afterward. No simulator, user database, external provider, shared app group or foreign cache was changed.

The original target emits two warnings about its pre-existing undeclared fixture JSON files. The target declaration and those files are preserved; the warnings are retained in the raw log.

## Baseline failure and successful reproduction

The first tiny baseline executable compiled against the original production modules but failed to link because the reused original objects include LLVM coverage instrumentation. No baseline case ran in that attempt. Its source, log and receipt remain in baseline01.

The successor added only the original verified -profile-generate linker setting from the accepted object's original build recipe. It did not use unresolved-symbol bypasses or replacement implementations. Baseline02 then compiled in 0.654 seconds and executed in 0.657 seconds, reproducing the root and nested key collapse with the exact original two-line conversion. Original module/object hashes remained unchanged. The five diagnostic observations include two reproduced failures, two preservation controls and the retained unsafe-integer rejection; they are not counted as candidate unit tests.

| Evidence | SHA-256 |
| --- | --- |
| Candidate raw build/runtime log | f4ba14a605a74c607dd557f004357d3c24e98a18943bb8260dbe70368d086921 |
| Candidate native test binary | e480d5496461921388dee7d28e66c302311da5dde0738631a8cdf72dfeef4853 |
| Original baseline runtime log | 67ff43f8500bec369ef41b7b4e0ad67544d407b954f7bea90360e6b391f09cac |
| Successful baseline executable | d1fb6d723566e495af208735973aa6a23aa5b7ed59df674898af69d7b718f1ce |
| Initial baseline link-failure log | 29b5751fbdcab0fff0e5532bc60ec77dd30ba5f3036636a6bae9dfc3557675a6 |

## Evidence custody and remaining scope

The compact proof contains original source files, original and private manifests, actual commands, named-case review, raw failed/successful baseline logs and the original candidate build/runtime log. Full linked artifacts remain in the closed native workspace:

`/Users/m1/builds/hanlin-presentation-value-3be487f3`

Encrypted archive status is recorded separately. No upload or restoration is claimed until the original immutable helper and actual content/metadata readback finish. Local original artifacts remain retained.

Next consumer work must use the original shared renderer, state/commit acknowledgment and ownership contracts. This gate does not certify OpenUI Share forms, AI operation dispatch, a mounted TaskWorkspace consumer, or an OS Shortcuts workflow.


## Archive custody update — 2026-12-07 20:24 UTC

A closed metadata-preserving archive was prepared successfully: 136 entries, 24,020,118 logical bytes, TAR 5,871,188 bytes, SHA-256 `b7d025129728fac52287145f0a2839fcb208a960b8afe251da0c5cee5934d8c9`. It contains the actual linked baseline probe and final test bundle, complete original source/test target closure, raw logs, original manifests, XML, controllers, and the preserved metadata correction. Source content and filesystem metadata were checked unchanged while packing.

The single ordinary `archive-object.py put` attempt failed at 20:24:22 UTC with Google Drive HTTP 403 `RATE_LIMIT_EXCEEDED` while resolving the existing encrypted archive root. Exit code 2, elapsed 3.921 seconds; no retry, authentication/configuration change, or alternate destination was attempted. No remote-copy or restore success is claimed. The complete archive and original native outputs remain on Mac1 at `/Users/m1/builds/hanlin-presentation-value-3be487f3/delivery/presentation-value-d427ff3f.tar.gz`; the compact source and test evidence are already published in Git at a05a8d32.

`archive-custody.zip` preserves eight raw custody payloads plus its manifest; SHA-256 `d31ab66378c5f72016808f5de1d812e14ca42f8f74879d02d3b912835d7b9b8a`, 17,346 bytes. This archive blocker does not change the measured native result: 11 methods / 20 expanded cases passed on the original candidate source; it does not qualify Share UI, AI application execution, or a full application build.
