# Native finite haptic feedback

The original HanlinAppleSystemService gains two additive operations through Core Haptics: system.haptics_capabilities and system.play_haptic_pattern. These five new files do not modify the original UI feedback player, AVAudioSession configuration, shared resource access, global catalog, Host dispatcher or tool registry.

## Original native surface

The passive hapticsCapabilities() operation copies CHHapticEngine.capabilitiesForHardware(): supportsHaptics, supportsAudio and the native minimum, maximum and default intensity/sharpness for both transient and continuous events. Every parameter query records either its actual native range or its actual error. Discovery constructs no engine or player and never requests permission or emits feedback.

The explicit @MainActor playHapticPattern(_:budget:checkCurrent:) operation uses the same original System service. Its immutable HanlinAppleHapticPatternRequest admits only haptic_transient and haptic_continuous events. Intensity and sharpness are required finite native Float parameters in 0...1. A transient has no duration; a continuous event requires a strictly positive finite duration. Event time plus duration must fit the finite timeline. No audio, AHAP files, caller filesystem path, loop, dynamic curve, external engine or permission object is decoded.

The standard trusted HanlinAppleHapticsBudget allows at most 65,536 UTF-8 request bytes, 128 events, 10 seconds of timeline and 30 seconds of operation timeout. The timeout defaults to 15 seconds; a caller may choose a shorter positive finite timeout. Swift-only policies may tighten, never raise, these bounds. Wire admission occurs before Data or JSON allocation. Unknown keys, explicit nulls, nonfinite values, booleans in numeric fields and empty patterns are rejected. The schema mirrors structural/range constraints; cross-field time-plus-duration arithmetic is enforced by the native request validation.

checkCurrent is a trusted, non-Codable original Host lifetime callback. It carries no new grant. The existing Host validates its original current session and operation authority. Haptic feedback presents no modal UI and requests no OS permission, so it does not manufacture or require a canPresentUI flag or user-gesture grant. Native foreground is checked independently. The native service independently requires the actual application to be active before creating and starting playback. Unsupported hardware is reported from the original native capability API, not inferred from an OS name or simulator label.

## Lifecycle and receipts

Each invocation owns one CHHapticEngine and one native advanced pattern player. playsHapticsOnly is set before engine start, loopEnabled is false and automatic shutdown/restart is disabled. No application audio-session category, activation or registry is changed. There is no automatic replay after engine reset, interruption, timeout or returning to foreground.

The advanced player's actual completion handler is installed before start. The implementation does not use notifyWhenPlayersFinished as a premature readiness/completion substitute. Native callback errors are copied to immutable value DTOs before crossing to the MainActor. That actor serializes the first completion/cancellation/timeout/reset/interruption/foreground-loss cause.

Cancellation during pending native engine start waits for its documented completion callback and then stops the engine. This prevents a delayed successful start from occurring after cleanup and returning. Once termination is chosen, foreground observers and native handlers are removed, submitted playback is cancelled, and the native engine stop callback is joined. Its error remains visible. The cancelled deadline task is joined before the one result continuation resumes. The native API's guaranteed start/stop callbacks remain the completion boundary; the service does not pretend it stopped hardware merely because a software deadline elapsed.

The result records native submission as not_submitted, attempted or accepted. A throwing player start is attempted because an error does not prove the absence of an effect. Native completion received, accepted/finished dates, the exact raw stopped reason, native error, late Host-context error, player-cancellation error and engine-stop outcome remain separate. A late context failure preserves the earlier native error and submission. automaticRetryAllowed is always false.

A completed native player acknowledges that Apple's player finished. It does not prove perceptible physical feedback, user attention or delivery of a notification. The service neither measures nor claims those outcomes. The existing UI selection/impact/notification feedback behavior is unchanged.

## Descriptor and Host boundary

HanlinAppleCapabilityCatalog.hapticsDescriptors returns only these two native descriptors. Passive discovery is read-only; playback requires foreground mainApplication and is an explicit hardware feedback side effect. The original global catalog owner must register the family array and the original Host owner must add operation-specific admission and dispatch. This leaf does not expose a new Agent/SDK permission or bypass an existing global registration guard.

Schemas and TypeScript are produced through the original descriptor helper and typeScriptDeclarations(for:) generator. Native response dates use the existing HanlinAppleJSONValueTransport codec. The passive capability response and real CHHapticPattern exports are valid native observations. Authored playback receipt fixtures are explicitly labelled contract fixtures and never presented as actual hardware playback.

## Verification ledger at source freeze

- New original HanlinAppleHapticsTests: strict request/admission, finite native values and budgets, real Core Haptics pattern/export round trips, actual passive native capability/range parity, concurrent passive calls, pre-engine cancellation and original context denial, receipt/descriptor invariants, and native schema/TypeScript exports.
- Focused native four-module source closure: NOT_RUN at this source checkpoint.
- Exact native-emitted JSON/schema and original Expo/NativeScript strict TypeScript compilers: NOT_RUN at this checkpoint.
- Generic iOS27 arm64 build-for-testing: NOT_RUN at this checkpoint; zero runtime playback is intended.
- Physical haptic hardware/start/completion/interruption/background acceptance: NOT_RUN.
- Original App/Host/SDK consumer and release acceptance: NOT_RUN.
- Previously accepted Network/Weather/Contacts/Calendar/Notification suites remain source-specific and are not rerun by this additive leaf.

Every later gate must record exact source/manifest, actual toolchain, selected cases, raw results and hashes without rewriting these original pending or failed receipts.

## Primary API evidence

Implementation was checked against the installed original iPhoneOS27 CoreHaptics public headers: CHHapticEngine, CHHapticPattern, CHHapticPatternPlayer, CHHapticEvent and CHHapticDeviceCapability. The start/stop completion contract and the distinction between advanced-player completion and notifyWhenPlayersFinished were read directly there. Exact header hashes and readable official Apple documentation are retained in personal-next-hardware-1125/NATIVE-COREHAPTICS-SDK-01.json and OFFICIAL-DOCS-QUALIFICATION-02.json.

Apple references:
- https://developer.apple.com/documentation/corehaptics/chhapticengine
- https://developer.apple.com/documentation/corehaptics/chhapticadvancedpatternplayer
- https://developer.apple.com/documentation/corehaptics/chhapticpattern

Ownership was checked across 1,598 refs, 1,167 unique heads, 4,388 native source blobs and 434 physical directories, with actual owner-UID fallback reads and both Mac processes. The existing UIKit-only HanlinFeedback and the preserved old FINAL03 notification catalog delta were explicitly excluded. HAPTICS-OWNERSHIP-01 SHA7be7d218 and WORKTREE-01 SHA54556de8 bind the exact five-path allocation and acd1638 base.

## Qualified first-terminal receipt successor

Independent root and Media review of source 729c found that the final Host check could overwrite the winning terminal outcome with context_invalidated. When the original cause was cancelled, timed_out or engine_reset without a native error, that cause was lost. The successor retains terminal.outcome exactly and applies a late failure through the existing contextError field only. A foreground loss that is itself the first cause still has outcome context_invalidated.

The original finalization uses one internal immutable receipt-context projection. A new parameterized regression selects only that production projection and verifies all seven first outcomes, including nil native errors, retained native completion/submission and unchanged retry prohibition. It also checks the successful current-context path leaves the receipt identical. There is no new DTO/schema field, permission layer or native playback fixture.

Frozen 729c evidence is preserved: original four-module 219-file macOS gate 18 methods / 60 executions PASS; four native-emitted schemas, 6 valid / 25 invalid fixtures and 8 negative TypeScript assertions PASS in both original installed compilers; generic iOS27 arm64 build-for-testing PASS with 0 runtime tests. Those are source 729c results and do not claim the successor was compiled. The successor's focused one-method/seven-case gate and affected iOS closure passed independently, as recorded below. Physical playback/interruption and actual Host/App acceptance remain NOT_RUN.

The native source reports supportsHaptics=false and supportsAudio=false on the observed Mac; native parameter attributes and exported patterns still come directly from Core Haptics. No hardware effect occurred in these tests. A Host revocation is checked at service boundaries; immediate revocation during playback requires cancellation of the original operation task.

## Closed source-specific gates

| Exact source | Gate | Actual result |
| --- | --- | --- |
| 729c6d9e6aff3a028a2d1564ab9cc2abdda9be5a | Original four-module macOS native suite | 18 methods / 60 executions PASS; no failure, skip, source drift or warning |
| 729c6d9e6aff3a028a2d1564ab9cc2abdda9be5a | Original emitted JSON and TypeScript | 4 schemas; 6 valid and 25 malformed fixtures; 8 expected TypeScript failures; both original Expo and NativeScript compilers PASS with unchanged input/compiler hashes |
| 729c6d9e6aff3a028a2d1564ab9cc2abdda9be5a | Generic iOS 27 arm64 build for testing | PASS; 219 original files; 0 runtime tests |
| 884ab81f0f4ccaaffb80c81c5bdba379a64eb527 | First-terminal regression on original production projection | 1 new method / 7 executions PASS; the prior 60 cases were not rerun |
| 884ab81f0f4ccaaffb80c81c5bdba379a64eb527 | Affected generic iOS 27 arm64 build for testing | PASS; 219 original files; 0 runtime tests |

The final documentation commit changes no Swift or test blob from 884ab81f. The original contracts, schemas, generator/codec and capability/pattern functions are unchanged from 729c6d9e; their authentic previous receipts are retained with their original source identity. The only successor production change is immutable late-context receipt annotation, with the seven new cases and affected compiler gate above.

Exact evidence is under haptics/:
- SOURCE-CHECKPOINT-01.json and TERMINAL-FIX-SOURCE-01.json preserve both sources and complete diffs.
- native-run-729c/NATIVE-RESULT-01.json: SHA2b057c211a7bb07c745b453d2e9a79769b3c7a26806bd28302c90ec82eb3ff11.
- native-run-729c/CROSS-RUNTIME-729C-01.json: SHAf039308095b6a208e3c6cef657abceb4a924833a359f49e906296e21bdda0a35.
- native-run-884a/NATIVE-RESULT-01.json: SHAf8605d3da53e4c1c3cdc7872ee8002054aec232881dc4321eaafb75a7d348304.
- Original iOS729 receipt: SHAaff35f4753f0d3014d6fc57b2179d7c881eec82326dfe1419ed67e4fe94e42f7.
- Successor iOS884 receipt: SHA37bd3261ff8d533511dfa372307f1808231607bb71d0463a457ba131bc98bfd4.
- Independent Media review: original finding ed9ec578 and corrected successor closure07e11560, with root review also clear.

The iOS closures preserve existing ReplayKit/Media/SoundAnalysis warnings in their raw logs; they do not claim a warning-free full app. No Haptics warning was emitted. Every owned native phase and cache/workspace lock closed. Source, full products, xcresults, raw logs and receipts are retained for combined verified custody. Archive transport is reported separately from code acceptance and never authorizes deletion by itself.

Physical haptic playback, actual interruption/background behavior, original Host/Tool/App/SDK consumption and TestFlight remain separate open acceptance requirements. The read-only and pattern tests cannot establish those outcomes, and the first-source peer finding is retained even though its compiler gates passed.
