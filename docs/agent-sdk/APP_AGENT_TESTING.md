# Agent Testing through the original application

`HanlinApplicationContext.makeAgentTestHostPreparation(evidence:)` connects the
Agent Test Runner to the application's existing SwiftData, provider, Keychain,
tool and Session paths. Each matrix row allocates a new original conversation
and original user/response rows. The namespace is derived from that actual
conversation ID; scene/generation identities come from the original owner.

```swift
let preparation = try application.makeAgentTestHostPreparation(evidence: evidence)
let report = try await runner.run(
    suite: suite,
    variants: variants,
    hostPreparation: preparation,
    repetitions: 2,
    localeIdentifier: "he"
)
```

The original editor can call the internal
`HanlinApplicationAgentTesting.makeHostPreparation(modelContext:evidence:)`
with its existing context. This does not install a new application runtime.

## Profile, provider and tools

The variant carries the immutable profile/model/runtime snapshot. Preparation
resolves the currently stored provider credential, endpoint and admission using
`APIManager`; a credential captured when a test screen opens is never reused.
Apple/CoreAI use their existing local factory branches without HTTP or cloud
credential lookup. Original conversation readiness remains authoritative.
Missing/ambiguous/unavailable base models and unavailable credentials block the
row; they do not substitute another provider or a pre-existing conversation.

The shared profile-engine helper is also used by the existing child-agent path.
The adapter uses the original explicit profile selections, tool bridge, Skills,
MCP, MiniApp/native capabilities, knowledge lookup, delegation and workflow
closures. Original permissions, current-profile checks and confirmations remain
in force. Testing an historical profile does not grant an exception to an
existing tool's current-authority requirement. A selected tool with an incapable
model is an explicit preparation failure.

## Fixture inputs

The application accepts `null` (no fixtures) or its version 1 inline-attachment
envelope. This is an App-specific contract for the original SDK's host-owned
`fixtureInputs`; it does not change the SDK test-definition schema.

```json
{
  "schemaVersion": 1,
  "attachments": [
    {"mediaType": "text/plain", "text": "Declared fixture contents"},
    {"mediaType": "application/octet-stream", "dataBase64": "AP8B/g=="}
  ]
}
```

The envelope has exactly `schemaVersion` and `attachments`. Every attachment has
`mediaType` and exactly one of `text` (literal UTF-8 bytes) or `dataBase64`
(canonical Base64). Empty bytes and an empty attachment array are valid. Unknown
keys/versions, malformed or noncanonical Base64 and ambiguous byte fields fail
before conversation allocation. Existing suite JSON limits remain in force;
this adapter adds no independent record/byte quota.

The original factory captures those bytes before allocating the row. After
APIManager admits the real request lease, it calls the original owner's
`registerAttachmentData`. The existing registry validates MIME/image data,
applies its actual budget and binds fresh handles to that request and namespace.
Only actual registered metadata becomes fixture-message text. Valid images also
use the original typed image part. Text/binary attachment content remains in the
original registry for the profile's selected attachment tools; it is not silently
concatenated into the prompt or promoted to system instructions. Tools and their
permissions are never enabled by a fixture.

The original runner keeps the case prompt as the final user message. Its existing
case fingerprint includes the exact inline payload. Each matrix row imports
fresh request-scoped handles; normal finish, failure and cancellation revoke
them through the original owner. A partial import failure uses the same joined
allocation cleanup and preserves unrelated conversations.

A path, URL or existing handle in a serialized definition is never opened or
granted authority. Native file fixtures still require the host's original
authorized file importer. Standalone SDK host-preparation callers retain that
route and their own declared fixture contract.

## Lifetime and cancellation

The same original Session/store execute the row once. The prepared handoff
retains its owner and provider admission, forwards the original presentation
reference and each original event, and preserves the original canonical row
binding. Event-observer errors fail the case and still join cleanup.

Before the factory returns, cancellation revokes only its newly allocated
owner. A joined cleanup task drains it and deletes only its own still-empty
conversation/messages. Independently changed rows and actual canonical data are
preserved. A delayed preparation cancellation cannot revoke a transferred case.

After admission, the runner always joins original `invalidateAndDrain`, reads
receipts from the same original store, inspects only correlated original
artifact metadata and then invokes the defaulted `finish` callback. It does not
finish or invalidate mismatched/unadmitted Sessions. The callback releases the
original owner; it does not create another run, retry effects or acquire fresh
authority. Executed original conversations remain available for reviewing the
canonical transcript and receipts.

## Reports and compatibility

`run(...namespace:factory:)` continues to require the exact SDK-issued identity.
Existing `HanlinAgentTestObservation.session` remains nonoptional. The new route
puts admitted actual identities into `observations`; rows that never admitted a
Session are in optional `unpreparedObservations`. Each unprepared row has the
batch/observation/case/variant/iteration identities and only `notRun`, `blocked`
or `cancelled` status. Merge UI matrix rows by observation ID. No placeholder
Session is fabricated. Old JSON lacking the optional field remains decodable.
Any unprepared row prevents `allDeterministicAssertionsPassed` from being true.

The prepared-session additions (`presentationReference`, `receiveEvent`,
`finish`) have defaults. The original final `inspectArtifacts` closure remains
the last initializer parameter for existing trailing-closure callers.

Evidence kind, source revision, environment and supplied references are Host
declarations. Deterministic assertion success alone does not certify live model
quality, actual native effects or physical-device acceptance. Use original
correlated receipts and external native/provider evidence for those claims.

## Verification scope

`HanlinAgentTestHostPreparationTests` exercises real SDK Session execution with
a declared fixture provider: actual identities, per-conversation namespaces,
profile and presentation-reference persistence, cleanup order, mismatch/occupied
store protection, preparation cancellation, repeated identity rejection,
observer failure and old report decoding.

`HanlinApplicationAgentTestingTests` uses the original application owner/store,
protected credential writer, provider parser and HanlinChatEngine transport
with URLProtocol HTTP fixtures. It verifies fresh original rows, immutable
profile snapshots, current credential rotation, original row bindings,
preparation cancellation/cleanup and explicit unsupported-input failures.
These are fixture tests; native compilation/execution results must be attached
separately at the immutable source SHA.
