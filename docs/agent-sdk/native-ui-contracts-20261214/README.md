# Original Host Native UI contract — Development V4

## Implemented scope

This change extends the original `HanlinHostTool` with optional native component metadata. The existing logical tool ID, localized descriptor, input/output schemas, capability policy, host catalog, invocation dispatcher and result store remain authoritative. There is no second component registry, permission store, renderer, credential store or interaction runtime.

`HanlinHostNativeUIRequest` binds an installed component and a supported placement to the original invocation, session, account/Space/scene generation, run, step, provider call, reserved result ID, deadline and exact original arguments. It is ephemeral and not Codable. A `HanlinHostNativeUIMount` is a host-issued receipt for that same request. Completed results require that receipt and cannot be retargeted to a different invocation. Fresh context and deadline checks run at request entry, mount and model-result projection.

Picker/form outputs retain the original tool's business shape. For example, `{ "selectedID": "original" }` stays that object; it is not wrapped in a new `{status,value}` envelope. The output descriptor is required, and the projection requires the host's original schema validator. Non-credential cancellation/failure/denial/timeouts use the original canonical tool outcomes; they cannot carry business payloads through this helper.

Credential components have a closed empty input schema and a closed status-only output schema. Both the accepted projected input and any retained original input bytes must contain an empty JSON object. Credential components cannot be classified as read-only or with a non-writing risk. The host supplies the actual effect state; this helper does not assert rollback or no effect after cancellation. Credential values and references never enter `HanlinHostNativeUIResult`.

## Required host integration

These values describe a trust boundary; their public initializers are not authentication or proof that UI actually appeared. The embedding host must:

1. Resolve only an installed, eligible original factory from the current authorized tool catalog. Component kind, schema, labels, provider identity and scope come from that registration, never from generated model content. A credential factory must not register itself as a general form.
2. Construct the request only inside the original `HostIntegration.execute` call after permission and original JSON Schema checks. Retain the dispatcher's live reservation, cancellation and revocation authority. Never resume by calling `continueInteraction`, which starts a new turn.
3. Use the original app view and its original state. The actual presenting scene chooses a supported placement and issues the mount receipt only after mounting. Queue admission, a navigation request and transcript replay are not successful presentation.
4. Recheck the original live reservation, consent, cancellation, account, scene and generation before mounting, before any effect, and before returning a result. The contract's freshness check does not replace those live checks.
5. For secrets, show a trusted host entry point with the original provider/scope and write through the existing credential owner/Keychain or official OAuth flow. Do not pass credentials through generic form state, progress text, canonical failure messages, tool content, logs, analytics, clipboard or reconciliation references.
6. Feed the returned business value through the original schema service and deliver through the same reserved tool result. Keep the original dispatcher responsible for correlation, deduplication, output bounds, terminal state and cancellation drain.

The validator callback can use the existing `HanlinHostSchemaValidation` service:

```swift
let value = try nativeResult.modelValue(
    for: originalNativeRequest,
    currentContext: liveContext
) { value, schema in
    let validation = try HanlinHostSchemaValidation(
        schemaJSON: schema.canonicalJSONData(limits: .unbounded)
    )
    try validation.validate(argumentsJSON: value.canonicalJSONData())
}
```

The embedding code must supply the original variables above. This is a result-validation example, not a factory, renderer, reservation implementation or credential form.

## Verification

The exact original PlatformContracts and HostContracts source closure was compiled on Mac 2 with Apple Swift 6.4, language mode 6, a single compilation job, and no external dependencies or source stubs. The temporary manifest follows the existing `Scripts/Tests/run_private_store_tests.py` source-closure approach; it is not a full-package build. Input hashes, manifest, execution receipt and raw tool output accompany this change.

Executed at 2026-12-14 00:27 UTC: **14 new Native UI contract tests and 1 affected existing catalog compatibility test passed**. The schema callback tests verify delegation, exact shape and rejection propagation; they do not claim to run the full schema engine. Native rendering, accessibility/RTL/dark/light, original credential persistence, live cancellation/resume, Lab/Main/MiniApps/consumer roundtrips, simulator, hardware, full SDK resolution and release remain unverified.

Original source base: `3ef963d26b718128738a3d13817b4ca29a5dcf74`. Asana master `1221445857060829`, contract child `1221445881504132`, credential child `1221445762541680`, same-call lifecycle child `1221445745142331`. All broader acceptance tasks remain open.

## Review changes

Naama's independent review of the initial draft found a business-output envelope mismatch and incorrect read-only classification allowed for credential storage. Both were corrected before the recorded compile/test run. Naama completed the final source review in PR82 review6323282272. Original host integration and native product acceptance remain open; source tests alone do not close the Native UI acceptance gate.
