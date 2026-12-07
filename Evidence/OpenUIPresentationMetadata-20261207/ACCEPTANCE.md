# Original OpenUI metadata native acceptance — 2026-12-07

## Result and scope

**PASS: 7 original Swift Testing methods / 10 expanded cases, 0 failures, 0 skips.**

The immutable product source is `b05f13500f2ffe42e5523ab79457ae8664605041`, tree `a66268e53c4f5c63d4ea6584f9a4a82e91f60a5b`. This gate compiled the complete original HanlinPlatformContracts and HanlinScriptContracts targets, their three original resources, and the original HanlinScriptContractsTests target. The selected filter executed only HanlinOpenUIPresentationMetadataTests. The other original test file compiled but was not selected.

This is metadata and contract acceptance on macOS. The 10 HanlinRichPresentationStateTests cases, 37 upper OpenUI cases (including 8 actual mounted UIKit/WK cases), full publisher host compilation, and Share/Shortcuts/Snippet system flows remain separate, unexecuted gates at this checkpoint.

## Source and execution

- Source input: 47 files, 44 Swift files and 3 resources; 433,817 bytes. Original package manifest is retained separately.
- Original test source SHA-256: `539f747f3821d3a9ca8e7e0dbd70c90cbeb2964218e8f94050c88863f5b04552`.
- Source-faithful focused package SHA-256: `f86a01023e6f2805aba84747ac3d9cd3ab1c84149f9eda850051a044b64c8787`. Original target dependencies, resources, Swift 6 mode and platform flags are retained; no replacement types, codecs or external package resolver.
- Host: Mac1, Xcode 27.0 / Swift 6.4, native macOS target, deployment minimum macOS 26.
- Actual command: `xcrun swift test --package-path <harness> --scratch-path <owned spm> --cache-path <owned package-cache> --jobs 1 -Xswiftc -module-cache-path -Xswiftc <owned module-cache> --filter HanlinOpenUIPresentationMetadataTests --xunit-output <execution01>/test-results.xml`, wrapped by `/usr/bin/time -l`.
- Started 2026-12-07 21:32:41 UTC; finished 21:33:04 UTC. Native job `job_b56d0f10a382`; PID/PGID 2180 was verified closed.
- Command elapsed 22.692 seconds; raw build reported 19.79 seconds. Maximum RSS 402,882,560 bytes; total owned allocation 138,514,432 bytes. The 120-second and 512-MiB guards did not trigger. Swap remained 2,661.50 MB; observed pressure remained level 1.
- All original source hashes and harness copies were verified unchanged after execution.

## Named case reconciliation

| Original method | Expanded cases | Result |
|---|---:|---|
| originalWidgetDeclarationKeepsItsWireContract | 1 | PASS |
| openUIDeclarationRetainsExplicitProfileAndResult | 1 | PASS |
| unsupportedContentTypeDoesNotBecomeAWidget | 1 | PASS |
| invalidResultVariableIsRejected | 3 | PASS |
| ordinaryFormResultKeyIsAcceptedButNullDiscriminatorIsRejected | 1 | PASS |
| unpinnedProfileIsRejected | 1 | PASS |
| invalidUTF8AndEmptyProgramsAreRejected | 2 | PASS |

The original Swift Testing log reports seven methods, including explicit three-case and two-case parameterized success records. The actual generated XML is `test-results-swift-testing.xml`; its seven method rows report zero errors, failures and skips. The unsuffixed requested XML path was not generated. Ten is the expanded case count, not an XML row count.

## Evidence and prior preparation failure

The compact ZIP contains 71 payload files plus its manifest: exact original source/resources/manifest, focused package, native runner, environment, command, build controls, raw log, actual XML, named-case review, and complete compiled product hash inventory. Every compact entry is SHA-256 verified. The executed binary remains on the original host at:

`/Users/m1/builds/hanlin-openui-metadata-3be487f3/spm/out/Products/Debug/HanlinScriptContractsTests.xctest/Contents/MacOS/HanlinScriptContractsTests`

It is 8,730,560 bytes, SHA-256 `869cb0a9fb2cc58b4ca8405722785eeed674ed3db670c4506e3afaeaae430297`.

An initial preparation script used an incorrect source prefix and stopped before source staging or compilation. Its original failure is preserved as PREPARATION_FAILURE01.json. The correction used the existing HanlinPlatform source paths; there was no production source or assertion change.

Raw log SHA-256: `f805db425f0ed64f556987cad937e9c4358381664fa4fde2704bcfc5cf35dfe0`.
Actual XML SHA-256: `b7d76cf7c7fc5285eb57a7cadfde9678a0e5f05b15b14394c257430e4fd69f57`.
CASE_REVIEW SHA-256: `33ebd84ef55a6e0674d6983c8b8db1f640000d9e9e8a6e51d828d5c2b59a34a3`.
Compact ZIP SHA-256: `0cd379145b2ed18cd43a59b5de2bf359e372fe0cdbe054595d892036593654d4`, 157,108 bytes.

Encrypted full-artifact custody is tracked separately and is not implied by this compact Git evidence.
