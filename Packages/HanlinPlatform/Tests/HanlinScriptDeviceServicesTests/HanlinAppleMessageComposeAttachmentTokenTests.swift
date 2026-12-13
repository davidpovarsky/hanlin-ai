import Foundation
import Testing
import HanlinScriptDeviceServices

@Suite("MessageCompose attachment token boundaries")
struct HanlinAppleMessageComposeAttachmentTokenTests {
    enum Field: String, CaseIterable, Sendable {
        case typeIdentifier, mimeType

        var expectedError: HanlinAppleMessageComposeError {
            .invalidRequest(self == .typeIdentifier ? "attachment_metadata" : "attachment_mime_type")
        }
    }

    enum LineEnding: String, CaseIterable, Sendable {
        case lf, cr, crlf

        var text: String {
            switch self {
            case .lf: "\n"
            case .cr: "\r"
            case .crlf: "\r\n"
            }
        }
    }

    @Test(arguments: Field.allCases, LineEnding.allCases)
    func attachmentTokensRejectTrailingLineEndings(field: Field, ending: LineEnding) throws {
        let typeIdentifier = "public.plain-text" + (field == .typeIdentifier ? ending.text : "")
        let mimeType = "text/plain" + (field == .mimeType ? ending.text : "")
        #expect(throws: field.expectedError) {
            try HanlinAppleMessageComposeAttachment(
                inputIndex: 0, fileName: "note.txt", typeIdentifier: typeIdentifier, mimeType: mimeType)
        }

        let metadata: [String: Any] = [
            "inputIndex": 0, "fileName": "note.txt",
            "typeIdentifier": typeIdentifier, "mimeType": mimeType
        ]
        let object: [String: Any] = ["operation": "prepare_mail", "attachments": [metadata]]
        let json = String(decoding: try JSONSerialization.data(withJSONObject: object), as: UTF8.self)
        #expect(throws: field.expectedError) {
            try HanlinAppleMessageComposeRequest.decode(json)
        }
    }

    @Test
    func validExplicitAttachmentTokensSurviveRequestRoundTrip() throws {
        let attachment = try HanlinAppleMessageComposeAttachment(
            inputIndex: 0, fileName: "note.txt", typeIdentifier: "public.plain-text", mimeType: "text/plain")
        let request = try HanlinAppleMessageComposeRequest(operation: .prepareMail, attachments: [attachment])
        let json = try request.encodedJSON()
        let decoded = try HanlinAppleMessageComposeRequest.decode(json)
        #expect(decoded == request)
        #expect(decoded.attachments == [attachment])
    }
}
