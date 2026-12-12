# DRAFT04 compatibility source record

Repository: davidpovarsky/hanlin-ai. Immutable revision: 7c03877bdde8d2f77f9c1a54535579bf3e1b7f4f (AA). Reviewer: /root/hanlin_release.

## Status

The actual Session forwards the proposed responseFiltered event, the app owner has no raw-finish-reason gate, and the original Continue button is absent when the persisted marker is content-filter. The selected fallback and telemetry implementations are not SDK-event consumers. These are source conclusions, not compilation, test, persistence or UI acceptance. Complete repository-wide exhaustive-consumer inventory remains open. The 17 DRAFT04 cases remain AUTHORED_NOT_RUN.

DRAFT04.patch remains unchanged: 19,670 bytes; SHA256 215978206a8216fdac8a7247d08c7a2d9f15366d376609c7c8b8149eac3ad168; Git blob 70217650c52350261b2003076c3ac774e0b90617. Artifact-only commit 2e1c861dbdff3f58266906a64cb69aa5943d4106 (tree 85981d13ae9f6248c9329b4d7a2094041bc83fe8) preserved it on hanlin/filtered-completion-draft04-evidence-8c41bf36. That closed operation used three writes and seven reads; production source was not changed. Root read all eight diff sections.

## Current custody

Earlier H inventory: 13 reads returned before a cache loss; the old large providers/bodies are no longer live. Their qualified identities and scoped findings remain historical evidence. Five genuinely unentered source reads then completed once each, with full providers stored before parsing, zero retries, pending zero. Exact bytes, computed Git blobs and server SHAs matched these immutable rows:

| Path | Bytes | Git blob |
| --- | ---: | --- |
| Packages/HanlinAgentSDK/Sources/HanlinAgentCore/HanlinAgentSession.swift | 92959 | 7bd3fce90c37a0a0469fd22fb82daea0a7549e9d |
| Packages/HanlinPresentationSDK/Sources/HanlinChatUI/HanlinMessageActions.swift | 5534 | 9570b977a9c474816b282a806647ea6881d6c883 |
| Packages/HanlinPresentationSDK/Sources/HanlinChatUI/HanlinMessageActionBar.swift | 15782 | 1e91ead9df3531ca3bfccc1c1a7ea3e27215a60c |
| Packages/HanlinPlatform/Sources/HanlinChatCore/HanlinOpenTelemetryTracer.swift | 16683 | e164eda0d19d905745d81b60543a3da618470260 |
| Packages/HanlinPlatform/Sources/HanlinChatCore/HanlinAISDKFallback.swift | 8277 | 8f41f7eeafa8cb7f2ca31d20e6c31068544e84eb |

Those five complete bodies/providers are H-held at report preparation. Operative source excerpts are persisted below. B owns the separately authorized APIManager lost-body recovery; H did not duplicate it. No source test or native command ran.

## Actual event type and forwarding

HanlinAgentSession.swift lines 6–13 establish the wrapper's real type:

```swift
public struct HanlinAgentEvent: Sendable {
    public let session: HanlinHostSession
    public let interactionOrigin: HanlinHostInteractionOrigin?
    public let runID: UUID
    public let step: Int
    public let sequence: UInt64
    public let event: HanlinAISDKStreamEvent
}
```

Session lines 689–716 use default handling for unknown SDK events and yield the same event. The proposed case therefore survives this path. The raw reason is recorded without a local diagnostic deny-list:

```swift
                            switch event {
                            case .stepStarted(let index, _): streamStep = index
                            case .textDelta(let text): try self.append(.text(text), run: run, stepOverride: streamStep)
                            case .reasoningDelta(let text): try self.append(.reasoning(text), run: run, stepOverride: streamStep)
                            case .finished(let reason, _):
                                // Original reconciliation reads the terminal tail.
                                // Close pending inputs before preserving that event.
                                try await self.closeInterventions(run, reason: .runEnded)
                                try self.requireActive(run: run)
                                try self.append(.finished(reason: reason), run: run, stepOverride: streamStep)
                            case .structuredPart(let part):
                                try self.append(.structuredPart(part, context: self.identity.context), run: run, stepOverride: streamStep)
                                // Preserve partial interrupted output in the authoritative conversation path.
                                try await self.persist(model: modelReference)
                                try await self.requireCurrent(run: run)
                                if case .a2uiMessage = part.payload {
                                    self.observedInteractionOrigins.insert(.init(session: self.identity, runID: run,
                                        messageID: part.messageID, partID: part.partID))
                                }
                            case .cancelled:
                                wasCancelled = true
                                try await self.closeInterventions(run, reason: .runCancelled)
                                try self.append(.cancelled, run: run, stepOverride: streamStep)
                            default: break
                            }
                            try self.requireActive(run: run)
                            continuation.yield(.init(session: self.identity, interactionOrigin: interactionOrigin,
                                runID: run, step: streamStep, sequence: eventSequence, event: event))
```

After iteration, lines 719–737 retain original producer, worker, intervention and persistence drains before choosing cancelled or completed. Generic completed semantics are not changed. The append helper at 1414–1418 only enforces sequence bounds and stores the transcript payload:

```swift
    private func append(_ payload: HanlinTranscriptPayload, run: UUID, stepOverride: Int? = nil) throws {
        guard sequence < UInt64.max else { throw HanlinHostError.storageLimitExceeded }
        entries.append(.init(runID: run, step: stepOverride ?? step, sequence: sequence, payload: payload))
        sequence += 1
    }
```

Original store/context/intervention failures can still throw. This is a local source classification finding, not a new end-to-end store validation pass.

## Actual app owner and terminal order

B delivered and H read the complete APIManager.processSDKAgentEngine function, lines 5299–5786, in four consecutive excerpts. B's full AA source: 327,501 bytes / SHA256 6a691016977b984013e3f132f8b4b7be077515f5f73655452ad64dabd9417c76 / Git 4345086a6bc992ef059a5b2e30f556fefbcf3e8c. Function: 28,651 bytes / SHA256 c904e861d78451fe807fc9ee4bd43d428cf4ba4bade1d28286faf34bd20f84d4. This is attributed to B's actual recovery; H does not claim full APIManager provider custody.

API field 83 is agentSessionOwner: HanlinAppAgentSessionOwner. The loop calls owner.receive(agentEvent, uiRunID:) before assigning event = agentEvent.event and switching. B's genuine Owner excerpt at 1895–1952 comes from the 135,166-byte AA file / Git 2f1ab298f1230911928ee40af5f6f75312cf2632. It validates original run/session/context and row identity, validates structured-part message identity, then forwards to optional presentation.receive and onAgentEvent. There is no raw reason guard. Its completion callback switches on typed completed/cancelled/failed outcome, not finish diagnostics.

Root separately read the full current A2UI adapter, shared consumer and app presentation: their structured-part handling does not validate terminal reasons. The known owner/presentation path therefore adds no raw-error/empty/length veto before DRAFT04's latch.

DRAFT04 preserves the original visible-text/completed-tool/structured-output guard. Only the positively latched original typed filter bypasses other/error/failed/unknown/empty raw diagnostic denial; unfiltered controls remain denied. Raw finished and stepFinished diagnostics are retained. Warning emission follows the existing producerStreamDrained, markSucceeded and diagnostic completion sequence.

## Continue and marker persistence

Prior qualified complete source reads established the direct UI callback chain:

- AI_HLY/ChatView.swift, 188,940 bytes / Git 39deef0c09b4cced4c98634f6c19c61b8f3c2fef, lines 2356–2361: onContinue exists only for an assistant message with modelFinishReason == length.
- AI_HLY/Views/Components/ChatViewComponents.swift, 219,727 bytes / Git 86d5aadd52f164eaf41a156d1251348fb6aacdbd, lines 1513–1530: passes onContinue directly to HanlinMessageActions.continueResponse.
- Newly held HanlinMessageActions declares an optional callback and copies it unchanged.
- Newly held HanlinMessageActionBar renders Continue only when that callback exists.

Actual ActionBar lines 214–219:

```swift
            if let onContinue = actions.continueResponse {
                Button(String(localized: "Continue", bundle: HanlinLocalization.bundle), systemImage: "arrow.right") { onContinue() }
                    .font(HanlinTypography.caption)
                    .disabled(isResponding)
                    .accessibilityIdentifier("hanlin-action-continue")
            }
```

The content-filter marker therefore supplies no Continue on this route, including typed-filter/raw-length output. Ordinary length retains its existing button. The independent Retry action is unchanged. This is source behavior, not a mounted UI test.

Historical AA ChatMessages.swift is 10,477 bytes / Git 3332647c502485ab7b8c8c010274eb086b18386b; line 141 declares plain stored optional modelFinishReason. Complete ClassicChatAgentProjection.swift is 19,678 bytes / Git 4b861dbafceba227ffc969f9556825201c32b308; its syncAgentRunProjection assigns agentRun and projects tools/resources, with no modelFinishReason assignment. The actual AgentActivityPersistence.swift setter is 791 bytes / Git 854e8df5d71d3e538ea45d9680a5b2aaa3e95afa; it only assigns encoded agentRunJSON or nil. This closes the identified local final-writer concern. The DRAFT04 fresh-reader persistence oracle remains unrun.

## Selected nonconsumers

The full HanlinAISDKFallback.swift defines candidate preparation, requirements and acquisition-error classification. Its switch is on URLError.Code; it does not receive HanlinAISDKStreamEvent.

The full HanlinOpenTelemetryTracer.swift implements original tracer/span interfaces and bounded attribute conversion. Its switches concern telemetry status and attribute values, not SDK events. Existing finish-reason privacy filtering is not a user-warning or terminal-admission policy. Neither file needs a case edit for DRAFT04.

## A2UI scope correction

The earlier adapter finding was limited to structured-part behavior, not missing whole-UI warning. Root's independent full AA reads qualified adapter 18,388 bytes / Git 53380aced7bf0c4fe78f968ccfb943c866a35ae8, shared consumer 4,889 bytes / Git be810a76c5e06cc9ac1a486fcca8113a48daf713, and app presentation 24,442 bytes / Git 9b2c412a9a4d441241879dc8b7e1f58970cb0e9b. Root also read ChatView 2165–2420: non-assistant rows retain their own IDs and original bubble route; canonical projection is selected only for its bound row. Thus the ordinary information row coexists with the A2UI flag in source. No duplicate adapter warning is proposed. No UI runtime or complete inner-bubble rendering proof is claimed.

## Remaining gate

The actual APIManager exhaustive switch is updated in DRAFT04; the actual Session switch has default handling. Complete repository-wide inventory of other exhaustive HanlinAISDKStreamEvent consumers remains unavailable. The original-owner inventory request is outstanding. Earlier default-branch empty searches were explicitly inconclusive for AA. Adding a public case may require changes in other exhaustive source consumers; no global compiler result is claimed.

All 17 authored cases remain unrun. No accepted parser/native work was replayed, no consumer SDK was repinned, and no production/main/release branch was changed. Original source/native ownership and later runtime/publication gates remain separate. This commit preserves source evidence only.
