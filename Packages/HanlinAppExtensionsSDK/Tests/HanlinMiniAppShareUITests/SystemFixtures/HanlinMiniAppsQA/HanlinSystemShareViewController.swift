import Foundation
import HanlinExtensionContracts
import HanlinMiniAppShareUI
import HanlinPlatformContracts
import HanlinScriptExtensions
import HanlinScriptStore
import UIKit
import UniformTypeIdentifiers

/// Nonshipping deterministic system-context qualification. This reuses the
/// original retained batch, admission, executor, native program and durable
/// receipt. It does not replace persistence or the NSExtensionContext.
@objc(HanlinSystemShareViewController)
final class HanlinSystemShareViewController: HanlinMiniAppShareViewController {
    override var hostConfiguration: HanlinExtensionHostConfiguration {
        (try? .load()) ?? .init()
    }

    override func handleCommittedBatch(
        _ batch: HanlinShareBatch, store inbox: HanlinShareInboxStore
    ) async throws -> Bool {
        guard let shared = try HanlinSharedMiniAppRequest.fromCommittedBatch(
            batch, inbox: inbox,
            store: HanlinScriptExtensionStore(hostConfiguration: hostConfiguration)
        ) else { return false }
        let store = try HanlinScriptExtensionStore(hostConfiguration: hostConfiguration)
        let request = try shared.validatedPresentation(in: store)
        guard case let .object(parameters) = request.parameters,
              case let .string(mode)? = parameters["qaProbe"] else {
            return try await super.handleCommittedBatch(batch, store: inbox)
        }
        guard ["successWins", "cancelWins", "persistFailure"].contains(mode) else {
            throw CocoaError(.coderInvalidValue)
        }
        let failure = HanlinSystemProbeError()
        let executor = HanlinInvocationExecutor(store: store)
        let receipt = try await executor.execute(shared.command) { [weak self] command in
            guard command.id == shared.invocationID, let self else {
                throw CancellationError()
            }
            if mode == "successWins" {
                let initial = try HanlinNativePresentationExecutor.prepare(request, store: store)
                guard case let .expo(_, context) = initial.prepared else {
                    throw HanlinNativePresentationError.unavailable
                }
                let action = HanlinWidgetActionCommand(
                    context: context, actionID: "choose", nonce: UUID().uuidString)
                let acknowledged = try HanlinNativePresentationExecutor.prepare(
                    request, store: store, action: action)
                return try HanlinNativePresentationExecutor.confirm(
                    request, revision: acknowledged.revision, store: store)
            }

            if mode == "persistFailure" {
                // This installation is unique to this fixture invocation. A real
                // filesystem obstruction makes the original tombstone write fail.
                let location = store.root.appending(path: "Packages", directoryHint: .isDirectory)
                    .appending(path: request.identity.installedPackageID.rawValue, directoryHint: .isDirectory)
                    .appending(path: "generations/1", directoryHint: .isDirectory)
                    .appending(path: "presentations")
                guard !FileManager.default.fileExists(atPath: location.path) else {
                    throw CocoaError(.fileWriteFileExists)
                }
                try Data("owned-system-qualification-obstruction".utf8).write(to: location, options: .atomic)
            }

            await MainActor.run { self.cancelSharing() }
            do {
                // The original cancellation API must publish its real tombstone,
                // even though the containing Share handler has been cancelled.
                try HanlinNativePresentationExecutor.cancel(request, store: store)
            } catch {
                await failure.record(error)
                throw error
            }
            throw CancellationError()
        }
        guard let receipt, receipt.invocationID == shared.invocationID else {
            throw CocoaError(.fileReadUnknown)
        }
        try saveProbeObservation(mode: mode, receipt: receipt, store: store,
            originalError: await failure.value)

        switch mode {
        case "successWins":
            guard receipt.status == .succeeded else {
                throw CocoaError(.coderInvalidValue)
            }
            let file = try HanlinShortcutResultFile.make(receipt.value ?? .null)
            let bytes = file.data
            let provider = NSItemProvider()
            provider.suggestedName = file.filename
            provider.registerDataRepresentation(
                forTypeIdentifier: (file.type ?? .data).identifier, visibility: .all
            ) { completion in
                completion(bytes, nil)
                return nil
            }
            let item = NSExtensionItem()
            item.attachments = [provider]
            // The real executor already committed success. handleCommittedBatch
            // is still active when this exact late cancellation happens.
            cancelSharing()
            completeSharing(returningItems: [item])
            return true
        case "cancelWins":
            guard receipt.status == .cancelled else { throw CocoaError(.coderInvalidValue) }
            throw CancellationError()
        default:
            guard receipt.status == .failed, let error = await failure.value else {
                throw CocoaError(.coderInvalidValue)
            }
            // Preserve the actual original persistence failure for the base
            // controller and real extension host; do not synthesize user-cancel.
            throw error
        }
    }

    private func saveProbeObservation(
        mode: String, receipt: HanlinInvocationReceipt, store: HanlinScriptExtensionStore,
        originalError: (any Error)?
    ) throws {
        let path = store.root.appending(path: "ResumeQueue/Receipts/\(receipt.invocationID.uuidString.lowercased()).json")
        let bytes = try Data(contentsOf: path)
        var observation: [String: Any] = [
            "mode": mode,
            "invocationID": receipt.invocationID.uuidString,
            "receiptStatus": receipt.status.rawValue,
            "observedAt": Date.now.timeIntervalSince1970,
            "beforeLateCancelAndComplete": mode == "successWins",
            "originalRecordUTF8": String(decoding: bytes, as: UTF8.self)
        ]
        if let originalError {
            let error = originalError as NSError
            observation["originalErrorDomain"] = error.domain
            observation["originalErrorCode"] = error.code
            observation["originalError"] = error.localizedDescription
        }
        let directory = store.root.deletingLastPathComponent()
            .appending(path: "SystemQualificationDiagnostics", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: observation, options: [.sortedKeys, .prettyPrinted])
            .write(to: directory.appending(path: "\(receipt.invocationID.uuidString).json"), options: .atomic)
        print("SYSTEM_TERMINAL_PROBE mode=\(mode) receipt=\(receipt.status.rawValue)")
    }
}

private actor HanlinSystemProbeError {
    private(set) var value: (any Error)?
    func record(_ error: any Error) { value = error }
}
