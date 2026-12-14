# Gateway turns in the original Hanlin SDK

## Current scope

The adapter uses the original HanlinChatCore engine, provider SDK encoders,
native event decoders and cancellation owner. It adds an explicit per-turn
transport policy; it does not add an engine, conversation history, credential
store, account registry or provider.

The only qualified catalog contract is currently **synthetic-only**.
Responses, Anthropic Messages and Gemini have a bounded text-only request
contract. Catalog entries outside that contract remain visible with
`isQualifiedTextModel == false`. Real provider access, commercial billing,
production account linking and live service deployment have not been enabled
or verified by this change.

The host must supply an approved HTTPS origin and the original authorization
closure for one consented account. The closure must verify/refresh that same
account's original `services.ai` authority; it must not read a mutable global
“selected account.” A local account ID, email, provider key or catalog entry
does not grant that authority. Create another `Service` for another account.
A `Model` retains the exact service from which its catalog was read, so its
generation and subsequent status read cannot be rebound to another service.

## Host call site

The existing host owns `approvedOrigin` and `resolveServicesAIToken`.
These two names below are supplied dependencies, not implemented authentication
APIs or a production configuration. The original issuer/consent/host integration
must be completed before any live use.

```swift
let service = try HanlinGatewayTurnTransport.Service(
    origin: approvedOrigin,
    authorization: resolveServicesAIToken
)

let catalog = try await service.models()
guard let model = catalog.first(where: {
    $0.protocolName == "messages" && $0.isQualifiedTextModel
}) else {
    // The host shows the requested capability as unavailable.
    return
}

let configuration = HanlinChatModelConfiguration(
    modelID: model.id,
    company: "ANTHROPIC",
    apiType: "anthropic",
    endpoint: approvedOrigin,
    apiKey: "",
    maxTokens: 64,
    promptCachePolicy: .noExplicitCaching
)
```

Select that configuration through the existing canonical engine/model path.
The empty provider `apiKey` is intentional: the pinned original provider SDK
accepts a supplied empty string without reading a provider key from the
environment. **Do not put the service bearer in `configuration.apiKey`.**
The native SDK builds its usual wire shape, and the Gateway transport replaces
the destination and all authentication headers before the first-party fetch.
No real vendor API key is required.

Use the existing engine, request context and run control for the turn:

```swift
let gatewayTurn = try HanlinGatewayTurnTransport(
    model: model,
    requestID: originalLogicalRequestID
)

let stream = try await engine.stream(
    messages: originalMessages,
    baseSystemPrompt: originalSystemPrompt,
    tools: [],
    gatewayTransport: gatewayTurn,
    runControl: originalRunControl,
    prepareStep: { _ in
        HanlinAISDKStepPreparation(activeToolAliases: [])
    }
)

do {
    for try await event in stream {
        // Deliver through the existing stream/event path.
        consumeOriginalEvent(event)
    }
} catch {
    // Keep the original cancellation/error and gatewayTurn.requestID.
    // Resolve authentication/consent through the original host.
}
await originalRunControl.waitUntilFinished()
```

The engine must be configured for the selected catalog model and native
protocol. All four existing `stream` overloads accept `gatewayTransport`.
Supplying an ordinary `transport` or a non-nil fallback with it is rejected
before generation or authorization. Do not route the adapter through a generic
transport callback: the named argument also binds the engine's retry policy.

| Catalog protocol | Configuration company | Configuration apiType |
|---|---|---|
| `responses` | `OPENAI` | `openai-responses` |
| `messages` | `ANTHROPIC` | `anthropic` |
| `gemini` | `GOOGLE` | `gemini` |

For this catalog, use an explicit output budget within its `maximumOutputTokens`
and `.noExplicitCaching` or `.providerDefault`. The existing defaults of 2048
output tokens and automatic caching are not silently downgraded. Explicit
sampling, reasoning controls, tools, structured output, images, cache
breakpoints and unqualified body fields are rejected. The adapter preserves
qualified body bytes exactly, including system text and native protocol fields.

## One generation and its receipt

The caller supplies the original logical request ID:
`[A-Za-z0-9_-]{1,96}`. The exact raw value is used in `Idempotency-Key` and
`GET /ai/requests/{id}`. The server's private `gateway:` prefix is never sent.

A turn has one shared, atomic claim. It is acquired synchronously before the
service authorization closure or the base `FetchFunction` suspends. The claim
is never reset by success, cancellation, rejection, transport ambiguity,
catalog reads or status reads. All copies of its transport closure share that
claim.

The original SDK's empty-result wrapper can attempt a second provider call even
when `maxRetries` is zero. The Gateway claim rejects that attempt before another
bearer resolution or base fetch and returns
`Failure.statusRequired(requestID:)`. The original wrapper and ordinary
provider behavior remain unchanged. The funded entry also rejects fallback
because the original fallback candidate otherwise owns another transport.

This boundary proves at most one invocation of the base `FetchFunction` for one
adapter instance. It does not prove one TCP request, prevent another process
from constructing a new adapter, or replace server-side idempotency.
A newly and explicitly requested generation needs its own logical ID; uncertain
delivery never authorizes inventing one automatically.

The request ID remains available after every failure. Once admitted,
`requiresStatusLookup` remains true even after successful visible text:
intermediate SDK usage is not a verified Gateway receipt.

```swift
if gatewayTurn.requiresStatusLookup {
    let status = try await gatewayTurn.status()
    // reserved means pending; settled/released come from the original service.
    // The state does not rearm gatewayTurn or authorize a new generation.
}
```

Status must contain the same raw ID, selected model and `synthetic-only` mode.
Unknown states, malformed bodies and mismatched identities fail closed.
`reasoningTokens == nil` remains unknown; explicit zero remains zero.
All prices/units exposed by this contract are illustrative fixture values.

HTTP 401 requests original authentication repair. Known 403 service codes
distinguish missing scope from an unlinked account; other 403 responses remain
permission failures. HTTP 402 is unavailable quota. HTTP 409, server failure or
post-fetch transport ambiguity require status for the same ID. Other rejected
responses expose only the documented service error code, never arbitrary
provider text or response bodies. Cancellation remains the original engine's `.cancelled` event. Its SDK abort
path finishes after that event; its outer cancellation catch may also throw
`HanlinChatError.cancelled`.

## Destination and lifetime

The public service initializer uses the original `makeFetch` and
`HanlinChatProviderSession` with its existing `NoRedirects` delegate. Its
configuration explicitly disables cookie storage, automatic cookies, URL
credential storage and URL caching. The adapter creates a new first-party
request with only its service bearer, content/accept headers and stable request
ID. It does not copy vendor headers, endpoint query credentials, userinfo,
organization headers or cookies.

The successful native response body is returned directly. No extra forwarding
task, copied decoder, or detached stream is introduced. The original TaskLocal
cancellation owner continues to cancel the underlying network operation.
Catalog and status JSON reads are bounded to 64 KiB.

## Validation and remaining integration

Native validation passed on 14 December 2026 with Xcode 27.0 / Swift 6.4
and the unchanged provider SDK revision
`abf0921c6e89e6521cc2b510ff11016b45a0ef08`. The runner reported **22 test
functions passed in two suites**: 20 new Gateway functions and two existing
fallback controls. Five new functions exercise 19 parameter cases; together
with the 15 nonparameter functions, these are 34 new scenario executions.
These counts describe one final run, not a sum of repeated runs.

The complete original HanlinChatCore, PlatformContracts and test targets were
compiled through the original manifest generator. All 113 source inputs and
the provider pin matched before and after the run. The fixture suite exercises
the original engine and pinned provider SDK with controlled HTTP responses.
Its scope does not include the complete app, signing or a live service.
[The validation receipt](evidence/gateway-turn-20261214.json) records commands,
input hashes, test cases, resource/process closure and retained earlier failures.

The host's production issuer/account/consent contract, original app funding
selection, live provider receipt/pricing qualification, signed app/extension
behavior and real network deployment remain separate acceptance work.
