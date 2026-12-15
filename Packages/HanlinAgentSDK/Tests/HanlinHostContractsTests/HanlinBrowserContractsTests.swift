import Foundation
import HanlinHostContracts
import Testing

@Suite("Browser value contracts preserve original identity without dispatch")
struct HanlinBrowserContractsTests {
    private let maximumBytes = 1_048_576
    private let originalURL = "https://example.test/page"
    private let deadline: Int64 = 1_800_000_000_000

    private func scope() throws -> HanlinBrowserScope {
        let namespace = try HanlinConversationNamespace(app: "browser-fixture",
            account: "caf\u{00e9}", workspace: "original-workspace", space: "original-space")
        let context = HanlinHostContext(namespace: namespace, sceneID: UUID(), generation: UUID(),
            objectReference: "original-page", selectionReferences: ["original-element"],
            sourceRevision: "original-revision", localeIdentifier: "he")
        return .init(session: .init(conversationID: UUID(), context: context), runID: UUID())
    }

    private func changedScope(_ original: HanlinBrowserScope, change: String) throws -> HanlinBrowserScope {
        let context = original.session.context
        let account = change == "unicodeAccount" ? "cafe\u{0301}" :
            (change == "account" ? "other-account" : context.namespace.account)
        let namespace = try HanlinConversationNamespace(app: context.namespace.app, account: account,
            workspace: context.namespace.workspace, space: context.namespace.space)
        let changedContext = HanlinHostContext(namespace: namespace,
            sceneID: change == "scene" ? UUID() : context.sceneID,
            generation: change == "generation" ? UUID() : context.generation,
            objectReference: context.objectReference,
            selectionReferences: change == "selection" ? ["other-element"] : context.selectionReferences,
            sourceRevision: change == "sourceRevision" ? "other-revision" : context.sourceRevision,
            localeIdentifier: context.localeIdentifier)
        return .init(session: .init(id: change == "session" ? UUID() : original.session.id,
            conversationID: change == "conversation" ? UUID() : original.session.conversationID,
            context: changedContext), runID: change == "run" ? UUID() : original.runID)
    }

    private func request(scope: HanlinBrowserScope, id: UUID = UUID(), version: Int = 1,
                         url: String = "https://example.test/page", action: HanlinBrowserAction = .read,
                         consent: UUID? = nil, deadline: Int64 = 1_800_000_000_000) -> HanlinBrowserActionRequest {
        .init(schemaVersion: version, id: id, scope: scope, expectedURL: url, action: action,
              consentRequestID: consent, deadlineEpochMilliseconds: deadline)
    }

    @Test(arguments: ["read", "navigate", "select", "scroll", "fill"])
    func ordinaryActionsRoundTripOriginalScopeAndExactPayload(kind: String) throws {
        let original = try scope()
        let elementID = UUID()
        let action: HanlinBrowserAction
        switch kind {
        case "read": action = .read
        case "navigate": action = .navigate(url: "https://example.test/next")
        case "select": action = .select(elementID: elementID)
        case "scroll": action = .scroll(direction: .down)
        case "fill": action = .fill(elementID: elementID, text: "")
        default: throw HanlinHostError.invalidArguments
        }
        let consentID = UUID()
        let value = request(scope: original, action: action, consent: consentID)
        let bytes = try value.canonicalPayloadData(maximumBytes: maximumBytes)
        let decoded = try JSONDecoder().decode(HanlinBrowserActionRequest.self, from: bytes)
        let reopenedBytes = try decoded.canonicalPayloadData(maximumBytes: maximumBytes)
        #expect(decoded.id == value.id)
        #expect(decoded.scope == original)
        #expect(decoded.consentRequestID == consentID)
        #expect(decoded.deadlineEpochMilliseconds == deadline)
        #expect(decoded.action.capability.rawValue == kind)
        #expect(reopenedBytes == bytes)

        let result = HanlinBrowserActionResult(id: value.id, scope: original, outcome: .completed)
        let resultBytes = try result.canonicalPayloadData(for: value, maximumBytes: maximumBytes)
        let decodedResult = try JSONDecoder().decode(HanlinBrowserActionResult.self, from: resultBytes)
        let reopenedResultBytes = try decodedResult.canonicalPayloadData(for: decoded, maximumBytes: maximumBytes)
        #expect(reopenedResultBytes == resultBytes)
        // These are value round trips. No consent resolution, dispatch or effect receipt is exercised.
    }

    @Test(arguments: ["session", "conversation", "run", "account", "scene", "generation",
                      "selection", "sourceRevision"])
    func resultsAndCancellationRejectReboundOriginalScopes(change: String) throws {
        let original = try scope()
        let value = request(scope: original)
        let changed = try changedScope(original, change: change)
        let result = HanlinBrowserActionResult(id: value.id, scope: changed, outcome: .completed)
        let cancellation = HanlinBrowserCancellationRequest(scope: changed, actionRequestID: value.id)
        #expect(throws: HanlinHostError.resultMismatch) {
            try result.canonicalPayloadData(for: value, maximumBytes: maximumBytes)
        }
        #expect(throws: HanlinHostError.resultMismatch) {
            try cancellation.canonicalPayloadData(for: value, maximumBytes: maximumBytes)
        }
    }

    @Test func canonicalBytesDistinguishSameIDChangesAndUnicodeEquivalentValues() throws {
        let original = try scope()
        let elementID = UUID(), consentID = UUID(), requestID = UUID()
        let composed = "\u{00e9}", decomposed = "e\u{0301}"
        #expect(composed == decomposed)
        let value = request(scope: original, id: requestID,
            action: .fill(elementID: elementID, text: composed), consent: consentID)
        let bytes = try value.canonicalPayloadData(maximumBytes: maximumBytes)
        let unicodeScope = try changedScope(original, change: "unicodeAccount")
        #expect(unicodeScope.session.context.namespace.account == original.session.context.namespace.account)
        #expect(unicodeScope != original)
        let variants = [
            request(scope: original, id: requestID, url: originalURL + "?step=2",
                action: .fill(elementID: elementID, text: composed), consent: consentID),
            request(scope: original, id: requestID, action: .read, consent: consentID),
            request(scope: original, id: requestID,
                action: .fill(elementID: UUID(), text: composed), consent: consentID),
            request(scope: original, id: requestID,
                action: .fill(elementID: elementID, text: decomposed), consent: consentID),
            request(scope: original, id: requestID,
                action: .fill(elementID: elementID, text: composed), consent: nil),
            request(scope: original, id: requestID,
                action: .fill(elementID: elementID, text: composed), consent: consentID, deadline: deadline + 1),
            request(scope: unicodeScope, id: requestID,
                action: .fill(elementID: elementID, text: composed), consent: consentID)
        ]
        for changed in variants {
            let changedBytes = try changed.canonicalPayloadData(maximumBytes: maximumBytes)
            #expect(changed.id == requestID)
            #expect(changedBytes != bytes)
        }
        let foreignResult = HanlinBrowserActionResult(id: requestID, scope: unicodeScope, outcome: .completed)
        let foreignCancellation = HanlinBrowserCancellationRequest(scope: unicodeScope, actionRequestID: requestID)
        #expect(throws: HanlinHostError.resultMismatch) {
            try foreignResult.canonicalPayloadData(for: value, maximumBytes: maximumBytes)
        }
        #expect(throws: HanlinHostError.resultMismatch) {
            try foreignCancellation.canonicalPayloadData(for: value, maximumBytes: maximumBytes)
        }
    }

    @Test(arguments: [-1, 0, 2])
    func unsupportedVersionsRejectAtEveryEnvelopeBoundary(version: Int) throws {
        let original = try scope()
        let value = request(scope: original)
        let unsupported = request(scope: original, id: value.id, version: version)
        let goodResult = HanlinBrowserActionResult(id: value.id, scope: original, outcome: .completed)
        let badResult = HanlinBrowserActionResult(schemaVersion: version, id: value.id,
            scope: original, outcome: .completed)
        let goodCancellation = HanlinBrowserCancellationRequest(scope: original, actionRequestID: value.id)
        let badCancellation = HanlinBrowserCancellationRequest(schemaVersion: version,
            scope: original, actionRequestID: value.id)
        #expect(throws: HanlinHostError.unsupportedVersion) {
            try unsupported.canonicalPayloadData(maximumBytes: maximumBytes)
        }
        #expect(throws: HanlinHostError.unsupportedVersion) {
            try badResult.canonicalPayloadData(for: value, maximumBytes: maximumBytes)
        }
        #expect(throws: HanlinHostError.unsupportedVersion) {
            try goodResult.canonicalPayloadData(for: unsupported, maximumBytes: maximumBytes)
        }
        #expect(throws: HanlinHostError.unsupportedVersion) {
            try badCancellation.canonicalPayloadData(for: value, maximumBytes: maximumBytes)
        }
        #expect(throws: HanlinHostError.unsupportedVersion) {
            try goodCancellation.canonicalPayloadData(for: unsupported, maximumBytes: maximumBytes)
        }
    }

    @Test func resultAndCancellationMustMatchTheOriginalActionRequestID() throws {
        let original = try scope()
        let value = request(scope: original)
        let wrongResult = HanlinBrowserActionResult(id: UUID(), scope: original, outcome: .completed)
        let wrongCancellation = HanlinBrowserCancellationRequest(scope: original, actionRequestID: UUID())
        #expect(throws: HanlinHostError.resultMismatch) {
            try wrongResult.canonicalPayloadData(for: value, maximumBytes: maximumBytes)
        }
        #expect(throws: HanlinHostError.resultMismatch) {
            try wrongCancellation.canonicalPayloadData(for: value, maximumBytes: maximumBytes)
        }
        let cancellation = HanlinBrowserCancellationRequest(scope: original, actionRequestID: value.id)
        let bytes = try cancellation.canonicalPayloadData(for: value, maximumBytes: maximumBytes)
        let reopened = try JSONDecoder().decode(HanlinBrowserCancellationRequest.self, from: bytes)
        let reopenedBytes = try reopened.canonicalPayloadData(for: value, maximumBytes: maximumBytes)
        #expect(reopened.id == cancellation.id)
        #expect(reopened.actionRequestID == value.id)
        #expect(reopened.scope == original)
        #expect(reopenedBytes == bytes)
        // A valid cancellation value is intent only; this does not assert that any task stopped.
    }

    @Test(arguments: ["", "/relative", "https://", "https:///missing-host",
                      "https://example.test:bad", "https://fixture-user@example.test/",
                      "https://fixture-user:fixture-password@example.test/",
                      "https://example.test/page one", "https://example.test/a\\b",
                      "https://example.test/a\tb", "https://example.test/a\u{7F}b",
                      "file:///tmp/fixture", "javascript:void(0)", "data:text/plain,fixture"])
    func malformedCredentialAndUnsupportedURLsRejectAtAllURLBoundaries(url: String) throws {
        let original = try scope()
        let value = request(scope: original)
        let invalidExpected = request(scope: original, url: url)
        let invalidNavigation = request(scope: original, action: .navigate(url: url))
        let invalidObservation = HanlinBrowserActionResult(id: value.id, scope: original,
            outcome: .observation(url: url, text: "untrusted fixture", elements: []))
        #expect(throws: HanlinHostError.invalidArguments) {
            try invalidExpected.canonicalPayloadData(maximumBytes: maximumBytes)
        }
        #expect(throws: HanlinHostError.invalidArguments) {
            try invalidNavigation.canonicalPayloadData(maximumBytes: maximumBytes)
        }
        #expect(throws: HanlinHostError.invalidArguments) {
            try invalidObservation.canonicalPayloadData(for: value, maximumBytes: maximumBytes)
        }
    }

    @Test(arguments: ["http://example.test:8080/",
                      "https://example.test:8443/a%2Fb?value=one%20two#section",
                      "https://example.test/page%20one%5Ctwo",
                      "HTTPS://EXAMPLE.test/page?text=%D7%A9%D7%9C%D7%95%D7%9D"])
    func validAbsoluteURLsPreserveTheirOriginalStringBytes(url: String) throws {
        let original = try scope()
        let value = request(scope: original, url: url, action: .navigate(url: url))
        let bytes = try value.canonicalPayloadData(maximumBytes: maximumBytes)
        let decoded = try JSONDecoder().decode(HanlinBrowserActionRequest.self, from: bytes)
        #expect(Data(decoded.expectedURL.utf8) == Data(url.utf8))
        switch decoded.action {
        case .navigate(let destination):
            #expect(Data(destination.utf8) == Data(url.utf8))
        default:
            Issue.record("The original navigation case was not preserved.")
        }
        let result = HanlinBrowserActionResult(id: value.id, scope: original,
            outcome: .observation(url: url, text: "page data", elements: []))
        let resultBytes = try result.canonicalPayloadData(for: value, maximumBytes: maximumBytes)
        let reopened = try JSONDecoder().decode(HanlinBrowserActionResult.self, from: resultBytes)
        switch reopened.outcome {
        case .observation(let observedURL, _, _):
            #expect(Data(observedURL.utf8) == Data(url.utf8))
        default:
            Issue.record("The original observation case was not preserved.")
        }
        // URL syntax admission is not an allowed-site or network decision.
    }

    @Test func encodedByteLimitsApplyToRequestResultAndCancellation() throws {
        let original = try scope()
        let text = String(repeating: "שלום 🌱", count: 64)
        let value = request(scope: original, action: .fill(elementID: UUID(), text: text))
        let result = HanlinBrowserActionResult(id: value.id, scope: original,
            outcome: .observation(url: originalURL, text: text, elements: [.init(id: UUID(), label: text)]))
        let cancellation = HanlinBrowserCancellationRequest(scope: original, actionRequestID: value.id)
        let requestBytes = try value.canonicalPayloadData(maximumBytes: maximumBytes)
        let resultBytes = try result.canonicalPayloadData(for: value, maximumBytes: maximumBytes)
        let cancellationBytes = try cancellation.canonicalPayloadData(for: value, maximumBytes: maximumBytes)
        let exactRequest = try value.canonicalPayloadData(maximumBytes: requestBytes.count)
        let exactResult = try result.canonicalPayloadData(for: value, maximumBytes: resultBytes.count)
        let exactCancellation = try cancellation.canonicalPayloadData(for: value, maximumBytes: cancellationBytes.count)
        #expect(exactRequest == requestBytes)
        #expect(exactResult == resultBytes)
        #expect(exactCancellation == cancellationBytes)
        #expect(throws: HanlinHostError.outputLimitExceeded) {
            try value.canonicalPayloadData(maximumBytes: requestBytes.count - 1)
        }
        #expect(throws: HanlinHostError.outputLimitExceeded) {
            try result.canonicalPayloadData(for: value, maximumBytes: resultBytes.count - 1)
        }
        #expect(throws: HanlinHostError.outputLimitExceeded) {
            try cancellation.canonicalPayloadData(for: value, maximumBytes: cancellationBytes.count - 1)
        }
        for invalidLimit in [0, -1] {
            #expect(throws: HanlinHostError.invalidArguments) {
                try value.canonicalPayloadData(maximumBytes: invalidLimit)
            }
            #expect(throws: HanlinHostError.invalidArguments) {
                try result.canonicalPayloadData(for: value, maximumBytes: invalidLimit)
            }
            #expect(throws: HanlinHostError.invalidArguments) {
                try cancellation.canonicalPayloadData(for: value, maximumBytes: invalidLimit)
            }
        }
        // These are encoded-envelope limits, not a pre-allocation or runtime collection bound.
    }

    @Test(arguments: ["same-label", "different-label"])
    func observationElementIdentityMustBeUniqueEvenWhenLabelsDiffer(change: String) throws {
        let original = try scope()
        let value = request(scope: original)
        let first = HanlinBrowserElement(id: UUID(), label: "untrusted label")
        let distinct = HanlinBrowserElement(id: UUID(), label: first.label)
        let control = HanlinBrowserActionResult(id: value.id, scope: original,
            outcome: .observation(url: originalURL, text: "", elements: [first, distinct]))
        _ = try control.canonicalPayloadData(for: value, maximumBytes: maximumBytes)
        let duplicate = HanlinBrowserElement(id: first.id,
            label: change == "different-label" ? "another label" : first.label)
        let invalid = HanlinBrowserActionResult(id: value.id, scope: original,
            outcome: .observation(url: originalURL, text: "", elements: [first, duplicate]))
        #expect(throws: HanlinHostError.invalidRecord) {
            try invalid.canonicalPayloadData(for: value, maximumBytes: maximumBytes)
        }
    }

    @Test(arguments: [Int64(0), Int64(-1)])
    func deadlineValidationIsPositiveShapeOnly(invalidDeadline: Int64) throws {
        let original = try scope()
        let invalid = request(scope: original, deadline: invalidDeadline)
        #expect(throws: HanlinHostError.invalidArguments) {
            try invalid.canonicalPayloadData(maximumBytes: maximumBytes)
        }
        let positive = request(scope: original, deadline: 1)
        let bytes = try positive.canonicalPayloadData(maximumBytes: maximumBytes)
        let decoded = try JSONDecoder().decode(HanlinBrowserActionRequest.self, from: bytes)
        #expect(decoded.deadlineEpochMilliseconds == 1)
        // The Host still owns current-time expiry. Successful value encoding is not admission.
    }

    @Test func unknownActionNamesCannotEnterThroughSynthesizedDecoding() throws {
        let value = request(scope: try scope())
        let bytes = try value.canonicalPayloadData(maximumBytes: maximumBytes)
        let decodedObject = try JSONSerialization.jsonObject(with: bytes)
        var object = try #require(decodedObject as? [String: Any])
        object["action"] = ["unsupported": [String: String]()]
        let unknown = try JSONSerialization.data(withJSONObject: object)
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(HanlinBrowserActionRequest.self, from: unknown)
        }
    }
}
