# Public canonical A2UI presentation consumer

## Product boundary and scope

`HanlinA2UIPresentationConsumer` is public in the `HanlinA2UIAgentPresentation`
product and module, declared by `Packages/HanlinPresentationSDK` and the unified
`HanlinSDK` manifest. Add that product to the consuming target and import
`HanlinA2UIAgentPresentation` normally. The shared product requires no
`HANLIN_A2UI_POC` flag and no `@testable` access.

The product owns the original `HanlinA2UIAgentPresentationAdapter`,
`HanlinA2UIPresentationConsumer` and `HanlinA2UICompleteBatchValidator`
implementations. It depends on the existing `HanlinA2UI`, `HanlinAgentCore`,
`HanlinHostContracts`, `HanlinPlatformContracts` and official A2UI core products.
It does not depend on `HanlinApplication`/`AI_Hanlin` or copy an engine,
renderer, transcript store, action dispatcher, provider or permission system.
Adding an agent presentation bridge does not add AgentCore to renderer-only
`HanlinA2UI` consumers.

The original application retains its names through thin typealiases and its
existing app feature flag. In particular,
`AI_Hanlin.HanlinA2UIPresentationConsumer` remains a public alias to this one
shared implementation. Returned projection types still belong to `HanlinA2UI`.
Platform minimums, external dependency revisions, fixture resources and
runtime ownership remain unchanged.

## Public API

All methods and properties are isolated to the main actor.

| Member | Original operation |
| --- | --- |
| `init(session:onInteraction:)` | Bind the actual live Session and report its renderer actions. |
| `init(readOnly:)` | Display canonical history without a live Session. |
| `bindCatalogs(_:forRun:)` | Bind the host's immutable installed catalog snapshot before the run's first part. |
| `bindUnavailableCatalogsForReplay(runID:)` | Keep a missing historical catalog unavailable in a read-only consumer. |
| `identity` | Return the exact captured Host session identity. |
| `source` | Read the original observable projection source. |
| `receive(_:)` | Admit an original `HanlinAgentEvent` through existing ordering and limits. |
| `completed(_:)` | Forward the original producer completion, failure or cancellation. |
| `producerStreamDrained(runID:)` | Seal successful input only after the same event consumer drains. |
| `invalidate(_:)` | Retire presentation and its admitted action origins for the exact identity. |
| `replay(_:runID:messageID:)` | Project the canonical original record as read-only history. |
| `isCurrent(_:)` | Recheck an original result generation before queued action handoff. |
| `discard(_:)` | Delete an explicitly owned generation and its presentation admission. |
| `hasRenderableModelPart(runID:part:)` | Distinguish protocol metadata from an actual visible root. |
| `validateCompleteParts(_:)` | Use the original complete-batch validator without publishing live content. |

The facade forwards original errors. A true result from `receive` means admitted
canonical content, not a promise that a visible root already exists. Neither
successful admission nor a current key grants a native tool permission.

## Ownership and event lifetime

Retain the consumer beside the **same** original `HanlinAgentSession`. Its
initializer does not install or overwrite any Session callback. The existing
owner composes its completion and invalidation observers explicitly:

~~~swift
import HanlinA2UIAgentPresentation
import HanlinA2UI
import HanlinAgentCore
import HanlinHostContracts

// This code runs on the main actor inside the existing conversation owner.
// session and queueOriginalInteraction are supplied by that owner.
let presentation = HanlinA2UIPresentationConsumer(session: session) { request, key in
    queueOriginalInteraction(request, key)
}

let existingCompletion = session.onRunCompletion
session.onRunCompletion = { completion in
    existingCompletion?(completion)
    presentation.completed(completion)
}
let existingInvalidation = session.onSessionInvalidated
session.onSessionInvalidated = { identity in
    existingInvalidation?(identity)
    presentation.invalidate(identity)
}
~~~

The owner forwards events from its one existing stream consumer. On successful
producer completion, `completed` latches EOF; it deliberately does not discard
buffered events. After that same consumer finishes its stream loop, call
`producerStreamDrained(runID:)` with the run identity obtained from the original
events/completion. The original completion must have been forwarded before this
drain call. Do not invent a run ID or introduce a second consumer of the stream.

Failure and cancellation are forwarded immediately, using their actual original
completion. When the owning conversation or context is retired, invalidate the
presentation for that exact Host identity and use the Session's existing lifetime
API. A different identity cannot retire this consumer.

Presentation invalidation is **not** cancellation or a persistence barrier.
The compatible `7f32cb0f` / `9bcdecfc` baseline provides
`await session.invalidate()`; this does not expose the newer Session drain API.
The owner still retains and joins its original operation tasks and follows the
actual producer's shutdown contract. Producers that already expose
`invalidateAndDrain()` retain that stronger original barrier. The facade neither
copies that implementation nor claims to add it to the older producer.

A row, inspector, sheet or expanded renderer disappearing does not itself own
conversation disposal. Use `discard` for an explicit generation deletion and
`invalidate` for actual owner/context retirement.

## Projection and observation

Read `presentation.source` in the SwiftUI body or the owner's
`withObservationTracking` closure. The computed property reads the original
observable adapter property, so replacement is observed through that read.
There is no facade snapshot cache.

Use the public `HanlinChatContentProjectionSource` and its ordered
`HanlinChatContentProjection.Part` values. The exact run ID, message ID and
canonical plain text identify the projection. Existing
`HanlinA2UIProjectedResultView` and `HanlinMessageMarkdownView` render original
surface and Markdown parts; `unavailable` remains unavailable. Adjacent text is
preserved when a surface is rejected, discarded or invalidated.

A previously retained source cannot revive a retired generation. Surface lookup
still consults the original weak store and exact key. Canonical history uses
`init(readOnly:)` and `replay`; it cannot receive live events or restore native
action admission.

## Explicit interactions and authority

`onInteraction` reports the original `HanlinHostInteractionRequest` together
with its original `HanlinA2UIResultKey`. It does not call Host methods, start a
model turn, open a destination, or grant read/write access.

Before handing off a queued action, the owner rechecks the current original
generation and the original projection's receiving-finished state, then calls
its existing Session/Host route explicitly. The same original APIs
(`admitInteraction`, `admitInlinePresentation`,
`admitHostResultInteraction`, `executePresentationTool`, and
`continueInteraction`) keep their existing provenance, current-context,
catalog, receipt and consent checks. Callers must not manufacture admission
from model text or a rendered control.

A receipt-backed source or native follow-up still requires the current original
message/tool receipt. This facade does not authorize notes or other writes from
model output. It does not alter the existing tool catalog or inline grammar.

## Complete-batch validation and provider capability

Use the facade's static callback with the existing native structured response:

~~~swift
import HanlinA2UIAgentPresentation
import HanlinChatCore
import HanlinPlatformContracts

let response = HanlinNativeStructuredResponse(
    messageID: actualMessageID,
    validateCompleteParts: HanlinA2UIPresentationConsumer.validateCompleteParts
)
~~~

The original callback validates the whole canonical batch using the unchanged
official processor, schema/graph checks and disposable scratch owner. It neither
registers a live result nor admits actions. Malformed or incomplete graphs remain
failures; prose, fenced JSON, partial bytes and repaired fragments do not acquire
canonical A2UI authority.

The actual native structured capability remains restricted by the original
`HanlinNativeStructuredResponse.supports` check: direct OpenAI Responses,
`gpt-6.1-terra`, HTTPS `api.openai.com/v1`, without URL credentials. This
facade is not a declaration of support for arbitrary compatible providers.
Fixture transports in tests prove the original consumer boundary only.

## SDK extraction and required current acceptance

The December 6 extraction changes the module boundary, access levels and public
product graph. Its adapter and validator bodies remain the original code. The
consumer additionally forwards the adapter's existing unavailable-catalog replay
operation. Revalidate the shared module and an external normal-import consumer
without the app feature flag, plus the original application aliases and affected
A2UI suites. A manifest check or parse-only result does not establish native
compilation, live interaction, replay or disposal success.

The original app suites retain their assertions and fixture membership. The
validator's Debug lifecycle tests import the shared bridge with `@testable` to
reach the same internal hooks; those hooks are not public production API.

### Historical facade acceptance

The following records describe the earlier app-product facade and its original
intake. They are provenance, not fresh acceptance of the shared SDK extraction.

The two restored original suites are taken from
`3637e8428fd7e37c8107d404efee23f040e1a854`. All original assertion bodies are
preserved. Adaptation is limited to locating the unchanged
`AI_HLYTests/A2UIFixtures/form.jsonl` in the current source/test bundle and importing
the actual extracted `HanlinA2UI` module for its private Debug lifecycle hooks.
Only the two tests that use those original Debug hooks are guarded by
`#if DEBUG`.

Current native acceptance must select **Debug** with the existing producer
`HANLIN_A2UI_POC` flag:

| Suite | Required cases | Purpose |
| --- | ---: | --- |
| `HanlinA2UIAgentPresentationTests` | 6 | Original buffered EOF, actions, replay, invalidation, malformed data, bounded identity and message isolation. |
| `HanlinA2UICompleteBatchValidatorTests` | 6 | Original schemas, graph/order/framing/resource bounds, scratch lifetime and absence of RPC authority. |
| `HanlinA2UIPublicConsumerTests` | 5 | Normal-import public construction, real action handoff, replay/revocation, observable source replacement and whole-batch validation. |

The new public file contains no `@testable` import. For an independent visibility
proof, compile it as a normal-import consumer against the same original product
without relying on other test files' `@testable AI_Hanlin` access. This is a
consumer verification of the existing graph, not a replacement product/package.
Original internal suites still need their existing testable module access.

Keep the exact original `form.jsonl` in the test resources. The helper first
accepts the existing source-relative fixture, then the original SwiftPM
`Bundle.module` resource, then the native test bundle. It throws if unavailable;
it does not substitute inline or fabricated data. The SwiftPM test target must
retain its existing resource accessor/membership.

The new fixture uses the original engine, Session, in-memory canonical store and
actual official form nodes. It waits for real producer completion before
consuming buffered events, and tests that callbacks survive construction.
Explicit form continuation is through the original Session; the fixture Host
denies native effects. These tests are not a real provider, Apple UI or native
effect pass.

The historical SDK receipt `sdk-batch-43735078623.json` records 29 selected
passes at the old source. It remains historical evidence and does not establish
a pass for the new facade, current extracted modules or this combined producer
pin. Google syntax parsing is likewise **PARSE_ONLY**; typechecking and the
17 current Debug cases remain the integration owner's native gate.

## Historical compatible intake

The five-path source unit is authored on the current isolated UI base
`8e055d82c05bc30f7a1150776a331aea6eea565a`. The bounded compatibility topic
applies the same five blobs to
`7f32cb0fe4ca9c1f0cff83f8a87e792163122aac`, which already contains the two
approved TorahLibraryKit codec blobs on the frozen `9bcdecfc` consumer pin.
The original adapter, validator, public projection types and relevant renderer
lifetime code are byte-identical across these two bases.

Session implementation differences are not imported into the compatibility
topic. The facade and current tests use APIs present in both bases; fixture
cleanup uses the older existing `invalidate()` API after completion. Combined
pin publication, explicit source membership and unchanged package graph
verification remain with PRO-03.
