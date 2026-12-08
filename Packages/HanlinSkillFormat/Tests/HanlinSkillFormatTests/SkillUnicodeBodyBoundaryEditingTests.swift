import Foundation
import Testing
import HanlinSkillFormat

@Suite("Skill body edits retain original Unicode boundary bytes")
struct SkillUnicodeBodyBoundaryEditingTests {
    private func document(body: String) throws -> SkillMarkdownDocument {
        let url = try #require(Bundle.module.url(forResource: "openclaw", withExtension: "md", subdirectory: "Fixtures"))
        let original = try SkillDocumentParser.parse(Data(contentsOf: url), validation: .strict)
        let header = Data(original.originalSource.prefix(original.bodyRange.lowerBound))
        return try SkillDocumentParser.parse(header + Data(body.utf8), validation: .strict)
    }

    @Test(arguments: ["\u{000B}", "\u{000C}", "\u{0085}", "\u{2028}", "\u{2029}"])
    func changedBodyRetainsEachSupportedUnicodeBoundary(boundary: String) throws {
        let rawBody = boundary + "old instructions" + boundary
        let parsed = try document(body: rawBody)
        let replacement = "חדש e\u{301} 😀"
        let edited = try parsed.updating(name: parsed.name, title: parsed.title,
                                         description: parsed.description, instructionBody: replacement)
        let expectedBody = Data((boundary + replacement + boundary).utf8)

        #expect(edited.rawBody == expectedBody)
        #expect(edited.originalSource == Data(parsed.originalSource.prefix(parsed.bodyRange.lowerBound)) + expectedBody)
        #expect(edited.root == parsed.root)
        #expect(Data(edited.instructionBody.utf8) == Data(replacement.utf8))
        #expect(parsed.rawBody == Data(rawBody.utf8))
    }

    @Test func mixedUnicodeBoundariesRetainCRLFHeaderAndBodyStyle() throws {
        let leading = "\u{2028}\r\n\u{0085}"
        let trailing = "\u{000C}\r\n\u{2029}"
        let seed = try document(body: "unused")
        let header = String(decoding: seed.originalSource.prefix(seed.bodyRange.lowerBound), as: UTF8.self)
            .replacingOccurrences(of: "\n", with: "\r\n")
        let parsed = try SkillDocumentParser.parse(Data(("\u{FEFF}" + header + leading + "old" + trailing).utf8),
                                                   validation: .strict)
        let edited = try parsed.updating(name: parsed.name, title: parsed.title,
                                         description: parsed.description, instructionBody: "first\rsecond\r\nthird\n\u{2028}inside")
        let expectedBody = Data((leading + "first\r\nsecond\r\nthird\r\n\u{2028}inside" + trailing).utf8)

        #expect(edited.originalSource == Data(parsed.originalSource.prefix(parsed.bodyRange.lowerBound)) + expectedBody)
        #expect(edited.rawFrontmatter == parsed.rawFrontmatter)
        #expect(edited.originalSource.starts(with: [0xEF, 0xBB, 0xBF]))
        #expect(Data(edited.instructionBody.utf8) == Data("first\nsecond\nthird\n\u{2028}inside".utf8))
        #expect(edited.root == parsed.root)
    }

    @Test func allNewlineBodyRetainsEachOriginalByteOnceWhenContentIsAdded() throws {
        let boundaries = "\u{0085}\r\n\u{2028}\u{2029}\u{000B}\u{000C}"
        let parsed = try document(body: boundaries)
        #expect(parsed.instructionBody.isEmpty)
        let edited = try parsed.updating(name: parsed.name, title: parsed.title,
                                         description: parsed.description, instructionBody: "New instructions")

        #expect(edited.rawBody == Data((boundaries + "New instructions").utf8))
        #expect(edited.rawFrontmatter == parsed.rawFrontmatter)
        #expect(edited.instructionBody == "New instructions")
        #expect(parsed.rawBody == Data(boundaries.utf8))
    }

    @Test func clearingInstructionsRetainsBothOriginalUnicodeEdges() throws {
        let leading = "\u{2028}\u{0085}"
        let trailing = "\u{2029}\u{000B}"
        let parsed = try document(body: leading + "remove this body" + trailing)
        let edited = try parsed.updating(name: parsed.name, title: parsed.title,
                                         description: parsed.description, instructionBody: "")

        #expect(edited.rawBody == Data((leading + trailing).utf8))
        #expect(edited.instructionBody.isEmpty)
        #expect(edited.rawFrontmatter == parsed.rawFrontmatter)
        #expect(edited.root == parsed.root)
    }

    @Test func replacementRetainsSignificantSpacesAndInternalUnicodeSeparators() throws {
        let parsed = try document(body: "\u{0085}old\u{2029}")
        let content = "  e\u{301} 😀\n\u{2028}inside\u{2029}\n  "
        let edited = try parsed.updating(name: parsed.name, title: parsed.title,
                                         description: parsed.description, instructionBody: "\u{2028}" + content + "\u{0085}")

        #expect(edited.rawBody == Data(("\u{0085}" + content + "\u{2029}").utf8))
        #expect(Data(edited.instructionBody.utf8) == Data(content.utf8))
        #expect(edited.rawFrontmatter == parsed.rawFrontmatter)
        #expect(edited.root == parsed.root)
    }

    @Test func simultaneousDescriptionAndBodyEditRetainsUnicodeEdgesAndUnknownMetadata() throws {
        let parsed = try document(body: "\u{000C}\u{2028}old\u{0085}")
        let edited = try parsed.updating(name: parsed.name, title: parsed.title,
                                         description: "Changed: # \"description\"", instructionBody: "changed body")

        #expect(edited.rawBody == Data("\u{000C}\u{2028}changed body\u{0085}".utf8))
        #expect(edited.description == "Changed: # \"description\"")
        #expect(edited.name == parsed.name)
        #expect(edited.metadata == parsed.metadata)
        #expect(edited.root["unknown-header"] == parsed.root["unknown-header"])
        #expect(edited.root["unknown-copy"] == parsed.root["unknown-copy"])
        #expect(edited.root["allowed-tools"] == parsed.root["allowed-tools"])
    }
}
