import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// Durable original bytes shared by Hanlin AI and MiniApps. URLs contain only
/// the transfer identifier; all package data remains in the existing App Group.
public struct MiniAppAuthoringTransfer: Codable, Hashable, Sendable, Identifiable {
    public enum Purpose: String, Codable, Sendable { case repair, install, create }
    public let schemaVersion: Int
    public let id: UUID
    public let purpose: Purpose
    public let originalFileName: String
    public let archiveSHA256: String
    public let creationRequestID: UUID?
    public let createdAt: Date

    public init(id: UUID = UUID(), purpose: Purpose, originalFileName: String,
                archiveSHA256: String, creationRequestID: UUID? = nil, createdAt: Date = .now) {
        schemaVersion = 1
        self.id = id
        self.purpose = purpose
        self.originalFileName = originalFileName
        self.archiveSHA256 = archiveSHA256
        self.creationRequestID = creationRequestID
        self.createdAt = createdAt
    }

    public var wakeURL: URL { Self.wakeURL(id: id, purpose: purpose) }

    fileprivate static func wakeURL(id: UUID, purpose: Purpose) -> URL {
        let scheme = purpose == .install ? "hanlinminiapps" : "chavrusachat"
        return URL(string: "\(scheme)://miniapp-authoring/v1/\(purpose.rawValue)/\(id.uuidString.lowercased())")!
    }

    public static func reference(in url: URL, purpose: Purpose) -> UUID? {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.scheme == (purpose == .install ? "hanlinminiapps" : "chavrusachat"),
              parts.host == "miniapp-authoring",
              parts.user == nil, parts.password == nil, parts.port == nil,
              parts.query == nil, parts.fragment == nil else { return nil }
        let prefix = "/v1/\(purpose.rawValue)/"
        guard parts.percentEncodedPath.hasPrefix(prefix),
              let id = UUID(uuidString: String(parts.percentEncodedPath.dropFirst(prefix.count))),
              url.absoluteString == wakeURL(id: id, purpose: purpose).absoluteString else { return nil }
        return id
    }
}

/// A creation request has no package yet. It uses the original authoring queue
/// and gains a result only through a linked, real import of a generated archive.
public struct MiniAppCreationRequest: Codable, Hashable, Sendable, Identifiable {
    public let schemaVersion: Int
    public let id: UUID
    public let purpose: MiniAppAuthoringTransfer.Purpose
    public let prompt: String
    public let engine: String
    public let createdAt: Date

    public init(id: UUID = UUID(), prompt: String, engine: String, createdAt: Date = .now) {
        schemaVersion = 1
        self.id = id
        purpose = .create
        self.prompt = prompt
        self.engine = engine
        self.createdAt = createdAt
    }

    public var wakeURL: URL { MiniAppAuthoringTransfer.wakeURL(id: id, purpose: .create) }


    public var submissionMarker: String { "[MiniApp create \(id.uuidString.lowercased())]" }

    /// Instructions for the already-mounted original composer. The tool linkage
    /// names this request, so a different conversation cannot claim its result.
    public func authoringPrompt(project: URL) -> String {
        """
        \(submissionMarker)
        צור מיני־אפליקציה אמיתית לפי הבקשה הבאה, עד לבנייה, אימות וייבוא ל־Hanlin MiniApps.
        Active engine: \(engine)
        Working project: \(project.path(percentEncoded: false))
        Creation request: \(id.uuidString.lowercased())

        Read get_miniapp_sdk for engine \(engine) and use its original current APIs, types, manifest and examples. Create the actual source files with write_miniapp at the working project. Use validate_miniapp and build_miniapp with engine \(engine); repair real diagnostics until a real source-preserving archive is produced. Do not create another runtime, provider, renderer or component catalog. Use only components actually available for this engine in the installed SDK.

        Deliver that exact built archive using import_miniapp with archive_path and creation_request_id "\(id.uuidString.lowercased())". Query import_miniapp with the returned transfer_id for the actual result. Report installed only when its durable receipt is installed with a nonempty installedPackageID. Queued, opened or submitted are pending states. Preserve the project, retained sources and original user data for Studio editing.

        User request:
        \(prompt)
        """
    }

    fileprivate var isValid: Bool {
        schemaVersion == 1 && purpose == .create
            && ["expo", "nativescript", "scriptwidget"].contains(engine)
            && !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

public struct MiniAppAuthoringTransferReceipt: Codable, Hashable, Sendable {
    public enum Status: String, Codable, Sendable {
        case queued, received, submitted, installed, failed
    }
    public let transferID: UUID
    public let status: Status
    public let conversationID: UUID?
    public let userMessageID: UUID?
    public let installedPackageID: String?
    public let installationTransferID: UUID?
    public let message: String?
    public let updatedAt: Date

    public init(transferID: UUID, status: Status, conversationID: UUID? = nil,
                userMessageID: UUID? = nil, installedPackageID: String? = nil,
                installationTransferID: UUID? = nil, message: String? = nil, updatedAt: Date = .now) {
        self.transferID = transferID
        self.status = status
        self.conversationID = conversationID
        self.userMessageID = userMessageID
        self.installedPackageID = installedPackageID
        self.installationTransferID = installationTransferID
        self.message = message
        self.updatedAt = updatedAt
    }
}

public struct MiniAppAuthoringTransferStore: Sendable {
    public enum StoreError: LocalizedError {
        case invalidRequest, missingPayload, invalidReceipt
        public var errorDescription: String? {
            switch self {
            case .invalidRequest: "The saved MiniApp request could not be read."
            case .missingPayload: "The original MiniApp package is missing."
            case .invalidReceipt: "The MiniApp delivery result does not match its request."
            }
        }
    }

    private struct Header: Decodable {
        let schemaVersion: Int
        let id: UUID
        let purpose: MiniAppAuthoringTransfer.Purpose
    }

    public let root: URL

    public init(transportRoot: URL) throws {
        root = transportRoot.appending(path: "Authoring/v1", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let values = try root.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard values.isDirectory == true, values.isSymbolicLink != true else { throw StoreError.invalidRequest }
    }

    /// Writes an isolated directory and publishes it only after every byte has
    /// been copied. A failed copy never leaves a ready request.
    public func enqueue(_ transfer: MiniAppAuthoringTransfer, archive: URL,
                        diagnosticsJSON: Data) throws {
        guard transfer.schemaVersion == 1, transfer.purpose != .create,
              transfer.creationRequestID == nil || transfer.purpose == .install,
              transfer.originalFileName == URL(filePath: transfer.originalFileName).lastPathComponent,
              !transfer.originalFileName.isEmpty,
              !["request.json", "diagnostics.json", "receipt.json"].contains(transfer.originalFileName),
              !transfer.originalFileName.contains("\\"),
              transfer.archiveSHA256.count == 64,
              transfer.archiveSHA256.allSatisfy({ $0.isHexDigit }) else { throw StoreError.invalidRequest }
        let values = try archive.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true else { throw StoreError.missingPayload }
        let final = directory(transfer.id)
        let staging = root.appending(path: ".staging-\(UUID().uuidString.lowercased())", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: staging) }
        try FileManager.default.copyItem(at: archive, to: staging.appending(path: transfer.originalFileName))
        try diagnosticsJSON.write(to: staging.appending(path: "diagnostics.json"), options: .atomic)
        try encoder.encode(transfer).write(to: staging.appending(path: "request.json"), options: .atomic)
        try encoder.encode(MiniAppAuthoringTransferReceipt(transferID: transfer.id, status: .queued))
            .write(to: staging.appending(path: "receipt.json"), options: .atomic)
        try transaction {
            if let creationID = transfer.creationRequestID {
                try validateInstallationLink(transfer, creationID: creationID)
            }
            try FileManager.default.moveItem(at: staging, to: final)
            if let creationID = transfer.creationRequestID {
                try linkInstallation(transfer, creationID: creationID)
            }
        }
    }

    public func enqueueCreation(_ request: MiniAppCreationRequest) throws {
        guard request.isValid else { throw StoreError.invalidRequest }
        let staging = root.appending(path: ".staging-\(UUID().uuidString.lowercased())", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: staging) }
        try encoder.encode(request).write(to: staging.appending(path: "request.json"), options: .atomic)
        try encoder.encode(MiniAppAuthoringTransferReceipt(transferID: request.id, status: .queued))
            .write(to: staging.appending(path: "receipt.json"), options: .atomic)
        try transaction { try FileManager.default.moveItem(at: staging, to: directory(request.id)) }
    }

    public func request(_ id: UUID) throws -> MiniAppAuthoringTransfer {
        guard try header(id).purpose != .create else { throw StoreError.invalidRequest }
        let value = try JSONDecoder().decode(MiniAppAuthoringTransfer.self,
            from: Data(contentsOf: directory(id).appending(path: "request.json")))
        guard value.id == id, value.schemaVersion == 1,
              value.creationRequestID == nil || value.purpose == .install,
              value.originalFileName == URL(filePath: value.originalFileName).lastPathComponent,
              !value.originalFileName.isEmpty, !value.originalFileName.contains("\\"),
              !["request.json", "diagnostics.json", "receipt.json"].contains(value.originalFileName)
        else { throw StoreError.invalidRequest }
        return value
    }

    public func creationRequest(_ id: UUID) throws -> MiniAppCreationRequest {
        let value = try JSONDecoder().decode(MiniAppCreationRequest.self,
            from: Data(contentsOf: directory(id).appending(path: "request.json")))
        guard value.id == id, value.isValid else { throw StoreError.invalidRequest }
        return value
    }

    public func creationRequests() throws -> [MiniAppCreationRequest] {
        try transaction {
            try requestIDs().compactMap { id in
                guard try header(id).purpose == .create else { return nil }
                return try creationRequest(id)
            }.sorted {
                $0.createdAt == $1.createdAt
                    ? $0.id.uuidString < $1.id.uuidString : $0.createdAt > $1.createdAt
            }
        }
    }

    public func archiveURL(for id: UUID) throws -> URL {
        let request = try request(id)
        let url = directory(id).appending(path: request.originalFileName)
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true else { throw StoreError.missingPayload }
        return url
    }

    public func diagnosticsURL(for id: UUID) throws -> URL {
        _ = try request(id)
        return directory(id).appending(path: "diagnostics.json")
    }

    /// Returns an existing attempt for identical bytes. A replacement is admitted
    /// only after the linked original importer actually failed. Published bytes
    /// are immutable; a repaired archive receives its own installation identity.
    public func installation(for creationID: UUID, archiveSHA256: String) throws -> MiniAppAuthoringTransfer? {
        try transaction {
            _ = try creationRequest(creationID)
            let previous = try rawReceipt(creationID)
            if let id = previous.installationTransferID {
                let transfer = try linkedInstallation(id, creationID: creationID)
                if transfer.archiveSHA256 == archiveSHA256 { return transfer }
                guard try rawReceipt(id).status == .failed else { throw StoreError.invalidReceipt }
                return nil
            }
            // Recover a process death after atomic package publication but before
            // the parent link was written. UIApplication.open follows that link.
            let candidates = try requestIDs().compactMap { id -> MiniAppAuthoringTransfer? in
                guard let transfer = try? request(id), transfer.creationRequestID == creationID else { return nil }
                return transfer
            }
            guard candidates.count <= 1 else { throw StoreError.invalidReceipt }
            guard let existing = candidates.first else { return nil }
            guard existing.archiveSHA256 == archiveSHA256 else { throw StoreError.invalidReceipt }
            try linkInstallation(existing, creationID: creationID)
            return existing
        }
    }

    public func receipt(for id: UUID) throws -> MiniAppAuthoringTransferReceipt {
        try transaction {
            let previous = try rawReceipt(id)
            guard try header(id).purpose == .create else { return previous }
            _ = try creationRequest(id)
            guard previous.status != .installed, previous.installedPackageID == nil else { throw StoreError.invalidReceipt }
            guard let installID = previous.installationTransferID else { return previous }
            _ = try linkedInstallation(installID, creationID: id)
            let installed = try rawReceipt(installID)
            guard installed.status == .installed || installed.status == .failed else { return previous }
            if installed.status == .installed {
                guard let packageID = installed.installedPackageID,
                      !packageID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw StoreError.invalidReceipt }
            }
            return .init(transferID: id, status: installed.status,
                conversationID: previous.conversationID, userMessageID: previous.userMessageID,
                installedPackageID: installed.installedPackageID, installationTransferID: installID,
                message: installed.message, updatedAt: max(previous.updatedAt, installed.updatedAt))
        }
    }

    public func record(_ receipt: MiniAppAuthoringTransferReceipt) throws {
        try transaction {
            if try header(receipt.transferID).purpose == .create {
                try recordCreation(receipt)
                return
            }
            _ = try request(receipt.transferID)
            let previous = try rawReceipt(receipt.transferID)
            if previous.status == .submitted || previous.status == .installed {
                guard receipt == previous else { throw StoreError.invalidReceipt }
                return
            }
            try writeReceipt(receipt)
        }
    }

    private func recordCreation(_ receipt: MiniAppAuthoringTransferReceipt) throws {
        _ = try creationRequest(receipt.transferID)
        let previous = try rawReceipt(receipt.transferID)
        guard receipt.status != .installed, receipt.installedPackageID == nil,
              receipt.installationTransferID == nil || receipt.installationTransferID == previous.installationTransferID,
              receipt.conversationID == nil || previous.conversationID == nil || receipt.conversationID == previous.conversationID,
              receipt.userMessageID == nil || previous.userMessageID == nil || receipt.userMessageID == previous.userMessageID
        else { throw StoreError.invalidReceipt }
        let conversationID = receipt.conversationID ?? previous.conversationID
        let messageID = receipt.userMessageID ?? previous.userMessageID
        if receipt.status == .submitted {
            guard conversationID != nil, messageID != nil else { throw StoreError.invalidReceipt }
        }
        if previous.status == .submitted || previous.userMessageID != nil {
            guard receipt.status == .submitted || receipt.status == .failed else { throw StoreError.invalidReceipt }
        } else if previous.status == .received {
            guard receipt.status != .queued else { throw StoreError.invalidReceipt }
        }
        try writeReceipt(.init(transferID: receipt.transferID, status: receipt.status,
            conversationID: conversationID, userMessageID: messageID,
            installationTransferID: previous.installationTransferID,
            message: receipt.message, updatedAt: receipt.updatedAt))
    }

    private func validateInstallationLink(_ transfer: MiniAppAuthoringTransfer, creationID: UUID) throws {
        _ = try creationRequest(creationID)
        guard transfer.purpose == .install, transfer.creationRequestID == creationID,
              transfer.id != creationID else { throw StoreError.invalidReceipt }
        let previous = try rawReceipt(creationID)
        guard previous.conversationID != nil, previous.userMessageID != nil else { throw StoreError.invalidReceipt }
        if let existing = previous.installationTransferID, existing != transfer.id {
            _ = try linkedInstallation(existing, creationID: creationID)
            guard try rawReceipt(existing).status == .failed else { throw StoreError.invalidReceipt }
        }
    }

    private func linkedInstallation(_ id: UUID, creationID: UUID) throws -> MiniAppAuthoringTransfer {
        let transfer = try request(id)
        guard transfer.purpose == .install, transfer.creationRequestID == creationID else { throw StoreError.invalidReceipt }
        return transfer
    }

    private func linkInstallation(_ transfer: MiniAppAuthoringTransfer, creationID: UUID) throws {
        try validateInstallationLink(transfer, creationID: creationID)
        let previous = try rawReceipt(creationID)
        if previous.installationTransferID == transfer.id { return }
        try writeReceipt(.init(transferID: creationID, status: previous.status,
            conversationID: previous.conversationID, userMessageID: previous.userMessageID,
            installationTransferID: transfer.id, message: previous.message))
    }

    private func header(_ id: UUID) throws -> Header {
        let value = try JSONDecoder().decode(Header.self,
            from: Data(contentsOf: directory(id).appending(path: "request.json")))
        guard value.id == id, value.schemaVersion == 1 else { throw StoreError.invalidRequest }
        return value
    }

    private func rawReceipt(_ id: UUID) throws -> MiniAppAuthoringTransferReceipt {
        let receipt = try JSONDecoder().decode(MiniAppAuthoringTransferReceipt.self,
            from: Data(contentsOf: directory(id).appending(path: "receipt.json")))
        guard receipt.transferID == id else { throw StoreError.invalidReceipt }
        return receipt
    }

    private func writeReceipt(_ receipt: MiniAppAuthoringTransferReceipt) throws {
        try encoder.encode(receipt).write(
            to: directory(receipt.transferID).appending(path: "receipt.json"), options: .atomic)
    }

    private func requestIDs() throws -> [UUID] {
        try FileManager.default.contentsOfDirectory(at: root,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey]).compactMap { url in
                guard let id = UUID(uuidString: url.lastPathComponent) else { return nil }
                let values = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                guard values.isDirectory == true, values.isSymbolicLink != true else { throw StoreError.invalidRequest }
                return id
            }
    }

    /// The original cross-app transport's flock pattern protects this store's
    /// link/receipt read-modify-write operations across windows and processes.
    private func transaction<Value>(_ operation: () throws -> Value) throws -> Value {
        let descriptor = open(root.appending(path: ".lock").path, O_CREAT | O_RDWR, mode_t(0o600))
        guard descriptor >= 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
        defer { _ = close(descriptor) }
        while flock(descriptor, LOCK_EX) != 0 {
            guard errno == EINTR else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
        }
        defer { _ = flock(descriptor, LOCK_UN) }
        return try operation()
    }

    private var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    private func directory(_ id: UUID) -> URL {
        root.appending(path: id.uuidString.lowercased(), directoryHint: .isDirectory)
    }
}
