import Foundation
import Testing
import HanlinHostContracts
import HanlinPlatformContracts
import TorahInspectorCore
@testable import HanlinTorahTools

@Suite("Library tools expose what the host's providers support")
struct HanlinTorahLibraryToolsTests {
    private static let work = TorahWorkReference(providerID: "library", workID: "book:1")
    private static let rashi = String(repeating: "אָמַר רַבִּי יִצְחָק ", count: 200)

    private static func source(_ reference: String) -> TorahSourceReference {
        .init(providerID: "library", stableBookID: "book:1", editionID: "base", canonicalRef: reference)
    }

    /// A provider with commentaries and a catalog, next to the text-only fixture.
    private func fixture(providerIDs: Set<String> = ["library"],
                         operations: Set<HanlinTorahOperation> = HanlinTorahOperation.reading)
        async throws -> (tools: TorahToolsFixture, contributor: HanlinTorahToolContributor) {
        let base = try await TorahToolsFixture.make()
        try await base.registry.register(.init(
            descriptor: .init(id: "library", displayName: "Library", connectivity: .local,
                capabilities: [.text, .links, .commentaries, .catalog, .navigation, .workMetadata,
                               .referenceResolution],
                attribution: .init(title: "Fixture"), corpusID: "library"),
            read: { TorahToolsFixture.resolved(source: Self.source($0.reference)) },
            links: { _ in [
                .init(sourceRef: "rashi:1", category: "Commentary", type: "פירוש", workTitle: "רש״י",
                      hebrewText: Self.rashi, relationshipKind: .commentary, semanticCategory: .commentary),
                .init(sourceRef: "ramban:1", category: "Commentary", type: "פירוש", workTitle: "רמב״ן",
                      hebrewText: "קצר", relationshipKind: .commentary, semanticCategory: .commentary)
            ] },
            library: .init(
                catalog: { _ in [.init(id: "shelf", title: "תנ״ך", children: [
                    .init(id: "1", title: "בראשית", work: Self.work)
                ])] },
                workMetadata: { .init(work: $0, title: "בראשית") },
                resolveReference: { _ in .init(work: Self.work, reference: "1:1") },
                navigation: { _ in [.init(id: "chapters", title: "פרקים", nodes: (1...3).map { chapter in
                    .init(reference: "\(chapter)", title: "פרק \(chapter)", children: (1...4).map {
                        .init(reference: "\(chapter):\($0)", title: "פסוק \($0)")
                    })
                })] })))
        let context = base.session.context
        let access = HanlinTorahAccess(context: context, providerIDs: providerIDs, operations: operations)
        return (base, try .init(registry: base.registry, authority: .init(
            catalogAccess: { _ in access }, invocationAccess: { _, _ in access })))
    }

    private func run(_ operation: HanlinTorahOperation, _ arguments: [String: Any],
                     on fixture: (tools: TorahToolsFixture, contributor: HanlinTorahToolContributor))
        async throws -> [String: Any] {
        let data = try JSONSerialization.data(withJSONObject: arguments, options: [.sortedKeys])
        let result = await fixture.contributor.execute(try fixture.tools.invocation(operation, arguments: data))
        guard case .completed(let content) = result.result.outcome, case .text(let text) = content.first else {
            Issue.record("\(operation) failed: \(result.result.outcome)")
            return [:]
        }
        return try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
    }

    private var passage: [String: Any] {
        ["providerID": "library", "stableBookID": "book:1", "editionID": "base", "canonicalRef": "1:1"]
    }
    private var book: [String: Any] { ["providerID": "library", "workID": "book:1"] }

    @Test func onlySupportedAndGrantedToolsAreOffered() async throws {
        let full = try await fixture()
        let aliases = Set(try await full.contributor.tools(for: full.tools.session.context, alongside: []).map(\.route.alias))
        #expect(aliases == ["torah_get_section", "torah_cite", "torah_get_links", "torah_find_works",
                            "torah_get_contents", "torah_get_work_details", "torah_resolve_reference"])
        // The text-only provider has no library to open.
        let textOnly = try await fixture(providerIDs: ["otzaria"])
        #expect(try await textOnly.contributor.tools(for: textOnly.tools.session.context, alongside: []).count == 2)
        // A host that did not opt in keeps the original tools.
        #expect(HanlinTorahAccess(context: full.tools.session.context, providerIDs: []).operations
            == [.read, .search, .cite])
    }

    @Test func aCommentaryIsReadToItsEnd() async throws {
        let fixture = try await fixture()
        var arguments: [String: Any] = ["source": passage, "maximumCharacters": 1_000, "commentators": ["רש\"י"]]
        var text = ""
        var pages = 0
        while pages < 20 {
            let output = try await run(.links, arguments, on: fixture)
            #expect((output["commentators"] as? [Any])?.count == 2)
            for entry in output["entries"] as? [[String: Any]] ?? [] { text += entry["text"] as? String ?? "" }
            pages += 1
            guard let cursor = output["nextCursor"] as? String else { break }
            arguments["cursor"] = cursor
        }
        #expect(pages > 1)
        #expect(text == Self.rashi)
        let list = try await run(.links, ["source": passage, "listOnly": true], on: fixture)
        #expect(list["entries"] == nil)
    }

    @Test func aBookIsFoundOpenedAndDescribed() async throws {
        let fixture = try await fixture()
        let found = try await run(.findWorks, ["providerID": "library", "query": "בראשית"], on: fixture)
        #expect((found["matches"] as? [[String: Any]])?.first?["title"] as? String == "בראשית")
        let top = try await run(.contents, ["work": book, "limit": 2], on: fixture)
        #expect((top["headings"] as? [Any])?.count == 2)
        #expect(top["totalCount"] as? Int == 3)
        #expect(top["nextOffset"] as? Int == 2)
        let chapter = try await run(.contents, ["work": book, "parentReference": "2"], on: fixture)
        #expect((chapter["headings"] as? [[String: Any]])?.last?["reference"] as? String == "2:4")
        let details = try await run(.workDetails, ["work": book], on: fixture)
        #expect((details["metadata"] as? [String: Any])?["title"] as? String == "בראשית")
        #expect(details["editions"] == nil)
        let resolved = try await run(.resolveReference, ["providerID": "library", "text": "בראשית א א"], on: fixture)
        #expect(resolved["reference"] as? String == "1:1")
    }

    @Test func aProviderOutsideTheGrantIsRefused() async throws {
        let fixture = try await fixture(providerIDs: ["otzaria"])
        let arguments = try JSONSerialization.data(withJSONObject: ["work": book], options: [.sortedKeys])
        let result = await fixture.contributor.execute(try fixture.tools.invocation(.contents, arguments: arguments))
        guard case .failed(let error) = result.result.outcome else { Issue.record("Expected a refusal"); return }
        #expect(error.code == .permissionDenied)
        #expect(result.effectState == .notDispatched)
    }
}
