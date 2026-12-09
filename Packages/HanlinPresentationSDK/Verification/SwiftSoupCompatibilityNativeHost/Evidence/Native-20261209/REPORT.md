# Native compatibility qualification — 9 December 2026

## Observed result and scope

**PASS: 13 unchanged original methods, 20 distinct expanded native invocations, zero failures and zero skipped cases.** The exact tested original source is 4c82825f28eb539fa2ce22885dc9ac5c72aa935d. This qualifies the original Hanlin rich-media metadata/parser/transaction component on the coherent SwiftSoup 2.14.4 dependency graph. It does not qualify a full application, live media picker, Notebook inline editor, shared provider, physical device, release or TestFlight delivery.

The three whole original test files are the ones already bound in INPUTS.json. They contain 4, 5 and 4 declared methods. The last suite expands to 11 invocations through its original parameterized arguments. The native Swift Testing log reports 13 tests in three suites; the unchanged xcresult contains 20 argument-specific results. RECONCILIATION.json compares the actual test identities and argument leaves against EXPECTED.json rather than inflating the declared-method summary.

The native process exited 0 after 61.948 seconds. Its 7,467-byte raw log has SHA-256 53f33a8f7aec2e2cc965b0e109f8c80ab9b10c5346b2b03831cd8e890c91f4d3. The reconciliation verifies all 1,641 frozen source files by content, Git blob and mode. No source input changed. The exact 20-pin lock remained 9dbbeaa414de035b1810ab27f206f936c9ed267d6a111861eaa9193e19b41e87; the actual clean checkouts matched their locked revisions.

## Honest raw-receipt reconciliation

The orchestration RESULT.json intentionally remains byte-identical, including its initial nativeStatus=NOT_RUN placeholder. Its actual terminal state is EXECUTED_REQUIRES_EXACT_RECONCILIATION, with process exit 0 and the saved native results. No raw failure or placeholder was rewritten to PASS. The separate RECONCILIATION.json records the exact case comparison, zero failure/skip counts, source and lock identity, unchanged descriptor/products and terminal process state. INPUTS.json also retains the generation-time NOT_RUN status because it describes the immutable source fixture, not a later execution.

## Original native route and signing

The supported runner executed in the signed-in user's Aqua/gui/501 context with process-scoped Xcode 27.2/27B52 and Swift 6.4.2. The original app-host relationship, TEST_HOST, BUNDLE_LOADER, LLDB test route, XCTest injection and debugger/security settings were retained. A new owned iPhone 18 Pro simulator used the installed iOS 27.0 runtime; no foreign simulator was changed.

Two prelaunch attempts are retained. A generic simulator destination resolved ONLY_ACTIVE_ARCH=NO even with the declared Debug setting and then with an explicit YES build argument. Neither attempt launched an application/test compiler. The third attempt selected the actual owned simulator, verified the resolved arm64/ONLY_ACTIVE_ARCH=YES settings for both targets and performed build-for-testing successfully in 139.882 seconds. Its full 2,711,496-byte build log remains in the encrypted evidence packet, SHA-256 730e0e5da51c8d354ddc2c5df7432700a67958e972778816787188a0de79d68a.

Normal Xcode Automatic simulator signing produced sealed ad-hoc app and test bundles. Both passed codesign --verify --strict before launch. The generated FormatVersion 1 xctestrun was used without editing; SHA-256 4f3e2591c910076c3ccb4dccb2a4948fc07c107b264c48b68d0307cc9d3252b3. test-without-building executed the original selected target. The four tracked app/test executable and Info.plist files, plus the generated descriptor, remained unchanged afterward. The separate archive inventories all product files at closure, and fresh restore validates the complete sealed bundles. The raw productsUnchangedAfterNativeRun field refers to those four tracked files; it is not a claim that a complete before-run product-tree hash was captured. The owned simulator was shut down normally; runner and wrapper processes were absent at final verification.

The previous B07 linker-only signatures and zero-case runs remain separate historical failures. This successful run establishes a working standard-signing native route on Mac2; it does not isolate signing as the only causal difference from the earlier Mac1 environment. Historical c806 binaries were unavailable, so no binary-signature equivalence with that old receipt is claimed.

## Dependency and production closure

Only SwiftSoup changed among the 20 structured original pins: exact 2.14.4 at 8397a860c6955924b584c50c5265c6aac0970015. The other 19 pin records remain identical to the original resolved seed. The checked-in original A2UI schema generator ran once against its exact original inputs; later attempts reused and rehashed those outputs.

Production package manifests and implementation in the tested 4c82825 source are byte-identical to 4391d7f2cf0325e3a3aa46482e0bbf9829cb8be0 used by the Notebook integration candidate. The later 4c commit modifies verification fixtures only. This receipt grants no original SDK owner release approval and enables no public host factory, storage provider, network permission or production route.

## Durable archive and recovery

Closed packet: hanlin-swiftsoup-4c82825-native20-evidence.tar.gz, 77,830,299 bytes, SHA-256 7a086f8cf6ab577b187f3715be4a7628723985bfed836aac411cc870f736ac07.

Encrypted remote:
dev_archive_crypt:evidence/Notebook/conv-f19b6fc77c8943949985c2d70c6f8cf0/hanlin-swiftsoup-4c82825-native20/hanlin-swiftsoup-4c82825-native20-evidence.tar.gz

The first original-helper PUT returned exit 2 with Google Drive per-minute project RATE_LIMIT_EXCEEDED/HTTP 403. The raw result and stderr remain preserved; no Retry-After value was exposed. After coordinated cooldown and after the other archive writer was terminal, one bounded retry used the same original helper, account and configuration. It returned VERIFIED_OFFLOAD_OK at 01:33:48 UTC. No credentials or remote configuration changed.

A fresh original-helper GET returned VERIFIED_RESTORE_OK. Independent verification at 01:36:49 UTC checked the complete remote-object hash, all 483 packet payload files, all 1,641 native-source files and all 1,629 original resolver-source files by SHA-256/Git blob/mode. The restored app and test bundle again passed strict codesign verification. RESTORE-VERIFY.json has SHA-256 788761e47dc60631f7eade01a12473fe8d3636f304558b19f1c6686710854d40. Local originals remain preserved.

The packet includes the signed host/test product, full build and native logs, xcresults, unchanged descriptor, exact native and resolver source exports, original resolver failures/success, source inventories and rejected older-parser graph receipts. It does not claim that the entire unrelated b25 application archive is a native20 input.

Google evidence:
 /mnt/development/projects/evidence/notebook-ios-candidate-f19b6fc7/hanlin-4c82825f/native-evidence

Mac2 evidence:
 /Users/m1/builds/hanlin-swiftsoup-compat-f19b6fc7/{evidence-native-01,evidence-native-02,evidence-native-03,evidence-test-01,archive}

This commit stores compact raw receipts and reconciliation for review. The complete immutable packet remains encrypted and independently restorable. No unchanged tests were rerun to replace a failed assertion with weaker coverage.
