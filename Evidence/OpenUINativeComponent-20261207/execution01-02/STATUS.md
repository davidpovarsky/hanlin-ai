# OpenUI component native attempts 01 and 02

## Current acceptance

The 47 authored component cases remain **NOT_RUN**. No simulator was selected, booted, installed, or used by this agent. Neither build completed. The accepted original metadata10, native27 TaskWorkspace, and other earlier suites keep their original scopes and are not attributed to this candidate.

Both attempts used source `c3e137f61a54b46e0cdb7160d8c9e9d2c33c58d8`, the unchanged 639-file v6 fixture (598 original source/provenance inputs), and the four original Swift package identities. The 12 fresh targets, original resources, 113 disjoint retained objects, assertions and source bodies were preserved.

| Attempt | Actual result | Closed-process and source evidence |
| --- | --- | --- |
| build01, 2026-12-07 23:51:31–23:52:17 UTC | Xcode code65 after46.071s. Generic simulator scheduled x86_64; retained original HanlinExpoWidgetSubset is arm64. The ChildView import failed on the incompatible target. | Child60540 finalESRCH; no signals, abort or resource errors. Original source unchanged. |
| build02, 23:58:49–23:59:01 UTC | Command-only ARCHS=arm64 successor. Original resource monitor aborted after12.610s when the sixth sample changed from pressure1 to pressure2. No further compiler acceptance is inferred. | Only owned child68800 received SIGTERM; finalESRCH. Source unchanged. Errors contain exactly the recorded MEMORY_PRESSURE assertion. |

The first build's peak observed own allocation was849,223,680 bytes. The second was858,013,696 bytes. Both remain below the original4GiB own allocation cap. The second run was admitted with pressure1, zero adjacent swap-out growth and52.12GB free disk, then stopped at the later memory-pressure sample. No resource threshold was relaxed and no automatic retry followed.

## Reviewed architecture correction

The separate `controller-arm64-v4` retains the original guardian, probe, source fences and phase budgets. Its runner differs in exactly three lines: the private controller path, the new execution-build02 path, and Xcode `ARCHS=arm64`. The original controller-v3, configuration and build01 evidence remain intact.

The diagnosis preserves the actual conflicting x86_64 SwiftDriver invocation, exact retained arm64 module hashes, and the original `lipo -archs` result for the113-object archive. Nine actual `SWIFTC_MAXIMUM_DETERMINISM overriding -j` notes are recorded in build01. The printed driver command still contains -j10; task-local determinism is the observed driver override.

The current successor runner is SHA-256 `689ca5d35bcd1dcf053c32cab241691e128b3cb027452d8d3d3778d850a4576a`; configuration `5e454192120c9f29f9231a2b2079a88e0ea21bb7794c8fc0f8fdb0e18281488a`. The full exact patch and source are inside the raw proof.

## Raw proof and limits

The compact raw proof is228,044 bytes, SHA-256 `974bbcf688f1307e8a4de58f97b36bcb07816ea21f38eca8c361718d94bb498d`. It contains37 payload files plus the manifest: actual preparation/generation/build receipts, complete raw native logs and available xcresult contents, architecture diagnosis, original and successor controllers/configurations, and admission observations.

Build01 result SHA-256: `5e6276dc96d82b987c368a56bbb9c01a29169885a051f304a2395253ca58090e`.
Build02 result SHA-256: `39c12673fa0a4e028e16999542820afe422d05eba2bcccf573fba7029efbdd08`.

All original inputs and local outputs remain under `/Users/m1/builds/hanlin-openui-share-3be487f3/native-ui-attempt01`. A final scoped process scan at2026-12-08 00:06:02UTC found no processes referencing this namespace. The observed resource-abort branch is preserved as a failed gate; deadline expiration, abnormal guardian interruption and an actual47-case test execution are not qualified by these runs. No Share, Shortcuts or full-application acceptance is claimed.
