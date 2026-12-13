#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(MessageUI)
import Foundation
import MessageUI
import Testing
import UniformTypeIdentifiers
@testable import HanlinScriptDeviceServices

/// Original native types and coordinated scratch-file reads only. No controller
/// is presented, account is configured, recipient contacted or user file mutated.
@MainActor
@Suite("Native MessageUI contracts and attachment admission")
struct HanlinAppleMessageComposeTests {
    @Test func immutableUnicodeRequestRoundTripsWithoutChangingItsSource() throws {
        var recipients = ["Example <person@example.com>"]
        let request = try HanlinAppleMessageComposeRequest(operation: .prepareMail, recipients: recipients,
            subject: "שלום", body: "Line one\nשורה שתיים", isHTML: false)
        recipients[0] = "changed@example.com"
        #expect(request.recipients == ["Example <person@example.com>"])
        #expect(try HanlinAppleMessageComposeRequest.decode(request.encodedJSON()) == request)
        #expect(request.subject == "שלום" && request.body == "Line one\nשורה שתיים")
    }

    @Test(arguments: [
        #"{"operation":"capabilities","body":"hidden"}"#,
        #"{"operation":"prepare_message","ccRecipients":["person@example.com"]}"#,
        #"{"operation":"prepare_message","isHTML":false}"#,
        #"{"operation":"prepare_message","preferredSendingEmailAddress":"person@example.com"}"#,
        #"{"operation":"prepare_message","ccRecipients":null}"#
    ])
    func rejectsFieldsThatTheNativeChannelCannotUse(_ json: String) {
        #expect(throws: (any Error).self) { try HanlinAppleMessageComposeRequest.decode(json) }
    }

    @Test(arguments: ["path", "fileURL", "accessToken", "authority"])
    func attachmentJSONNeverCreatesFileAuthority(_ field: String) throws {
        let attachment: [String: Any] = ["inputIndex": 0, "fileName": "a.txt",
            "typeIdentifier": "public.plain-text", field: "untrusted"]
        let object: [String: Any] = ["operation": "prepare_mail", "attachments": [attachment]]
        let json = String(decoding: try JSONSerialization.data(withJSONObject: object), as: UTF8.self)
        #expect(throws: HanlinAppleMessageComposeError.invalidRequest("attachment_unknown_field")) {
            try HanlinAppleMessageComposeRequest.decode(json)
        }
    }

    @Test(arguments: ["", "  ", "one@example.com\nBcc:other@example.com", "person\0@example.com",
                      String(repeating: "x", count: HanlinAppleMessageComposeRequest.maximumRecipientBytes + 1)])
    func invalidRecipientHeadersAreRejected(_ address: String) {
        #expect(throws: (any Error).self) {
            try HanlinAppleMessageComposeRequest(operation: .prepareMail, recipients: [address])
        }
    }

    @Test func recipientLimitAppliesAcrossToCcAndBcc() {
        #expect(throws: HanlinAppleMessageComposeError.invalidRequest("recipient_count")) {
            try HanlinAppleMessageComposeRequest(operation: .prepareMail,
                recipients: Array(repeating: "a@example.com", count: 50),
                ccRecipients: Array(repeating: "b@example.com", count: 50),
                bccRecipients: ["c@example.com"])
        }
    }

    @Test func contentBoundsUseUTF8BytesAndKeepAllowedNewlines() throws {
        let body = String(repeating: "א", count: HanlinAppleMessageComposeRequest.maximumBodyBytes / 2)
        let request = try HanlinAppleMessageComposeRequest(operation: .prepareMessage, body: body)
        #expect(request.body?.utf8.count == HanlinAppleMessageComposeRequest.maximumBodyBytes)
        #expect(throws: (any Error).self) {
            try HanlinAppleMessageComposeRequest(operation: .prepareMessage, body: body + "א")
        }
        #expect(throws: (any Error).self) {
            try HanlinAppleMessageComposeRequest(operation: .prepareMail, subject: "Title\nInjected header")
        }
        let ordinary = try HanlinAppleMessageComposeRequest(operation: .prepareMail, body: "A\nB\tC")
        #expect(ordinary.body == "A\nB\tC")
    }

    @Test(arguments: ["", "..", "../secret", "one/two.txt", "one\\two.txt", "name\nheader"])
    func attachmentNamesCannotBePathsOrHeaders(_ name: String) {
        #expect(throws: (any Error).self) {
            try HanlinAppleMessageComposeAttachment(inputIndex: 0, fileName: name, typeIdentifier: "public.plain-text")
        }
    }

    @Test func duplicateOrMissingResourceIndicesAreRejected() throws {
        let one = try HanlinAppleMessageComposeAttachment(inputIndex: 0, fileName: "one.txt",
                                                         typeIdentifier: "public.plain-text")
        let gap = try HanlinAppleMessageComposeAttachment(inputIndex: 2, fileName: "two.txt",
                                                         typeIdentifier: "public.plain-text")
        #expect(throws: (any Error).self) {
            try HanlinAppleMessageComposeRequest(operation: .prepareMail, attachments: [one, one])
        }
        #expect(throws: (any Error).self) {
            try HanlinAppleMessageComposeRequest(operation: .prepareMail, attachments: [one, gap])
        }
    }

    @Test func passiveCapabilitiesReportTheActualNativeChecks() {
        let value = HanlinAppleMessageComposeService.capabilities()
        #expect(value.canSendMail == MFMailComposeViewController.canSendMail())
        #expect(value.canSendText == MFMessageComposeViewController.canSendText())
        #expect(value.canSendSubject == MFMessageComposeViewController.canSendSubject())
        #expect(value.canSendAttachments == MFMessageComposeViewController.canSendAttachments())
        #expect(value.requiresVisibleUserPresentation)
    }

    @Test(arguments: [MFMailComposeResult.cancelled, .saved, .sent, .failed])
    func nativeMailOutcomesRetainTheirDistinctMeaning(_ result: MFMailComposeResult) {
        let receipt = HanlinAppleMessageComposePresentation.nativeReceipt(result, error: nil)
        let expected: HanlinAppleMessageComposeStatus = switch result {
        case .cancelled: .cancelled
        case .saved: .saved
        case .sent: .sent
        case .failed: .failed
        @unknown default: .unknown
        }
        #expect(receipt.channel == .mail && receipt.status == expected && receipt.source == .nativeDelegate)
        #expect(!receipt.recipientDeliveryConfirmed && !receipt.automaticRetryAllowed)
    }

    @Test(arguments: [MessageComposeResult.cancelled, .sent, .failed])
    func nativeMessageOutcomesDoNotClaimRecipientDelivery(_ result: MessageComposeResult) {
        let receipt = HanlinAppleMessageComposePresentation.nativeReceipt(result)
        let expected: HanlinAppleMessageComposeStatus = switch result {
        case .cancelled: .cancelled
        case .sent: .sent
        case .failed: .failed
        @unknown default: .unknown
        }
        #expect(receipt.channel == .message && receipt.status == expected && receipt.source == .nativeDelegate)
        #expect(!receipt.recipientDeliveryConfirmed && !receipt.automaticRetryAllowed)
    }

    @Test func nativeFailureRetainsCodeWithoutCopyingPrivateErrorText() {
        let failure = NSError(domain: "native-test-domain", code: 12,
            userInfo: [NSLocalizedDescriptionKey: "private recipient details"])
        let receipt = HanlinAppleMessageComposePresentation.nativeReceipt(.failed, error: failure)
        #expect(receipt.status == .failed && receipt.errorDomain == failure.domain && receipt.errorCode == failure.code)
        #expect((try? JSONEncoder().encode(receipt)).map { !String(decoding: $0, as: UTF8.self).contains("private recipient") } == true)
    }

    @Test func originalUTTypeAndAuthorizedDataReachTheNativeAttachmentBoundary() async throws {
        let metadata = try HanlinAppleMessageComposeAttachment(inputIndex: 0, fileName: "שלום.txt",
            typeIdentifier: UTType.utf8PlainText.identifier)
        let request = try HanlinAppleMessageComposeRequest(operation: .prepareMail, attachments: [metadata])
        let bytes = Data("שלום\nExact original bytes".utf8)
        let values = try await HanlinAppleMessageComposeService.resolveAttachments(request, authorizedInputs: [.data(bytes)])
        #expect(values.count == 1 && values[0].data == bytes && values[0].metadata == metadata)
        #expect(values[0].mimeType == UTType.utf8PlainText.preferredMIMEType)
    }

    @Test func remainingAggregateBudgetRejectsTheThirdAttachment() async throws {
        let attachments = try (0..<3).map { try HanlinAppleMessageComposeAttachment(
            inputIndex: $0, fileName: "part\($0).bin", typeIdentifier: UTType.data.identifier) }
        let request = try HanlinAppleMessageComposeRequest(operation: .prepareMail, attachments: attachments)
        let bytes = Data(repeating: 0x5a, count: HanlinAppleMessageComposeRequest.maximumAttachmentBytes)
        await #expect(throws: HanlinAppleMessageComposeError.attachmentTooLarge(2)) {
            try await HanlinAppleMessageComposeService.resolveAttachments(request,
                authorizedInputs: [.data(bytes), .data(bytes), .data(bytes)])
        }
    }

    @Test func perAttachmentLimitPrecedesNativeControllerConstruction() async throws {
        let metadata = try HanlinAppleMessageComposeAttachment(inputIndex: 0, fileName: "large.bin",
            typeIdentifier: UTType.data.identifier)
        let request = try HanlinAppleMessageComposeRequest(operation: .prepareMail, attachments: [metadata])
        let bytes = Data(count: HanlinAppleMessageComposeRequest.maximumAttachmentBytes + 1)
        await #expect(throws: HanlinAppleMessageComposeError.attachmentTooLarge(0)) {
            try await HanlinAppleMessageComposeService.resolveAttachments(request, authorizedInputs: [.data(bytes)])
        }
    }

    @Test func inputsMustMatchTheDeclaredResourcesExactly() async throws {
        let request = try HanlinAppleMessageComposeRequest(operation: .prepareMail)
        await #expect(throws: HanlinAppleMessageComposeError.invalidRequest("authorized_attachment_input_count")) {
            try await HanlinAppleMessageComposeService.resolveAttachments(request, authorizedInputs: [.data(Data([1]))])
        }
    }

    @Test func nativeDirectoryTypeCannotBecomeAnAttachment() async throws {
        let metadata = try HanlinAppleMessageComposeAttachment(inputIndex: 0, fileName: "folder",
            typeIdentifier: UTType.folder.identifier)
        let request = try HanlinAppleMessageComposeRequest(operation: .prepareMail, attachments: [metadata])
        await #expect(throws: HanlinAppleMessageComposeError.unsupportedAttachmentType(0)) {
            try await HanlinAppleMessageComposeService.resolveAttachments(request, authorizedInputs: [.data(Data([1]))])
        }
    }

    @Test func cancellationPrecedesAnyAttachmentAccess() async throws {
        let metadata = try HanlinAppleMessageComposeAttachment(inputIndex: 0, fileName: "missing.txt",
            typeIdentifier: UTType.plainText.identifier)
        let request = try HanlinAppleMessageComposeRequest(operation: .prepareMail, attachments: [metadata])
        let work = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await HanlinAppleMessageComposeService.resolveAttachments(request,
                authorizedInputs: [.fileURL(URL(fileURLWithPath: "/unreadable/cancelled-test-input"))])
        }
        await #expect(throws: CancellationError.self) { try await work.value }
    }

    @Test func cancelledPreparationDoesNotEvenConstructANativeController() async throws {
        let request = try HanlinAppleMessageComposeRequest(operation: .prepareMail)
        let work = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await HanlinAppleMessageComposeService.prepare(request)
        }
        await #expect(throws: CancellationError.self) { try await work.value }
    }

    @Test func originalCoordinatedReaderKeepsScratchSourceBytesUnchanged() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("owned-input.txt")
        let bytes = Data("owned native test attachment\nשלום".utf8)
        try bytes.write(to: source)
        let metadata = try HanlinAppleMessageComposeAttachment(inputIndex: 0, fileName: "owned-input.txt",
            typeIdentifier: UTType.utf8PlainText.identifier)
        let request = try HanlinAppleMessageComposeRequest(operation: .prepareMail, attachments: [metadata])
        let values = try await HanlinAppleMessageComposeService.resolveAttachments(request, authorizedInputs: [.fileURL(source)])
        #expect(values.first?.data == bytes)
        #expect(try Data(contentsOf: source) == bytes)
    }

    @Test func unsupportedRequestedMessageFeaturesAreNotSilentlyDiscarded() throws {
        let subject = try HanlinAppleMessageComposeRequest(operation: .prepareMessage, subject: "Required subject")
        #expect(throws: HanlinAppleMessageComposeError.unsupportedSubject) {
            try HanlinAppleMessageComposeService.requireAvailability(subject,
                capabilities: .init(canSendMail: false, canSendText: true, canSendSubject: false, canSendAttachments: false))
        }
        let attachment = try HanlinAppleMessageComposeAttachment(inputIndex: 0, fileName: "a.txt",
            typeIdentifier: UTType.plainText.identifier)
        let request = try HanlinAppleMessageComposeRequest(operation: .prepareMessage, attachments: [attachment])
        #expect(throws: HanlinAppleMessageComposeError.unsupportedAttachments) {
            try HanlinAppleMessageComposeService.requireAvailability(request,
                capabilities: .init(canSendMail: false, canSendText: true, canSendSubject: true, canSendAttachments: false))
        }
    }
}
#endif
