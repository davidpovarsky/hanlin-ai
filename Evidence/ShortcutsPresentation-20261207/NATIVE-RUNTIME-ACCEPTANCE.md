# Native runtime acceptance — 2026-12-07

## Result

**The integrated native candidate ran 91 cases: 90 passed, 1 failed, 0 skipped.** This is not an overall acceptance PASS.

The ordinary-JSON output defect is fixed and all 19 native presentation lifecycle cases passed. The remaining failure is the Get Result cancellation receipt equality assertion at line 126; its owner is investigating the exact persistence difference. It remains a required gate.

| Suite | Passed | Failed |
| --- | ---: | ---: |
| Original Expo native toggles and buttons | 8 | 0 |
| Exact Get MiniApp Result | 13 | 1 |
| Confirmed native Snippet and Share lifecycle | 19 | 0 |
| Original Share request admission | 24 | 0 |
| Original committed Share Inbox ingress | 26 | 0 |

There are 49 Swift Testing methods in 5 suites; parameterized invocations account for the 91 cases. Counts are reconciled from the actual xcresult leaf nodes, not inferred from authored test names.

## Source correction

The first complete run executed 64 cases: 55 passed and 9 failed. All nine failures came from decoding ordinary JavaScript output as tagged HanlinJSONValue persistence data, including explicit null.

The fix adds two public wrapper methods to the original HanlinManifestJSONValue adapter in HanlinPlatformContracts. HanlinNativePresentationEffect calls those wrappers for ordinary JSON. The tagged HanlinValue/HanlinJSONValue persistence formats and strict byte-ingress canonical parser remain unchanged. No second codec was introduced.

The entire original HanlinPlatformContracts directory was compared against 7de4, Share 51db and Studio 15b2857a: no baseline difference. The adapter baseline SHA256 is ebf50ac1114b9f7c3d2264ab2ef86dadb7b3b720c5e4201901a7cbcc30a64e72. The added regression checks explicit null, true/false, Int64.max, integers beyond JavaScript's exact range, Hebrew and nested values, and verifies tagged persistence still round-trips.

## Exact native candidate

- Source base: b1c7af8a26ee1af3fe25ecba18e18af766e80239 plus the ordinary-JSON source correction recorded by file hashes.
- Share request and ingress source/tests: 3690f4f18b3b68dcb0195ce3a13cfa48f3613e53, including the fail-closed declared filename rule.
- Six original ScriptStore sources: 51db01e0dec0b41efe585e3e3a68bc3b11a9c1a6, SHA256-matched to the owner's real source staging.
- Fresh native targets: all 85 ScriptExtensions source files, original full PlatformContracts target, original 6-source ScriptStore target. Genuine cached native dependency objects were linked normally; replaced targets' cached objects were excluded.
- Xcode 27.2, Swift 6.4.2, iOS Simulator SDK 27.2, arm64.
- Actual device: iPhone 18 Pro, iOS 27.2 build 24B8117; owned UUID 1BD85C21-37D8-42FB-85A8-369C6D01FE63.
- Standard Xcode build-for-testing passed in 44.9 seconds. Actual test-without-building returned 65 with the one failing assertion. Source files, test executable and generated descriptor hashes were unchanged during execution.

The source/binary manifests, exact per-case outcomes and artifact hashes are in native-runtime-current.json. The initial real source failure is retained in native-runtime-failure.json.

## Harness and retained preparation failures

Mac2 current immutable harness and source closure:
`/Users/m1/builds/hanlin-shortcuts-presentation-3be487f3/native-runtime-attempt03`.

Its Package.swift, PREPARATION.json and xcode-derived products reconstruct the native compile/link graph. The execution01 directory contains Tests.xcresult, complete logs, summary/tests JSON, original resource SHA256 closure, process records and strict reconciliation.

Initial execution exposed missing original cached dependency resource bundles. They were copied byte-for-byte into the test bundle without altering source or assertions. The missing-resource crash, conservative no-overwrite preparation stop, authenticated-transfer fallback after HTTP 403, and bounded Xcode scheme-discovery timeout remain recorded in the previous attempt directories. None is represented as a source or runtime PASS.

All owned native process groups exited. Xcode had already shut down the exact simulator; simctl reported its Shutdown state. The simulator and read-only native artifacts were handed to /root/miniapps_share for the separate actual Share UI and file-provider gate. That later source cut must report its own results.

## Still NOT_RUN for this candidate

System Shortcuts interactive Snippet, system Share extension roundtrip and next-action consumption, physical iPhone/iPad, complete App Intents metadata extraction, full signed release build, archive/export, Apple validation and TestFlight. These unit/integration executions do not stand in for those gates.
