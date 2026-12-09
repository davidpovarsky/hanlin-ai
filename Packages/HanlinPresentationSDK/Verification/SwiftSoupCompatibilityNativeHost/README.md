# Original SwiftSoup compatibility candidate

The production change is limited to HanlinPresentationSDK's SwiftSoup requirement: replace revision bba848db50462894e7fc0891d018dfecad4ef11e with exact version 2.14.4. The required resolved revision is 8397a860c6955924b584c50c5265c6aac0970015, already used by Notebook's original NotesSyncKit rich importer. No parser, media-store implementation, transport, permissions, source projection or test assertion is replaced.

## Reproduced integration defect

Notebook b25bb148b15bbd12a280873d6e4a60d04f514c17 pins original Hanlin f4403e72da6804de37cc30c2d4b7089d5821d54e. Its unchanged iOS graph resolved on Mac2 with Xcode 27.2/27B52 and Swift 6.4.2. The resolver exited 0 after 122.433 seconds but selected the older Hanlin SwiftSoup revision for the whole graph. The actual clean checkout was read back at that older revision. The original five-pin app lock became a 24-pin graph; all other 2,725 frozen input files stayed unchanged.

This is **FAIL_DEPENDENCY_ADMISSION despite resolver exit 0**. No application compiler was started with the downgraded parser. The raw process result is preserved.

- Job: job_24e09a032ee6.
- Log: 9,008 bytes; SHA-256 3153fbd5610e93e2a8042d3fa8c5e5e5e2ce589016330d9db15092360f7b0a47.
- Before lock: b72ff2f3099c6b4b8ace60565deaa68753fa6a30a8449c8c474a549f9ca56732.
- Rejected generated lock: 9528ccd891cb9d5ff7743455fea611e171bc2e4822dd8d7d353befa2ded388db.
- Closed receipt packet: 15 payloads; 220,306 bytes; SHA-256 40a61ba78217bf8226a23b520d4c1cdd9b45c7c1b085251ec81ea4a8eda3339d.
- Verified Google evidence: /mnt/development/projects/evidence/notebook-ios-candidate-f19b6fc7/b25bb148/original-resolver.

The original GitHub comparison shows the Notebook revision is 509 commits after the Hanlin pin. Parser, DOM, selector and package declarations differ. Its returned 300-file list reaches the API limit and is not claimed to be the total changed-file count. The existing Notebook rich-import qualification cannot justify this downgrade.

Hanlin's original application declares the compatible range 2.8.7..<3.0.0. Coherent full application intake and qualification remain with its original owner; this SDK contribution does not claim full Hanlin application acceptance.

## Native obligation and original fixture

This host adapts the checked-in Composer/MediaPolicy native fixture with its original project parser and serializer. It retains the unchanged SwiftUI WindowGroup application, real application target, TEST_HOST/BUNDLE_LOADER, iOS 27 minimum, Swift 6, testability and Debug ONLY_ACTIVE_ARCH=YES. It links the local original HanlinA2UI product. Production source, resources and dependency manifests other than the explicit parser requirement remain original.

It references whole unchanged original test files:

| Source in AI_HLYTests | Declared methods | Expected expanded invocations | Obligation |
| --- | ---: | ---: | --- |
| HanlinRichMediaMetadataTests.swift | 4 | 4 | Unicode/entities, absent attribution, grapheme bounds, untrusted metadata and approved source |
| HanlinRichMediaMetadataTransactionTests.swift | 5 | 5 | Shared parsing/cache, sibling cancellation, late parser replacement, capacity, parser failure/retry |
| HanlinRichMediaRetiredTransactionTests.swift | 4 | 11 | Real drain completion, same-URL replacement, cancellation before admission and shared image/document capacity |
| Total | 13 | 20 | Confirm actual invocations from native results |

Whole original parameterized transaction cases preserve shared admission controls. No test source is sliced, rewritten or replaced with a mock parser. Original test functions invoke production SwiftSoup parsing after controlled suspension.

Run prepare.py only to regenerate this isolated project and INPUTS.json. The manifest binds the original fixture, host, whole test files and SDK manifest by SHA-256. Query Test-action build settings so both app and test targets are inspected.

Before native execution compare the original accepted xctestrun and launch route. A host that compiles or installs but never starts cases remains NOT_RUN. Use the existing signed-in user's supported native runner when required; do not alter debugger/security permissions or skip validations. Preserve raw failure evidence.

## Initial publication state (historical)

**CANDIDATE / NOT_RUN** at initial publication. Generate a coherent native lock and prove actual SwiftSoup 2.14.4 at 8397a860 before starting a compiler. No public host factory, production provider, shared storage route, release branch or TestFlight build is enabled by this contribution.

Original owner coordination: task https://app.asana.com/0/0/1221075810967698, root comment 1221305802899209. Actual authoring agent: /root/asana_sync_recovery under conversation conv-f19b6fc77c8943949985c2d70c6f8cf0.

## Original launcher provenance

The metadata host now uses the original application's LLDB TestAction and shouldUseLaunchSchemeArgsEnv=NO, independently read from the original f440 AI_HLY scheme and matching the qualified c806/published e3 route. B's fixture-only 8abc1321 contribution is composed separately without altering its test sources or historical receipts. Generated INPUTS records the metadata scheme digest. The original debugger/wait semantics are preserved. Prepare with build-for-testing and inspect the generated xctestrun before test-without-building; no descriptor patch, permission relaxation or launch success is assumed.

## Coherent resolution receipt

The candidate resolver passed on Mac2 with Xcode 27.2/27B52 at 2026-12-09T00:42:56Z: job_929369c9b2de, exit 0, 53.102 seconds. Exactly 20 pins remain. Only SwiftSoup changed from the original B seed to 2.14.4 at 8397a860c6955924b584c50c5265c6aac0970015. The other 19 pins are byte-equal as structured pin records. Actual SwiftSoup and uim checkouts are clean and match their locked revisions. All 1,629 frozen original inputs remained byte-identical.

Generated lock SHA-256: 9dbbeaa414de035b1810ab27f206f936c9ed267d6a111861eaa9193e19b41e87. Raw 6,249-byte log SHA-256: 2ab979dad792abdbcc28a4efd9dd412f55d44ddf8c43bb1ff27a6763caca700f. Source for this resolution was 2e865ad2; subsequent changes only align the two verification fixtures to the original LLDB route and retain evidence. Package manifests and implementation inputs to resolution did not change.

The first attempt failed before resolution because the unchanged mac-storage helper timed out its xcodebuild-version probe after 15 seconds. Its exit 2 and 101-byte log are retained separately. The fresh same probe later returned 0 in 0.274 seconds before one retry through the original helper. No helper timeout, security boundary or validation flag was weakened.

Evidence/Resolver-20261209 preserves both raw process results, both complete logs and the original seed. The 24-payload closed transfer packet was independently rehashed after transfer to Google; SHA-256: 487fc218e0d597f208a924f849003825f25f2526ca0e5181f04745626496905f. Native 20 and full-app qualification remain NOT_RUN; a resolved graph is not native acceptance.

## Native bundle signing admission

The inherited Composer review fixture disabled CODE_SIGNING_ALLOWED and CODE_SIGNING_REQUIRED in both Debug targets. The actual accepted original application uses standard Automatic signing, and its accepted build-for-testing command has no such override. The preserved B07 app, executable and test bundle each failed strict codesign verification: only linker signatures existed, Info.plist was not bound and resources were unsealed. The two exact diagnostic receipts are retained in the sibling SwiftSoupCompatibilityNativeHost/Evidence/Signing-20261209 directory. The historical c806 accepted binaries are absent at their recorded paths, so this is a source/command comparison, not a binary-signature equivalence claim.

Preparation now removes only the review fixture signing-disable overrides and uses the original standard Automatic route. Do not add a command-line signing-disable override for this native test host. Build-for-testing must produce app and test bundles that pass codesign --verify --strict before launch. Keep the generated xctestrun unchanged and retain all original tests, debugger and security checks. This source alignment has not yet proved startup or a native test result; prior zero-case failures remain preserved separately. No production SDK source, entitlement, provider or release-signing configuration changes.

## Native result recorded after the immutable source freeze

The exact 4c82825f source has now passed all 13 original methods / 20 expanded native invocations. The separate [native qualification report](Evidence/Native-20261209/REPORT.md) preserves the original NOT_RUN placeholders, both prelaunch failures, actual signed app/test execution and full source/lock reconciliation. The encrypted archive was freshly downloaded and independently verified. Historical preparation statements above describe their recorded stage; no raw receipt or generated INPUTS was rewritten. Scope remains the original metadata/parser/transaction component, with production owner approval and application/provider/release qualification separate.
