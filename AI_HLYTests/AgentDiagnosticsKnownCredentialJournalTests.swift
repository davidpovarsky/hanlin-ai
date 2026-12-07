import CryptoKit
import Foundation
import HanlinChatCore
import Testing
#if canImport(HanlinChatDiagnosticsProof)
@testable import HanlinChatDiagnosticsProof
#else
@testable import AI_Hanlin
#endif

/// Synthetic credentials only. These cases exercise the original queued journal,
/// readable files and authenticated raw frames; they perform no network request.
@Suite("Known request credentials in automatic diagnostics")
struct AgentDiagnosticsKnownCredentialJournalTests {
    @Test(arguments: [
        "body", "nested-json", "cookie", "signed-url", "url-password",
        "lowercase-bearer", "mixedcase-bearer", "api-key"
    ])
    func requestCredentialsCannotReappearAsOrdinaryProviderText(source: String) async throws {
        let secret = "JOURNAL_FIXTURE_CREDENTIAL_42_B7"
        var request = URLRequest(url: URL(string: "https://journal.invalid/v1/chat")!)
        request.httpMethod = "POST"
        var body: [String: Any] = [
            "messages": [["role": "user", "content": "ordinary prompt שלום 🙂"]],
            "inputTokens": 42
        ]
        switch source {
        case "body":
            body["configuration"] = ["password": secret]
        case "nested-json":
            let nested = try JSONSerialization.data(withJSONObject: ["apiKey": secret])
            body["arguments"] = String(decoding: nested, as: UTF8.self)
        case "cookie":
            request.setValue("session=" + secret + "; theme=fixture", forHTTPHeaderField: "Cookie")
        case "signed-url":
            request.url = URL(string: "https://journal.invalid/v1/chat?X-Amz-Signature=" + secret + "&view=plain")!
        case "url-password":
            var url = URLComponents(string: "https://journal.invalid/v1/chat")!
            url.user = "fixture-user"
            url.password = secret
            request.url = try #require(url.url)
        case "lowercase-bearer":
            request.setValue("bearer " + secret, forHTTPHeaderField: "Authorization")
        case "mixedcase-bearer":
            request.setValue("bEaReR  " + secret, forHTTPHeaderField: "Authorization")
        case "api-key":
            request.setValue(secret, forHTTPHeaderField: "X-Api-Key")
        default:
            Issue.record("Unexpected synthetic credential source")
            return
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
        let reply = "Echoed " + secret + "; ordinary שָׁלוֹם 🙂 e\u{301}"
        let capture = try await self.capture([Exchange(request: request, reply: reply)])
        let expected = "Echoed <redacted>; ordinary שָׁלוֹם 🙂 e\u{301}"

        #expect(capture.snapshots.count == 2)
        #expect(capture.snapshots.values.allSatisfy { $0 == expected })
        #expect(!capture.readableEvents.contains(secret))
        #expect(capture.readableEvents.contains("ordinary prompt"))
        #expect(capture.manifest["truncated"] as? Bool == false)
        #expect(capture.manifest["droppedByteCount"] as? Int == 0)
        try expectRawExchange(capture, request: request, reply: reply, index: 0)
    }

    @Test(arguments: ["completed", "failed", "cancelled"])
    func terminalSnapshotsUseTheSharedShortAndOverlappingCredentialRules(status: String) async throws {
        let short = "Z9"
        let prefix = "JOURNAL_FIXTURE_OVERLAP"
        let longer = prefix + "_TAIL"
        var request = URLRequest(url: URL(string: "https://journal.invalid/v1/chat")!)
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "passwords": [prefix, longer], "auth_token": short,
            "messages": [["role": "user", "content": "ordinary retained prompt"]]
        ], options: [.sortedKeys])
        let reply = longer + " / " + prefix + " / Z9 / AZ9B / Z9_suffix / ordinary"
        let capture = try await self.capture([Exchange(request: request, reply: reply)],
            terminalStatus: status, terminalError: "transport echoed " + longer + " Z9")
        let expected = "<redacted> / <redacted> / <redacted> / AZ9B / Z9_suffix / ordinary"

        #expect(capture.snapshots.count == 2)
        #expect(capture.snapshots.values.allSatisfy { $0 == expected })
        let end = try #require(capture.events.first { $0["stage"] as? String == "transport.end" })
        #expect(end["error"] as? String == "transport echoed <redacted> <redacted>")
        #expect(capture.manifest["status"] as? String == status)
        #expect(capture.manifest["truncated"] as? Bool == false)
        try expectRawExchange(capture, request: request, reply: reply, index: 0)
    }

    @Test
    func ordinaryConversationAndNonsecretURLFieldsRemainExact() async throws {
        let ordinary = "ordinary private conversation שָׁלוֹם 🙂 e\u{301}; tokenizer passwordless"
        var request = URLRequest(url: URL(string: "https://journal.invalid/v1/chat?chapter=2&view=plain")!)
        request.httpMethod = "POST"
        request.setValue("ordinary", forHTTPHeaderField: "X-Fixture-Label")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "messages": [["role": "user", "content": ordinary]],
            "inputTokens": 42, "outputTokens": 17
        ], options: [.sortedKeys])
        let capture = try await self.capture([Exchange(request: request, reply: ordinary)])

        #expect(capture.snapshots.count == 2)
        #expect(capture.snapshots.values.allSatisfy { $0 == ordinary })
        let event = try #require(capture.events.first { $0["stage"] as? String == "transport.request" })
        #expect(event["url"] as? String == request.url?.absoluteString)
        let body = try #require(event["body"] as? [String: Any])
        let messages = try #require(body["messages"] as? [[String: Any]])
        #expect(messages.first?["content"] as? String == ordinary)
        #expect(body["inputTokens"] as? Int == 42)
        #expect(body["outputTokens"] as? Int == 17)
        #expect(capture.manifest["captureError"] as? String == "")
        try expectRawExchange(capture, request: request, reply: ordinary, index: 0)
    }

    @Test
    func metadataOnlyKeepsItsOptOutWhileMaskingKnownCredentialsInErrors() async throws {
        let secret = "JOURNAL_METADATA_ONLY_FIXTURE"
        var request = URLRequest(url: URL(string: "https://journal.invalid/v1/chat")!)
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "password": secret, "messages": [["role": "user", "content": "ordinary private text"]]
        ], options: [.sortedKeys])
        let capture = try await self.capture([Exchange(request: request, reply: secret)],
            terminalStatus: "failed", terminalError: "network echoed " + secret, full: false)

        #expect(capture.rawFile == nil)
        #expect(capture.snapshotFile == nil)
        #expect(capture.snapshots.isEmpty)
        #expect(capture.manifest["encryptedRaw"] as? Bool == false)
        #expect(capture.manifest["captureError"] as? String == "")
        #expect(!capture.readableEvents.contains(secret))
        #expect(!capture.readableEvents.contains("ordinary private text"))
        let requestEvent = try #require(capture.events.first { $0["stage"] as? String == "transport.request" })
        #expect((requestEvent["body"] as? [String: Any])?.isEmpty == true)
        let end = try #require(capture.events.first { $0["stage"] as? String == "transport.end" })
        #expect(end["error"] as? String == "network echoed <redacted>")
    }

    @Test
    func laterRequestRetainsEarlierKnownCredentialsWithoutChangingRawAttempts() async throws {
        let firstSecret = "JOURNAL_FIRST_REQUEST_FIXTURE"
        let secondSecret = "JOURNAL_SECOND_REQUEST_FIXTURE"
        var first = URLRequest(url: URL(string: "https://journal.invalid/first")!)
        first.httpMethod = "POST"
        first.httpBody = try JSONSerialization.data(withJSONObject: ["client_secret": firstSecret], options: [.sortedKeys])
        var second = URLRequest(url: URL(string: "https://journal.invalid/second")!)
        second.httpMethod = "POST"
        second.setValue("session=" + secondSecret, forHTTPHeaderField: "Cookie")
        second.httpBody = try JSONSerialization.data(withJSONObject: ["content": "second ordinary request"], options: [.sortedKeys])
        let firstReply = "first " + firstSecret + " ordinary"
        let secondReply = "prior " + firstSecret + "; current " + secondSecret + " ordinary"
        let capture = try await self.capture([
            Exchange(request: first, reply: firstReply),
            Exchange(request: second, reply: secondReply)
        ])

        #expect(capture.snapshots.count == 4)
        #expect(capture.snapshots.values.filter { $0 == "first <redacted> ordinary" }.count == 2)
        #expect(capture.snapshots.values.filter { $0 == "prior <redacted>; current <redacted> ordinary" }.count == 2)
        #expect(!capture.readableEvents.contains(firstSecret))
        #expect(!capture.readableEvents.contains(secondSecret))
        try expectRawExchange(capture, request: first, reply: firstReply, index: 0)
        try expectRawExchange(capture, request: second, reply: secondReply, index: 1)
    }

    private struct Exchange {
        let request: URLRequest
        let reply: String
    }

    private struct RawRecord {
        let requestID: UUID
        let kind: String
        let plaintext: Data
    }

    private struct Capture {
        let requestIDs: [UUID]
        let wires: [Data]
        let readableEvents: String
        let events: [[String: Any]]
        let snapshots: [String: String]
        let manifest: [String: Any]
        let records: [RawRecord]
        let rawFile: Data?
        let snapshotFile: Data?
    }

    private func capture(_ exchanges: [Exchange], terminalStatus: String = "completed",
                         terminalError: String? = nil, full: Bool = true) async throws -> Capture {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "hanlin-known-credentials-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let base = directory.appending(path: "agent-session-fixture")
        let key = SymmetricKey(data: Data(repeating: 0x27, count: 32))
        let journal = AgentDiagnosticsJournal(baseURL: base, runID: UUID(), groupID: UUID(),
            full: full, keyProvider: { key })
        var requestIDs: [UUID] = []
        var wires: [Data] = []
        for exchange in exchanges {
            let id = UUID()
            requestIDs.append(id)
            journal.setRound(id)
            journal.transportObserver(.request(id: id, request: exchange.request))
            let body = try JSONSerialization.data(withJSONObject: [
                "choices": [["delta": ["content": exchange.reply]]]
            ], options: [.sortedKeys])
            let wire = Data("data: ".utf8) + body + Data("\n\ndata: [DONE]\n\n".utf8)
            wires.append(wire)
            journal.transportObserver(.bytes(id: id, data: wire))
            journal.stage("consumer.content", round: id, text: exchange.reply)
            journal.transportObserver(.end(id: id, error: terminalError))
        }
        await journal.checkpoint(status: terminalStatus)
        let eventsData = try Data(contentsOf: URL(filePath: base.path + "-stage-events.jsonl"))
        let readable = String(decoding: eventsData, as: UTF8.self)
        let events = try readable.split(separator: "\n").map { line in
            try #require(try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])
        }
        let snapshotURL = URL(filePath: base.path + "-stage-snapshots.json")
        let snapshotData = FileManager.default.fileExists(atPath: snapshotURL.path) ? try Data(contentsOf: snapshotURL) : nil
        let snapshots: [String: String]
        if let snapshotData {
            snapshots = try #require(try JSONSerialization.jsonObject(with: snapshotData) as? [String: String])
        } else { snapshots = [:] }
        let manifestData = try Data(contentsOf: URL(filePath: base.path + "-manifest.json"))
        let manifest = try #require(try JSONSerialization.jsonObject(with: manifestData) as? [String: Any])
        let rawURL = URL(filePath: base.path + ".raw.enc")
        let rawData = FileManager.default.fileExists(atPath: rawURL.path) ? try Data(contentsOf: rawURL) : nil
        var records: [RawRecord] = []
        if let rawData {
            for line in rawData.split(separator: 0x0A) {
                let object = try #require(try JSONSerialization.jsonObject(with: Data(line)) as? [String: Any])
                let aad = try #require(object["aad"] as? String)
                let fields = aad.split(separator: "|", omittingEmptySubsequences: false)
                #expect(fields.count == 4)
                let requestID = try #require(fields.count == 4 ? UUID(uuidString: String(fields[1])) : nil)
                let encoded = try #require(object["combined"] as? String)
                let combined = try #require(Data(base64Encoded: encoded))
                let box = try AES.GCM.SealedBox(combined: combined)
                let plaintext = try AES.GCM.open(box, using: key, authenticating: Data(aad.utf8))
                #expect(object["byteCount"] as? Int == plaintext.count)
                #expect(object["sha256"] as? String == SHA256.hash(data: plaintext).map { String(format: "%02x", $0) }.joined())
                records.append(RawRecord(requestID: requestID, kind: String(fields[3]), plaintext: plaintext))
            }
            #expect(manifest["rawFileSHA256"] as? String == SHA256.hash(data: rawData).map { String(format: "%02x", $0) }.joined())
        }
        return Capture(requestIDs: requestIDs, wires: wires, readableEvents: readable, events: events,
            snapshots: snapshots, manifest: manifest, records: records, rawFile: rawData, snapshotFile: snapshotData)
    }

    private func expectRawExchange(_ capture: Capture, request: URLRequest, reply: String, index: Int) throws {
        let requestID = capture.requestIDs[index]
        let requests = capture.records.filter { $0.requestID == requestID && $0.kind == "request" }
        #expect(requests.count == 1)
        let requestRecord = try #require(requests.first)
        let raw = try #require(try JSONSerialization.jsonObject(with: requestRecord.plaintext) as? [String: Any])
        let bodyBase64 = try #require(raw["bodyBase64"] as? String)
        #expect(Data(base64Encoded: bodyBase64) == (request.httpBody ?? Data()))
        #expect(raw["url"] as? String == request.url?.absoluteString)
        #expect(raw["headers"] as? [String: String] == (request.allHTTPHeaderFields ?? [:]))
        #expect(raw["method"] as? String == request.httpMethod)
        let chunks = capture.records.filter { $0.requestID == requestID && $0.kind == "response_chunk" }
        #expect(chunks.reduce(into: Data()) { $0.append($1.plaintext) } == capture.wires[index])
        let stages = capture.records.filter { $0.requestID == requestID && $0.kind == "stage_consumer.content" }
        #expect(stages.count == 1)
        #expect(stages.first?.plaintext == Data(reply.utf8))
    }
}
