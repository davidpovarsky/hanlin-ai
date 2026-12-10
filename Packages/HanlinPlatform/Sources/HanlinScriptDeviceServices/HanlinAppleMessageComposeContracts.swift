import Foundation

public enum HanlinAppleMessageComposeOperation: String, Codable, CaseIterable, Sendable {
    case capabilities
    case prepareMail = "prepare_mail"
    case prepareMessage = "prepare_message"

    public var operationID: String { "message_compose." + rawValue }

    var requestKeys: Set<String> {
        switch self {
        case .capabilities: ["operation"]
        case .prepareMail: ["operation", "recipients", "ccRecipients", "bccRecipients", "subject", "body",
                            "isHTML", "preferredSendingEmailAddress", "attachments"]
        case .prepareMessage: ["operation", "recipients", "subject", "body", "attachments"]
        }
    }
}

public enum HanlinAppleMessageComposeChannel: String, Codable, Sendable {
    case mail, message
}

/// Attachment metadata names an index in resources already authorized by the
/// original host. A route/JSON value never grants access to a filesystem path.
public struct HanlinAppleMessageComposeAttachment: Codable, Hashable, Sendable {
    public let inputIndex: Int
    public let fileName: String
    public let typeIdentifier: String
    public let mimeType: String?

    public init(inputIndex: Int, fileName: String, typeIdentifier: String, mimeType: String? = nil) throws {
        self.inputIndex = inputIndex
        self.fileName = fileName
        self.typeIdentifier = typeIdentifier
        self.mimeType = mimeType
        try validate()
    }

    public func validate() throws {
        guard (0..<HanlinAppleMessageComposeRequest.maximumAttachments).contains(inputIndex),
              !fileName.isEmpty, fileName.utf8.count <= 255,
              fileName != ".", fileName != "..",
              !fileName.contains("/"), !fileName.contains("\\"),
              !fileName.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains),
              !typeIdentifier.isEmpty, typeIdentifier.utf8.count <= 255,
              typeIdentifier.range(of: #"\A[A-Za-z0-9][A-Za-z0-9.-]*\z"#, options: .regularExpression) != nil else {
            throw HanlinAppleMessageComposeError.invalidRequest("attachment_metadata")
        }
        if let mimeType {
            guard mimeType.utf8.count <= 255,
                  mimeType.range(of: #"\A[A-Za-z0-9!#$&^_.+-]+/[A-Za-z0-9!#$&^_.+-]+\z"#,
                                 options: .regularExpression) != nil else {
                throw HanlinAppleMessageComposeError.invalidRequest("attachment_mime_type")
            }
        }
    }
}

/// Immutable preparation request. Validation is repeated at every native/host
/// boundary; copying or editing source JSON cannot alter a prepared controller.
public struct HanlinAppleMessageComposeRequest: Codable, Equatable, Sendable {
    public static let maximumRecipients = 100
    public static let maximumRecipientBytes = 1_024
    public static let maximumSubjectBytes = 1_024
    public static let maximumBodyBytes = 262_144
    public static let maximumAttachments = 16
    public static let maximumAttachmentBytes = 10 * 1_024 * 1_024
    public static let maximumTotalAttachmentBytes = 25 * 1_024 * 1_024
    public static let maximumWireBytes = 524_288

    public let operation: HanlinAppleMessageComposeOperation
    public let recipients: [String]?
    public let ccRecipients: [String]?
    public let bccRecipients: [String]?
    public let subject: String?
    public let body: String?
    public let isHTML: Bool?
    public let preferredSendingEmailAddress: String?
    public let attachments: [HanlinAppleMessageComposeAttachment]?

    public init(operation: HanlinAppleMessageComposeOperation, recipients: [String]? = nil,
                ccRecipients: [String]? = nil, bccRecipients: [String]? = nil,
                subject: String? = nil, body: String? = nil, isHTML: Bool? = nil,
                preferredSendingEmailAddress: String? = nil,
                attachments: [HanlinAppleMessageComposeAttachment]? = nil) throws {
        self.operation = operation
        self.recipients = recipients
        self.ccRecipients = ccRecipients
        self.bccRecipients = bccRecipients
        self.subject = subject
        self.body = body
        self.isHTML = isHTML
        self.preferredSendingEmailAddress = preferredSendingEmailAddress
        self.attachments = attachments
        try validate()
    }

    public var channel: HanlinAppleMessageComposeChannel? {
        switch operation {
        case .capabilities: nil
        case .prepareMail: .mail
        case .prepareMessage: .message
        }
    }

    public static func decode(_ json: String) throws -> Self {
        let data = Data(json.utf8)
        guard data.count <= maximumWireBytes else {
            throw HanlinAppleMessageComposeError.invalidRequest("request_size")
        }
        let request = try JSONDecoder().decode(Self.self, from: data)
        try validateWire(data, operation: request.operation)
        try request.validate()
        return request
    }

    public func encodedJSON() throws -> String {
        try validate()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return String(decoding: try encoder.encode(self), as: UTF8.self)
    }

    public func validate() throws {
        try Self.validateWire(JSONEncoder().encode(self), operation: operation)
        let addresses = (recipients ?? []) + (ccRecipients ?? []) + (bccRecipients ?? [])
        guard addresses.count <= Self.maximumRecipients else {
            throw HanlinAppleMessageComposeError.invalidRequest("recipient_count")
        }
        for address in addresses { try Self.validateAddress(address) }
        if let preferredSendingEmailAddress { try Self.validateAddress(preferredSendingEmailAddress) }
        if let subject {
            guard subject.utf8.count <= Self.maximumSubjectBytes,
                  !subject.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else {
                throw HanlinAppleMessageComposeError.invalidRequest("subject")
            }
        }
        if let body {
            guard body.utf8.count <= Self.maximumBodyBytes, !body.contains("\0") else {
                throw HanlinAppleMessageComposeError.invalidRequest("body")
            }
        }
        let values = attachments ?? []
        guard values.count <= Self.maximumAttachments,
              Set(values.map(\.inputIndex)) == Set(0..<values.count),
              Set(values.map(\.inputIndex)).count == values.count else {
            throw HanlinAppleMessageComposeError.invalidRequest("attachment_indices")
        }
        for attachment in values { try attachment.validate() }
    }

    private static func validateAddress(_ address: String) throws {
        guard !address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              address.utf8.count <= maximumRecipientBytes,
              !address.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else {
            throw HanlinAppleMessageComposeError.invalidRequest("recipient")
        }
        // Apple owns editing/address interpretation. Do not pretend to verify
        // account ownership, recipient existence or RFC delivery here.
    }

    private static func validateWire(_ data: Data, operation: HanlinAppleMessageComposeOperation) throws {
        guard data.count <= maximumWireBytes,
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              Set(object.keys).isSubset(of: operation.requestKeys),
              !object.values.contains(where: { $0 is NSNull }) else {
            throw HanlinAppleMessageComposeError.invalidRequest("unknown_or_inapplicable_field")
        }
        if let attachments = object["attachments"] as? [[String: Any]] {
            let allowed: Set<String> = ["inputIndex", "fileName", "typeIdentifier", "mimeType"]
            guard attachments.allSatisfy({ Set($0.keys).isSubset(of: allowed) &&
                !$0.values.contains(where: { $0 is NSNull }) }) else {
                throw HanlinAppleMessageComposeError.invalidRequest("attachment_unknown_field")
            }
        }
    }
}

public struct HanlinAppleMessageComposeCapabilities: Codable, Equatable, Sendable {
    public let canSendMail: Bool
    public let canSendText: Bool
    public let canSendSubject: Bool
    public let canSendAttachments: Bool
    public let requiresVisibleUserPresentation: Bool

    public init(canSendMail: Bool, canSendText: Bool, canSendSubject: Bool, canSendAttachments: Bool) {
        self.canSendMail = canSendMail
        self.canSendText = canSendText
        self.canSendSubject = canSendSubject
        self.canSendAttachments = canSendAttachments
        self.requiresVisibleUserPresentation = true
    }
}

public enum HanlinAppleMessageComposeStatus: String, Codable, CaseIterable, Sendable {
    case prepared, cancelled, saved, sent, failed, interrupted, unknown
}

public struct HanlinAppleMessageComposeReceipt: Codable, Equatable, Sendable {
    public enum Source: String, Codable, Sendable { case preparation, nativeDelegate, hostLifecycle }
    public let channel: HanlinAppleMessageComposeChannel
    public let status: HanlinAppleMessageComposeStatus
    public let source: Source
    public let errorDomain: String?
    public let errorCode: Int?
    public let recipientDeliveryConfirmed: Bool
    public let automaticRetryAllowed: Bool

    public init(channel: HanlinAppleMessageComposeChannel, status: HanlinAppleMessageComposeStatus,
                source: Source, errorDomain: String? = nil, errorCode: Int? = nil) {
        self.channel = channel; self.status = status; self.source = source
        self.errorDomain = errorDomain; self.errorCode = errorCode
        recipientDeliveryConfirmed = false
        automaticRetryAllowed = false
    }
}

public enum HanlinAppleMessageComposeError: Error, Equatable, Sendable {
    case invalidRequest(String)
    case unavailable(HanlinAppleMessageComposeChannel)
    case unsupportedSubject
    case unsupportedAttachments
    case unsupportedAttachmentType(Int)
    case attachmentTooLarge(Int)
    case attachmentRejected(Int)
}
