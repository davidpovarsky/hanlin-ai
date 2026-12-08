# Expo cancelled action completion — ARCH-01 source handoff

## Requirement and ownership

This change addresses the existing MiniApp action service used by Share and other
foreground callers. It is linked to Share `1220374076182161` and ARCH-01
`1221233946586333`. Ownership was announced through the original development inbox
as `msg-7be1112634204fae814bc0303e6468a1` and recorded in ARCH comment
`1221303550219416`. The source owner is `/root/miniapps_share`; the independent
reviewer is `/root/presentation_sdk`; root owns integration.

The isolated branch is `hanlin/expo-action-cancellation-20261208-3be487f3`, based
on `8321f585f424253395850b1633942818de2412ba`. That base includes the prior Share
Form source/evidence. None of its OpenUI, validator, catalog, locale, or generated
bundle files changes here. No root worktree, consumed native fixture, main branch,
PR47 state, or release is modified by this handoff.

## Observed defect and exact original path

The original `HanlinMiniAppActionChannel.cancel` removes a cancelled invocation
and resumes its caller with `CancellationError`. A later legacy completion
correctly throws `unknownInvocation`. The original `ExpoHostServicesAdapter`
propagates this error. Because `serveMiniAppActions` awaits `actions.complete`
outside its handler catch, the same service promise rejects before reading the
next invocation.

This matters for the original foreground path:
`HanlinScriptingPlatform.executeHeadlessAction` reuses its active Expo session
when the installed package is already active. Its existing session bridge binds
the provider through the concrete AppContext. The sample's original registration
runs once; it does not restart the failed service. The dedicated ephemeral
assistant-tool session has separate teardown and is not claimed to share this
remaining-open-session defect.

The existing public `hostServices.actions.register` directly calls
`serveMiniAppActions`, with the source instruction to call once after loading
the complete handler table. The original loop awaits its handler and completion
before its next read. The new acknowledgement mechanism relies on and enforces
only that sequential runtime contract.

## API and dependency delta

| Original owner/file | Narrow change | Preserved contract |
| --- | --- | --- |
| `HanlinMiniAppCore/HanlinMiniAppActionChannel.swift` | Adds `nextForRuntime()` and `acknowledgeCompletion(id:deliveryID:result:)`, with one runtime delivery slot | The original queue, continuations, registration, generic `next()` and throwing `complete(id:result:)` remain the execution mechanism |
| `Request` in the same actor | Optional `deliveryID`, populated only by a runtime read | Generic request JSON omits the field; input/value types and invocation UUID are unchanged |
| Same actor's cancellation callback | Captures the Pending entry's fresh delivery identity | A scheduled old callback cannot cancel a newer entry that reuses its invocation UUID |
| `ExpoHostServicesAdapter` | `actions.next` selects the runtime read; a present valid completion token selects the strict ACK method | Existing session/provider binding, malformed-ID decoding, result/error conversion and no-token completion remain in the original adapter |
| `HanlinExpoUI/src/miniapp-actions.ts` | Echoes the native token and verifies exact returned identities/disposition | Same handler loop; normal handler errors still become failed replies; completion/authorization/transport errors remain outside that catch |
| Original Swift and TS test files | Adds cancellation/identity/next-request boundaries | All four original Swift methods and all three original TS methods are byte-preserved |
| Original entrypoint documentation | Describes protocol, compatibility and evidence limits | No new capability, surface, engine, queue, registry, dependency or session manager |

The runtime slot stores one `(invocation ID, delivery ID, cancelled flag)` from
delivery until its matching ACK or close. A second runtime read during that
interval throws `duplicateReader`. Generic `next()` may still independently
deliver requests. Only cancellation of the exact runtime Pending entry marks
the slot; generic and never-delivered cancellations cannot replace it. A normal
legacy completion clears a runtime slot only when both Pending identities match.

An exact cancelled ACK consumes the slot without publishing a result. Duplicate,
wrong-token, foreign-channel and unknown-ID ACKs throw. Reusing an invocation
UUID creates a new delivery identity, so the old ACK cannot complete it.
`close()` clears the slot and preserves the original pending-request errors.
The original generic completion API is intentionally not redefined as a
token-aware protocol; generic callers continue to own their existing invocation
identity discipline.

## Wire compatibility

| Host / service combination | Behavior |
| --- | --- |
| Updated host and updated service | Exact token-aware ACK permits the service to continue after a delivered cancellation; native caller remains cancelled |
| Updated host and older prepared service | Successful legacy completion remains `{ok:true}`; late cancelled no-token completion retains its original error |
| Older host and updated service | No-token requests retain the legacy completion path and behavior |

A present malformed delivery token cannot select the legacy path. A token-aware
reply requires `ok: true`, the exact invocation and delivery IDs, and a known
`completed` or `cancelled` disposition. A transport exception is never converted
into cancellation by inspecting its error string. The host and prepared Expo
service must both contain this source change to receive the new cancellation
continuation behavior.

## Verification and limits

The retained baseline executes the original TypeScript loop with a controlled
completion transport that rejects a cancelled no-token reply. Its expected
positive test fails before request two: `baseline01/RESULT.json`, SHA-256
`2e31ac9bde6a8508583802738ccb35eaf54dddec5c9d3a014fc1c05d2c599691`.
This is an actual TypeScript transport-fixture result, not a Swift execution.

The updated original test file ran once with Node `v24.22.0` and passed all
10 top-level methods. Node reports 26 successful outcomes, including 16 nested
subtests; the three parent test records are aggregates, so there are 23 leaf
checks. Raw result: `focused01/RESULT.json`, SHA-256
`10aec8251064493d8c98badf602efeb83e6366840646a2fef6bc7c64285644e7`.
The same cancellation fixture now services the second request without another
registration. Other cases cover serial handler/ACK waiting, malformed or
unrelated ACKs, explicit transport/authorization/identity failures, ordinary
handler failure propagation and legacy compatibility.

The original Swift suite contains 12 authored methods: four preserved and eight
new. New cases cover the actual actor's cancellation winner, one runtime slot,
independent generic readers, a proven queued-but-undelivered cancellation,
UUID reuse, duplicate/wrong/foreign ACKs, close, handler failure and legacy
completion. The queued case uses the original `duplicateInvocation` response
to prove a same-ID invocation is pending before cancellation; it adds no sleep
or test-only channel API.

**Swift channel, Expo adapter, Apple typechecking and device acceptance are
NOT_RUN.** Neither the GCP host nor the local executor has Swift available in
this task. No Mac query, native build, simulator, Expo runtime or source-specific
Form test replay was performed. The prior Form evidence remains its separate
50 retained + 1 corrected + 1 fresh-bundle witness, not a new full52 run.

## Integration

Integrate only the reviewed six-file product/test/doc delta and its compact raw
evidence from this owned branch. Root owns any merge into the combined SDK branch.
The original native gate must compile the changed MiniAppCore and host adapter
against this exact source and execute the new Swift cases before native
acceptance is claimed. The original session lifecycle and capability authorities
remain dependencies; no independently invented host or parser qualifies them.
