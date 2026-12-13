import CryptoKit
import Foundation
import Testing
@testable import AI_Hanlin

/// Synthetic credentials only. These cases use the original app recorder and
/// reopen its JSON/TXT files; they do not replace persistence or the journal.
@MainActor
@Suite("Request credentials in original recorder files", .serialized)
struct AgentDiagnosticsKnownCredentialRecorderTests {
    private let ordinary = "ordinary conversation שלום🙂"

    @Test(arguments: ["body-field", "nested-json", "body-url", "url-password"])
    func preparedRequestCredentialsCannotReappearInPersistedText(source: String) async throws {
        let secret = "recorderFixtureOpaqueValue"
        let extra: [String: Any]
        switch source {
        case "body-field":
            extra = ["api_key": secret]
        case "nested-json":
            let nested = try JSONSerialization.data(withJSONObject: ["credentials": ["password": secret]])
            extra = ["tool_arguments": String(decoding: nested, as: UTF8.self)]
        case "body-url":
            extra = ["attachment": "https://recorder-fixture.invalid/data?key=\(secret)&part=ordinary"]
        case "url-password":
            extra = ["attachment": "https://fixture-user:\(secret)@recorder-fixture.invalid/data"]
        default:
            throw FixtureError.unknownCase
        }
        let body = try requestBody(extra)
        let result = try await capture { recorder in
            // There need not yet be an effective transport request. The real
            // beginRound entry point persists the prepared body immediately.
            let round = await recorder.beginRound(index: 1, trigger: "initialUserRequest", requestData: body)
            await recordEcho(secret, recorder: recorder, round: round)
        }

        try expectEchoWasMasked(result, secret: secret)
        let round = try #require(result.session.rounds.first)
        let request = try #require(round.request.sanitizedJSON)
        #expect(!request.contains(secret))
        #expect(request.contains("ordinary conversation"))
    }

    @Test(arguments: ["lowercase-bearer", "mixed-case-bearer", "access-token",
                      "cookie", "header-url", "legacy-authorization-substring", "effective-body", "short-header"])
    func effectiveRequestsMaskEchoesAndRetainOriginalProtection(source: String) async throws {
        let secret = source == "short-header" ? "q9" : "effectiveFixtureOpaqueValue"
        let headers: [String: String]
        switch source {
        case "lowercase-bearer":
            headers = ["Authorization": "bearer " + secret]
        case "mixed-case-bearer":
            headers = ["Authorization": "bEaReR  " + secret]
        case "access-token":
            headers = ["X-Access-Token": secret]
        case "cookie":
            headers = ["Cookie": "sid=\(secret); Path=/; SameSite=Lax"]
        case "header-url":
            headers = ["Referer": "https://recorder-fixture.invalid/data?credential=\(secret)&part=ordinary"]
        case "effective-body":
            headers = [:]
        case "short-header":
            headers = ["X-API-Key": secret]
        case "legacy-authorization-substring":
            // The original recorder deliberately covered this broader header
            // spelling. Shared discovery must add to, not narrow, that coverage.
            headers = ["X-Authorization-Trace": secret]
        default:
            throw FixtureError.unknownCase
        }
        let preparedBody = try requestBody()
        let body = try requestBody(source == "effective-body" ? ["api_key": secret] : [:])
        let result = try await capture { recorder in
            let round = await recorder.beginRound(index: 1, trigger: "initialUserRequest", requestData: preparedBody)
            await recorder.recordModelRequest(roundID: round, requestData: body, httpHeaders: headers)
            await recordEcho(secret, recorder: recorder, round: round)
        }

        try expectEchoWasMasked(result, secret: secret)
        let round = try #require(result.session.rounds.first)
        let storedHeaders = try #require(round.request.sanitizedHeaders)
        #expect(Set(storedHeaders.keys) == Set(headers.keys))
        #expect(storedHeaders.values.allSatisfy { !$0.contains(secret) })
    }

    @Test(arguments: ["short", "overlapping"])
    func shortAndOverlappingValuesKeepTheSharedBoundaryMeaning(kind: String) async throws {
        let extra: [String: Any]
        let reply: String
        let expected: String
        switch kind {
        case "short":
            extra = ["token": "q9"]
            reply = "visible q9 / xq9 / q9x / \(ordinary)"
            expected = "visible <redacted> / xq9 / q9x / \(ordinary)"
        case "overlapping":
            extra = ["credentials": ["token": "opaqueFixture", "password": "opaqueFixtureSuffix"]]
            reply = "visible opaqueFixtureSuffix / opaqueFixture / \(ordinary)"
            expected = "visible <redacted> / <redacted> / \(ordinary)"
        default:
            throw FixtureError.unknownCase
        }
        let body = try requestBody(extra)
        let result = try await capture { recorder in
            let round = await recorder.beginRound(index: 1, trigger: "initialUserRequest", requestData: body)
            await recorder.recordStreamEvent(roundID: round, visibleContent: reply,
                visibleReasoningSummary: reply)
            await recorder.finishRound(roundID: round, finishReason: "stop", usage: nil)
        }

        let round = try #require(result.session.rounds.first)
        #expect(round.response.visibleContent == expected)
        #expect(round.response.visibleReasoningSummary == expected)
        #expect(result.readable.contains(expected))
        #expect(result.session.isComplete && result.session.status == "completed")
    }

    @Test
    func laterRequestsKeepEarlierCredentialsAcrossTheOriginalRounds() async throws {
        let first = "firstPreparedFixtureValue"
        let effective = "effectiveHeaderFixtureValue"
        let second = "secondPreparedFixtureValue"
        let firstBody = try requestBody(["client_secret": first])
        let secondBody = try requestBody(["credential": second])
        let result = try await capture { recorder in
            let one = await recorder.beginRound(index: 1, trigger: "initialUserRequest", requestData: firstBody)
            await recorder.recordModelRequest(roundID: one, requestData: firstBody,
                httpHeaders: ["Cookie": "sid=\(effective)"])
            await recorder.recordStreamEvent(roundID: one, visibleContent: "\(first) / \(effective)",
                visibleReasoningSummary: nil)
            await recorder.finishRound(roundID: one, finishReason: "tool_calls", usage: nil)
            let two = await recorder.beginRound(index: 2, trigger: "toolResult", requestData: secondBody)
            await recorder.recordStreamEvent(roundID: two, visibleContent: "\(first) / \(effective) / \(second)",
                visibleReasoningSummary: ordinary)
            await recorder.finishRound(roundID: two, finishReason: "stop", usage: nil)
        }

        #expect(result.session.rounds.count == 2)
        #expect(result.session.rounds.map(\.index) == [1, 2])
        #expect(result.session.rounds.first?.response.visibleContent == "<redacted> / <redacted>")
        #expect(result.session.rounds.last?.response.visibleContent == "<redacted> / <redacted> / <redacted>")
        #expect(result.session.rounds.last?.response.visibleReasoningSummary == ordinary)
        for secret in [first, effective, second] {
            #expect(!result.json.contains(secret))
            #expect(!result.readable.contains(secret))
        }
    }

    @Test(arguments: ["prepared-body", "effective-header"])
    func metadataOnlyMasksKnownErrorsWithoutPersistingConversation(source: String) async throws {
        let secret = "metadataFixtureOpaqueValue"
        let body = try requestBody(source == "prepared-body" ? ["password": secret] : [:])
        let result = try await capture(level: .metadataOnly) { recorder in
            let round = await recorder.beginRound(index: 1, trigger: "initialUserRequest", requestData: body)
            if source == "effective-header" {
                await recorder.recordModelRequest(roundID: round, requestData: body,
                    httpHeaders: ["X-Access-Token": secret])
            }
            await recordEcho(secret, recorder: recorder, round: round)
        }

        let round = try #require(result.session.rounds.first)
        #expect(result.session.level == .metadataOnly)
        #expect(round.request.sanitizedJSON == nil)
        #expect(round.response.visibleContent == nil)
        #expect(round.response.visibleReasoningSummary == nil)
        #expect(round.response.error == "round failed <redacted>")
        #expect(result.session.error == "run failed <redacted>")
        #expect(result.session.status == "failed" && result.session.isComplete)
        #expect(!result.json.contains(secret))
        #expect(!result.readable.contains(secret))
        #expect(!result.json.contains(ordinary))
        #expect(!result.readable.contains(ordinary))
    }

    @Test
    func exactTransportBytesAndTheTerminalRecorderRemainUnchanged() async throws {
        let secret = "rawBodyFixtureOpaqueValue"
        let body = try requestBody(["api_key": secret])
        var request = URLRequest(url: URL(string: "https://recorder-fixture.invalid/v1/chat/completions")!)
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue("Bearer rawHeaderFixtureOpaqueValue", forHTTPHeaderField: "Authorization")
        let requestHeaders = request.allHTTPHeaderFields ?? [:]
        let reply = "visible \(secret) / \(ordinary)"
        let event = try JSONSerialization.data(withJSONObject: ["choices": [["delta": ["content": reply]]]])
        let wire = Data("data: ".utf8) + event + Data("\n\ndata: [DONE]\n\n".utf8)
        let attempt = UUID()
        let result = try await capture { recorder in
            let round = await recorder.beginRound(index: 1, trigger: "initialUserRequest", requestData: body)
            await recorder.recordModelRequest(roundID: round, requestData: body, httpHeaders: requestHeaders)
            recorder.journal.transportObserver(.request(id: attempt, request: request))
            recorder.journal.transportObserver(.bytes(id: attempt, data: wire))
            recorder.journal.transportObserver(.end(id: attempt, error: nil))
            await recorder.recordStreamEvent(roundID: round, visibleContent: reply, visibleReasoningSummary: nil)
            await recorder.finishRound(roundID: round, finishReason: "stop", usage: nil)
            await recorder.complete(status: "completed")
            let files = await recorder.fileURLs()
            let terminalJSON = try Data(contentsOf: files.json)
            let terminalText = try Data(contentsOf: files.text)
            let late = try requestBody(["password": "lateFixtureMustNotMutateTerminal"])
            _ = await recorder.beginRound(index: 2, trigger: "late", requestData: late)
            await recorder.recordModelRequest(roundID: round, requestData: late,
                httpHeaders: ["Cookie": "late=lateFixtureMustNotMutateTerminal"])
            await recorder.recordStreamEvent(roundID: round, visibleContent: "late", visibleReasoningSummary: "late")
            await recorder.finishRound(roundID: round, finishReason: "error", usage: nil, error: "late")
            await recorder.complete(status: "failed", error: "late")
            let afterJSON = try Data(contentsOf: files.json)
            let afterText = try Data(contentsOf: files.text)
            #expect(afterJSON == terminalJSON)
            #expect(afterText == terminalText)
        }

        #expect(result.session.rounds.count == 1)
        #expect(result.session.status == "completed" && result.session.isComplete)
        #expect(result.session.rounds.first?.response.visibleContent == "visible <redacted> / \(ordinary)")
        let encrypted = try #require(result.encryptedRaw)
        let key = try AgentDiagnosticsJournal.existingDeviceKey()
        let raw = try AgentDiagnosticsRawReviewer.decode(encrypted, runID: result.runID, key: key)
        #expect(raw.attempts.count == 1)
        let rawAttempt = try #require(raw.attempts.first)
        #expect(rawAttempt.id == attempt)
        let rawRequest = try #require(rawAttempt.request)
        let requestObject = try JSONSerialization.jsonObject(with: rawRequest)
        let requestFields = try #require(requestObject as? [String: Any])
        #expect(requestFields["headers"] as? [String: String] == requestHeaders)
        #expect(requestFields["url"] as? String == request.url?.absoluteString)
        #expect(requestFields["method"] as? String == "POST")
        let encodedBody = try #require(requestFields["bodyBase64"] as? String)
        #expect(Data(base64Encoded: encodedBody) == body)
        #expect(rawAttempt.chunks.reduce(into: Data()) { $0.append($1) } == wire)
        #expect(!result.json.contains(secret))
        #expect(!result.readable.contains(secret))
    }

    @Test
    func ordinaryContentAndAnotherRunDoNotInheritCredentialLabels() async throws {
        let secret = "isolatedFixtureOpaqueValue"
        let firstBody = try requestBody(["password": secret])
        let first = try await capture { recorder in
            let round = await recorder.beginRound(index: 1, trigger: "initialUserRequest", requestData: firstBody)
            await recorder.recordStreamEvent(roundID: round, visibleContent: secret, visibleReasoningSummary: nil)
            await recorder.finishRound(roundID: round, finishReason: "stop", usage: nil)
        }
        #expect(first.session.rounds.first?.response.visibleContent == "<redacted>")
        let publicURL = "https://recorder-fixture.invalid/reference?page=reader&section=overview"
        let secondBody = try requestBody(["description": secret, "documentation": publicURL])
        let reply = "\(secret) / reader overview / \(ordinary)"
        let second = try await capture { recorder in
            let round = await recorder.beginRound(index: 1, trigger: "initialUserRequest", requestData: secondBody)
            await recorder.recordModelRequest(roundID: round, requestData: secondBody,
                httpHeaders: ["X-Trace": secret])
            await recorder.recordStreamEvent(roundID: round, visibleContent: reply, visibleReasoningSummary: ordinary)
            await recorder.finishRound(roundID: round, finishReason: "stop", usage: nil)
        }

        #expect(first.runID != second.runID)
        let round = try #require(second.session.rounds.first)
        #expect(round.response.visibleContent == reply)
        #expect(round.response.visibleReasoningSummary == ordinary)
        #expect(round.request.sanitizedHeaders?["X-Trace"] == secret)
        #expect(second.readable.contains(reply))
        let requestText = try #require(round.request.sanitizedJSON)
        let storedRequestObject = try JSONSerialization.jsonObject(with: Data(requestText.utf8))
        let storedRequest = try #require(storedRequestObject as? [String: Any])
        #expect(storedRequest["description"] as? String == secret)
        #expect(storedRequest["documentation"] as? String == publicURL)
    }

    private enum FixtureError: Error { case unknownCase }

    private struct Capture {
        let runID: UUID
        let session: AgentDiagnosticsSession
        let json: String
        let readable: String
        let encryptedRaw: Data?
    }

    private func requestBody(_ extra: [String: Any] = [:]) throws -> Data {
        var object: [String: Any] = [
            "model": "recorder-credential-fixture",
            "stream": true,
            "messages": [["role": "user", "content": ordinary]]
        ]
        for (name, value) in extra { object[name] = value }
        return try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    }

    private func recordEcho(_ secret: String, recorder: AgentDiagnosticsRecorder, round: UUID) async {
        await recorder.recordStreamEvent(roundID: round, visibleContent: "reply \(secret) / \(ordinary)",
            visibleReasoningSummary: "reasoning \(secret) / \(ordinary)")
        await recorder.finishRound(roundID: round, finishReason: "error", usage: nil,
            error: "round failed \(secret)")
        await recorder.complete(status: "failed", error: "run failed \(secret)")
    }

    private func expectEchoWasMasked(_ result: Capture, secret: String) throws {
        let round = try #require(result.session.rounds.first)
        #expect(round.response.visibleContent == "reply <redacted> / \(ordinary)")
        #expect(round.response.visibleReasoningSummary == "reasoning <redacted> / \(ordinary)")
        #expect(round.response.error == "round failed <redacted>")
        #expect(result.session.error == "run failed <redacted>")
        #expect(result.session.status == "failed" && result.session.isComplete)
        #expect(result.readable.contains("reply <redacted> / \(ordinary)"))
        #expect(result.readable.contains("reasoning <redacted> / \(ordinary)"))
        #expect(!result.json.contains(secret))
        #expect(!result.readable.contains(secret))
    }

    private func capture(
        level: AgentDiagnosticsLevel = .fullLocalDebug,
        _ operation: @MainActor (AgentDiagnosticsRecorder) async throws -> Void
    ) async throws -> Capture {
        let defaults = UserDefaults.standard
        let keys = [
            AgentDiagnosticsConfiguration.levelKey,
            AgentDiagnosticsConfiguration.retentionKey,
            AgentDiagnosticsConfiguration.automaticCaptureMigrationKey,
            AgentDiagnosticsConfiguration.automaticRetentionMigrationKey
        ]
        let saved = keys.map { ($0, defaults.object(forKey: $0)) }
        defer {
            for (key, value) in saved {
                if let value { defaults.set(value, forKey: key) }
                else { defaults.removeObject(forKey: key) }
            }
        }
        defaults.set(true, forKey: AgentDiagnosticsConfiguration.automaticCaptureMigrationKey)
        defaults.set(true, forKey: AgentDiagnosticsConfiguration.automaticRetentionMigrationKey)
        defaults.set(level.rawValue, forKey: AgentDiagnosticsConfiguration.levelKey)
        // The fixture must never let an existing user retention choice remove
        // another run while creating its uniquely named original recorder.
        defaults.set(0, forKey: AgentDiagnosticsConfiguration.retentionKey)
        let runID = UUID()
        let started = await AgentDiagnosticsRecorder.start(runID: runID, groupID: UUID(),
            providerID: "fixture", modelID: "recorder-credential-fixture")
        let recorder = try #require(started)
        let files = await recorder.fileURLs()
        defer { AgentDiagnosticsRecorder.deleteSessionFiles(jsonURL: files.json) }
        do {
            try await operation(recorder)
            await recorder.complete(status: "completed")
            let jsonData = try Data(contentsOf: files.json)
            let session = try AgentDiagnosticsSession.decodeStoredFile(jsonData)
            let readable = try String(contentsOf: files.text, encoding: .utf8)
            let rawURL = URL(filePath: files.json.deletingPathExtension().path + ".raw.enc")
            let raw = FileManager.default.fileExists(atPath: rawURL.path) ? try Data(contentsOf: rawURL) : nil
            return Capture(runID: runID, session: session, json: String(decoding: jsonData, as: UTF8.self),
                readable: readable, encryptedRaw: raw)
        } catch {
            await recorder.complete(status: "failed")
            throw error
        }
    }
}
