# Lower19 app and CoreSimulator lifecycle proposal

Status: SOURCE-ONLY PROPOSAL. No boot, install, app launch or test dispatch is authorized or performed by this document. The build-only successor remains frozen at source7e906e280cf60ff4ddb4121aca8b480706fa3727; its first prepare admission was refused before any child because actual pressure was not1. The refused controller did not serialize the raw numeric value, so no exact value is inferred. The preceding01:31 sample was2; both01:37 samples were1.

## Reuse the existing mechanisms

The existing lower19 run_phase.py / phase_guard.py remain the only native runner/guardian. Extend their already separated test branch after build acceptance; do not introduce another test runner, runtime, daemon, timer service or task store. Its direct-parent ownership, absolute CLOCK_MONOTONIC deadline, exact compiler-output worker identification, no shared-build-service signals, normal-pressure/resource gates and strict terminal predicates remain.

For app lifetime, reuse the public exact-device/exact-bundle teardown pattern already reviewed in the SDK owner's phase-b-guard.py, SHA97387f040a39e5c868bdbd0ca60d6230af064b965fb140ff95bf94a6a500c505, and worker SHA1a25df1eba2214fc513936a8a750da3ee35528b080f1d87942b0f1487303da3e. Those files are source-reviewed only; their actual runtime branch has not run. Do not inherit a nonexistent timeout/app-cleanup PASS. The original104-case recipe was a SwiftPM test closure and does not establish app-host lifetime control. The Share owner's public shutdown receipt establishes only that actual shutdown, not a terminate/timeout guarantee.

Source pointers:
- /mnt/development/projects/shortcuts-lab-native-3be487f3/notification-conversion-phaseb/bootstrap03-proposal/phase-b-guard.py
- /mnt/development/projects/shortcuts-lab-native-3be487f3/notification-conversion-phaseb/bootstrap03-proposal/phase-b-worker.py
- /Users/m1/builds/hanlin-miniapp-share-tests-3be487f3/native-ui-attempt02/test-runner.py (read-only historical comparison; do not copy old wait/killpg logic).
- /Users/m1/builds/hanlin-miniapp-share-tests-3be487f3/system-shortcuts-apple-ui-driver-0d2878a6-attempt01/shortcuts-apple-ui-allowonce02/OWNED-DEVICE-SHUTDOWN.json, SHA4629dc152280d75738fe523915af0be844621b0c938ca88e8070dafbdeb9688a.
- Adjacent DEVICE-HANDOFF-LOWER19.json, SHA7b78d0ad918b0d20a9ec2c78e20603d421530c5f388fe4b933ce63c235657e74.

## Frozen ownership and prerequisites

Only device1BD85C21-37D8-42FB-85A8-369C6D01FE63, currently handed off Shutdown, may be used. Preserve the original ActionsLab app, all App Groups, signed workflow and retained data. No erase, reset, uninstall, system-service restart, global trust change or other device access. New nonshipping host bundle is com.hanlin.richstate.lower19.conv3be487f3; a preexisting installation of this unique bundle blocks an assumed fresh install and requires custody reconciliation.

The whole original test remains15methods/19expanded cases, SHA dcdf4ed6e2bac722e691d53e6f41c29661c461b92223c600693f975fb35932c6. Before any device operation, the new build must be accepted, and actual xctestrun plus app/test binaries must exist and be hashed. Require actual single-image link maps/exported-symbol evidence, exact83580ee2 framework payload, and all8 original resource bundles/22payloads. Verify actual signing/architecture from the built artifacts; this plan does not assume signing succeeded or authorize changes to original producer bytes. If a runtime copy needs an additional signing step, prepare and review its exact before/after manifest separately.

## Bounded phase plan

1. Read the exact current device entry through the original supported UUID-filtered simctl list command. Confirm name/runtime/availability and Shutdown match custody. Refresh original inbox, memory pressure, swap, free disk and global/per-UID process headroom.
2. Use the existing original bootstrap pattern for only this device: public boot and bounded bootstatus, with an independently armed own helper guardian and shutdown on a failed bootstrap. Proposed bounds: boot20seconds, readiness60seconds; no retry. Root must review the concrete invocation/guardian extension before dispatch.
3. Install the unique new frozen host through public simctl install with a20-second helper bound. Obtain both app and data containers using public get_app_container and validate both beneath this exact device. Verify CFBundleIdentifier/executable/frozen framework/resources and a fresh absence of native-link-identity.json. No original app or data is modified.
4. Run the existing one test-without-building branch with actual new xctestrun/project products,19whole cases and no UI automation. Retain the existing240-second native test limit. The guardian must be armed before launch and must own both the Xcode command group and the distinct app lifetime described below.
5. After the terminal test result or any abort/deadline/parent loss, perform the public exact-device/exact-bundle terminate attempt once, independently of parent receipt writing. Reconcile the actual app identity and absence separately from the Xcode group. Shut down only the handed-off device, using a separately bounded public helper, and confirm the exact device state. Preserve installed test app/data for evidence; do not uninstall.

Proposed cleanup bounds: own helper soft/hard drains retain the existing strict bounds; a public terminate helper is limited to3seconds, followed by at most20seconds for the exact-device shutdown helper. These are explicitly recorded post-native cleanup bounds, not extra time to continue running tests. A helper error, missing identity, EPERM, unknown state or surviving app cannot qualify clean closure.

## App identity: Xcode group absence is insufficient

Unlike the SDK probe, Xcode may launch the test host through CoreSimulator, so the test runner cannot assume a simctl-launch stdout PID. Reuse the actual existing diagnostic host rather than synthesize an app acknowledgement:
- HanlinRichStateHost.swift, SHA525963e21ee28224f4793c6008ad3a114be4e3f413a28a744b848a6eec544d11, mounts Color.clear and calls NativeLinkIdentity.record() in its original SwiftUI task.
- NativeLinkIdentity.swift already records actual process ID, bundle, the exact run environment marker, loaded images and dladdr ownership for HanlinPreparedRichPresentation, HanlinValue and HanlinNativePresentationMetadata to Documents/native-link-identity.json.

The guardian can retain bounded observations of the verified installed executable path, UID, PID and start identity while the current Xcode run is active. Independently reconcile the original diagnostic file's fresh run marker/PID/bundle against that process identity and the installed artifact manifest. No missing marker/PID is fabricated. The record must show exactly one HanlinRichStateNativeHost image and all three type identities in that same image. The original SwiftUI task has not yet been observed in this new host; a missing record is an open identity gate even if the authored tests pass.

Only public exact-bundle terminate and exact-device shutdown may target the app/OS boundary. Do not signal CoreSimulatorService, testmanagerd, SpringBoard, shared Xcode services or any foreign PID. The independent guardian must attempt public teardown even if the host PID acknowledgement is lost; absence still requires a verified process/container/run identity or an explicit unknown outcome. Preserve all observations and treat ambiguity as failure, not PASS.

No blocking full argv/report pipe writes belong in the active deadline loop. Native app/result reads and ps helpers must have bounded subprocess/read size, and cannot prevent the independent deadline from initiating teardown. Use the current guardian's deferred full reporting pattern. Before implementation, root should review the exact small test-only guard delta, particularly early failure before install and loss of the app acknowledgement.

## Resources and acceptance

Keep the existing2GiB whole build namespace cap. For eventual device operations, measure the actual current device allocation baseline and propose an additional bounded device-growth allowance based on the accepted build's actual app size plus original boot receipts; do not reuse an unmeasured full4GiB claim. The previous handoff recorded roughly389 fewer per-UID processes after shutting this device down; a proposed initial headroom512 for boot leaves a measured margin. Reconcile this against fresh actual process limits and owner forecasts before admission rather than assuming global host exclusivity. Normal memory pressure, stable swap, OS4GiB and actual peers>=13GiB remain unchanged.

Require actual19 authored expanded cases with full names/arguments,15 methods, zero authored failures/skips and source/product unchanged. Xcode exit0 or a zero-test summary is insufficient. Retain original raw warnings and failed runs; do not weaken assertions. Report separately:
- source and reused artifact verification;
- build/link/resources/signing;
- actual authored contract tests;
- app identity/single-image proof;
- app/helper/device terminal custody.

This is a lower native contract test gate. It does not qualify OpenUI47, mounted forms, Snippet UI, system Share, a real Shortcuts roundtrip, a physical device or a shipping app.
