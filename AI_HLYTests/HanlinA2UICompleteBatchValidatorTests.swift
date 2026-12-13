#if HANLIN_A2UI_POC
import A2UICore
import Foundation
import HanlinPlatformContracts
import Testing
@testable import AI_Hanlin
@testable import HanlinA2UI
@testable import HanlinA2UIAgentPresentation

@Suite(.serialized) @MainActor
struct HanlinA2UICompleteBatchValidatorTests {
    private typealias Validator = HanlinA2UIAgentPresentation.HanlinA2UICompleteBatchValidator

    private func fixture(message: UUID = UUID(), part: UUID = UUID()) throws -> [HanlinChatStructuredPart] {
        let url = try originalA2UIValidatorFixtureURL()
        return try String(contentsOf: url, encoding: .utf8).split(separator: "\n").enumerated().map { index, json in
            try .init(messageID: message, partID: part, sequence: UInt64(index),
                      payload: .a2uiMessage(protocolVersion: "1.0", json: Data(json.utf8)))
        }
    }

    private func replacing(_ parts: [HanlinChatStructuredPart], at index: Int, json: String) throws -> [HanlinChatStructuredPart] {
        var result = parts
        let old = parts[index]
        result[index] = try .init(messageID: old.messageID, partID: old.partID, sequence: old.sequence,
                                 payload: .a2uiMessage(protocolVersion: "1.0", json: Data(json.utf8)))
        return result
    }

    @Test func completeBatchUsesOfficialSchemasAndResolvesForwardReferences() throws {
        let form = try fixture()
        try Validator.validate(form)
        let partial = try replacing(form, at: 1, json: #"{"version":"1.0","updateComponents":{"surfaceId":"form-a","components":[{"id":"root","component":"Card","child":"later"}]}}"#)
        let completed = try replacing(partial, at: 2, json: #"{"version":"1.0","updateComponents":{"surfaceId":"form-a","components":[{"id":"later","component":"Text","text":"Complete"}]}}"#)
        try Validator.validate(completed)
        // An exact canonical duplicate is suppressed rather than recreating the same surface.
        try Validator.validate([form[0], form[0]] + Array(form.dropFirst()))
    }

    @Test func finalGraphRejectsMissingRootDanglingReferencesAndSchemaErrors() throws {
        let form = try fixture()
        let dangling = try replacing(form, at: 2, json: #"{"version":"1.0","updateComponents":{"surfaceId":"form-a","components":[{"id":"root","component":"Card","child":"missing"}]}}"#)
        #expect(throws: Validator.Failure.incompleteGraph) { try Validator.validate(dangling) }
        #expect(throws: Validator.Failure.incompleteGraph) { try Validator.validate([form[0]]) }
        let invalid = try replacing(form, at: 2, json: #"{"version":"1.0","updateComponents":{"surfaceId":"form-a","components":[{"id":"root","component":"Text","text":42}]}}"#)
        #expect(throws: Validator.Failure.invalidFrame) { try Validator.validate(invalid) }
    }

    @Test func independentOwnersReuseWireAndPartIDsWithoutSharingGraphs() throws {
        let messageA = UUID(), messageB = UUID(), part = UUID()
        let first = try fixture(message: messageA, part: part)
        let second = try fixture(message: messageB, part: part)
        try Validator.validate(first + second)
        let broken = try replacing(first, at: 2, json: #"{"version":"1.0","updateComponents":{"surfaceId":"form-a","components":[{"id":"root","component":"Card","child":"greeting"}]}}"#)
        #expect(throws: Validator.Failure.incompleteGraph) { try Validator.validate(broken + second) }
        let deleted = try HanlinChatStructuredPart(messageID: messageA, partID: part, sequence: 3,
            payload: .a2uiMessage(protocolVersion: "1.0", json: Data(#"{"version":"1.0","deleteSurface":{"surfaceId":"form-a"}}"#.utf8)))
        try Validator.validate(first + [deleted] + second)
        let recreate = try HanlinChatStructuredPart(messageID: messageA, partID: part, sequence: 4, payload: first[0].payload)
        #expect(throws: Validator.Failure.invalidFrame) { try Validator.validate(first + [deleted, recreate]) }
    }

    #if DEBUG
    @Test func wholeBatchFramingRejectsBeforeAnyScratchConstruction() throws {
        let first = try fixture()
        let malformed = try HanlinChatStructuredPart(messageID: UUID(), partID: UUID(), sequence: 0,
            payload: .a2uiMessage(protocolVersion: "1.0", json: Data("{PRIVATE_CANARY".utf8)))
        var disposed = 0
        #expect(throws: Validator.Failure.invalidFrame) {
            try Validator.validateForLifecycleTests(first + [malformed]) { _ in disposed += 1 }
        }
        #expect(disposed == 0)
        let rpc = try replacing(first, at: 2, json: #"{"version":"1.0","callRendererFunction":{"surfaceId":"form-a","functionCallId":"x","call":{"name":"openUrl","args":{"url":"https://example.com"}}}}"#)
        #expect(throws: Validator.Failure.invalidFrame) {
            try Validator.validateForLifecycleTests(rpc) { _ in disposed += 1 }
        }
        #expect(disposed == 0)
    }
    #endif

    @Test func canonicalOrderKindsProtocolAndResourceBoundsArePreserved() throws {
        #expect(throws: Validator.Failure.emptyBatch) { try Validator.validate([]) }
        let parts = try fixture()
        #expect(throws: Validator.Failure.invalidSequence) { try Validator.validate([parts[1], parts[0]]) }
        let changedKind = try HanlinChatStructuredPart(messageID: parts[0].messageID, partID: parts[0].partID,
                                                      sequence: 1, payload: .textDelta("Changed kind"))
        #expect(throws: Validator.Failure.invalidSequence) { try Validator.validate([parts[0], changedKind]) }
        let future = try HanlinChatStructuredPart(messageID: UUID(), partID: UUID(), sequence: 0,
            payload: .a2uiMessage(protocolVersion: "v0.9", json: Data("{}".utf8)))
        #expect(throws: Validator.Failure.unsupportedProtocol) { try Validator.validate([future]) }
        #expect(throws: Validator.Failure.resourceLimit) {
            try Validator.validate(Array(repeating: parts[0], count: HanlinA2UIContentLimits.maximumFrames + 1))
        }
        let message = UUID(), textPart = UUID()
        let large = try HanlinChatStructuredPart(messageID: message, partID: textPart, sequence: 0,
            payload: .textDelta(String(repeating: "x", count: HanlinA2UIContentLimits.maximumTextBytesPerMessage)))
        let extra = try HanlinChatStructuredPart(messageID: message, partID: textPart, sequence: 1, payload: .textDelta("x"))
        #expect(throws: Validator.Failure.resourceLimit) { try Validator.validate([large, extra]) }
    }

    #if DEBUG
    @Test func scratchProcessorsDisposeOnSuccessAndFailureWithoutRPCAuthority() throws {
        var retained: [HanlinA2UISession] = []
        let probe: (HanlinA2UISession) -> Void = { session in
            #expect(session.sdkProcessorForLifecycleTests.outboundListener == nil)
            retained.append(session)
        }
        let valid = try fixture()
        try Validator.validateForLifecycleTests(valid, onDisposing: probe)
        #expect(throws: Validator.Failure.incompleteGraph) {
            try Validator.validateForLifecycleTests([valid[0]], onDisposing: probe)
        }
        #expect(retained.count == 2)
        for session in retained {
            #expect(session.isClosed && session.surfaceIDs.isEmpty)
            #expect(session.sdkProcessorForLifecycleTests.surfaceGroupModel.surfacesMap.isEmpty)
            guard case .failure(let rejection) = session.receive("{}") else { Issue.record("Disposed scratch accepted input"); continue }
            #expect(rejection.failure == .closed)
        }
    }
    #endif
    @Test func configuredBatchAndOriginalProcessorAgreeWithoutDefaultRetry() throws {
        let configuration = try A2UICatalogConfigurationFixture.configuration()
        let parts = try A2UICatalogConfigurationFixture.parts()
        try Validator.validate(parts, catalogs: configuration)
        #expect(throws: Validator.Failure.invalidFrame) { try Validator.validate(parts) }

        let session = HanlinA2UISession(catalogs: configuration, onEvent: { _ in })
        defer { session.close() }
        var lifetime = HanlinA2UIFrameLifetime()
        for json in A2UICatalogConfigurationFixture.frames {
            try lifetime.receive(json, in: session).get()
        }
        try session.validateCompleteGraphs()
        #expect(session.surface(A2UICatalogConfigurationFixture.surfaceID)?.rootNode?.type
            == A2UICatalogConfigurationFixture.componentName)

        let invalid = try replacing(parts, at: 2, json: #"{"version":"1.0","updateComponents":{"surfaceId":"host-form","components":[{"id":"root","component":"HostCatalogField","label":"Wrong schema","value":42}]}}"#)
        #expect(throws: Validator.Failure.invalidFrame) {
            try Validator.validate(invalid, catalogs: configuration)
        }
        #expect(throws: Validator.Failure.incompleteGraph) {
            try Validator.validate([parts[0]], catalogs: configuration)
        }
        let deleted = try HanlinChatStructuredPart(messageID: parts[0].messageID, partID: parts[0].partID,
            sequence: 3, payload: .a2uiMessage(protocolVersion: "1.0",
                json: Data(#"{"version":"1.0","deleteSurface":{"surfaceId":"host-form"}}"#.utf8)))
        let recreated = try HanlinChatStructuredPart(messageID: parts[0].messageID, partID: parts[0].partID,
            sequence: 4, payload: parts[0].payload)
        #expect(throws: Validator.Failure.invalidFrame) {
            try Validator.validate(parts + [deleted, recreated], catalogs: configuration)
        }
        #expect(throws: Validator.Failure.resourceLimit) {
            try Validator.validate(Array(repeating: parts[0], count: HanlinA2UIContentLimits.maximumFrames + 1),
                                   catalogs: configuration)
        }
    }

    #if DEBUG
    @Test func configuredScratchDisposesOnEveryGraphOutcomeAndDoesNotInstallRPC() throws {
        let configuration = try A2UICatalogConfigurationFixture.configuration()
        let parts = try A2UICatalogConfigurationFixture.parts()
        var retained: [HanlinA2UISession] = []
        let probe: (HanlinA2UISession) -> Void = { session in
            #expect(session.catalogConfiguration.extensionReferences == configuration.extensionReferences)
            #expect(session.sdkProcessorForLifecycleTests.outboundListener == nil)
            retained.append(session)
        }
        try Validator.validateForLifecycleTests(parts, catalogs: configuration, onDisposing: probe)
        #expect(throws: Validator.Failure.incompleteGraph) {
            try Validator.validateForLifecycleTests([parts[0]], catalogs: configuration, onDisposing: probe)
        }
        let invalid = try replacing(parts, at: 2, json: #"{"version":"1.0","updateComponents":{"surfaceId":"host-form","components":[{"id":"root","component":"HostCatalogField","label":"Wrong schema","value":42}]}}"#)
        #expect(throws: Validator.Failure.invalidFrame) {
            try Validator.validateForLifecycleTests(invalid, catalogs: configuration, onDisposing: probe)
        }
        #expect(retained.count == 3)
        for session in retained {
            #expect(session.isClosed && session.isInputSealed && session.surfaceIDs.isEmpty)
            #expect(session.sdkProcessorForLifecycleTests.surfaceGroupModel.surfacesMap.isEmpty)
            #expect(session.sdkProcessorForLifecycleTests.outboundListener == nil)
        }
        let count = retained.count
        #expect(throws: Validator.Failure.invalidFrame) {
            try Validator.validateForLifecycleTests(parts, onDisposing: probe)
        }
        #expect(retained.count == count, "Uninstalled catalogs fail framing before scratch construction.")
    }
    #endif

}

private func originalA2UIValidatorFixtureURL() throws -> URL {
    let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("A2UIFixtures/form.jsonl")
    if FileManager.default.fileExists(atPath: source.path) { return source }
    #if SWIFT_PACKAGE
    if let url = Bundle.module.url(forResource: "form", withExtension: "jsonl",
                                   subdirectory: "A2UIFixtures") { return url }
    #endif
    for bundle in Bundle.allBundles {
        if let url = bundle.url(forResource: "form", withExtension: "jsonl",
                                subdirectory: "A2UIFixtures")
            ?? bundle.url(forResource: "form", withExtension: "jsonl") { return url }
    }
    throw NSError(domain: "HanlinA2UITestResource", code: 1,
                  userInfo: [NSLocalizedDescriptionKey: "Missing original A2UIFixtures/form.jsonl"])
}

#endif
