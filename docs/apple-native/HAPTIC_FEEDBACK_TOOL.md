# Original System Tool and Haptics integration

This change extends the existing `apple_system_information` tool and the original SystemServicesBroker. The empty legacy `{}` invocation still executes `system.information`; explicit network, haptic capability and finite haptic playback requests use their original typed native contracts.

## Request and authority

The original System tool accepts only its optional `operationID` and a `parameters` object. Its small envelope limit is checked before constructing Data or canonical JSON. The selected native decoder then applies its own wire, field, event, timeline and timeout policy. Parameters cannot carry a file, permission, caller context, budget, custom audio, AHAP path, loop or alternate engine.

The request schema contains the exact original Network and both Haptics request schemas. An omitted operation remains legacy information and requires empty parameters. The decoder rejects fields from another operation even when the union used for model discovery contains them.

The original Host operation registration, `allowsAppleAPI`, operation allowlist and capability checks remain in place. External file inputs are rejected. Haptics dispatch occurs before generic parameter Data allocation and uses only `HanlinAppleSystemService.hapticsCapabilities()` or `playHapticPattern(_:checkCurrent:)`. The trusted callback rechecks the original operation/context policy at the service's existing boundaries. Immediate cancellation during a native effect still belongs to the existing original operation task.

Haptic feedback presents no modal UI and has no OS permission prompt. No caller is given a fabricated `canPresentUI`, user gesture or grant. The original service independently checks actual application foreground before engine creation and player start, and observes foreground loss. Discovery queries actual native hardware support without creating an engine or playing feedback. No new playback registry, context store, timer or renderer is introduced by the Tool or Broker.

## Native result presentation

The existing NativeUI cards display actual haptic/audio support and the four native event-parameter queries in returned order. Each parameter keeps either the native minimum, maximum and default or its actual native query error. Unsupported hardware remains an ordinary truthful capability result.

Playback keeps the first terminal outcome, attempted versus accepted submission, actual native completion notification, event count, native pattern duration, precise acceptance/finish dates, native stop reason and each separate native, context, cancellation and cleanup error. A late context failure does not replace the original outcome. All original response data remains in the model result and its copy action.

The Tool classifies the result as incomplete when the native outcome/submission/completion or a retained native/context/cleanup error requires it. A completed native playback with a late context or cleanup failure therefore remains visible as completed playback with a separate error, while the overall Tool does not claim an unqualified success. No result proves that a person physically felt feedback; no automatic replay action is created. The existing native-result fallback preserves the acknowledgment if display or result retention later fails.

All existing Network result rendering remains unchanged. Only its request-schema test is updated for the two newly supported System operations and the exact original Network schema remains the first alternative.

## Source and verification scope

The new App suite `HanlinAppleHapticsToolTests` contains 11 methods and 38 planned cases. It covers both original request decoders, cross-operation and forged-input rejection, the exact native schemas, truthful support/error projection, all native outcomes and submissions, separate late-context/cleanup errors, absent metadata, date precision and the absence of replay controls. These are App source fixtures; their runtime acceptance is NOT_RUN until the original App owner consumes this exact source.

Portable Swift grammar and full preimage-inverse preservation checks qualify this source change separately. The 45 new English/Hebrew keys preserve all 700 previous localization objects. Native resource compilation is recorded in its own exact receipt and is not an App or Swift consumer test.

The native Haptics leaf retains its separate original macOS 18-method/60-case gate, four emitted schemas and TypeScript checks, and its first-terminal successor's new 1-method/7-case gate. Source-specific iOS build-for-testing is compiler acceptance only. These results do not qualify the complete App, physical haptic playback, interruption on a device, or an Expo/NativeScript/agent runtime invocation.

## Original global registration

This integration does not replace the global catalog owned by the original PRO03 integrator. The small additive registration of `networkInformation` and `hapticsDescriptors` must be composed there against the current actual source. Until that registration is present, the unchanged original registered-operation guard rejects an unregistered operation. Publication of this source is not a claim that this guard has already passed.

The original integration/App/SDK/release producer remains the sole consumer and distribution path. No frozen common, Host or SDK operation is retargeted.
