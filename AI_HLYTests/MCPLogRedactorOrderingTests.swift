import Testing
@testable import AI_Hanlin

@MainActor
@Suite("MCP log redaction ordering")
struct MCPLogRedactorOrderingTests {
    @Test func masksBearerCredentialsBeforeGenericHeaderKeys() {
        let credential = "MCP_ORDERING_FIXTURE_VALUE_123"
        let messages = [
            "before Authorization: Bearer \(credential); after",
            "before authorization=bEaReR \(credential); after",
            "before Bearer \(credential); after",
            "before token=\(credential); after"
        ]

        for message in messages {
            let redacted = MCPLogRedactor.redact(message)

            #expect(!redacted.contains(credential))
            #expect(redacted.contains("<redacted>"))
            #expect(redacted.hasPrefix("before "))
            #expect(redacted.hasSuffix("; after"))
        }
    }
}
