import Foundation
import Testing
import HanlinAgentCore
import HanlinHostContracts
import HanlinPlatformContracts
import TorahInspectorCore
@testable import HanlinTorahTools

@Suite("Shared Torah tools through original Hanlin host authority")
struct HanlinTorahToolsTests {
    @Test func originalAliasesAreUniqueAndWriteIsOmittedWithoutNativeAuthority() async throws {
        let fixture = try await TorahToolsFixture.make()
        let tools = try await fixture.contributor.tools(for: fixture.session.context, alongside: [])
        #expect(Set(tools.map(\.route.alias)) == ["torah_get_section", "torah_cite"])
        #expect(tools.allSatisfy { $0.writeGuarantee == .readOnly })
        await #expect(throws: HanlinHostError.duplicateAlias) {
            try await fixture.contributor.tools(for: fixture.session.context, alongside: tools)
        }
    }

    @Test func dispatcherReadUsesOriginalRegistryAndExcludesRawProviderPayload() async throws {
        let fixture = try await TorahToolsFixture.make()
        let result = try await fixture.dispatch(.read, arguments: TorahToolsFixture.readArguments())
        #expect(result.effectState == .confirmedNoEffect)
        let json = try outputJSON(result)
        #expect(String(decoding: json, as: UTF8.self).contains("בְּרֵאשִׁית בָּרָא"))
        #expect(!String(decoding: json, as: UTF8.self).contains("PRIVATE_RAW_PROVIDER_PAYLOAD"))
        let value = try HanlinJSONValue.decodeCanonicalJSON(json)
        guard case .object(let object) = value else { Issue.record("Expected source JSON"); return }
        let sourceJSON = try #require(object["source"]).canonicalJSONData()
        #expect(try JSONDecoder().decode(TorahSourceReference.self, from: sourceJSON) == TorahToolsFixture.source)
        #expect(await fixture.authority.reads == 1)
    }

    @Test func exactSchemaRejectsModelSuppliedQuoteTextAndLossyProjectionBeforeRead() async throws {
        let fixture = try await TorahToolsFixture.make(native: true)
        let source = try HanlinJSONValue.decodeCanonicalJSON(JSONEncoder().encode(TorahToolsFixture.source))
        let injection = try HanlinJSONValue.object(["source": source, "text": .string("Invented quotation")]).canonicalJSONData()
        let attempt = try fixture.invocation(.insertQuote, arguments: injection, expectedRevision: "revision-1")
        let rejected = await fixture.contributor.execute(attempt)
        #expect(rejected.effectState == .notDispatched)
        #expect(failureCode(rejected) == .invalidArguments)
        let valid = try TorahToolsFixture.readArguments()
        let mismatch = try fixture.invocation(.read, arguments: valid, projected: .object(["reference": .string("different")]))
        let mismatchResult = await fixture.contributor.execute(mismatch)
        #expect(mismatchResult.effectState == .notDispatched)
        #expect(await fixture.authority.reads == 0)
        #expect(await fixture.authority.nativeCalls == 0)
    }

    @Test func offlineSearchRetainsPartialFailuresAndDoesNotCallOnlineEngine() async throws {
        let fixture = try await TorahToolsFixture.make()
        try await fixture.registry.register(.init(descriptor: .init(
            id: "zayit", displayName: "Zayit", connectivity: .local, capabilities: [.search],
            attribution: .init(title: "Original index"), corpusID: "otzaria"),
            search: { _ in .init(hits: [.init(searchProviderID: "zayit", source: TorahToolsFixture.source,
                title: "בראשית", snippet: "A snippet is not citation text")]) }))
        try await fixture.registry.register(.init(descriptor: .init(
            id: "sefaria", displayName: "Sefaria", connectivity: .online, capabilities: [.search],
            attribution: .init(title: "Original online provider")),
            search: { _ in Issue.record("Offline operation entered the online engine"); return .init(hits: []) }))
        let result = try await fixture.dispatch(.search, arguments: Data(#"{"query":"בראשית"}"#.utf8))
        let text = String(decoding: try outputJSON(result), as: UTF8.self)
        #expect(text.contains("network_disabled"))
        #expect(text.contains("zayit"))
        #expect(text.contains("otzaria"))
        #expect(!text.contains("PRIVATE_RAW"))
    }

    @Test func revokingOriginalHostWhileReadSuspendsRejectsPublication() async throws {
        let gate = TorahToolGate()
        let fixture = try await TorahToolsFixture.make(read: { _ in
            await gate.enter()
            return TorahToolsFixture.resolved()
        })
        let invocation = try fixture.invocation(.read, arguments: TorahToolsFixture.readArguments())
        let task = Task { await fixture.contributor.execute(invocation) }
        await gate.waitForEntry()
        await fixture.authority.revoke()
        await gate.release()
        let result = await task.value
        #expect(result.effectState == .confirmedNoEffect)
        #expect(failureCode(result) == .operationUnavailable)
        #expect(await fixture.authority.reads == 1)
    }

    @Test func missingWriterOrExpectedRevisionNeverFetchesOrMutates() async throws {
        let absent = try await TorahToolsFixture.make()
        let arguments = try TorahToolsFixture.citationArguments()
        let missing = await absent.contributor.execute(
            try absent.invocation(.insertQuote, arguments: arguments, expectedRevision: "revision-1"))
        #expect(missing.effectState == .notDispatched)
        #expect(await absent.authority.reads == 0)
        let present = try await TorahToolsFixture.make(native: true)
        let noRevision = await present.contributor.execute(try present.invocation(.insertQuote, arguments: arguments))
        #expect(noRevision.effectState == .notDispatched)
        #expect(await present.authority.nativeCalls == 0)
        #expect(await present.authority.reads == 0)
    }

    @Test func originalHostConsentDenialPreventsBothSourceReadAndMutation() async throws {
        let fixture = try await TorahToolsFixture.make(native: true)
        await fixture.authority.deny()
        let result = await fixture.contributor.execute(try fixture.invocation(.insertQuote,
            arguments: TorahToolsFixture.citationArguments(), expectedRevision: "revision-1"))
        #expect(result.effectState == .notDispatched)
        #expect(failureCode(result) == .permissionDenied)
        #expect(await fixture.authority.reads == 0)
        #expect(await fixture.authority.nativeCalls == 0)
    }

    @Test func staleSourceEditionCannotEnterOriginalEditor() async throws {
        let fixture = try await TorahToolsFixture.make(native: true)
        let original = TorahToolsFixture.source
        let wrong = TorahSourceReference(providerID: original.providerID, stableBookID: original.stableBookID,
            editionID: "Different edition", profileID: original.profileID, generationID: original.generationID,
            canonicalRef: original.canonicalRef, sectionRef: original.sectionRef, startLine: original.startLine)
        let result = try await fixture.dispatch(.insertQuote,
            arguments: TorahToolsFixture.citationArguments(source: wrong), expectedRevision: "revision-1")
        #expect(result.effectState == .confirmedNoEffect)
        #expect(await fixture.authority.nativeCalls == 0)
    }

    @Test func exactFreshCitationReachesOriginalAtomicCallbackWithItsReceipt() async throws {
        let fixture = try await TorahToolsFixture.make(native: true)
        let result = try await fixture.dispatch(.insertQuote, arguments: TorahToolsFixture.citationArguments(),
                                                expectedRevision: "revision-1")
        #expect(result.effectState == .confirmedCommitted)
        #expect(result.reconciliationReference == "fixture/editor/1")
        #expect(await fixture.authority.lastCitation?.source == TorahToolsFixture.source)
        #expect(await fixture.authority.lastCitation?.text == "בְּרֵאשִׁית בָּרָא")
        #expect(await fixture.authority.nativeCalls == 1)
    }

    @Test func uncertainNativeEffectUsesOriginalDispatcherReplayProtection() async throws {
        let fixture = try await TorahToolsFixture.make(native: true, mode: .throwAfterEntry)
        let arguments = try TorahToolsFixture.citationArguments()
        let run = UUID()
        let first = try await fixture.dispatch(.insertQuote, arguments: arguments, callID: "same-original-call",
                                               runID: run, expectedRevision: "revision-1")
        let second = try await fixture.dispatch(.insertQuote, arguments: arguments, callID: "same-original-call",
                                                runID: run, expectedRevision: "revision-1")
        #expect(first.effectState == .uncertain)
        #expect(second == first)
        #expect(first.reconciliationReference == nil)
        #expect(await fixture.authority.nativeCalls == 1)
        #expect(await fixture.authority.reads == 1)
    }

    @Test func dispatcherRetainsOriginalCommittedReceiptBeforeSuppressingStaleDelivery() async throws {
        let fixture = try await TorahToolsFixture.make(native: true, mode: .changeContextAfterCommit)
        await #expect(throws: HanlinHostError.staleContext) {
            try await fixture.dispatch(.insertQuote, arguments: TorahToolsFixture.citationArguments(),
                                       expectedRevision: "revision-1")
        }
        let receipts = await fixture.dispatcher.receipts(for: fixture.session)
        #expect(receipts.count == 1)
        #expect(receipts.first?.effectState == .confirmedCommitted)
        #expect(receipts.first?.reconciliationReference == "fixture/editor/1")
        #expect(await fixture.authority.nativeCalls == 1)
    }

    @Test func successWithoutAnOriginalReceiptIsNotReportedAsCommitted() async throws {
        let fixture = try await TorahToolsFixture.make(native: true, mode: .missingReceipt)
        let result = try await fixture.dispatch(.insertQuote, arguments: TorahToolsFixture.citationArguments(),
                                                expectedRevision: "revision-1")
        #expect(result.effectState == .uncertain)
        #expect(result.reconciliationReference == nil)
        #expect(await fixture.authority.nativeCalls == 1)
    }

    @Test func alreadyCancelledInvocationNeverReadsOrMutates() async throws {
        let fixture = try await TorahToolsFixture.make(native: true)
        let invocation = try fixture.invocation(.insertQuote,
            arguments: TorahToolsFixture.citationArguments(), expectedRevision: "revision-1")
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return await fixture.contributor.execute(invocation)
        }
        let result = await task.value
        #expect(result.effectState == .notDispatched)
        #expect(failureCode(result) == .cancelled)
        #expect(await fixture.authority.reads == 0)
        #expect(await fixture.authority.nativeCalls == 0)
    }

    private func outputJSON(_ result: HanlinHostExecutionResult) throws -> Data {
        guard case .completed(let content) = result.result.outcome,
              content.count == 1, case .text(let text) = content[0] else {
            throw HanlinHostError.resultMismatch
        }
        return Data(text.utf8)
    }

    private func failureCode(_ result: HanlinHostExecutionResult) -> HanlinErrorCode? {
        guard case .failed(let error) = result.result.outcome else { return nil }
        return error.code
    }
}
