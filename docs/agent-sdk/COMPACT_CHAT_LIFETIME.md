# Compact chat run lifetime

The existing HanlinCompactAgentClient continues to use the original
HanlinChatEngine, provider routing, parser, configuration store and credential
resolver. Each turn reloads its host configuration and resolves the current
credential reference. The client does not retain a plaintext Keychain result
for a subsequent turn.

## SDK surface

`start(messages:systemContext:cacheScope:runID:)` returns a
`HanlinCompactAgentRun`. The default run identity is a new UUID. A host that
reserves its UI lifetime before awaiting the actor may supply that identity.
The handle owns one original producer; its event stream has one consumer.

`events` forwards the original `HanlinChatStreamEvent` without projecting away
supported fields. Text, provider reasoning, usage, finish reason and response
metadata remain actual provider/engine observations. An absent field remains
absent. This does not add a tool Host, citations, attachments or native result
parts to the compact text request. Rich agent tools continue to require the
original AgentSDK Host and its authority.

`cancel()` cancels only the handle's producer. `cancelAndWait()` cancels and
awaits that facade producer. The original engine still owns cancellation of its
URLSession/SDK stream; joining the facade is not a fabricated physical transport
acknowledgement or deadline. Native fixture tests separately require the real
URLProtocol `stopLoading` witness and continued delivery on another handle.

The existing `stream(messages:systemContext:cacheScope:)` signature remains
unchanged. It returns a text projection of one `start` invocation, with the same
compact error mapping and cancellation forwarded through both producer layers.

## Translation session

The existing shared `TranslationProviderSession` reserves `chatRunID` before
its first await. `cancelChat()` clears the current UI lifetime and cancels its
retained task/handle while preserving all received text. Every content, event
and terminal update checks both the current run identity and the original
assistant message identity. A late completion or error cannot close or alter a
replacement run.

The task holds the session weakly across suspension. Finishing the original
Translation context or releasing the session cancels its pending producer.
`finish(with:)` keeps the original translation result selection and invokes
the same Apple `context.finish(translation:)`.

The UI can use:

- `chatRunID: UUID?` and `isChatStreaming` for its current run.
- `cancelChat()` for Stop.
- `chatTokenUsage`, `chatFinishReason` and `chatResponseMetadata` for observed
  facts; these reset to nil when a new turn starts.
- `onChatEvent(runID, event)` for current-run original events. No event archive
  or extra model invocation is created.

PRO-01 owns the presentation and actual Stop control. These source changes do
not claim UI interaction acceptance.

## Verification

The new SDK suite exercises the original HTTP/SDK routes for Chat Completions
and Responses, structured events and legacy text, per-handle cancellation,
continued delivery to a sibling request, configuration/credential rotation,
cancellation before and during original configuration loading, provider errors,
and cancellation of a legacy stream consumer.

The iOS session suite uses the original TranslationProviderSession and the
installed Apple TranslationUIProviderContext protocol with a controlled context
fixture. Its provider is the original HanlinChatEngine plus URLProtocol; it does
not substitute a dispatcher. It verifies queued stale frames across replacement,
partial text, context finish, actual request cancellation, weak lifetime and
observed metadata. The native system sheet and user interaction remain separate
PRO-01 integration gates.

Native execution is NOT_RUN until a frozen source is admitted and real logs,
exit status, discovered case IDs and xcresult are recorded. The installed public
Xcode 27 iOS SDK marks TranslationUIProvider unavailable on macOS and Catalyst;
a macOS-only run cannot qualify the four iOS session methods.
