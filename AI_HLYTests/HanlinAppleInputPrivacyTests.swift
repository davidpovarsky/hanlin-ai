import Foundation
import Testing
@testable import AI_Hanlin

@Suite("Apple native sensitive input diagnostics")
struct HanlinAppleInputPrivacyTests {
    @Test func pluralPDFPasswordsAreClassifiedAndNeverEchoed() throws {
        let input: [String: Any] = ["parameters": [
            "passwords": ["document-password", NSNull(), "second-password"] as [Any],
            "outputOwnerPassword": "owner-password",
            "outputUserPassword": "user-password",
            "pageNumbers": [1, 2]
        ]]
        let credentials = AgentDiagnosticsRedactor.credentials(in: input)
        #expect(credentials == ["document-password", "second-password", "owner-password", "user-password"])
        let json = AgentDiagnosticsRedactor.sanitizedJSONString(from: input)
        for credential in credentials { #expect(!json.contains(credential)) }
        let decoded = try #require(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        let parameters = try #require(decoded["parameters"] as? [String: Any])
        #expect(parameters["pageNumbers"] as? [Int] == [1, 2])
        #expect(parameters["passwords"] as? String == "<redacted>")
        let echo = AgentDiagnosticsRedactor.redactKnownCredentials(
            in: "Native response quoted document-password and owner-password", credentials: credentials) as? String
        #expect(echo == "Native response quoted <redacted> and <redacted>")
    }

    @Test func canonicalFieldClassificationIsSharedWithProtectedWorkflowStorage() {
        for field in ["passwords", "inputPasswords", "outputOwnerPassword", "output_user_password", "API-Key"] {
            #expect(AgentDiagnosticsRedactor.isSensitiveField(field))
        }
        for field in ["pageNumbers", "operationID", "passwordRequired", "isEncrypted"] {
            #expect(!AgentDiagnosticsRedactor.isSensitiveField(field))
        }
    }

    @Test func jsonEncodedNativeArgumentsRetainTheSameSensitiveClassification() {
        let wrapped: [String: Any] = [
            "arguments": ["apple.invoke", #"{"operationID":"pdf.export","parameters":{"passwords":["one","two"]}}"#]
        ]
        #expect(AgentDiagnosticsRedactor.credentials(in: wrapped) == ["one", "two"])
        let sanitized = AgentDiagnosticsRedactor.sanitizedJSONString(from: wrapped)
        #expect(!sanitized.contains("\\\"one\\\"") && !sanitized.contains("\\\"two\\\""))
    }
}
