# Original-engine coexistence: feasibility and prerequisites

This lane owns one internal iOS Simulator experiment linking the unchanged original Node bridge and NodeMobile framework beside the exact original SwiptermKit release. It does not qualify RuntimeCore, HanlinRuntimeBroker, CPython, a physical device, product integration or distribution. Actual execution and its retained failed attempts are reported in the companion evidence; this document records why the narrower experiment is faithful and why the full three-engine prerequisite remains open.

## Source and scope

The isolated source branch is `hanlin/linux-coexistence-20261208-ff770f81`, based on `aa2ad17349f7b7ba1b2c302f5049a3d1e83077ab`. Original Node sources and native dependency metadata were checked against current App160 source `b597867b63772a6bf8e691348466bafaf7fbe5b6`. The Node tree is unchanged (`5e816254be812b83b56776257090d6982994c5bd`).

The test reuses `AI_HLY/Downstream/RuntimeCore/Node/Package.swift`, unchanged `Native/NodeRunner.mm` and `NodeRunner.h`, the original local `Vendor/NodeMobile` package, and the complete original Host resource archive. Its C entry point is the existing `HanlinNodeStart`; requests use the existing authenticated Host HTTP protocol, execution journal, Worker jobs and cancellation API. There is no replacement execution bridge, queue or package manager.

The original bridge is process-lifetime and one-shot. The test does not invent an unload operation. It closes only descriptors that it opened, shuts down the original guest, and allows the owned XCTest runner to terminate its process-lifetime Node engine.

## Qualified original inputs

| Input | Identity |
|---|---|
| NodeMobile current SDK catalog archive | SHA256 `4961d30c9f061d04f6ba7ab02e16505b4e6100a4aedc43a3f27d57fb29ff5597`, 62,632,862 bytes |
| Original Node arm64 Simulator binary | SHA256 `353324c68fe2dc42053477277fdc4cc48147a381b8b507f041e64f1201b293f0`, 99,995,904 bytes |
| Original complete Host resource ZIP | SHA256 `ca2f2d9744ce3e7d6a44c9bb34168234ebc3b9be206840bc7767eada293d66be`, 82,005,404 bytes |
| Host archive expansion | 28,859 members, 357,504,530 bytes; no symlink members; 47 original tracked Host source files verified against the frozen Git source |
| SwiptermKit consumed release | `0.2.2026120802`, revision `9b6bfa2dd81067757c0c2b771ced948a5cda1ec6` |
| Swipterm manifest | SHA256 `5283d80fb3cfddfd3b6a120b2cc18df7863ab87119674242dfe2ef638c618f97` |
| Verified Alpine POC fixture | SHA256 `d5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672`, Alpine minirootfs 3.25.0 aarch64 |

The current Node SDK catalog archive is distinct from the older archive recorded in the original runtime dependency lock. The experiment uses the original currently published SDK catalog artifact and records that choice; it does not alter either tracked pin. The Host ZIP is a JavaScript/SDK resource archive, not an `AI_Hanlin.app` host or evidence that the application was compiled.

Input staging preserves exact archive hashes and validates bounded ZIP members before extraction. It rejects traversal, symbolic links, nonregular members, duplicate names and declared expansion beyond 512 MiB. It copies only stable regular input files and verifies source identity before and after copying. The test verifies actual SwiftPM revision, manifest and selected Simulator native binary hashes before creating its owned Simulator.

## Why CPython needs the original host graph

The existing Python native bridge initializes CPython with `config.install_signal_handlers = 1`. Each original Python execution constructs the Apple binding through `Python/Native/PythonAppleContext.hpp`, which has a strong, non-weak `HanlinPythonInvokeApple` reference. The original definition is in `Python/PythonRuntimeBridge.swift` and delegates to its original Apple transport.

That Swift bridge depends on the original `IOSSystemLite` working-directory lock, runtime execution types/resources and `Core/HanlinRuntimeAppleBinding.swift`. The binding constructs `Node/RuntimeCommandDispatcher.swift`; that dispatcher depends on original Python, shell and Node services and invokes `HanlinHostServicesBroker.shared`. A C-only three-engine bundle would need a replacement Apple callback or removal of this original dependency. Neither is included here.

The existing `AppRuntimeCore` and `HanlinRuntimeBroker` are application actors with real host, workspace, policy and queue dependencies. Their actual native interruption tests import the original `AI_Hanlin` module using testability. The Xcode test target uses `AI_Hanlin.app/AI_Hanlin` as its `TEST_HOST` and `BUNDLE_LOADER`; the root package has a broad application target rather than an independently buildable RuntimeCore product.

Original NodeMobile and Python framework metadata supplies iOS device/Simulator slices, with no macOS slice. A macOS CLI using system Node or Python would test different engines. The two-engine Simulator experiment therefore uses the genuine supported slice and makes no macOS substitution.

## Existing-host and archive discovery

Read-only inspection of the active App160 original-host workspace and 47 known Git worktrees found no qualified, closed, source-matching Debug Simulator application/test host in the inspected local scopes. The latest inspected original-host readiness receipt recorded no native compiler/test execution and unresolved setup. Its later original source-copy attempt was `FAILED_PRESERVED_NO_RETRY`; the workspace remains under its existing owner's pin.

This is not a global assertion that no suitable archive exists. A bounded call to the original Development Archive status helper ran from 12:26:01.550501 to 12:26:41.619501 UTC on December 8, 2026. The helper's own `rclone lsf dev_archive_crypt:` operation timed out after 40 seconds and returned exit 2. No credential changes, repeated restore loop or other owner's workspace mutation followed. Raw observed source and discovery details are retained in `feasibility-observations.json`.

## Limits of the experiment

The same-process test observes signal registrations without changing them or sending process-global signals. Framework loading has already occurred before its first sample, so it cannot establish the state before Go's loader initialization. Owned file, pipe and UNIX socketpair checks test preservation of specific descriptors; a changing global descriptor count is not treated as a leak because the original Node engine remains resident.

TCP checks exercise the original Node loopback server and guest loopback TCP while both engines are active. Cancellation uses the original guest process signal and original Node job API. A failed POST is not replayed and original execution IDs remain unique.

No performance ranking, cross-engine benchmark, long-duration coexistence soak, full application/broker acceptance, Python coexistence, physical-device result, security clearance or licensing/distribution approval is inferred.
