import Foundation
import Testing
import HanlinAgentActivityCore

@Suite("Known credentials retain JSON and ordinary diagnostic bytes")
struct AgentDiagnosticsEscapedCredentialTests {
    enum EchoCredential: CaseIterable, Sendable {
        case quote, backslash, slash

        var value: String {
            switch self {
            case .quote: "SYNTHETIC_\"_QUOTE_VALUE"
            case .backslash: "SYNTHETIC_\\_BACKSLASH_VALUE"
            case .slash: "SYNTHETIC_/_SLASH_VALUE"
            }
        }
    }

    enum ScalarCredential: CaseIterable, Sendable {
        case newline, tab, supplementary

        var value: String {
            switch self {
            case .newline: "SYNTHETIC_\n_LINE_VALUE"
            case .tab: "SYNTHETIC_\t_TAB_VALUE"
            case .supplementary: "SYNTHETIC_🔑_SCALAR_VALUE"
            }
        }

        var encoded: String {
            switch self {
            case .newline: #"SYNTHETIC_\n_LINE_VALUE"#
            case .tab: #"SYNTHETIC_\t_TAB_VALUE"#
            case .supplementary: #"SYNTHETIC_\uD83D\uDD11_SCALAR_VALUE"#
            }
        }
    }

    enum UnmatchedInput: CaseIterable, Sendable {
        case formattedJSON, nestedJSON, plainText, malformedJSON

        var value: String {
            switch self {
            case .formattedJSON:
                " \t" + #"{ "ordinary" : "\u0065\u0301 🙂", "url":"https:\/\/example.invalid\/a", "count":1.00e+2, "dup":1, "dup":2 }"# + "\r\n"
            case .nestedJSON:
                #"["{ \"ordinary\" : \"\\u0065\\u0301\", \"number\" : 1.00 }", "שלום🙂"]"#
            case .plainText:
                "ordinary e\u{301} שלום🙂 \\ \" /\r\n"
            case .malformedJSON:
                #"{ "ordinary" : "kept\\value", broken }"#
            }
        }
    }

    enum ShortCredential: CaseIterable, Sendable {
        case letter, slash, quote

        var value: String {
            switch self {
            case .letter: "q"
            case .slash: "q/"
            case .quote: "q\""
            }
        }
    }

    @Test(arguments: EchoCredential.allCases)
    func escapedEchoIsMaskedThroughOriginalPersistenceOrder(kind: EchoCredential) throws {
        let secret = kind.value
        let request: [String: Any] = ["password": secret]
        let known = AgentDiagnosticsRedactor.credentials(in: request)
        #expect(known.contains(secret))
        let requestSafe = try #require(AgentDiagnosticsRedactor.sanitizeJSONObject(request) as? [String: Any])
        #expect(requestSafe["password"] as? String == "<redacted>")
        let ordinary = "ordinary content שלום🙂"
        let provider = try Self.json([
            "message": "echo \(secret) tail", "ordinary": ordinary, "count": 7, "enabled": true
        ])
        // The genuine Journal.event and Recorder.persist public call order.
        let record: [String: Any] = ["responseBody": provider, "status": 200]
        let safe = AgentDiagnosticsRedactor.redactKnownCredentials(
            in: AgentDiagnosticsRedactor.sanitizeJSONObject(record), credentials: known)
        let persisted = try Self.object(Self.json(safe))
        let body = try #require(persisted["responseBody"] as? String)
        let decoded = try Self.object(body)
        #expect(decoded["message"] as? String == "echo <redacted> tail")
        #expect(decoded["ordinary"] as? String == ordinary)
        #expect(decoded["count"] as? Int == 7)
        #expect(decoded["enabled"] as? Bool == true)
        #expect(persisted["status"] as? Int == 200)
        #expect(known == [secret], "Redaction must not modify the original credential set")
    }

    @Test(arguments: ScalarCredential.allCases)
    func escapedControlAndSupplementaryScalarsRetainJSONBoundaries(kind: ScalarCredential) throws {
        let source = #"{"message":"🙂 before "# + kind.encoded + #" after שלום","ordinary":"\u0061"}"#
        let expected = #"{"message":"🙂 before <redacted> after שלום","ordinary":"\u0061"}"#
        let safe = try Self.redact(source, credentials: [kind.value])
        #expect(Array(safe.utf8) == Array(expected.utf8))
        let decoded = try Self.object(safe)
        #expect(decoded["message"] as? String == "🙂 before <redacted> after שלום")
        #expect(decoded["ordinary"] as? String == "a")
    }

    @Test func onlyCredentialSpansChangeInFormattedJSON() throws {
        let source = " \t" + #"{ "message" : "echo \u0053YNTHETIC_\"_QUOTE_VALUE tail", "ordinary" : "\u0065\u0301", "url" : "https:\/\/example.invalid\/a", "number" : 1.00e+2, "dup":1, "dup":2 }"# + "\r\n"
        let expected = " \t" + #"{ "message" : "echo <redacted> tail", "ordinary" : "\u0065\u0301", "url" : "https:\/\/example.invalid\/a", "number" : 1.00e+2, "dup":1, "dup":2 }"# + "\r\n"
        let safe = try Self.redact(source, credentials: [EchoCredential.quote.value])
        #expect(Array(safe.utf8) == Array(expected.utf8), "Keep formatting, duplicate keys, numeric and unrelated escape spelling")
        #expect(try Self.object(safe)["message"] as? String == "echo <redacted> tail")
    }

    @Test(arguments: UnmatchedInput.allCases)
    func unmatchedInputRemainsByteExact(kind: UnmatchedInput) throws {
        let source = kind.value
        let safe = try Self.redact(source, credentials: [EchoCredential.quote.value, "", "absent"])
        #expect(Array(safe.utf8) == Array(source.utf8), "Workflow protection treats a changed value as evidence of a credential")
    }

    @Test func nestedJSONEchoRemainsValidAcrossFiveEncodedLayers() throws {
        let secret = EchoCredential.backslash.value
        var source = try Self.json(["message": "echo \(secret) tail", "ordinary": "e\u{301} שלום🙂"])
        for _ in 0..<5 {
            source = try Self.json(["payload": source, "ordinary": "https://example.invalid/a", "count": 7])
        }
        var safe = try Self.redact(source, credentials: [secret])
        for _ in 0..<5 {
            let layer = try Self.object(safe)
            #expect(layer["ordinary"] as? String == "https://example.invalid/a")
            #expect(layer["count"] as? Int == 7)
            safe = try #require(layer["payload"] as? String)
        }
        let inner = try Self.object(safe)
        #expect(inner["message"] as? String == "echo <redacted> tail")
        #expect(inner["ordinary"] as? String == "e\u{301} שלום🙂")
    }

    @Test(arguments: ShortCredential.allCases)
    func shortCredentialBoundariesUseDecodedCharacters(kind: ShortCredential) throws {
        let secret = kind.value
        let message = "\(secret) | pre\(secret)post | _\(secret)_ | שלום\(secret)word"
        let source = try Self.json(["message": message])
        let safe = try Self.redact(source, credentials: [secret])
        #expect(try Self.object(safe)["message"] as? String
            == "<redacted> | pre\(secret)post | _\(secret)_ | שלום\(secret)word")
    }

    @Test func longestKnownCredentialWinsAcrossEscapedSpelling() throws {
        let secret = EchoCredential.quote.value
        let source = try Self.json(["message": "\(secret) and SYNTHETIC"])
        let safe = try Self.redact(source, credentials: ["", "SYNTHETIC", secret])
        #expect(try Self.object(safe)["message"] as? String == "<redacted> and <redacted>")
    }

    @Test func literalCredentialThatIsJSONIsStillMaskedAsAWhole() throws {
        let secret = #"{"fixture":"SYNTHETIC_VALUE"}"#
        let source = try Self.json(["message": secret, "ordinary": "unchanged"])
        let safe = try Self.redact(source, credentials: [secret])
        #expect(try Self.object(safe)["message"] as? String == "<redacted>")
        #expect(try Self.object(safe)["ordinary"] as? String == "unchanged")
        #expect(try Self.redact(secret, credentials: [secret]) == "<redacted>")
    }

    @Test func ordinaryScalarTypesAndObjectValuesRemainIntact() throws {
        let body = #"{"message":"7 true","count":7,"enabled":true,"absent":null}"#
        let input: [String: Any] = ["body": body, "ordinary": [7, true, NSNull()] as [Any], "echo": "7"]
        let safe = try #require(AgentDiagnosticsRedactor.redactKnownCredentials(in: input, credentials: ["7", "true"]) as? [String: Any])
        let decoded = try Self.object(try #require(safe["body"] as? String))
        #expect(decoded["message"] as? String == "<redacted> <redacted>")
        #expect(decoded["count"] as? Int == 7)
        #expect(decoded["enabled"] as? Bool == true)
        #expect(decoded["absent"] is NSNull)
        #expect(safe["echo"] as? String == "<redacted>")
        let ordinary = try #require(safe["ordinary"] as? [Any])
        #expect(ordinary[0] as? Int == 7 && ordinary[1] as? Bool == true && ordinary[2] is NSNull)
    }

    @Test func quotedJSONFragmentRetainsItsOriginalOuterBytes() throws {
        let source = " \t" + #""echo SYNTHETIC_\/_SLASH_VALUE tail""# + "\r\n"
        let expected = " \t" + #""echo <redacted> tail""# + "\r\n"
        let safe = try Self.redact(source, credentials: [EchoCredential.slash.value])
        #expect(Array(safe.utf8) == Array(expected.utf8))
        #expect(try JSONSerialization.jsonObject(with: Data(safe.utf8), options: [.fragmentsAllowed]) as? String == "echo <redacted> tail")
    }

    @Test func malformedJSONKeepsTheOriginalLiteralReplacementPath() throws {
        let secret = EchoCredential.quote.value
        let source = "invalid { echo \(secret) tail \\ unchanged"
        #expect(try Self.redact(source, credentials: [secret]) == "invalid { echo <redacted> tail \\ unchanged")
    }

    private static func redact(_ text: String, credentials: Set<String>) throws -> String {
        try #require(AgentDiagnosticsRedactor.redactKnownCredentials(in: text, credentials: credentials) as? String)
    }

    private static func json(_ value: Any) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]), as: UTF8.self)
    }

    private static func object(_ text: String) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
    }
}
