import Foundation
import Testing
import HanlinPlatformContracts
@testable import HanlinScriptDeviceServices

@Suite("Original MessageUI Host projection")
struct HanlinAppleMessageComposeHostBindingTests {
    @Test(arguments: ["message_compose.prepare_mail", "message_compose.prepare_message"])
    func nativeRequestPreservesRecipientAndContent(operationID: String) throws {
        let request = try HanlinAppleMessageComposeHostRequest.decode(operationID: operationID,
            parametersJSON: #"{"recipients":["דוגמה@example.test"],"subject":"","body":"שלום\nWorld"}"#)
        #expect(request.operation.operationID == operationID)
        #expect(request.recipients == ["דוגמה@example.test"])
        #expect(request.subject == "")
        #expect(request.body == "שלום\nWorld")
        #expect(request.isHTML == nil)
    }

    @Test(arguments: [
        ("message_compose.send", "{}"),
        ("mail.prepare_mail", "{}"),
        ("message_compose.prepare_mail", #"{"operation":"prepare_message"}"#),
        ("message_compose.prepare_message", #"{"isHTML":true}"#),
        ("message_compose.capabilities", #"{"body":"must not prepare"}"#),
        ("message_compose.prepare_mail", #"{"body":null}"#)
    ])
    func incompatibleOperationsCannotEnterTheNativeChannel(operationID: String, json: String) {
        #expect(throws: (any Error).self) {
            try HanlinAppleMessageComposeHostRequest.decode(operationID: operationID, parametersJSON: json)
        }
    }

    @Test(arguments: ["path", "inputAttachments", "canPresentUI", "userGesture"])
    func modelJSONCannotCarryResourceOrPresentationAuthority(key: String) throws {
        let value: HanlinJSONValue = .object([key: .string("not-authority")])
        let json = String(decoding: try value.canonicalJSONData(limits: .unbounded), as: UTF8.self)
        #expect(throws: (any Error).self) {
            try HanlinAppleMessageComposeHostRequest.decode(operationID: "message_compose.prepare_mail", parametersJSON: json)
        }
    }

    @Test func metadataRetainsIndexButDoesNotBecomeAFileGrant() throws {
        let json = #"{"attachments":[{"inputIndex":0,"fileName":"report.pdf","typeIdentifier":"com.adobe.pdf","mimeType":"application/pdf"}]}"#
        let request = try HanlinAppleMessageComposeHostRequest.decode(
            operationID: "message_compose.prepare_mail", parametersJSON: json)
        let attachment = try #require(request.attachments?.first)
        #expect(attachment.inputIndex == 0)
        #expect(attachment.fileName == "report.pdf")
        #expect(request.attachments?.count == 1)
        #expect(throws: (any Error).self) {
            try HanlinAppleMessageComposeHostRequest.decode(operationID: "message_compose.prepare_mail",
                parametersJSON: #"{"attachments":[{"inputIndex":0,"fileName":"report.pdf","typeIdentifier":"com.adobe.pdf","url":"file:///private/data"}]}"#)
        }
    }

    @Test func oversizedUTF8IsRejectedBeforeParsing() {
        let json = String(repeating: "א", count: HanlinAppleMessageComposeRequest.maximumWireBytes / 2 + 1)
        #expect(json.count < HanlinAppleMessageComposeRequest.maximumWireBytes)
        do {
            _ = try HanlinAppleMessageComposeHostRequest.decode(operationID: "message_compose.prepare_mail",
                parametersJSON: json)
            Issue.record("Oversized malformed input must not reach JSON parsing.")
        } catch let HanlinAppleMessageComposeError.invalidRequest(reason) {
            #expect(reason == "host_operation_or_parameters")
        } catch { Issue.record("The original Host byte admission must precede parsing: \(error)") }
    }

    @Test func passiveDiscoveryHasNoDraftFields() throws {
        let request = try HanlinAppleMessageComposeHostRequest.decode(
            operationID: "message_compose.capabilities", parametersJSON: "{}")
        #expect(request.operation == .capabilities)
        #expect(request.channel == nil && request.attachments == nil && request.body == nil)
    }
}
