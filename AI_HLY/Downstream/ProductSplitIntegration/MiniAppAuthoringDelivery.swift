import CryptoKit
import Foundation
import HanlinProductSplit
import UIKit

@MainActor
enum MiniAppAuthoringDelivery {
    enum DeliveryError: LocalizedError {
        case companionUnavailable, packageChanged, creationNotInstalled
        var errorDescription: String? {
            switch self {
            case .companionUnavailable:
                "Hanlin MiniApps could not be opened. The package is saved in the delivery queue."
            case .packageChanged:
                "The package bytes no longer match the saved import request."
            case .creationNotInstalled:
                "The MiniApp has not finished installing."
            }
        }
    }

    nonisolated static func store() throws -> MiniAppAuthoringTransferStore {
        let container = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: "group.com.itorah.shared")
        return try .init(transportRoot: SplitAppStorageLayout.transportRoot(appGroupContainer: container))
    }

    nonisolated static func digest(_ url: URL) throws -> String {
        SHA256.hash(data: try Data(contentsOf: url, options: .mappedIfSafe))
            .map { String(format: "%02x", $0) }.joined()
    }

    nonisolated static func prepareRepair(archive: URL, originalFileName: String, diagnostics: Data) throws -> URL {
        let transfer = MiniAppAuthoringTransfer(purpose: .repair,
            originalFileName: originalFileName, archiveSHA256: try digest(archive))
        try store().enqueue(transfer, archive: archive, diagnosticsJSON: diagnostics)
        return transfer.wakeURL
    }

    nonisolated static func verifiedArchive(_ id: UUID, purpose: MiniAppAuthoringTransfer.Purpose)
        throws -> (MiniAppAuthoringTransferStore, MiniAppAuthoringTransfer, URL) {
        let store = try store()
        let transfer = try store.request(id)
        guard transfer.purpose == purpose else { throw MiniAppAuthoringTransferStore.StoreError.invalidRequest }
        let archive = try store.archiveURL(for: id)
        guard try digest(archive) == transfer.archiveSHA256 else { throw DeliveryError.packageChanged }
        return (store, transfer, archive)
    }


    nonisolated static func prepareCreation(prompt: String, engine: String) throws -> MiniAppCreationRequest {
        let request = MiniAppCreationRequest(prompt: prompt, engine: engine)
        try store().enqueueCreation(request)
        return request
    }

    /// The original generated archive is available for Studio editing only after
    /// this creation's exact linked importer acknowledges a real installed ID.
    nonisolated static func creationArchiveURL(for id: UUID) throws -> URL {
        let store = try store()
        _ = try store.creationRequest(id)
        let receipt = try store.receipt(for: id)
        guard receipt.status == .installed,
              let installedID = receipt.installedPackageID,
              !installedID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let transferID = receipt.installationTransferID else { throw DeliveryError.creationNotInstalled }
        let (_, transfer, archive) = try verifiedArchive(transferID, purpose: .install)
        guard transfer.creationRequestID == id else { throw MiniAppAuthoringTransferStore.StoreError.invalidReceipt }
        return archive
    }

    /// The tool succeeds at queueing; only the receiver's durable receipt can
    /// report an installation. It uses exactly the regular import/install path.
    static func importArchive(at url: URL, creationRequestID: UUID? = nil,
                              conversationID: UUID? = nil) async throws -> String {
        let store = try store()
        let archiveSHA256 = try digest(url)
        let transfer: MiniAppAuthoringTransfer
        if let creationRequestID {
            _ = try store.creationRequest(creationRequestID)
            let origin = try store.receipt(for: creationRequestID)
            guard let conversationID, origin.conversationID == conversationID,
                  origin.userMessageID != nil else { throw MiniAppAuthoringTransferStore.StoreError.invalidReceipt }
            if let existing = try store.installation(for: creationRequestID, archiveSHA256: archiveSHA256) {
                transfer = existing
                _ = try verifiedArchive(existing.id, purpose: .install)
            } else {
                transfer = MiniAppAuthoringTransfer(purpose: .install,
                    originalFileName: url.lastPathComponent, archiveSHA256: archiveSHA256,
                    creationRequestID: creationRequestID)
                try store.enqueue(transfer, archive: url, diagnosticsJSON: Data("{}".utf8))
            }
        } else {
            transfer = MiniAppAuthoringTransfer(purpose: .install,
                originalFileName: url.lastPathComponent, archiveSHA256: archiveSHA256)
            try store.enqueue(transfer, archive: url, diagnosticsJSON: Data("{}".utf8))
        }
        let opened = await withCheckedContinuation { continuation in
            UIApplication.shared.open(transfer.wakeURL, options: [:]) {
                continuation.resume(returning: $0)
            }
        }
        let receipt = try store.receipt(for: transfer.id)
        let message: String
        switch receipt.status {
        case .installed:
            message = receipt.message ?? "Hanlin MiniApps installed the original package and published its catalog entry."
        case .failed:
            message = receipt.message ?? "Hanlin MiniApps could not install the original package."
        case .received:
            message = "Hanlin MiniApps received the package and is validating/installing it. Query import_miniapp with transfer_id for the result."
        case .submitted:
            message = receipt.message ?? "The receiver submitted this request. Query import_miniapp with transfer_id for its result."
        case .queued:
            message = opened
                ? "The original package is queued in Hanlin MiniApps. Query import_miniapp with transfer_id for its actual installation result."
                : "The original package remains queued. Open Hanlin MiniApps and retry this wake URL."
        }
        var payload: [String: Any] = [
            "transfer_id": transfer.id.uuidString.lowercased(),
            "status": receipt.status.rawValue,
            "companion_opened": opened,
            "wake_url": transfer.wakeURL.absoluteString,
            "message": message,
            "receipt": try JSONSerialization.jsonObject(with: JSONEncoder().encode(receipt))
        ]
        if let creationRequestID { payload["creation_request_id"] = creationRequestID.uuidString.lowercased() }
        if let installedID = receipt.installedPackageID { payload["installedPackageID"] = installedID }
        return String(decoding: try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]), as: UTF8.self)
    }

    nonisolated static func status(transferID: UUID) throws -> String {
        let receipt = try store().receipt(for: transferID)
        return String(decoding: try JSONEncoder().encode(receipt), as: UTF8.self)
    }

    private static var activeImports: [UUID: Task<UUID?, Error>] = [:]
    private static var importTail: Task<Void, Never>?

    /// Returns only this delivery's failed/inspectable attempt, never a global
    /// preview owned by another window. Successful installation has no preview.
    @discardableResult
    static func receiveImport(_ id: UUID, platform: HanlinScriptingPlatform) async throws -> UUID? {
        if let active = activeImports[id] {
            return try await active.value
        }
        let predecessor = importTail
        let task = Task { @MainActor in
            if let predecessor { await predecessor.value }
            return try await performImport(id, platform: platform)
        }
        activeImports[id] = task
        importTail = Task { _ = await task.result }
        defer { activeImports[id] = nil }
        return try await task.value
    }

    private static func performImport(_ id: UUID, platform: HanlinScriptingPlatform) async throws -> UUID? {
        let (store, transfer, archive) = try verifiedArchive(id, purpose: .install)
        let previous = try store.receipt(for: id)
        if previous.status == .installed { return nil }
        try store.record(.init(transferID: id, status: .received))
        let attemptID = UUID()
        let inspectedAttemptID = await platform.importPackage(from: archive, attemptID: attemptID)
        guard inspectedAttemptID == attemptID, platform.currentImportAttemptID == attemptID,
              platform.preview?.source.contentSHA256 == transfer.archiveSHA256 else {
            let message: String
            if platform.currentImportAttemptID == attemptID, case .failed(let reason) = platform.activity { message = reason }
            else { message = "The import was replaced by another package before installation." }
            try store.record(.init(transferID: id, status: .failed, message: message))
            return attemptID
        }
        if let creationID = transfer.creationRequestID {
            let creation = try store.creationRequest(creationID)
            guard platform.authoringReport?.engine == creation.engine else {
                try store.record(.init(transferID: id, status: .failed,
                    message: "The generated package must retain source for the requested \(creation.engine) engine."))
                return attemptID
            }
        }
        guard platform.canInstallPreview else {
            let description = platform.importDiagnostics.map(\.message).joined(separator: "\n")
            try store.record(.init(transferID: id, status: .failed,
                message: description.isEmpty ? "Import validation did not succeed." : description))
            return attemptID
        }
        switch await platform.installPreview(expectedAttemptID: attemptID) {
        case .installed(let packageID):
            // The canonical store returned this exact attempt's actual result.
            // A newer preview or another package's failure cannot replace it.
            try await HanlinMiniAppsProvider(platform: platform).refreshCatalog()
            let publicationMessage = platform.widgetPublicationDiagnostics[packageID].map {
                "The package is installed, but an extension could not be published: " + $0.redactedReportString
            }
            try store.record(.init(transferID: id, status: .installed,
                installedPackageID: packageID.rawValue, message: publicationMessage))
            return nil
        case .rejected(let message):
            try store.record(.init(transferID: id, status: .failed, message: message))
            return attemptID
        }
    }
}
