# Original upstream iOS Simulator POC — 8 December 2026

## Observed result

One standalone XCTest executed successfully against the original SwiptermKit release on an owned iOS Simulator: **1 test passed, 0 failed, 11 functional receipt rows passed**. This is simulator evidence for the original native engine and the isolated fixture. Physical-device, Hanlin product integration, source-reproduction, licensing and distribution gates remain separate.

The exact source is in [the simulator target](../../../Scripts/Runtime/linux-poc/simulator/). The immutable [summary](../../../Scripts/Runtime/linux-poc/simulator/evidence/20261208/simulator-poc-summary.json) has SHA256 `47716457695d240346b7e0429c7a5083f2748c5d189c74d111ac688fe487bba1`. The [raw xcodebuild log](../../../Scripts/Runtime/linux-poc/simulator/evidence/20261208/attempt3-xcode-test.log), [xcresult summary](../../../Scripts/Runtime/linux-poc/simulator/evidence/20261208/attempt3-xcresult-summary.json), exported attachment and all prior native build/init failures are retained.

## Inputs and platform

| Input | Observed identity |
| --- | --- |
| Official repository | `https://github.com/swipt-automation/SwiptermKit` |
| Exact release revision | `3ddefa0506f162e45c7191497f959726c9530334` (`0.2.2026120801`); clean checkout |
| Final Package.swift SHA256 | `4ce938aff11bda8c540d5b0354c04955d12ef7ea5f59239b25f304d056775084` |
| Final XCTest source SHA256 | `70f5faaa48e7258d749f66448f58475156a31411f283678c9fe7d86b7c88f21d` |
| Actual signed XCTest binary SHA256 | `eca4ee2ae245dbdc4ec993f297d29f4b2d585769c80fdff04d3e1912e36eba0e` |
| iOS Simulator kernel static archive SHA256 | `aa25e2c1a368764133b26342f1d9d16ef6cbd8cd60b96d8524d0a0d9b430f9de` |
| iOS Simulator LibSwipterm static archive SHA256 | `00a17cba5d0958c5d0bf02279fba11094b01f67f205db24aca9c0810c9b6714d` |
| Alpine rootfs | `alpine-minirootfs-3.25.0-aarch64.tar.gz`, SHA256 `d5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672` |
| XCTest destination | iPhone 17, iOS Simulator 27.0, OS build `24A434`, arm64 |
| Owned UDID | `3A73CCDD-42D6-464B-9E94-2C79BBCA23A0` |
| Toolchain | Xcode 27.0 / `27A266a`; Apple Swift 6.4 (`swiftlang-6.4.0.34.1`) |

The actual xcresult device record matches the UDID created for this execution. `vtool -show-build` reports `IOSSIMULATOR`, minimum OS 27.0 and SDK 27.0 for the executed test binary. The original kernel reports `6.12.120-swipterm` from the guest. The rootfs hash is checked again inside the test, after Xcode has bundled it. [Identity evidence](../../../Scripts/Runtime/linux-poc/simulator/evidence/20261208/source-artifact-toolchain-identity.json).

## Functional coverage

| Check | Actual observation |
| --- | --- |
| Rootfs identity and installation | Exact expected SHA256; original LinuxRootImageBuilder completed; installed-image query succeeded |
| JIT state | Explicitly disabled and unprepared before and after the scenario |
| Native boot | Original `.native(.swipterm)` kernel booted in managed-init mode |
| Process and PTY | Both stdout/stderr markers and kernel identity received on a combined PTY; guest exit code 7 preserved |
| Guest files | 29-byte UTF-8 payload containing Hebrew round-tripped without modification |
| Controlled host mount | Owned allowed file readable; write rejected as read-only; absolute symlink and parent escape reads denied |
| Cancellation | Original process API delivered SIGKILL; termination reported signal 9 |
| Lifecycle | Suspend/resume followed by a successful command; shutdown returned |

The complete [XCTest attachment](../../../Scripts/Runtime/linux-poc/simulator/evidence/20261208/attachments/9E628CE4-9785-4DC8-9393-CB70948E60A3.json) has SHA256 `d98189725936621067bcf1f3b1bef7ece7ca15b7bcdf3d7821f89b72b9265501`. Its parsed rows were compared with the raw process-log rows and are equal.

The successful xcodebuild invocation ran from `2026-12-08T11:21:06.113655Z` through `2026-12-08T11:21:20.811169Z`. XCTest reported 0.623 seconds for the single test; building and running together took 14.697 seconds. These are observations from a functional test, not benchmark results. The helper intentionally includes a 100 ms PTY output-drain delay.

## Failures retained and resolved

The first test command exited 65 before executing a test. SwiftPM had copied the entire directory named `Resources` into the generated resource bundle, and `codesign` rejected the resulting bundle format. Removing global signing overrides alone did not resolve it: a later build-for-testing command also exited 65 with zero tests executed. Both xcresult bundles and logs remain in the closed archive, and both raw logs are committed.

The packaging correction copies only the verified rootfs file to the resource bundle's top level, uses the matching `Bundle.module` lookup, and retains Xcode's default signing. The original failed Package.swift and XCTest file are preserved under `source-attempts`; only resource lookup changed in the XCTest scenario. The upstream dependency and engine were not modified.

The newly created simulator's initial boot stalled during `AddressBookLegacy.migrator`. The first 150-second wait and a bounded 30-second follow-up both timed out. The follow-up therefore did not launch a second functional test. One controlled shutdown/boot of this owned UDID completed data migration in approximately 17 seconds, after which the corrected wrapper executed the single passing scenario. No other simulator was booted, shut down, erased or deleted.

An earlier package-list query also rejected disabled automatic resolution before a lockfile existed. That observation is recorded as setup tool output only; no standalone raw query receipt was captured. Subsequent normal resolution produced the exact pinned lockfile. This setup observation is not represented as a retained native test failure.

Apple documents that copying a directory retains its structure, while copying a single resource places that file at the bundle top level. The observed code-signing rejection and subsequent successful signature are the direct evidence for this wrapper correction. References: [Swift package resources](https://developer.apple.com/documentation/xcode/bundling-resources-with-a-swift-package), [bundle content placement](https://developer.apple.com/documentation/bundleresources/placing-content-in-a-bundle).

## Signing and remaining limits

`codesign --display --verbose=4` identifies the actual XCTest binary and resource bundle as **ad hoc** signatures with no TeamIdentifier. `codesign --verify --strict --verbose=4` succeeds for both. This establishes local Simulator signing; it does not establish distribution signing, device provisioning, entitlements on a physical device or TestFlight eligibility. [Signature/platform receipt](../../../Scripts/Runtime/linux-poc/simulator/evidence/20261208/built-test-signature-platform.json).

The build emitted a warning that the clang driver used a macOS 27.0 sysroot while targeting arm64 iOS Simulator. The warning is retained in [build-warnings.json](../../../Scripts/Runtime/linux-poc/simulator/evidence/20261208/build-warnings.json); the binary platform and actual xcresult destination independently establish that the test ran on iOS Simulator. No additional rerun was used to hide or suppress the warning. The separate AppIntents metadata-skipped warning is expected for a standalone target without an AppIntents dependency.

This scenario does not cover full network policy, stress or endurance, app foreground/background behavior, physical-device energy use, memory limits, the two Hanlin applications, Agents/Skills/MCP/Tools/Studio, package-management integration or distribution licensing. The mount probe is a controlled fixture check, not a complete security audit. Earlier macOS R5 evidence remains byte-for-byte unchanged.

## Ownership, storage and retention

The source worktree is `/Users/m1/builds/hanlin-linux-poc-source-ff770f81`; the isolated native workspace is `/Users/m1/builds/hanlin-linux-sim-poc-ff770f81`. The recorded preflight found no active native compiler/build processes, 72% free-memory indication and approximately 71.15 GB free disk. A current storage plan was obtained; all build/cache paths used for this test were private to its workspace.

After the run, only the owned simulator was shut down. Actual allocated sizes were 434,896 KiB for the workspace before archive creation and 494,336 KiB for that simulator's directory. The later archive adds its recorded size. No existing release workspace, cache or device was removed, and changes in fleet-wide free space are not attributed to this task.

The closed ZIP contains all three xcresult bundles, the exact signed test products, exact source/lockfile and all original attempt receipts. It excludes live simulator data and caches. ZIP integrity and the embedded test binary hash were checked locally. Archive transfer and restore outcomes are recorded separately in [archive-summary.json](../../../Scripts/Runtime/linux-poc/simulator/evidence/20261208/archive-summary.json); an upload error is not treated as successful durable retention.

The [source README](../../../Scripts/Runtime/linux-poc/simulator/README.md) contains the reproduction commands, owned-device requirements and result interpretation.
