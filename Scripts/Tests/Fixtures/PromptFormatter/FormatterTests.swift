import Foundation

// Synthetic model values. Attachment and retrieval operations must never run
// in this formatter-only proof; their stubs throw instead of silently succeeding.
private enum FixtureError: Error {
    case dependencyOutsideScope
    case mismatch(String)
}
private struct FixturePrompt { let content: String }
private struct FixtureImage {
    func jpegData(compressionQuality: Double) -> Data? { nil }
}
private struct FixtureCode { let code: String; let output: String }
private struct FixtureKnowledge { let title: String; let content: String }
private struct RequestMessage {
    let role: String
    let text: String
    let modelName: String
    let modelDisplayName: String
    var prompt: [FixturePrompt]? = nil
    var images: [FixtureImage]? = nil
    var imageText: String? = nil
    var document: [URL]? = nil
    var documentText: String? = nil
    var htmlContent: String? = nil
    var codeBlock: [FixtureCode]? = nil
    var knowledgeCard: [FixtureKnowledge]? = nil
}
private struct AllModels {
    var company: String?
    var name: String? = "fixture-model"
    var displayName: String? = "Fixture model"
    var supportsMultimodal = false
}
private struct CanvasData {
    var title = ""
    var content = ""
}
private struct StreamData: Sendable { let operationalState: String }
private struct SystemOptimizer {
    init(context: Int) {}
    func supportPhoto(inputImage: FixtureImage) async throws -> String {
        throw FixtureError.dependencyOutsideScope
    }
}
private func restoreBaseModelName(from name: String) -> String { name }

@MainActor
private final class FormatterFixture {
    let sections: HanlinSystemPromptSections
    let context = 0
    var imageText = ""
    var documentText = ""
    var usedDefault = false
    var usedCustom = false

    init(stable: [String], context: [String]) {
        self.sections = HanlinSystemPromptSections(stableSections: stable, contextSections: context)
    }

    func getSystemMessageText(modelDisplayName: String, modelInfo: AllModels,
                              query: String, toolUseEnabled: Bool) async -> HanlinSystemPromptSections {
        usedDefault = true
        return sections
    }
    func getCustomSystemMessageText(modelDisplayName: String, customSystemMessage: String,
                                    modelInfo: AllModels, query: String,
                                    toolUseEnabled: Bool) async -> HanlinSystemPromptSections {
        usedCustom = true
        return sections
    }
    func extractContent(from url: URL) async throws -> String {
        throw FixtureError.dependencyOutsideScope
    }
    func format(company: String? = "ANTHROPIC", system: String = "Default",
                messages: [RequestMessage], canvas: CanvasData = CanvasData()) async throws -> [[String: Any]] {
        try await buildFormattedMessages(
            from: messages, modelInfo: AllModels(company: company), currentLanguage: "en",
            selectedPromptsContent: nil, isObservation: false, toolUseEnabled: false,
            systemMessage: system, canvasData: canvas, continuation: nil)
    }

    // ORIGINAL_API_MANAGER_FORMATTER
}

@main
@MainActor
private struct FormatterTests {
    static func message(_ role: String, _ text: String) -> RequestMessage {
        RequestMessage(role: role, text: text, modelName: "fixture-model", modelDisplayName: "Fixture model")
    }
    static func assertMessages(_ actual: [[String: Any]], _ expected: [(String, String)]) throws {
        let roles = actual.map { $0["role"] as? String }
        let content = actual.map { $0["content"] as? String }
        guard roles == expected.map({ Optional($0.0) }), content == expected.map({ Optional($0.1) }) else {
            throw FixtureError.mismatch("Expected \(expected); observed roles \(roles), content \(content)")
        }
    }
    static func assertCanvasSequence(_ actual: [[String: Any]], _ expected: [(String, String)]) throws {
        let normalized = actual.map { message -> [String: Any] in
            guard let content = message["content"] as? String,
                  content.contains("Canvas Title:\nFixture title"),
                  content.contains("Canvas Content:\nFixture body") else { return message }
            return ["role": message["role"] ?? "", "content": "<canvas>"]
        }
        try assertMessages(normalized, expected)
    }
    static func main() async throws {
        var results: [[String: String]] = []
        let casePrefix = CommandLine.arguments.dropFirst().first ?? ""
        func run(_ name: String, _ test: () async throws -> Void) async {
            guard name.hasPrefix(casePrefix) else { return }
            do {
                try await test()
                results.append(["name": name, "status": "EXECUTED_PASS"])
            } catch {
                results.append(["name": name, "status": "FAILED", "error": String(describing: error)])
            }
        }

        await run("nonOpenAIDefaultRetainsStableAndCurrentContext") {
            let f = FormatterFixture(stable: ["Identity", "Preferences"], context: ["Time now", "Memory A"])
            try await assertMessages(f.format(messages: [message("user", "Question")]),
                [("system", "Identity\n\nPreferences"), ("system", "Time now\n\nMemory A"), ("user", "Question")])
            guard f.usedDefault && !f.usedCustom else { throw FixtureError.mismatch("Wrong prompt producer") }
        }
        await run("nonOpenAICustomRetainsCurrentContext") {
            let f = FormatterFixture(stable: ["Custom identity"], context: ["Current memory"])
            try await assertMessages(f.format(system: "Custom identity", messages: [message("user", "Question")]),
                [("system", "Custom identity"), ("system", "Current memory"), ("user", "Question")])
            guard f.usedCustom && !f.usedDefault else { throw FixtureError.mismatch("Wrong custom producer") }
        }
        await run("contextRefreshPreservesStableCachePrefix") {
            let first = FormatterFixture(stable: ["Stable"], context: ["Time A", "Memory A"])
            let second = FormatterFixture(stable: ["Stable"], context: ["Time B", "Memory B"])
            let a = try await first.format(messages: [message("user", "First")])
            let b = try await second.format(messages: [message("user", "Second")])
            try assertMessages(a, [("system", "Stable"), ("system", "Time A\n\nMemory A"), ("user", "First")])
            try assertMessages(b, [("system", "Stable"), ("system", "Time B\n\nMemory B"), ("user", "Second")])
        }
        await run("generatedPrefixDoesNotAdmitHistoricalSystem") {
            let f = FormatterFixture(stable: ["Stable"], context: ["Current memory"])
            try await assertMessages(f.format(messages: [
                message("user", "Question"), message("system", "Stale memory"),
                message("assistant", "Answer"), message("system", "Later instruction")]),
                [("system", "Stable"), ("system", "Current memory"), ("user", "Question"), ("assistant", "Answer")])
        }
        await run("leadingExplicitSystemKeepsOriginalSingleSystemPolicy") {
            let f = FormatterFixture(stable: ["Generated"], context: ["Generated memory"])
            try await assertMessages(f.format(messages: [
                message("system", "Explicit instructions"), message("user", "Question"),
                message("system", "Later instruction")]),
                [("system", "Explicit instructions"), ("user", "Question")])
        }
        await run("stableOnlyDoesNotCreateEmptyContext") {
            let f = FormatterFixture(stable: ["Stable"], context: [""])
            try await assertMessages(f.format(messages: [message("user", "Question"), message("system", "Stale")]),
                [("system", "Stable"), ("user", "Question")])
        }
        await run("contextOnlyUsesOneSystemSlot") {
            let f = FormatterFixture(stable: [""], context: ["Current memory"])
            try await assertMessages(f.format(messages: [message("user", "Question"), message("system", "Stale")]),
                [("system", "Current memory"), ("user", "Question")])
        }
        await run("emptyPromptRetainsOriginalHistoricalSystemPolicy") {
            let f = FormatterFixture(stable: [], context: [])
            try await assertMessages(f.format(messages: [
                message("user", "Question"), message("system", "First historical"), message("system", "Second historical")]),
                [("user", "Question"), ("system", "First historical")])
        }
        await run("openAIDeveloperSectionsAndExistingSystemPolicyStayIntact") {
            let f = FormatterFixture(stable: ["Stable"], context: ["Current memory"])
            try await assertMessages(f.format(company: "OPENAI", messages: [
                message("user", "Question"), message("system", "First historical"), message("system", "Second historical")]),
                [("developer", "Stable"), ("developer", "Current memory"), ("user", "Question"), ("system", "First historical")])
        }
        await run("unknownProviderRetainsContext") {
            let f = FormatterFixture(stable: ["Stable"], context: ["Current memory"])
            try await assertMessages(f.format(company: nil, messages: [message("user", "Question")]),
                [("system", "Stable"), ("system", "Current memory"), ("user", "Question")])
        }
        await run("caseInsensitiveOpenAIRemainsDeveloper") {
            let f = FormatterFixture(stable: ["Stable"], context: ["Current memory"])
            try await assertMessages(f.format(company: "openai", messages: [message("user", "Question")]),
                [("developer", "Stable"), ("developer", "Current memory"), ("user", "Question")])
        }
        await run("contentRemainsVerbatimAndNonConversationRolesStayFiltered") {
            let f = FormatterFixture(stable: ["  הוראות\n原文  "], context: ["זיכרון\n\nTime"])
            try await assertMessages(f.format(messages: [
                message("information", "hidden"), message("error", "hidden"), message("search", "results"), message("user", " שאלה ")]),
                [("system", "  הוראות\n原文  "), ("system", "זיכרון\n\nTime"), ("user", "results"), ("user", " שאלה ")])
        }
        await run("canvasStandardBeforeCurrentUserAfterSystemPrefix") {
            let f = FormatterFixture(stable: ["Stable"], context: ["Current memory"])
            try await assertCanvasSequence(f.format(messages: [message("user", "Question")],
                canvas: CanvasData(title: "Fixture title", content: "Fixture body")),
                [("system", "Stable"), ("system", "Current memory"), ("user", "<canvas>"), ("user", "Question")])
        }
        await run("canvasBeforeLastUserPreservesEarlierHistory") {
            let f = FormatterFixture(stable: ["Stable"], context: ["Current memory"])
            try await assertCanvasSequence(f.format(messages: [
                message("user", "Earlier"), message("assistant", "Answer"), message("user", "Current")],
                canvas: CanvasData(title: "Fixture title", content: "Fixture body")),
                [("system", "Stable"), ("system", "Current memory"), ("user", "Earlier"),
                 ("assistant", "Answer"), ("user", "<canvas>"), ("user", "Current")])
        }
        await run("canvasWithoutSystemBeforeFirstUser") {
            let f = FormatterFixture(stable: [], context: [])
            try await assertCanvasSequence(f.format(messages: [message("user", "Question")],
                canvas: CanvasData(title: "Fixture title", content: "Fixture body")),
                [("user", "<canvas>"), ("user", "Question")])
        }
        await run("canvasExplicitLeadingSystemRemainsFirst") {
            let f = FormatterFixture(stable: ["Generated"], context: ["Generated memory"])
            try await assertCanvasSequence(f.format(messages: [message("system", "Explicit"), message("user", "Question")],
                canvas: CanvasData(title: "Fixture title", content: "Fixture body")),
                [("system", "Explicit"), ("user", "<canvas>"), ("user", "Question")])
        }
        await run("canvasWithoutAnyUserAppends") {
            let f = FormatterFixture(stable: ["Stable"], context: ["Current memory"])
            try await assertCanvasSequence(f.format(messages: [message("assistant", "Answer")],
                canvas: CanvasData(title: "Fixture title", content: "Fixture body")),
                [("system", "Stable"), ("system", "Current memory"), ("assistant", "Answer"), ("user", "<canvas>")])
        }
        let encoded = try JSONSerialization.data(withJSONObject: results, options: [.sortedKeys])
        print("RESULT_JSON:" + String(decoding: encoded, as: UTF8.self))
        if results.contains(where: { $0["status"] != "EXECUTED_PASS" }) { exit(1) }
    }
}
