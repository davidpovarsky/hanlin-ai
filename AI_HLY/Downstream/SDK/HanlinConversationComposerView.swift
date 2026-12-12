import Foundation
import HanlinHostContracts
import Observation
import SwiftUI
import SwiftData
import HanlinPlatformContracts

enum HanlinConversationSurface: Equatable { case full, composer }

/// Share this object between the transcript and a composer placed elsewhere in
/// the host's layout. The existing endpoint bridge retains one live ChatView
/// owner and all of its original bindings, callbacks and generation checks.
@MainActor @Observable
public final class HanlinConversationPresentation {
    public let conversationID: UUID
    public var transcriptBottomInset: CGFloat = 0
    public private(set) var composerHeight: CGFloat = 0
    let context: HanlinApplicationContext
    let bridge = HanlinActiveComposerSessionBridge()
    @ObservationIgnored private var isPreparingSharedBatch = false

    public init(context: HanlinApplicationContext, conversationID: UUID) throws {
        _ = try context.record(conversationID)
        self.context = context
        self.conversationID = conversationID
        bridge.expectedActiveSessionID = conversationID
    }

    public var isReady: Bool { bridge.activeEndpoint?.isReadyToSend == true }
    public var isRunning: Bool { bridge.activeEndpoint?.isResponding.wrappedValue == true }
    public var draft: String {
        get { bridge.activeEndpoint?.currentMessage ?? "" }
        set { bridge.activeEndpoint?.message.wrappedValue = newValue }
    }

    /// Seeds only an empty draft owned by this exact displayed lifetime.
    /// A pre-mount call throws and is never queued. Native edits take precedence;
    /// this neither sends a message nor changes the selected conversation.
    @discardableResult
    public func seedDraftIfEmpty(_ text: String, for lifetime: HanlinConversationLifetime) throws -> Bool {
        try Task.checkCancellation()
        guard lifetime.context === context, lifetime.conversationID == conversationID else {
            throw HanlinHostError.staleContext
        }
        try lifetime.validateMountedSource()
        let record = try context.record(conversationID)
        guard let endpoint = bridge.activeEndpoint,
              bridge.expectedActiveSessionID == conversationID,
              endpoint.sessionID == conversationID, endpoint.chatRecord === record,
              endpoint.ownsDisplayedLifetime?(lifetime) == true else {
            throw HanlinHostError.staleContext
        }
        try endpoint.validateInputOwner?()
        try lifetime.validateMountedSource()
        try Task.checkCancellation()
        // Source/input validators may synchronously revoke or replace the mount.
        guard let current = bridge.activeEndpoint,
              bridge.expectedActiveSessionID == conversationID,
              current.sessionID == conversationID,
              current.registrationToken == endpoint.registrationToken,
              current.chatRecord === record,
              current.ownsDisplayedLifetime?(lifetime) == true else {
            throw HanlinHostError.staleContext
        }
        let isBusy = current.isResponding.wrappedValue
        let latestDraft = current.currentMessage
        try Task.checkCancellation()
        // Bindings and the native getter can also reenter. The final witness is
        // pure and belongs to the actual ChatView owner; no host callback follows.
        guard let original = bridge.activeEndpoint,
              bridge.expectedActiveSessionID == conversationID,
              original.sessionID == conversationID,
              original.registrationToken == endpoint.registrationToken,
              original.chatRecord === record,
              record.id == conversationID, !record.isDeleted,
              record.modelContext === context.modelContainer.mainContext,
              original.ownsDisplayedLifetime?(lifetime) == true else {
            throw HanlinHostError.staleContext
        }
        guard !isBusy else { throw HanlinComposerInputCommitError.busy }
        guard latestDraft.isEmpty, !text.isEmpty else { return false }
        original.message.wrappedValue = text
        return true
    }

    public var capabilityAttachments: [HanlinCapabilityAttachment] {
        get { bridge.activeEndpoint?.capabilityDraft?.capabilitySnapshot ?? [] }
        set { bridge.activeEndpoint?.capabilityDraft?.capabilityAttachments = newValue }
    }

    public var availableCapabilities: [HanlinComposerCapabilityDescriptor] {
        let toolPreparation = context.configuration.toolPreparation
        guard let rows = try? context.modelContainer.mainContext.fetch(FetchDescriptor<AllModels>()) else {
            return HanlinComposerCapabilities.catalog(agentModels: [], toolPreparation: toolPreparation)
        }
        return HanlinComposerCapabilities.catalog(agentModels: rows, toolPreparation: toolPreparation)
    }

    @discardableResult
    public func send() -> Bool { bridge.performSendUser(expectedSessionID: conversationID) }
    /// Commits a currently mounted form before the original synchronous send.
    /// Failure preserves the latest draft and is surfaced to the calling host.
    /// The legacy synchronous send() returns false while this await is needed.
    @discardableResult
    public func sendCommittingInput() async throws -> Bool {
        try await bridge.performSendUserCommittingInput(expectedSessionID: conversationID)
    }
    @discardableResult
    public func stop() -> Bool { bridge.performCancel(expectedSessionID: conversationID) }

    /// Adds an immutable Share Inbox batch to this mounted original Composer.
    /// Preparation keeps the source batch and uses the existing verified file
    /// copies. It never sends a message or changes the selected conversation.
    public func appendSharedBatch(_ batchID: UUID) async throws {
        try Task.checkCancellation()
        guard !isPreparingSharedBatch else { throw HanlinComposerInputCommitError.busy }
        let endpoint = try sharedDraftEndpoint()
        isPreparingSharedBatch = true
        defer { isPreparingSharedBatch = false }

        let prepared = try await context.prepareSharedDraft(
            batchID: batchID,
            availableFileSlots: 5 - endpoint.selectedDocumentURLs.wrappedValue.count
        )
        do {
            let current = try sharedDraftEndpoint(matching: endpoint)
            guard current.selectedDocumentURLs.wrappedValue.count + prepared.files.count <= 5 else {
                throw ChavrusaShareDraftError.fileLimit
            }
            // Read the original draft owner again after preparation so typing
            // during the await is preserved, including native unrendered edits.
            if !prepared.text.isEmpty {
                let message = current.currentMessage
                current.message.wrappedValue = message.isEmpty
                    ? prepared.text : message + "\n\n" + prepared.text
            }
            current.selectedDocumentURLs.wrappedValue.append(contentsOf: prepared.files)
        } catch {
            await context.discardPreparedSharedDraft(prepared)
            throw error
        }
    }

    private func sharedDraftEndpoint(
        matching previous: HanlinActiveComposerSessionBridge.Endpoint? = nil
    ) throws -> HanlinActiveComposerSessionBridge.Endpoint {
        try Task.checkCancellation()
        guard let endpoint = bridge.activeEndpoint,
              endpoint.sessionID == conversationID,
              bridge.expectedActiveSessionID == conversationID else { throw CancellationError() }
        try endpoint.validateInputOwner?()
        try Task.checkCancellation()
        // The host validator can revoke the mount synchronously. Re-read the
        // original registration before touching any live draft binding.
        guard let current = bridge.activeEndpoint,
              current.sessionID == conversationID,
              bridge.expectedActiveSessionID == conversationID,
              current.registrationToken == endpoint.registrationToken,
              current.chatRecord === endpoint.chatRecord,
              !current.isResponding.wrappedValue else { throw CancellationError() }
        if let previous {
            guard current.registrationToken == previous.registrationToken,
                  current.chatRecord === previous.chatRecord else { throw CancellationError() }
        }
        guard current.chatRecord === (try context.record(conversationID)) else {
            throw CancellationError()
        }
        return current
    }

    func measuredComposer(_ height: CGFloat) {
        guard height.isFinite, height >= 0, abs(composerHeight - height) > 1 else { return }
        composerHeight = height
    }
}

/// The original transcript/state owner with its composer hosted through the
/// shared presentation object. Mount one transcript for each presentation.
@MainActor
public struct HanlinConversationTranscriptView: View {
    private let presentation: HanlinConversationPresentation

    public init(presentation: HanlinConversationPresentation) {
        self.presentation = presentation
    }

    public var body: some View {
        HanlinResolvedConversationView(destination: .init(conversationID: presentation.conversationID),
            externalComposerBottomInset: presentation.transcriptBottomInset)
            .environment(\.hanlinExternalCompactComposerHost, true)
            .environment(\.hanlinExternalDockHeight, presentation.composerHeight)
            .environment(\.hanlinComposerSessionBridge, presentation.bridge)
            .hanlinApplicationContext(presentation.context)
    }
}

/// Use the context initializer for an original composer with no transcript.
/// Use the presentation initializer beside HanlinConversationTranscriptView to
/// place that same conversation's composer anywhere in the host layout.
@MainActor
public struct HanlinConversationComposerView: View {
    private let context: HanlinApplicationContext
    private let conversationID: UUID
    private let presentation: HanlinConversationPresentation?
    private let availableWorkspaceSize: CGSize
    @FocusState private var inputIsActive: Bool

    public init(context: HanlinApplicationContext, conversationID: UUID,
                availableWorkspaceSize: CGSize = .zero) {
        self.context = context
        self.conversationID = conversationID
        self.presentation = nil
        self.availableWorkspaceSize = availableWorkspaceSize
    }

    public init(presentation: HanlinConversationPresentation,
                availableWorkspaceSize: CGSize = .zero) {
        self.context = presentation.context
        self.conversationID = presentation.conversationID
        self.presentation = presentation
        self.availableWorkspaceSize = availableWorkspaceSize
    }

    public var body: some View {
        Group {
            if let presentation {
                if let endpoint = presentation.bridge.activeEndpoint,
                   endpoint.sessionID == conversationID {
                    HanlinMountedComposerContent(endpoint: endpoint,
                        isInputActive: $inputIsActive,
                        availableWorkspaceSize: availableWorkspaceSize)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                            presentation.measuredComposer($0)
                        }
                }
            } else {
                HanlinResolvedConversationView(destination: .init(conversationID: conversationID),
                    surface: .composer, availableComposerWorkspaceSize: availableWorkspaceSize == .zero ? nil : availableWorkspaceSize)
            }
        }
        .hanlinApplicationContext(context)
    }
}
