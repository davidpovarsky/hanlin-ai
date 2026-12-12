# DRAFT04 compatibility successor: exhaustive TestRunner consumer

Status: source-only correction proposal. DRAFT04.patch and COMPATIBILITY-01.md remain unchanged. No production source was applied, no test ran, and no compiler or runtime pass is claimed.

## Concrete blocker

The actual current-AA file Packages/HanlinAgentSDK/Sources/HanlinAgentCore/HanlinAgentTestRunner.swift contains an exhaustive switch on HanlinAgentEvent.event in ObservationState.receive. Its type is the real HanlinAISDKStreamEvent, as established by the current Session declaration preserved in COMPATIBILITY-01.md. There is no default case. DRAFT04's added responseFiltered case therefore requires an explicit arm in this consumer.

Original source: 35,199 UTF-8 bytes, Git a46e7421ace10f213b520f064133e98c35f62d27, at 7c03877bdde8d2f77f9c1a54535579bf3e1b7f4f. The complete provider/body were retained and byte/Git/server-SHA checked. The complete switch was read at lines 579–609:

```swift
    func receive(_ event: HanlinAgentEvent) throws {
        guard admit(event.session, run: event.runID), event.sequence == nextSequence else {
            throw HanlinAgentTestingError.mismatchedEvidence
        }
        nextSequence += 1
        switch event.event {
        case .runStarted: events.append(.runStarted)
        case .modelAttempt(let attempt):
            guard attempt.sequence == UInt64(modelAttempts.count) + 1 else {
                throw HanlinAgentTestingError.mismatchedEvidence
            }
            events.append(.modelAttempt)
            modelAttempts.append(attempt)
        case .stepStarted: events.append(.stepStarted); finalText = ""
        case .textDelta(let text): events.append(.text); finalText += text
        case .structuredPart: events.append(.structuredPart)
        case .source, .textCitations: events.append(.source)
        case .file(let mediaType, let data):
            events.append(.file)
            artifacts.append(.init(runID: event.runID, source: .providerFile,
                reference: "provider-file:\(event.sequence)", mediaType: mediaType,
                byteCount: data.count, sha256: HanlinAgentTestRunner.digest(data)))
        case .toolCall(let call): events.append(.toolCall); requestedTools.append(call.name)
        case .toolResult: events.append(.toolResult)
        case .toolApprovalRequest, .toolApprovalResolved, .toolOutputDenied: events.append(.toolApproval)
        case .stepFinished: events.append(.stepFinished)
        case .finished(_, let usage): events.append(.finished); self.usage = usage; finished = true
        case .cancelled: events.append(.cancelled); cancelled = true
        case .structuredResponseStarted, .reasoningDelta, .toolCallArgumentsStarted, .toolCallArgumentsDelta: break
        }
    }
```

## Minimum correction

DRAFT04-COMPATIBILITY-DELTA01.patch adds responseFiltered to the existing no-op metadata group. Identity and sequence checks still happen before the switch. It neither marks finished nor grants a completed result, increments a semantic count, changes public test-event kinds, or changes accepted test expectations. Existing cancellation and finish handling remain unchanged.

Postimage: 35,218 bytes, Git 1c9a3e2f179ffe0036124e45040754525d653ecc. Exact patch: 942 bytes, Git 83a54615cbdda17c789fc87ea35b9cb53c651164; one addition/one deletion. Whole-file inverse was checked with the actual original body. The patch omits mode metadata because the current Contents row did not expose it; no mode change is proposed.

## Additional bounded inventory

One current-AA listing of the positively grounded HanlinAgentCore directory returned 15 complete rows. Three row-backed source reads then returned once each, without retries:

- HanlinAgentDelegationCoordinator.swift: 26,832 bytes / Git 13a79b6e945598d6d7d91fc352a6aa3dcb240155. Complete event loop at 422–437 has default: break and forwards the original event through progress. It does not require a new enum arm.
- HanlinAgentTeamInvocation.swift: 17,674 bytes / Git b71969a0584b75c0500c719f3a0b7487c3f7fd95. It prepares original delegation requests; the full source has no SDK-event or HanlinAgentEvent consumer.
- HanlinAgentTestRunner.swift: the genuine exhaustive switch above, requiring this correction.

B separately owns and read all 522 lines of HanlinAgentWorkflowCoordinator.swift from the same returned directory row: 29,634 bytes / SHA256 3a4b3f411aa317f3ddd222542bbeb76e93fe1d52eb4263847cb82d96c2e9f4f3 / Git 1af374ff2162fe8114862cdd8ef1710e0d739a95. B reports workflow-state/step-kind switches and workflow journal payloads, with no SDK-event consumer. H did not duplicate that source read. B's original workflow scope and ownership remain separate.

One discovery search for the correct public enum name returned no default-branch matches. It is explicitly inconclusive for immutable AA and is not absence or complete inventory evidence. It will not be repeated as a substitute for a source inventory.

## Remaining compatibility scope

Known Session, app-owner and A2UI forwarding; original marker persistence/Continue callbacks; selected Fallback/Tracer nonconsumers; DelegationCoordinator default handling; and the explicit TestRunner correction are now accounted for. Complete in-repository exhaustive-consumer inventory remains open. The original source-owner inventory request is outstanding.

The Session's local append accepts raw finished diagnostics, but later store.save remains an external delegate. A precise transcript/store validation source join is still required before asserting that every contradictory raw value, especially empty, survives that persistence boundary. This note does not invent a rejection. The actual typed-filter gate in APIManager and its five unchanged unfiltered deny controls remain as reviewed.

All 17 DRAFT04 authored cases remain AUTHORED_NOT_RUN. This compatibility delta adds no executed-case or test-count credit. Original generic completed behavior, raw diagnostics, partial text, length warning, refusal, cancellation and source ownership remain unchanged.
