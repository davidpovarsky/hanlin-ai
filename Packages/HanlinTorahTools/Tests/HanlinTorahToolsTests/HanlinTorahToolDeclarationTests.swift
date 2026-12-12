import Foundation
import Testing
import HanlinAgentCore
import HanlinHostContracts
import HanlinPlatformContracts
import TorahInspectorCore
import HanlinTorahTools

@Suite("Original Torah declaration metadata before Host preparation")
struct HanlinTorahToolDeclarationTests {
    @Test func declarationsMatchTheOriginalAdmittedCatalogWithoutProviderWork() async throws {
        // Obtain metadata before constructing the existing domain fixture. No
        // session, registry, host authority, or writer is supplied to this API.
        let declarations = try HanlinTorahOperation.allCases.map {
            try HanlinTorahToolSchema.declaration(for: $0)
        }
        let fixture = try await TorahToolsFixture.make(native: true)
        try await fixture.registry.register(.init(descriptor: .init(
            id: "zayit", displayName: "Zayit", connectivity: .local,
            capabilities: [.search], attribution: .init(title: "Original declaration fixture"),
            corpusID: "otzaria"), search: { _ in
                Issue.record("Declaration or catalog preparation called the search provider")
                return .init(hits: [])
            }))
        let admitted = try await fixture.contributor.tools(
            for: fixture.session.context, alongside: [])
        #expect(declarations.count == 4)
        #expect(admitted.count == declarations.count)
        #expect(Set(admitted.map(\.route.alias)) == Set(declarations.map(\.route.alias)))
        for declaration in declarations {
            let actual = try #require(admitted.first {
                $0.route.logicalToolID == declaration.route.logicalToolID
            })
            #expect(actual.route == declaration.route)
            #expect(actual.descriptor == declaration.descriptor)
            #expect(actual.writeGuarantee == declaration.writeGuarantee)
            #expect(actual.originalInputSchemaJSON == declaration.originalInputSchemaJSON)
            #expect(declaration.originalInputSchemaJSON != nil)
        }
        #expect(await fixture.authority.reads == 0)
        #expect(await fixture.authority.nativeCalls == 0)
    }

    @Test func declarationsDoNotGrantMissingProviderWriterOrRevokedAuthority() async throws {
        let declarations = try HanlinTorahOperation.allCases.map {
            try HanlinTorahToolSchema.declaration(for: $0)
        }
        let quote = try #require(declarations.first { $0.route.alias == HanlinTorahOperation.insertQuote.rawValue })
        #expect(quote.writeGuarantee == .atomicRevisionMutation)

        // The original fixture has text access, but no search provider or native
        // writer. Declaring either operation must not make it an admitted route.
        let fixture = try await TorahToolsFixture.make()
        let admitted = try await fixture.contributor.tools(
            for: fixture.session.context, alongside: [])
        #expect(Set(admitted.map(\.route.alias)) == [
            HanlinTorahOperation.read.rawValue, HanlinTorahOperation.cite.rawValue
        ])
        let missingWriter = await fixture.contributor.execute(try fixture.invocation(
            .insertQuote, arguments: TorahToolsFixture.citationArguments(),
            expectedRevision: "revision-1"))
        #expect(missingWriter.effectState == .notDispatched)
        guard case .failed(let writerError) = missingWriter.result.outcome else {
            Issue.record("Declaration admitted a quote without the original writer")
            return
        }
        #expect(writerError.code == .operationUnavailable)

        await fixture.authority.deny()
        await #expect(throws: HanlinHostError.denied) {
            try await fixture.contributor.tools(for: fixture.session.context, alongside: [])
        }
        let refused = await fixture.contributor.execute(try fixture.invocation(
            .read, arguments: TorahToolsFixture.readArguments()))
        #expect(refused.effectState == .notDispatched)
        guard case .failed(let authorityError) = refused.result.outcome else {
            Issue.record("Declaration bypassed the revoked original authority")
            return
        }
        #expect(authorityError.code == .permissionDenied)
        #expect(await fixture.authority.reads == 0)
        #expect(await fixture.authority.nativeCalls == 0)
    }
}
