import CryptoKit
import Foundation
import HanlinChatCore
import Testing
#if canImport(HanlinChatDiagnosticsProof)
@testable import HanlinChatDiagnosticsProof
#else
@testable import AI_Hanlin
#endif

/// Original encrypted journal -> authenticated decode -> original direct/SDK replay
/// -> final redacted report. All response bytes are local; no provider is contacted.
@Suite("Explicit provider refusal in local diagnostic review", .serialized, .timeLimit(.minutes(1)))
struct AgentDiagnosticsRefusalReviewTests {
    @Test(arguments: ["Refused", "לא אוכל לעזור", "无法提供🙂", "e\u{301}", "👩🏽‍💻", " \t\r\n "])
    func actualEncryptedUnicodeRefusalShowsBothOriginalTypedResults(_ text: String) async throws {
        let chunks = try refusalChunks(text, ending: "stop")
        try await withCapture([.init(chunks: chunks)]) { capture in
            let report = try await AgentDiagnosticsRawReviewer.report(capture, apiType: "OpenAI", modelID: "gpt-4o-mini")
            let bytes = Data(report.text.utf8)
            #expect(bytes.range(of: Data("Direct refusal text:\n\(text)".utf8)) != nil)
            #expect(bytes.range(of: Data("SDK refusal text:\n\(text)".utf8)) != nil)
            #expect(report.text.contains("Direct refusal observed: true. SDK refusal observed: true."))
            #expect(report.text.contains("Parser-vs-SDK refusal text bytes equal: true."))
            #expect(report.text.contains("SDK finish: NOT_OBSERVED."))
            #expect(!report.text.contains("SDK error: none"))
            #expect(capture.recordCount == chunks.count + 1 && capture.attempts.count == 1)
        }
    }

    @Test(arguments: ["stop", "length", "content_filter", "done", "eof"])
    func originalProviderFinishReasonIsSeparateFromSuccessfulSDKCompletion(_ ending: String) async throws {
        let text = "Refusal with visible earlier content שלום"
        var chunks = [try event(delta: ["role": "assistant", "content": "Original partial answer"])]
        chunks += try refusalChunks(text, ending: ending)
        try await withCapture([.init(chunks: chunks)]) { capture in
            let report = try await AgentDiagnosticsRawReviewer.report(capture, apiType: "OpenAI", modelID: "gpt-4o-mini")
            let raw = ["done", "eof"].contains(ending) ? "NOT_OBSERVED" : ending
            #expect(report.text.contains("Direct refusal raw finish reason: \(raw)."))
            #expect(report.text.contains("SDK refusal raw finish reason: \(raw)."))
            #expect(report.text.contains("Direct content:\nOriginal partial answer"))
            #expect(report.text.contains("SDK content:\nOriginal partial answer"))
            #expect(report.text.contains("SDK finish: NOT_OBSERVED."))
            #expect(report.text.contains("Direct refusal observed: true. SDK refusal observed: true."))
            #expect(report.text.contains("Parser-vs-SDK refusal text bytes equal: true."))
        }
    }

    @Test func splitCapturedCredentialsAreRedactedFromTheWholeRefusalComparison() async throws {
        let fragments = ["Original שלום🙂 ", "DIAGNOSTIC_HEADER_", "SECRET ",
                         "DIAGNOSTIC_BODY_", "SECRET ", "DIAGNOSTIC_URL_", "SECRET"]
        var chunks = try fragments.map { try event(delta: ["refusal": $0]) }
        chunks += try endingChunks("content_filter")
        // Split the actual captured UTF-8 bytes as well as the refusal deltas.
        let perByte = chunks.flatMap { $0.map { Data([$0]) } }
        try await withCapture([.init(chunks: perByte, secrets: true)]) { capture in
            let report = try await AgentDiagnosticsRawReviewer.report(capture, apiType: "OpenAI", modelID: "gpt-4o-mini")
            #expect(report.text.contains("Direct refusal observed: true. SDK refusal observed: true."))
            #expect(report.text.contains("Direct refusal text:\nOriginal שלום🙂"))
            #expect(report.text.contains("SDK refusal text:\nOriginal שלום🙂"))
            for secret in ["DIAGNOSTIC_HEADER_SECRET", "DIAGNOSTIC_BODY_SECRET", "DIAGNOSTIC_URL_SECRET"] {
                #expect(!report.text.contains(secret))
            }
            #expect(!report.text.contains("bodyBase64") && !report.text.contains("combined"))
            #expect(!capture.incompleteTail && capture.recordCount == perByte.count + 1)
        }
    }

    @Test(arguments: ["absent", "null", "empty", "number", "object", "finish_only"])
    func ordinaryOrWrongTypedRefusalDoesNotCreateAnExplicitRefusalSection(_ representation: String) async throws {
        var delta: [String: Any] = ["role": "assistant", "content": "Unchanged ordinary answer שלום🙂"]
        switch representation {
        case "null": delta["refusal"] = NSNull()
        case "empty": delta["refusal"] = ""
        case "number": delta["refusal"] = 17
        case "object": delta["refusal"] = ["text": "Not a refusal string"]
        default: break
        }
        let finish = representation == "finish_only" ? "content_filter" : "stop"
        let chunks = [try event(delta: delta, finish: finish), Data("data: [DONE]\n\n".utf8)]
        try await withCapture([.init(chunks: chunks)]) { capture in
            let report = try await AgentDiagnosticsRawReviewer.report(capture, apiType: "OpenAI", modelID: "gpt-4o-mini")
            #expect(!report.text.contains("Explicit provider refusal comparison"))
            #expect(!report.text.contains("refusal observed:") && !report.text.contains("refusal text:"))
            #expect(report.text.contains("Direct content:\nUnchanged ordinary answer שלום🙂"))
            #expect(report.text.contains("SDK content:\nUnchanged ordinary answer שלום🙂"))
            #expect(report.text.contains("First parser-vs-SDK content mismatch byte: none."))
            #expect(report.text.contains("SDK error: none"))
            #expect(report.text.contains("This report is redacted and is not an exact raw export."))
        }
    }

    @Test func providerErrorAfterRefusalIsVisibleWithoutClaimingComparableTypedRefusals() async throws {
        let originalError = "Original provider error after refusal"
        let wireError = try JSONSerialization.data(withJSONObject: [
            "error": ["message": originalError, "type": "fixture_error", "code": "original_error", "param": NSNull()]
        ])
        let chunks = [try event(delta: ["role": "assistant", "refusal": "Observed original refusal"]),
                      Data("data: ".utf8) + wireError + Data("\n\n".utf8)]
        try await withCapture([.init(chunks: chunks)]) { capture in
            let report = try await AgentDiagnosticsRawReviewer.report(capture, apiType: "OpenAI", modelID: "gpt-4o-mini")
            #expect(report.text.contains("Direct refusal observed: true. SDK refusal observed: false."))
            #expect(report.text.contains("Parser-vs-SDK refusal text bytes equal: NOT_COMPARABLE."))
            #expect(report.text.contains("Direct refusal text:\nObserved original refusal"))
            #expect(report.text.contains("SDK refusal text:\nNOT_OBSERVED"))
            #expect(report.text.contains(originalError) && !report.text.contains("SDK error: none"))
            #expect(report.text.contains("SDK finish: NOT_OBSERVED."))
        }
    }

    @Test func refusalComparisonPrecedesLargeOriginalRequestInTheReviewPreview() async throws {
        let history = String(repeating: "ORIGINAL_SYSTEM_HISTORY ", count: 4000)
        let text = "UNIQUE_TYPED_REFUSAL"
        try await withCapture([.init(chunks: try refusalChunks(text, ending: "stop"), history: history)]) { capture in
            let report = try await AgentDiagnosticsRawReviewer.report(capture, apiType: "OpenAI", modelID: "gpt-4o-mini")
            let preview = String(report.text.prefix(65_536))
            #expect(preview.contains("Direct refusal text:\n" + text))
            #expect(preview.contains("SDK refusal text:\n" + text))
            #expect(report.text.contains(history) && report.text.count > 65_536)
            let comparison = try #require(report.text.range(of: "Explicit provider refusal comparison"))
            let request = try #require(report.text.range(of: " request:\n"))
            #expect(comparison.lowerBound < request.lowerBound)
        }
    }

    @Test func multipleOriginalAttemptsKeepRefusalTextBoundToItsOwnAttempt() async throws {
        let first = FixtureAttempt(chunks: try refusalChunks("FIRST_REFUSAL", ending: "length"))
        let second = FixtureAttempt(chunks: [
            try event(delta: ["role": "assistant", "content": "SECOND_NORMAL_ANSWER"], finish: "stop"),
            Data("data: [DONE]\n\n".utf8)
        ])
        try await withCapture([first, second]) { capture in
            let report = try await AgentDiagnosticsRawReviewer.report(capture, apiType: "OpenAI", modelID: "gpt-4o-mini")
            let firstStart = try #require(report.text.range(of: "Attempt " + first.id.uuidString))
            let secondStart = try #require(report.text.range(of: "Attempt " + second.id.uuidString))
            let firstSection = String(report.text[firstStart.lowerBound..<secondStart.lowerBound])
            let requestStart = try #require(report.text.range(of: "Attempt " + first.id.uuidString + " request:"))
            let secondSection = String(report.text[secondStart.lowerBound..<requestStart.lowerBound])
            #expect(firstSection.contains("Direct refusal text:\nFIRST_REFUSAL"))
            #expect(firstSection.contains("SDK refusal raw finish reason: length."))
            #expect(secondSection.contains("SDK content:\nSECOND_NORMAL_ANSWER"))
            #expect(!secondSection.contains("Explicit provider refusal comparison") && !secondSection.contains("FIRST_REFUSAL"))
            #expect(report.text.components(separatedBy: "Explicit provider refusal comparison").count == 2)
            #expect(capture.attempts.map(\.id) == [first.id, second.id])
        }
    }

    private struct FixtureAttempt {
        let id = UUID()
        let chunks: [Data]
        var history = "Original local diagnostic request"
        var secrets = false
    }

    private func withCapture(_ attempts: [FixtureAttempt],
                             operation: (AgentDiagnosticsRawReviewer.Capture) async throws -> Void) async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "hanlin-refusal-review-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        // Prepare every throwing input before enqueuing any original journal work.
        let requests = try attempts.map { attempt -> URLRequest in
            let endpoint = attempt.secrets ? "https://review.invalid/chat?sig=DIAGNOSTIC_URL_SECRET" : "https://review.invalid/chat"
            var request = URLRequest(url: try #require(URL(string: endpoint)))
            var body: [String: Any] = ["messages": [["role": "system", "content": attempt.history]]]
            if attempt.secrets {
                request.setValue("Bearer DIAGNOSTIC_HEADER_SECRET", forHTTPHeaderField: "Authorization")
                body["nested"] = ["api_key": "DIAGNOSTIC_BODY_SECRET"]
            }
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            return request
        }
        let base = directory.appending(path: "agent-session-refusal-review")
        let run = UUID(), key = SymmetricKey(size: .bits256)
        let journal = AgentDiagnosticsJournal(baseURL: base, runID: run, groupID: UUID(), full: true, keyProvider: { key })
        for (attempt, request) in zip(attempts, requests) {
            journal.transportObserver(.request(id: attempt.id, request: request))
            for chunk in attempt.chunks { journal.transportObserver(.bytes(id: attempt.id, data: chunk)) }
            journal.transportObserver(.end(id: attempt.id, error: nil))
        }
        // No throwing observation or file cleanup may precede this original drain.
        await journal.checkpoint(status: "failed")
        let bytes = try Data(contentsOf: URL(filePath: base.path + ".raw.enc"))
        let capture = try AgentDiagnosticsRawReviewer.decode(bytes, runID: run, key: key)
        try #require(!capture.incompleteTail && capture.attempts.map(\.id) == attempts.map(\.id))
        try await operation(capture)
    }

    private func event(delta: [String: Any], finish: String? = nil) throws -> Data {
        let payload: [String: Any] = [
            "id": "original-diagnostic-refusal", "object": "chat.completion.chunk", "created": 1,
            "model": "gpt-4o-mini",
            "choices": [["index": 0, "delta": delta, "finish_reason": finish as Any? ?? NSNull()]]
        ]
        return Data("data: ".utf8) + (try JSONSerialization.data(withJSONObject: payload)) + Data("\n\n".utf8)
    }

    private func refusalChunks(_ text: String, ending: String) throws -> [Data] {
        // Fragment by original scalars to retain decomposed and multi-scalar text.
        try text.unicodeScalars.map { try event(delta: ["refusal": String($0)]) } + endingChunks(ending)
    }

    private func endingChunks(_ ending: String) throws -> [Data] {
        if ending == "eof" { return [] }
        if ending == "done" { return [Data("data: [DONE]\n\n".utf8)] }
        return [try event(delta: [:], finish: ending), Data("data: [DONE]\n\n".utf8)]
    }
}
