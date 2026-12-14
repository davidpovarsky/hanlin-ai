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
        try await HanlinMiniAppSharePresentation.present(
            request: request, store: store,
            presenting: { [weak self] content in
                guard let self else { throw CancellationError() }
                try self.presentInteractiveContent(UIHostingController(rootView: content))
            },
            endingInput: { [weak self] in
                guard let self else { throw CancellationError() }
                try self.endInteractiveInput()
            },
            cancel: { [weak self] in self?.cancelSharing() }
        )
    }

    /// Scope keyboard/marked-text completion to this extension's own view tree.
    private func endInteractiveInput() throws {
        guard isViewLoaded, view.window != nil else { throw CancellationError() }
        func unmark(in candidate: UIView) -> Bool {
            if candidate.isFirstResponder {
                (candidate as? any UITextInput)?.unmarkText()
                return true
            }
            for child in candidate.subviews where unmark(in: child) { return true }
            return false
        }
        _ = unmark(in: view)
        view.endEditing(false)
    }
}

/// Reuses the original MiniApp confirmation session in an already-admitted scene.
/// This callable creates no delivery claim or Host permission. Its caller must
/// retain the original claimed command, current authority and real scene lifetime.
@MainActor
public enum HanlinMiniAppSharePresentation {
    public static func present(
        request: HanlinNativePresentationRequest,
        store: HanlinScriptExtensionStore,
        presenting: @escaping @MainActor (AnyView) throws -> Void,
        endingInput: @escaping @MainActor () throws -> Void,
        cancel: (@MainActor () -> Void)? = nil,
        validateCurrent: @escaping @MainActor () throws -> Void = {},
        mountAcknowledgement: AnyView? = nil
    ) async throws -> HanlinValue {
        guard request.requiresConfirmation == true,
              let snapshot = try store.loadReadOnly() else {
            throw HanlinNativePresentationError.unavailable
        }
        let richAppID: String?
        switch try HanlinNativePresentationExecutor.contentDescriptor(for: request, in: snapshot) {
        case .widget: richAppID = nil
        case .openUI:
            guard let record = snapshot.intentEntities.first(where: {
                $0.identity == request.identity && $0.id == request.actionName
            }), let appID = record.appID else { throw HanlinNativePresentationError.unavailable }
            richAppID = appID.rawValue
        }
        let session = HanlinMiniAppShareSession(request: request, store: store, richAppID: richAppID)
        let cancelPresentation: @MainActor () -> Void = cancel ?? {
            Task { @MainActor in await session.cancel() }
        }
        let beforeConfirm: @MainActor () -> Bool = {
            do {
                try validateCurrent()
                return true
            } catch {
                // Revocation cannot enter confirmation. The same original
                // cancellation path drains and preserves any committed winner.
                cancelPresentation()
                return false
            }
        }
        return try await withTaskCancellationHandler {
            if Task.isCancelled { await session.cancel() }
            // Even cancellation before entry is awaited through this original
            // consumer; no detached tombstone is mistaken for completion.
            return try await session.wait {
                try validateCurrent()
                let view = HanlinMiniAppShareView(
                    session: session, cancel: cancelPresentation,
                    endingInput: {
                        try validateCurrent()
                        try endingInput()
                    },
                    beforeConfirm: beforeConfirm,
                    mountAcknowledgement: mountAcknowledgement
                )
                try presenting(AnyView(view))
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
    let endingInput: @MainActor () throws -> Void
    let beforeConfirm: @MainActor () -> Bool
    let mountAcknowledgement: AnyView?

    var body: some View {
        let generation = session.generation
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if session.usesRichPresentation {
                        Group {
                            if let presentation = session.richPresentation {
                                HanlinMiniAppOpenUIContent(presentation: presentation)
                            } else if session.isLoading {
                                ProgressView()
                            }
                        }
                        .id(generation)
                        .disabled(session.isConfirming || session.isClosing)
                        .task(id: generation) { await session.prepareRich(generation: generation) }
                    } else {
                        HanlinNativePresentationContentView(
                            request: session.request, store: session.store,
                            onExecution: { session.received($0, generation: generation) },
                            onLoadingChanged: { session.loadingChanged($0, generation: generation) }
                        )
                        .id(generation)
                        .disabled(session.isConfirming || session.isClosing)
                    }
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
                    if !session.usesRichPresentation, !session.isLoading, session.revision == nil, !session.isClosing {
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
                    if let presentation = session.richPresentation {
                        HanlinMiniAppRichConfirmationButton(session: session,
                            presentation: presentation, endingInput: endingInput,
                            beforeConfirm: beforeConfirm)
                    } else {
                        Button {
                            guard beforeConfirm() else { return }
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
        }
        .interactiveDismissDisabled(session.isConfirming || session.isClosing)
        .background {
            if !session.isClosing, let mountAcknowledgement {
                mountAcknowledgement
            }
        }
    }
}

@MainActor
private struct HanlinMiniAppRichConfirmationButton: View {
    @ObservedObject var session: HanlinMiniAppShareSession
    @ObservedObject var presentation: HanlinMiniAppOpenUIPresentation
    let endingInput: @MainActor () throws -> Void
    let beforeConfirm: @MainActor () -> Bool

    var body: some View {
        Button {
            guard beforeConfirm() else { return }
            session.confirm(endingInput: endingInput)
        } label: {
            if session.isConfirming {
                ProgressView()
            } else {
                Text(String(localized: "Done", bundle: HanlinLocalization.bundle))
            }
        }
        .disabled(!session.canConfirm || !presentation.canAcknowledge)
        .accessibilityIdentifier("hanlin.share.confirm")
    }
}
#endif
