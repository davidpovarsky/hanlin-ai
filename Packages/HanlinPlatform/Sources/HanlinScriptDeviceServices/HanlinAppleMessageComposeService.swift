#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(MessageUI)
import Foundation
import MessageUI
import UIKit
import UniformTypeIdentifiers

struct HanlinAppleResolvedMessageComposeAttachment: Sendable {
    let metadata: HanlinAppleMessageComposeAttachment
    let data: Data
    let mimeType: String
}

/// The single original native MessageUI factory. It never presents or sends:
/// an admitted visible host must explicitly present the returned controller.
@MainActor
public enum HanlinAppleMessageComposeService {
    public static func capabilities() -> HanlinAppleMessageComposeCapabilities {
        .init(canSendMail: MFMailComposeViewController.canSendMail(),
              canSendText: MFMessageComposeViewController.canSendText(),
              canSendSubject: MFMessageComposeViewController.canSendSubject(),
              canSendAttachments: MFMessageComposeViewController.canSendAttachments())
    }

    public static func prepare(
        _ request: HanlinAppleMessageComposeRequest,
        authorizedInputs: [HanlinAppleResourceInput] = []
    ) async throws -> HanlinAppleMessageComposePresentation {
        try Task.checkCancellation()
        try request.validate()
        guard let channel = request.channel else {
            throw HanlinAppleMessageComposeError.invalidRequest("composition_operation_required")
        }
        try requireAvailability(request, capabilities: capabilities())
        let attachments = try await resolveAttachments(request, authorizedInputs: authorizedInputs)
        try Task.checkCancellation()
        // Availability can change while coordinated attachment reads are pending.
        try requireAvailability(request, capabilities: capabilities())
        switch channel {
        case .mail:
            let controller = MFMailComposeViewController()
            controller.setToRecipients(request.recipients)
            controller.setCcRecipients(request.ccRecipients)
            controller.setBccRecipients(request.bccRecipients)
            if let subject = request.subject { controller.setSubject(subject) }
            if let body = request.body { controller.setMessageBody(body, isHTML: request.isHTML ?? false) }
            if let address = request.preferredSendingEmailAddress {
                controller.setPreferredSendingEmailAddress(address)
            }
            for attachment in attachments {
                try Task.checkCancellation()
                controller.addAttachmentData(attachment.data, mimeType: attachment.mimeType,
                                             fileName: attachment.metadata.fileName)
            }
            return HanlinAppleMessageComposePresentation(request: request, mailController: controller)
        case .message:
            for attachment in attachments {
                guard MFMessageComposeViewController.isSupportedAttachmentUTI(attachment.metadata.typeIdentifier) else {
                    throw HanlinAppleMessageComposeError.unsupportedAttachmentType(attachment.metadata.inputIndex)
                }
            }
            let controller = MFMessageComposeViewController()
            controller.recipients = request.recipients
            controller.body = request.body
            controller.subject = request.subject
            for attachment in attachments {
                try Task.checkCancellation()
                guard controller.addAttachmentData(attachment.data, typeIdentifier: attachment.metadata.typeIdentifier,
                                                   filename: attachment.metadata.fileName) else {
                    throw HanlinAppleMessageComposeError.attachmentRejected(attachment.metadata.inputIndex)
                }
            }
            return HanlinAppleMessageComposePresentation(request: request, messageController: controller)
        }
    }

    static func requireAvailability(_ request: HanlinAppleMessageComposeRequest,
                                    capabilities: HanlinAppleMessageComposeCapabilities) throws {
        guard let channel = request.channel else {
            throw HanlinAppleMessageComposeError.invalidRequest("composition_operation_required")
        }
        switch channel {
        case .mail:
            guard capabilities.canSendMail else { throw HanlinAppleMessageComposeError.unavailable(.mail) }
        case .message:
            guard capabilities.canSendText else { throw HanlinAppleMessageComposeError.unavailable(.message) }
            if request.subject != nil, !capabilities.canSendSubject {
                throw HanlinAppleMessageComposeError.unsupportedSubject
            }
            if !(request.attachments ?? []).isEmpty, !capabilities.canSendAttachments {
                throw HanlinAppleMessageComposeError.unsupportedAttachments
            }
        }
    }

    /// Off-main-actor IO uses the original bounded coordinated resource reader.
    /// A native composer receives in-memory bytes, so no second file store or
    /// long-lived security-scoped URL is retained by this service.
    #if compiler(>=6.2)
    @concurrent
    #endif
    nonisolated static func resolveAttachments(
        _ request: HanlinAppleMessageComposeRequest,
        authorizedInputs: [HanlinAppleResourceInput]
    ) async throws -> [HanlinAppleResolvedMessageComposeAttachment] {
        try Task.checkCancellation()
        try request.validate()
        let metadata = request.attachments ?? []
        guard authorizedInputs.count == metadata.count else {
            throw HanlinAppleMessageComposeError.invalidRequest("authorized_attachment_input_count")
        }
        var remaining = HanlinAppleMessageComposeRequest.maximumTotalAttachmentBytes
        var result: [HanlinAppleResolvedMessageComposeAttachment] = []
        for attachment in metadata {
            try Task.checkCancellation()
            guard let type = UTType(attachment.typeIdentifier), type.conforms(to: .data) else {
                throw HanlinAppleMessageComposeError.unsupportedAttachmentType(attachment.inputIndex)
            }
            let limit = min(HanlinAppleMessageComposeRequest.maximumAttachmentBytes, remaining)
            let input = authorizedInputs[attachment.inputIndex]
            if case .data(let data) = input, data.count > limit {
                throw HanlinAppleMessageComposeError.attachmentTooLarge(attachment.inputIndex)
            }
            let snapshot: HanlinAppleResourceSnapshot
            do {
                snapshot = try HanlinAppleResourceAccess.snapshot(
                    input, maximumByteCount: limit, checkCancellation: { try Task.checkCancellation() })
            } catch HanlinAppleDeviceServiceError.invalidRequest(let reason)
                        where reason == "apple_resource_byte_limit_exceeded" {
                throw HanlinAppleMessageComposeError.attachmentTooLarge(attachment.inputIndex)
            }
            defer { snapshot.cleanup() }
            let data: Data
            switch snapshot.input {
            case .data(let value): data = value
            case .fileURL(let url):
                try Task.checkCancellation()
                data = try Data(contentsOf: url)
            }
            try Task.checkCancellation()
            guard !data.isEmpty else {
                throw HanlinAppleMessageComposeError.invalidRequest("empty_attachment")
            }
            guard data.count <= limit else {
                throw HanlinAppleMessageComposeError.attachmentTooLarge(attachment.inputIndex)
            }
            remaining -= data.count
            result.append(.init(metadata: attachment, data: data,
                                mimeType: attachment.mimeType ?? type.preferredMIMEType ?? "application/octet-stream"))
        }
        return result
    }
}

/// Owns only the actual native controller and its delegate receipt. No send API
/// or scene registry exists here. Keep this object alive while presenting it.
@MainActor
public final class HanlinAppleMessageComposePresentation: NSObject, Identifiable,
    @MainActor MFMailComposeViewControllerDelegate, @MainActor MFMessageComposeViewControllerDelegate {
    public let id = UUID()
    public let request: HanlinAppleMessageComposeRequest
    public let viewController: UIViewController
    public private(set) var receipt: HanlinAppleMessageComposeReceipt
    public var completion: (@MainActor (HanlinAppleMessageComposeReceipt) -> Void)?

    init(request: HanlinAppleMessageComposeRequest, mailController: MFMailComposeViewController) {
        self.request = request; viewController = mailController
        receipt = .init(channel: .mail, status: .prepared, source: .preparation)
        super.init()
        mailController.mailComposeDelegate = self
        mailController.isModalInPresentation = true
    }

    init(request: HanlinAppleMessageComposeRequest, messageController: MFMessageComposeViewController) {
        self.request = request; viewController = messageController
        receipt = .init(channel: .message, status: .prepared, source: .preparation)
        super.init()
        messageController.messageComposeDelegate = self
        messageController.isModalInPresentation = true
    }

    public func mailComposeController(_ controller: MFMailComposeViewController,
                                      didFinishWith result: MFMailComposeResult, error: Error?) {
        guard viewController === controller else { return }
        finish(Self.nativeReceipt(result, error: error))
    }

    public func messageComposeViewController(_ controller: MFMessageComposeViewController,
                                            didFinishWith result: MessageComposeResult) {
        guard viewController === controller else { return }
        finish(Self.nativeReceipt(result))
    }

    /// Closing/backgrounding is not a fabricated native cancellation. An actual
    /// delegate result that arrives afterwards supersedes this unknown outcome.
    public func invalidate() {
        if receipt.source == .preparation {
            finish(.init(channel: receipt.channel, status: .interrupted, source: .hostLifecycle))
        }
        if viewController.presentingViewController != nil {
            viewController.dismiss(animated: false)
        }
    }

    private func finish(_ value: HanlinAppleMessageComposeReceipt) {
        guard receipt.source != .nativeDelegate else { return }
        guard value.source == .nativeDelegate || receipt.source == .preparation else { return }
        receipt = value
        completion?(value)
    }

    static func nativeReceipt(_ result: MFMailComposeResult, error: Error?) -> HanlinAppleMessageComposeReceipt {
        let status: HanlinAppleMessageComposeStatus
        switch result {
        case .cancelled: status = .cancelled
        case .saved: status = .saved
        case .sent: status = .sent
        case .failed: status = .failed
        @unknown default: status = .unknown
        }
        let failure = error.map { $0 as NSError }
        return .init(channel: .mail, status: status, source: .nativeDelegate,
                     errorDomain: failure?.domain, errorCode: failure?.code)
    }

    static func nativeReceipt(_ result: MessageComposeResult) -> HanlinAppleMessageComposeReceipt {
        let status: HanlinAppleMessageComposeStatus
        switch result {
        case .cancelled: status = .cancelled
        case .sent: status = .sent
        case .failed: status = .failed
        @unknown default: status = .unknown
        }
        return .init(channel: .message, status: status, source: .nativeDelegate)
    }
}
#endif
