#if canImport(UIKit)
import Foundation
import HanlinExtensionContracts
import HanlinLocalization
import HanlinPlatformContracts
import HanlinScriptExtensions
import HanlinScriptStore
import HanlinShareExtensionUI
import HanlinTranslationUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Optional native MiniApp adapter over the original Share Inbox and renderer.
/// Ordinary shared items continue through HanlinShareViewController unchanged.
open class HanlinMiniAppShareViewController: HanlinShareViewController {
    open override func handleCommittedBatch(
        _ batch: HanlinShareBatch, store inbox: HanlinShareInboxStore
    ) async throws -> Bool {
        guard let shared = try HanlinSharedMiniAppRequest.fromCommittedBatch(
            batch, inbox: inbox,
            store: HanlinScriptExtensionStore(hostConfiguration: hostConfiguration)
        ) else { return false }
        let store = try HanlinScriptExtensionStore(hostConfiguration: hostConfiguration)
        let request = try shared.validatedPresentation(in: store)
        let executor = HanlinInvocationExecutor(store: store)
        let receipt = try await executor.execute(shared.command) { [weak self] command in
            guard command.id == shared.invocationID else {
                throw HanlinSharedMiniAppRequestError.invalidRequest
            }
            // UI only begins inside the handler after the original fenced claim.
            // An existing running/terminal receipt must never open a second UI.
            guard let self else { throw CancellationError() }
            _ = try shared.validatedPresentation(in: store)
            return try await self.present(request: request, store: store)
        }
        // Inspect the actual terminal receipt even when the outer task was
        // cancelled. A failed tombstone/commit must not become a false cancel ACK.
        guard let receipt, receipt.invocationID == shared.invocationID else {
            throw HanlinMiniAppShareError.resultUnavailable
        }
        switch receipt.status {
        case .succeeded:
            let file = try HanlinShortcutResultFile.make(receipt.value ?? .null)
            let data = file.data
            let provider = NSItemProvider()
            provider.suggestedName = file.filename
            provider.registerDataRepresentation(
                forTypeIdentifier: (file.type ?? .data).identifier, visibility: .all
            ) { completion in
                completion(data, nil)
                return nil
            }
            let item = NSExtensionItem()
            item.attachments = [provider]
            // Returning items is the supported extension-host handoff. Shortcuts'
            // forwarding behavior is separately qualified; exact-ID Get Result
            // reads this same already-committed receipt when needed.
            completeSharing(returningItems: [item])
        case .cancelled:
            throw CancellationError()
        default:
            throw HanlinMiniAppShareError.resultUnavailable
        }
        return true
    }

    private func present(
        request: HanlinNativePresentationRequest, store: HanlinScriptExtensionStore
    ) async throws -> HanlinValue {
        let session = HanlinMiniAppShareSession(request: request, store: store)
        return try await withTaskCancellationHandler {
            // Always enter the awaited session. A pre-wait cancellation must
            // not let an unstructured onCancel task outlive the receipt commit.
            return try await session.wait {
                let view = HanlinMiniAppShareView(session: session) { [weak self] in
                    self?.cancelSharing()
                }
                try presentInteractiveContent(UIHostingController(rootView: view))
            }
        } onCancel: {
            Task { @MainActor in await session.cancel() }
        }
    }
}

private enum HanlinMiniAppShareError: Error, LocalizedError {
    case resultUnavailable
    var errorDescription: String? {
        String(localized: "The shared action could not finish. Cancel and try again.", bundle: HanlinLocalization.bundle)
    }
}

private struct HanlinMiniAppShareView: View {
    @ObservedObject var session: HanlinMiniAppShareSession
    let cancel: () -> Void

    var body: some View {
        let generation = session.generation
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HanlinNativePresentationContentView(
                        request: session.request, store: session.store,
                        onExecution: { session.received($0, generation: generation) },
                        onLoadingChanged: { session.loadingChanged($0, generation: generation) }
                    )
                    .id(generation)
                    .disabled(session.isConfirming || session.isClosing)
                    if let error = session.errorMessage {
                        Text(error).foregroundStyle(.red)
                            .accessibilityIdentifier("hanlin.share.confirmationError")
                        Button {
                            session.refresh()
                        } label: {
                            Text(String(localized: "Try again", bundle: HanlinLocalization.bundle))
                        }
                        .disabled(session.isLoading || session.isConfirming || session.isClosing)
                    }
                    if !session.isLoading, session.revision == nil, !session.isClosing {
                        Text(String(localized: "Waiting for a MiniApp result…", bundle: HanlinLocalization.bundle))
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("hanlin.share.waitingForResult")
                    }
                }
                .padding()
            }
            .navigationTitle(String(localized: "MiniApp", bundle: HanlinLocalization.bundle))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        cancel()
                    } label: {
                        Text(String(localized: "Cancel", bundle: HanlinLocalization.bundle))
                    }
                    .disabled(session.isClosing)
                    .accessibilityIdentifier("hanlin.share.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        session.confirm()
                    } label: {
                        if session.isConfirming {
                            ProgressView()
                        } else {
                            Text(String(localized: "Done", bundle: HanlinLocalization.bundle))
                        }
                    }
                    .disabled(!session.canConfirm)
                    .accessibilityIdentifier("hanlin.share.confirm")
                }
            }
        }
        .interactiveDismissDisabled(session.isConfirming || session.isClosing)
    }
}
#endif
