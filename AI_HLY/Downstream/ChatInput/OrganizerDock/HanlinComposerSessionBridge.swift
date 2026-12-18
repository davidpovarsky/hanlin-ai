import HanlinLocalization
import HanlinChatUI
import HanlinPresentationKit
import HanlinPlatformContracts
//
//  HanlinComposerSessionBridge.swift
//  AI_HLY
//
//  Strongly typed @MainActor session bridge connecting the single persistent compact
//  composer dock to the currently mounted ChatView's live @State bindings and callbacks,
//  or to the unsent compact Home draft when on the root home screen (§4.3 & §4.4).
//

import Foundation
import Observation
import SwiftData
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Environment Keys for Compact Persistent Composer Ownership

private struct HanlinExternalCompactComposerHostKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

private struct HanlinExternalDockHeightKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

/// The containing workspace owns creation and routing. In a standalone
/// consumer without this callback, no destructive substitute is offered.
private struct HanlinStartNewConversationKey: EnvironmentKey {
    static let defaultValue: (@MainActor @Sendable () -> Void)? = nil
}

private struct HanlinCompactSendFocusKey: EnvironmentKey {
    static let defaultValue: (@MainActor @Sendable (UUID, UUID) -> Void)? = nil
}

private struct HanlinComposerSessionBridgeKey: EnvironmentKey {
    static let defaultValue: HanlinActiveComposerSessionBridge? = nil
}

extension EnvironmentValues {
    var hanlinCompactSendFocus: (@MainActor @Sendable (UUID, UUID) -> Void)? {
        get { self[HanlinCompactSendFocusKey.self] }
        set { self[HanlinCompactSendFocusKey.self] = newValue }
    }

    var hanlinStartNewConversation: (@MainActor @Sendable () -> Void)? {
        get { self[HanlinStartNewConversationKey.self] }
        set { self[HanlinStartNewConversationKey.self] = newValue }
    }

    var hanlinExternalCompactComposerHost: Bool {
        get { self[HanlinExternalCompactComposerHostKey.self] }
        set { self[HanlinExternalCompactComposerHostKey.self] = newValue }
    }

    var hanlinExternalDockHeight: CGFloat {
        get { self[HanlinExternalDockHeightKey.self] }
        set { self[HanlinExternalDockHeightKey.self] = newValue }
    }

    var hanlinComposerSessionBridge: HanlinActiveComposerSessionBridge? {
        get { self[HanlinComposerSessionBridgeKey.self] }
        set { self[HanlinComposerSessionBridgeKey.self] = newValue }
    }
}

// MARK: - Original ChatView Draft Owner

// Compatibility name for original app call sites; implementation lives in HanlinChatUI.
typealias HanlinComposerDraft = HanlinChatUI.HanlinComposerDraft

// MARK: - Per-Chat Transient Draft & Attachment Cache

@MainActor
struct HanlinChatDraftSnapshot {
    struct QuoteDraft {
        weak var record: ChatRecords?
        let contextID: ObjectIdentifier?
        let ownerID: UUID
        let quotes: [HanlinMessageQuote]
    }

    var message: String
    var selectedImages: [UIImage]
    var selectedDocumentURLs: [URL]
    var selectedURLs: [String]
    var selectedPrompts: [PromptRepo]
    var selectedModelIndex: Int
    var ifKnowledge: Bool
    var ifSearch: Bool
    var ifToolUse: Bool
    var ifThink: Bool
    var ifAudio: Bool
    var ifPlanning: Bool
    var thinkingLength: Int
    var selectedImageSize: String
    var imageReversePrompt: String
    var temporaryRecord: Bool = false
    var capabilityAttachments: [HanlinCapabilityAttachment] = []
    var quoteDraft: QuoteDraft? = nil
}

/// A mounted form lends its original input commit boundary to the existing
/// composer. This value owns no draft, renderer, request, or execution queue.
@MainActor
struct HanlinComposerInputCommit {
    enum LeaveChoice: Equatable, Sendable { case save, discard }

    typealias Commit = @MainActor (
        _ validating: @escaping @MainActor () throws -> Void,
        _ continuation: @escaping @MainActor () throws -> Bool
    ) async throws -> Bool
    typealias Leave = @MainActor (
        _ choice: LeaveChoice,
        _ validatingInput: @escaping @MainActor () throws -> Void,
        _ validatingRoute: @escaping @MainActor () throws -> Void,
        _ continuation: @escaping @MainActor () throws -> Bool
    ) async throws -> Bool

    /// The existing Home UI lifetime token, never a tool invocation identity.
    let id: UUID
    let perform: Commit
    let prepareToLeave: Leave?

    // Preserve the original initializer and trailing-closure binding exactly.
    init(id: UUID, perform: @escaping Commit) {
        self.init(id: id, perform: perform, prepareToLeave: nil)
    }

    init(id: UUID, perform: @escaping Commit, prepareToLeave: Leave?) {
        self.id = id
        self.perform = perform
        self.prepareToLeave = prepareToLeave
    }
}

enum HanlinComposerInputCommitRegistration {
    case available(HanlinComposerInputCommit)
    case retired(UUID)
}

enum HanlinComposerInputCommitError: LocalizedError {
    case changedInput, replaced, busy, destinationUnavailable

    var errorDescription: String? {
        let key: String.LocalizationValue
        switch self {
        case .changedInput: key = "composer_input_changed"
        case .replaced: key = "composer_input_replaced"
        case .busy: key = "composer_input_busy"
        case .destinationUnavailable: key = "home_navigation_destination_unavailable"
        }
        return String(localized: key, table: "AgentHomeLive", bundle: HanlinLocalization.bundle)
    }
}

// MARK: - Active Composer Session Bridge

@MainActor
@Observable
final class HanlinActiveComposerSessionBridge {

    @MainActor
    struct Endpoint {
        let sessionID: UUID
        let registrationToken: UUID
        var isReadyToSend: Bool
        var chatRecord: ChatRecords
        var modelTemp: [AllModels]
        var temporaryRecord: Bool
        var respondIndex: Int

        // Live bindings into the mounted ChatView
        var selectedModelIndex: Binding<Int>
        var showScrollToBottomButton: Binding<Bool>
        var needScrollToBottomButton: Binding<Bool>
        var isMultiSelectMode: Binding<Bool>
        var selectedMessageIDs: Binding<Set<UUID>>
        var chatTemps: Binding<[ChatMessages]>

        var showTemperatureSlider: Binding<Bool>
        var temperature: Binding<Double>
        var showTopPSlider: Binding<Bool>
        var topP: Binding<Double>
        var showMaxTokensSlider: Binding<Bool>
        var maxTokens: Binding<Int>
        var showMaxMessagesNumSlider: Binding<Bool>
        var maxMessagesNum: Binding<Int>

        var message: Binding<String>
        var selectedImages: Binding<[UIImage]>
        var selectedDocumentURLs: Binding<[URL]>
        var selectedURLs: Binding<[String]>
        var selectedPrompts: Binding<[PromptRepo]>
        var showPhotoSourceOptions: Binding<Bool>

        var showModelSuggestions: Binding<Bool>
        var filteredModels: Binding<[AllModels]>

        var isResponding: Binding<Bool>
        var isFeedBack: Binding<Bool>

        var ifKnowledge: Binding<Bool>
        var ifSearch: Binding<Bool>
        var ifToolUse: Binding<Bool>
        var ifThink: Binding<Bool>
        var ifAudio: Binding<Bool>
        var ifPlanning: Binding<Bool>
        var thinkingLength: Binding<Int>

        var showKnowledgeAlert: Binding<Bool>
        var knowledgeAlertMessage: Binding<String>
        var showSearchAlert: Binding<Bool>

        var selectedImageSize: Binding<String>
        var imageReversePrompt: Binding<String>

        // Live callbacks into the mounted ChatView's authoritative production methods
        var onSelectModel: (Int) -> Void
        var onSendUser: () -> Void
        var onVoiceSend: (@MainActor (String, HanlinConversationTurnEvents) -> Void)? = nil
        var onVoiceCancel: (@MainActor (UUID) -> Void)? = nil
        var onSendObserve: () -> Void
        var onCancel: () -> Void
        var validateSendAcceptance: (() -> Bool)? = nil

        // A retained SwiftUI Binding may still carry the preceding render's
        // value during a native edit. This getter reads the very same draft
        // owner synchronously; it does not keep a second copy of the text.
        var readCurrentMessageState: (() -> NativeMultilineTextEditor.TextState?)? = nil
        var capabilityDraft: HanlinComposerDraft? = nil
        // Presentation-only value; the original endpoint retains all live ownership.
        var presentationProfile: PresentationProfile? = nil

        // Read the original mounted owner's current registration rather than a
        // copy from the previous SwiftUI render (including a just-mounted form).
        var readInputCommit: (() -> HanlinComposerInputCommit?)? = nil
        var validateInputOwner: (() throws -> Void)? = nil
        // A pure witness supplied only by the original mounted ChatView. An
        // arbitrary same-row lifetime cannot stand in for its actual owner.
        var ownsDisplayedLifetime: (@MainActor (HanlinConversationLifetime) -> Bool)? = nil
        // Leaving a still-displayed original form does not grant permission to
        // save or execute in a revoked context. Legacy endpoints keep their
        // existing validator unless they supply this narrower UI witness.
        var validateNavigationOwner: (() throws -> Void)? = nil
        var readCurrentSelectedModelID: (() -> UUID?)? = nil
        var onInputPreparationFailure: ((Error) -> Void)? = nil

        var currentMessage: String {
            readCurrentMessageState?()?.text ?? message.wrappedValue
        }

        var requiresInputCommit: Bool { readInputCommit?() != nil }

        /// No await separates final validation from the original synchronous
        /// continuation. It may retire this form by accepting a send; do not
        /// report that successful transition as a post-send stale-input error.
        func withCommittedInput(
            validating: @escaping @MainActor () throws -> Void = {},
            perform continuation: @escaping @MainActor () throws -> Bool
        ) async throws -> Bool {
            let operation = try inputCommitOperation(validating: validating, perform: continuation)
            return try await operation()
        }

        /// Capture at the original UI event, before its Task is scheduled.
        /// The returned operation never substitutes a later edited payload.
        func inputCommitOperation(
            validating: @escaping @MainActor () throws -> Void = {},
            perform continuation: @escaping @MainActor () throws -> Bool
        ) throws -> @MainActor () async throws -> Bool {
            try validateInputOwner?()
            try validating()
            guard let input = readInputCommit?() else { return { try continuation() } }
            let witness = try SendWitness(self)
            return {
                try await input.perform({
                    try Task.checkCancellation()
                    try validateInputOwner?()
                    try validating()
                    guard readInputCommit?()?.id == input.id else {
                        throw HanlinComposerInputCommitError.replaced
                    }
                    guard try SendWitness(self) == witness else {
                        throw HanlinComposerInputCommitError.changedInput
                    }
                }, continuation)
            }
        }

        /// Button and keyboard callbacks preserve the existing immediate path
        /// when no form is mounted; only a real input commit suspends sending.
        func requestSendUser() {
            guard requiresInputCommit else { onSendUser(); return }
            do {
                let operation = try inputCommitOperation { onSendUser(); return true }
                Task { @MainActor in
                    do { _ = try await operation() }
                    catch { onInputPreparationFailure?(error) }
                }
            } catch { onInputPreparationFailure?(error) }
        }

        func requestSendObserve() {
            guard requiresInputCommit else { onSendObserve(); return }
            do {
                let operation = try inputCommitOperation { onSendObserve(); return true }
                Task { @MainActor in
                    do { _ = try await operation() }
                    catch { onInputPreparationFailure?(error) }
                }
            } catch { onInputPreparationFailure?(error) }
        }

        private struct SendWitness: Equatable {
            let textState: NativeMultilineTextEditor.TextState?
            let textBytes: [UInt8]
            let imageIDs: [ObjectIdentifier]
            let documentBytes: [[UInt8]]
            let urlBytes: [[UInt8]]
            let prompts: [PromptWitness]
            let capabilityBytes: Data
            let modelID: UUID?
            let modelIndex: Int
            let temporary: Bool
            let knowledge, search, tools, think, audio, planning: Bool
            let thinkingLength: Int
            let imageSizeBytes, reversePromptBytes: [UInt8]
            let temperature, topP: Double
            let maxTokens, maxMessages: Int

            @MainActor
            init(_ endpoint: Endpoint) throws {
                textState = endpoint.readCurrentMessageState?()
                // Swift String equality treats canonically equivalent Unicode
                // as equal. A pending send must preserve the actual user bytes,
                // including endpoints without a native-editor revision witness.
                textBytes = Array((textState?.text ?? endpoint.message.wrappedValue).utf8)
                imageIDs = endpoint.selectedImages.wrappedValue.map(ObjectIdentifier.init)
                documentBytes = endpoint.selectedDocumentURLs.wrappedValue.map { Array($0.absoluteString.utf8) }
                urlBytes = endpoint.selectedURLs.wrappedValue.map { Array($0.utf8) }
                prompts = endpoint.selectedPrompts.wrappedValue.map(PromptWitness.init)
                // The original Codable value includes nested configuration
                // strings. Its Hashable equality also canonicalizes Unicode.
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.sortedKeys]
                capabilityBytes = try encoder.encode(endpoint.capabilityDraft?.capabilitySnapshot ?? [])
                modelIndex = endpoint.selectedModelIndex.wrappedValue
                if let current = endpoint.readCurrentSelectedModelID { modelID = current() }
                else { modelID = endpoint.modelTemp.indices.contains(modelIndex) ? endpoint.modelTemp[modelIndex].id : nil }
                temporary = endpoint.temporaryRecord
                knowledge = endpoint.ifKnowledge.wrappedValue
                search = endpoint.ifSearch.wrappedValue
                tools = endpoint.ifToolUse.wrappedValue
                think = endpoint.ifThink.wrappedValue
                audio = endpoint.ifAudio.wrappedValue
                planning = endpoint.ifPlanning.wrappedValue
                thinkingLength = endpoint.thinkingLength.wrappedValue
                imageSizeBytes = Array(endpoint.selectedImageSize.wrappedValue.utf8)
                reversePromptBytes = Array(endpoint.imageReversePrompt.wrappedValue.utf8)
                temperature = endpoint.temperature.wrappedValue
                topP = endpoint.topP.wrappedValue
                maxTokens = endpoint.maxTokens.wrappedValue
                maxMessages = endpoint.maxMessagesNum.wrappedValue
            }
        }
    }

    private struct PromptWitness: Equatable {
        let id: UUID
        let nameBytes: [UInt8]?
        let contentBytes: [UInt8]?
        init(_ prompt: PromptRepo) {
            id = prompt.id
            nameBytes = prompt.name.map { Array($0.utf8) }
            contentBytes = prompt.content.map { Array($0.utf8) }
        }
    }

    /// Currently mounted chat endpoint (`nil` when on Home or Library).
    private(set) var activeEndpoint: Endpoint?

    func ownsAdmittedComposer(sessionID: UUID, token: UUID) -> Bool {
        guard expectedActiveSessionID == sessionID, let endpoint = activeEndpoint else { return false }
        return endpoint.sessionID == sessionID && endpoint.registrationToken == token
    }

    /// Optional authoritative active session ID set by the workspace router to reject out-of-order registrations.
    var expectedActiveSessionID: UUID?

    /// Cached per-chat draft & attachment snapshots across compact and wide navigation switches.
    private(set) var perChatDrafts: [UUID: HanlinChatDraftSnapshot] = [:]

    /// Tracks active temporary chat IDs across layout transitions so temporary chats are excluded from recent lists and preserved on resize.
    private(set) var temporaryChatIDs: Set<UUID> = []

    /// Pending one-time first-turn handoff created from the compact Home screen.
    private(set) var pendingFirstTurn: HanlinPendingFirstTurn?

    @ObservationIgnored private var firstTurnInputPreparation:
        (submissionID: UUID, registrationToken: UUID, task: Task<Void, Never>)?

    /// One UI navigation attempt, never a queue of actions or a tool identity.
    private(set) var navigationPreparationID: UUID?
    @ObservationIgnored private var navigationPreparationTask: Task<Void, Never>?
    // The synchronous destination may unregister its own endpoint. Its separate
    // callback token detects cancellation/replacement after releasing the Task
    // handle, without reviving an obsolete failure recipient.
    @ObservationIgnored private var navigationCallbackID: UUID?

    /// One failed original UI request for its native confirmation. It is never
    /// replayed automatically, and cannot adopt a newer endpoint or Home input.
    struct NavigationFailure: Identifiable {
        let id = UUID()
        let message: String
        fileprivate let request: NavigationRequest
    }

    fileprivate struct NavigationRequest {
        let expectedSessionID: UUID?
        let endpointID: UUID?
        let registration: UUID?
        let row: ObjectIdentifier?
        let inputID: UUID?
        let validating: @MainActor () throws -> Void
        let perform: @MainActor () throws -> Void

        @MainActor func requireCurrent(_ bridge: HanlinActiveComposerSessionBridge) throws {
            try Task.checkCancellation()
            let current = bridge.activeEndpoint
            guard bridge.expectedActiveSessionID == nil || bridge.expectedActiveSessionID == expectedSessionID,
                  current?.sessionID == endpointID, current?.registrationToken == registration,
                  current.map({ ObjectIdentifier($0.chatRecord) }) == row,
                  current?.readInputCommit?()?.id == inputID else {
                throw HanlinComposerInputCommitError.replaced
            }
            try validating()
        }
    }

    private(set) var navigationFailure: NavigationFailure?
    var showsNavigationFailure = false

    /// Set of submission IDs already accepted, guaranteeing at-most-once execution.
    private(set) var completedSubmissionIDs: Set<UUID> = []

    /// Prevents temporary chat deletion in `ChatView.onDisappear` when layout mode transitions between compact and wide.
    var isTransitioningLayoutMode: Bool = false

    func beginLayoutModeTransition() {
        isTransitioningLayoutMode = true
    }

    func endLayoutModeTransition() {
        isTransitioningLayoutMode = false
    }

    func setTemporaryChat(_ isTemporary: Bool, for sessionID: UUID) {
        if isTemporary {
            temporaryChatIDs.insert(sessionID)
        } else {
            temporaryChatIDs.remove(sessionID)
        }
        if var snapshot = perChatDrafts[sessionID] {
            snapshot.temporaryRecord = isTemporary
            perChatDrafts[sessionID] = snapshot
        }
    }

    func isTemporaryChat(_ sessionID: UUID) -> Bool {
        temporaryChatIDs.contains(sessionID) || (perChatDrafts[sessionID]?.temporaryRecord == true)
    }

    // MARK: - Home ("new") Unsent Draft State

    /// Unpersisted placeholder record used only for binding compatibility while on the compact Home root.
    /// Never inserted into SwiftData `ModelContext`.
    let homePlaceholderRecord = ChatRecords(
        name: HanlinConversationCreation.defaultTitle,
        type: "chat",
        lastEdited: Date()
    )

    let homeDraft = HanlinComposerDraft()
    var homeMessage: String {
        get { homeDraft.text }
        set { homeDraft.text = newValue }
    }
    var homeSelectedImages: [UIImage] = []
    var homeSelectedDocumentURLs: [URL] = []
    var homeSelectedURLs: [String] = []
    var homeSelectedPrompts: [PromptRepo] = []
    var homeSelectedModelIndex: Int = 0
    var homeIfKnowledge: Bool = false
    var homeIfSearch: Bool = false
    var homeIfToolUse: Bool = true
    var homeIfThink: Bool = false
    var homeIfAudio: Bool = false
    var homeIfPlanning: Bool = false
    var homeThinkingLength: Int = 0
    var homeSelectedImageSize: String = "square"
    var homeImageReversePrompt: String = ""
    var homeTemperature: Double = 0.8
    var homeTopP: Double = 0.9
    var homeMaxTokens: Int = 2048
    var homeMaxMessagesNum: Int = 20
    var homeShowTemperatureSlider: Bool = false
    var homeShowTopPSlider: Bool = false
    var homeShowMaxTokensSlider: Bool = false
    var homeShowMaxMessagesNumSlider: Bool = false
    var homeShowPhotoSourceOptions: Bool = false
    var homeShowModelSuggestions: Bool = false
    var homeFilteredModels: [AllModels] = []
    var homeShowKnowledgeAlert: Bool = false
    var homeKnowledgeAlertMessage: String = ""
    var homeShowSearchAlert: Bool = false
    var homeIsFeedBack: Bool = false

    init() {}

    // MARK: - Endpoint Registration & Generation Protection (§4.3)

    typealias QuoteSend = HanlinDraftPersistence.CapturedWriter.QuoteSend
    @ObservationIgnored private var quoteSends: [QuoteSend] = []

    func trackQuoteSend(_ receipt: QuoteSend) {
        quoteSends.append(receipt)
    }

    func forgetQuoteSend(_ receipt: QuoteSend) {
        quoteSends.removeAll { $0 === receipt }
    }

    func pendingQuoteIDs(for draft: HanlinComposerDraft, record: ChatRecords) -> Set<UUID> {
        quoteSends.reduce(into: Set<UUID>()) { $0.formUnion($1.pendingIDs(for: draft, record: record)) }
    }

    // A successor writer has no local receipt. Only an existing owner of the
    // staged generation can attach its terminal comparison to that receipt.
    func observeQuoteRetirement(_ capture: HanlinDraftPersistence.CapturedWriter.Retirement,
                                of draft: HanlinComposerDraft, record: ChatRecords, excluding local: QuoteSend?) {
        for receipt in quoteSends where receipt !== local {
            receipt.observeRetirement(capture, of: draft, record: record)
        }
    }

    func acknowledgeQuotes(_ receipt: QuoteSend, record: ChatRecords, conversationID: UUID) {
        defer { forgetQuoteSend(receipt) }
        guard let saved = perChatDrafts[conversationID]?.quoteDraft,
              saved.record === record, saved.contextID == record.modelContext.map({ ObjectIdentifier($0) }),
              receipt.owns(saved.ownerID) else { return }
        let remaining = saved.quotes.filter { !receipt.quoteIDs.contains($0.id) }
        perChatDrafts[conversationID]?.quoteDraft = .init(record: record, contextID: saved.contextID,
            ownerID: saved.ownerID, quotes: remaining)
    }

    /// Nil means this mount must fall back to the row. An empty array records
    /// the original owner's removal of the final quote.
    func restorableQuotes(sessionID: UUID, record: ChatRecords,
                          draft: HanlinComposerDraft) -> [HanlinMessageQuote]? {
        quoteSource(sessionID: sessionID, record: record, draft: draft)?.quotes
    }

    private func quoteSource(sessionID: UUID, record: ChatRecords,
                             draft: HanlinComposerDraft) -> (owner: UUID, quotes: [HanlinMessageQuote])? {
        guard expectedActiveSessionID == nil || expectedActiveSessionID == sessionID,
              pendingFirstTurn?.targetChatID != sessionID, record.id == sessionID, !record.isDeleted,
              !draft.hasEditedQuotes, draft.quoteSnapshot.isEmpty,
              let cached = perChatDrafts[sessionID] else { return nil }

        // Same-row handoff may precede unregister and the final autosave.
        // Consult the outgoing owner before its last published snapshot.
        let candidate: HanlinChatDraftSnapshot.QuoteDraft?
        if let current = activeEndpoint, current.sessionID == sessionID {
            guard current.chatRecord === record else { return nil }
            candidate = captureQuoteDraft(from: current)
        } else {
            candidate = cached.quoteDraft
        }
        guard let saved = candidate, saved.record === record,
              saved.contextID == record.modelContext.map({ ObjectIdentifier($0) }),
              saved.ownerID != draft.snapshot.ownerID else { return nil }
        return (saved.ownerID, HanlinDraftPersistence.liveQuotes(saved.quotes, in: record))
    }

    func restoreCachedDraftIfNeeded(into endpoint: Endpoint) {
        guard pendingFirstTurn?.targetChatID != endpoint.sessionID,
              let cached = perChatDrafts[endpoint.sessionID] else {
            return
        }
        if endpoint.currentMessage.isEmpty && !cached.message.isEmpty {
            endpoint.message.wrappedValue = cached.message
            if endpoint.chatRecord.modelContext != nil {
                endpoint.chatRecord.input = cached.message
            }
        }
        if endpoint.selectedImages.wrappedValue.isEmpty && !cached.selectedImages.isEmpty {
            endpoint.selectedImages.wrappedValue = cached.selectedImages
        }
        if endpoint.selectedDocumentURLs.wrappedValue.isEmpty && !cached.selectedDocumentURLs.isEmpty {
            endpoint.selectedDocumentURLs.wrappedValue = cached.selectedDocumentURLs
        }
        if endpoint.selectedURLs.wrappedValue.isEmpty && !cached.selectedURLs.isEmpty {
            endpoint.selectedURLs.wrappedValue = cached.selectedURLs
        }
        if endpoint.selectedPrompts.wrappedValue.isEmpty && !cached.selectedPrompts.isEmpty {
            endpoint.selectedPrompts.wrappedValue = cached.selectedPrompts
        }
        if endpoint.capabilityDraft?.capabilityAttachments.isEmpty == true {
            endpoint.capabilityDraft?.capabilityAttachments = cached.capabilityAttachments
        }
        if let draft = endpoint.capabilityDraft,
           let source = quoteSource(sessionID: endpoint.sessionID, record: endpoint.chatRecord, draft: draft) {
            if source.quotes.isEmpty { draft.clearQuotes() }
            for quote in source.quotes { draft.attachQuote(quote) }
            for receipt in quoteSends {
                receipt.inherit(from: source.owner, into: draft, record: endpoint.chatRecord)
            }
        }
        endpoint.ifKnowledge.wrappedValue = cached.ifKnowledge
        endpoint.ifSearch.wrappedValue = cached.ifSearch
        endpoint.ifToolUse.wrappedValue = cached.ifToolUse
        endpoint.ifThink.wrappedValue = cached.ifThink
        endpoint.ifAudio.wrappedValue = cached.ifAudio
        endpoint.ifPlanning.wrappedValue = cached.ifPlanning
        endpoint.thinkingLength.wrappedValue = cached.thinkingLength
        endpoint.selectedImageSize.wrappedValue = cached.selectedImageSize
        endpoint.imageReversePrompt.wrappedValue = cached.imageReversePrompt
        // The mounted chat resolves an explicit UUID before registration, including
        // an unavailable selection (-1). A stale draft index must not undo that.
        // Index-only legacy conversations keep their existing draft restore policy.
        if endpoint.chatRecord.selectedModelID == nil,
           endpoint.modelTemp.indices.contains(cached.selectedModelIndex),
           !endpoint.modelTemp[cached.selectedModelIndex].isHidden {
            endpoint.selectedModelIndex.wrappedValue = cached.selectedModelIndex
        }
    }

    func register(endpoint: Endpoint) {
        if let expectedID = expectedActiveSessionID, endpoint.sessionID != expectedID {
            return
        }
        if let current = activeEndpoint,
           current.registrationToken != endpoint.registrationToken || current.sessionID != endpoint.sessionID {
            if current.sessionID != endpoint.sessionID {
                // The new chat can register before the old chat unregisters.
                // Capture its live quotes without recreating a cleared draft.
                perChatDrafts[current.sessionID]?.quoteDraft = captureQuoteDraft(from: current)
            }
            cancelNavigationPreparation()
        }
        restoreCachedDraftIfNeeded(into: endpoint)
        activeEndpoint = endpoint
        snapshotDraft(from: endpoint)
        fulfillPendingFirstTurnIfReady()
    }

    /// Replace only this exact mounted UI owner. In particular, an unavailable
    /// Scene must not restore an older cached draft or borrow a newer token.
    @discardableResult
    func replaceOwnedUnavailableEndpoint(_ endpoint: Endpoint, replacing token: UUID) -> Bool {
        guard !endpoint.isReadyToSend,
              expectedActiveSessionID == nil || expectedActiveSessionID == endpoint.sessionID,
              let current = activeEndpoint, current.registrationToken == token,
              current.sessionID == endpoint.sessionID, current.chatRecord === endpoint.chatRecord else { return false }
        cancelNavigationPreparation()
        activeEndpoint = endpoint
        snapshotDraft(from: endpoint)
        return true
    }

    /// A genuine reappearance may restore an unavailable UI projection only
    /// into an empty registry whose router still explicitly selects that Chat.
    /// It never admits execution or restores cached values over current input.
    @discardableResult
    func registerUnavailableEndpointIfVacant(_ endpoint: Endpoint) -> Bool {
        guard !endpoint.isReadyToSend, activeEndpoint == nil,
              expectedActiveSessionID == endpoint.sessionID else { return false }
        activeEndpoint = endpoint
        snapshotDraft(from: endpoint)
        return true
    }

    func update(endpoint: Endpoint) {
        guard let current = activeEndpoint,
              current.sessionID == endpoint.sessionID,
              current.registrationToken == endpoint.registrationToken,
              current.chatRecord === endpoint.chatRecord else {
            // A retained old mount cannot overwrite the newer same-chat
            // owner's cached draft even when it cannot replace its endpoint.
            if activeEndpoint?.sessionID == endpoint.sessionID { return }
            // Even when not the compact external activeEndpoint (e.g. wide split view), keep per-chat draft snapshot fresh
            if expectedActiveSessionID == nil || expectedActiveSessionID == endpoint.sessionID {
                snapshotDraft(from: endpoint)
            }
            return
        }
        activeEndpoint = endpoint
        snapshotDraft(from: endpoint)
        fulfillPendingFirstTurnIfReady()
    }

    func unregister(sessionID: UUID, token: UUID) {
        guard let current = activeEndpoint,
              current.sessionID == sessionID,
              current.registrationToken == token else {
            return
        }
        cancelNavigationPreparation()
        snapshotDraft(from: current)
        activeEndpoint = nil

        if let pending = pendingFirstTurn,
           pending.targetChatID == sessionID,
           pending.isPendingHandoff {
            restoreHomeDraft(from: pending)
            var cancelled = pending
            cancelled.status = .cancelled(reason: "Target chat view disappeared before first-turn handoff completed.")
            pendingFirstTurn = cancelled
        }
    }

    func snapshotDraft(from endpoint: Endpoint) {
        if endpoint.temporaryRecord {
            temporaryChatIDs.insert(endpoint.sessionID)
        } else {
            temporaryChatIDs.remove(endpoint.sessionID)
        }
        perChatDrafts[endpoint.sessionID] = HanlinChatDraftSnapshot(
            message: endpoint.currentMessage,
            selectedImages: endpoint.selectedImages.wrappedValue,
            selectedDocumentURLs: endpoint.selectedDocumentURLs.wrappedValue,
            selectedURLs: endpoint.selectedURLs.wrappedValue,
            selectedPrompts: endpoint.selectedPrompts.wrappedValue,
            selectedModelIndex: endpoint.selectedModelIndex.wrappedValue,
            ifKnowledge: endpoint.ifKnowledge.wrappedValue,
            ifSearch: endpoint.ifSearch.wrappedValue,
            ifToolUse: endpoint.ifToolUse.wrappedValue,
            ifThink: endpoint.ifThink.wrappedValue,
            ifAudio: endpoint.ifAudio.wrappedValue,
            ifPlanning: endpoint.ifPlanning.wrappedValue,
            thinkingLength: endpoint.thinkingLength.wrappedValue,
            selectedImageSize: endpoint.selectedImageSize.wrappedValue,
            imageReversePrompt: endpoint.imageReversePrompt.wrappedValue,
            temporaryRecord: endpoint.temporaryRecord,
            capabilityAttachments: endpoint.capabilityDraft?.capabilitySnapshot ?? [],
            quoteDraft: captureQuoteDraft(from: endpoint)
        )
    }

    private func captureQuoteDraft(from endpoint: Endpoint) -> HanlinChatDraftSnapshot.QuoteDraft? {
        guard endpoint.chatRecord.id == endpoint.sessionID, !endpoint.chatRecord.isDeleted else { return nil }
        let contextID = endpoint.chatRecord.modelContext.map { ObjectIdentifier($0) }
        if let draft = endpoint.capabilityDraft {
            let quotes = draft.quoteSnapshot.filter { $0.conversationID == endpoint.sessionID }
            if !quotes.isEmpty || (draft.hasEditedQuotes && draft.quoteSnapshot.isEmpty) {
                return .init(record: endpoint.chatRecord, contextID: contextID,
                    ownerID: draft.snapshot.ownerID, quotes: quotes)
            }
        }
        // An unavailable projection has no new draft to publish. Keep only a
        // matching original snapshot, including an explicit empty removal.
        guard !endpoint.isReadyToSend, let saved = perChatDrafts[endpoint.sessionID]?.quoteDraft,
              saved.record === endpoint.chatRecord, saved.contextID == contextID else { return nil }
        return saved
    }

    func clearCachedDraft(for sessionID: UUID) {
        perChatDrafts.removeValue(forKey: sessionID)
        temporaryChatIDs.remove(sessionID)
    }

    // MARK: - Guarded Action Dispatch (§4.3)

    @discardableResult
    func performSendUser(expectedSessionID: UUID) -> Bool {
        guard activeEndpoint?.requiresInputCommit != true else { return false }
        return dispatchSendUser(expectedSessionID: expectedSessionID)
    }

    private func dispatchSendUser(expectedSessionID: UUID) -> Bool {
        guard let endpoint = activeEndpoint,
              endpoint.sessionID == expectedSessionID,
              endpoint.isReadyToSend,
              !endpoint.isResponding.wrappedValue,
              endpoint.modelTemp.indices.contains(endpoint.selectedModelIndex.wrappedValue) else {
            return false
        }
        guard ChatViewBottom.shouldEnableSend(
            message: endpoint.currentMessage,
            selectedImagesCount: endpoint.selectedImages.wrappedValue.count,
            selectedDocumentsCount: endpoint.selectedDocumentURLs.wrappedValue.count,
            selectedPromptsCount: endpoint.selectedPrompts.wrappedValue.count,
            selectedCapabilitiesCount: endpoint.capabilityDraft?.capabilityAttachments.count ?? 0,
            isResponding: endpoint.isResponding.wrappedValue
        ) else {
            return false
        }
        endpoint.onSendUser()
        snapshotDraft(from: endpoint)
        return true
    }

    @discardableResult
    func performSendObserve(expectedSessionID: UUID) -> Bool {
        guard activeEndpoint?.requiresInputCommit != true else { return false }
        return dispatchSendObserve(expectedSessionID: expectedSessionID)
    }

    private func dispatchSendObserve(expectedSessionID: UUID) -> Bool {
        guard let endpoint = activeEndpoint,
              endpoint.sessionID == expectedSessionID,
              endpoint.isReadyToSend,
              !endpoint.isResponding.wrappedValue,
              endpoint.modelTemp.indices.contains(endpoint.selectedModelIndex.wrappedValue) else {
            return false
        }
        endpoint.onSendObserve()
        return true
    }

    @discardableResult
    func performSendUserCommittingInput(expectedSessionID: UUID) async throws -> Bool {
        guard let endpoint = sendEndpoint(expectedSessionID: expectedSessionID) else { return false }
        return try await endpoint.withCommittedInput(validating: {
            try self.requireCurrentEndpoint(endpoint, expectedSessionID: expectedSessionID)
        }) { self.dispatchSendUser(expectedSessionID: expectedSessionID) }
    }

    @discardableResult
    func performSendObserveCommittingInput(expectedSessionID: UUID) async throws -> Bool {
        guard let endpoint = sendEndpoint(expectedSessionID: expectedSessionID) else { return false }
        return try await endpoint.withCommittedInput(validating: {
            try self.requireCurrentEndpoint(endpoint, expectedSessionID: expectedSessionID)
        }) { self.dispatchSendObserve(expectedSessionID: expectedSessionID) }
    }

    func requestSendUser(expectedSessionID: UUID) {
        guard let endpoint = sendEndpoint(expectedSessionID: expectedSessionID) else { return }
        guard endpoint.requiresInputCommit else {
            _ = performSendUser(expectedSessionID: expectedSessionID)
            return
        }
        do {
            let operation = try endpoint.inputCommitOperation(validating: { [weak self] in
                guard let self else { throw HanlinComposerInputCommitError.replaced }
                try self.requireCurrentEndpoint(endpoint, expectedSessionID: expectedSessionID)
            }) { [weak self] in self?.dispatchSendUser(expectedSessionID: expectedSessionID) ?? false }
            Task { @MainActor in
                do { _ = try await operation() }
                catch { endpoint.onInputPreparationFailure?(error) }
            }
        } catch { endpoint.onInputPreparationFailure?(error) }
    }

    func requestSendObserve(expectedSessionID: UUID) {
        guard let endpoint = sendEndpoint(expectedSessionID: expectedSessionID) else { return }
        guard endpoint.requiresInputCommit else {
            _ = performSendObserve(expectedSessionID: expectedSessionID)
            return
        }
        do {
            let operation = try endpoint.inputCommitOperation(validating: { [weak self] in
                guard let self else { throw HanlinComposerInputCommitError.replaced }
                try self.requireCurrentEndpoint(endpoint, expectedSessionID: expectedSessionID)
            }) { [weak self] in self?.dispatchSendObserve(expectedSessionID: expectedSessionID) ?? false }
            Task { @MainActor in
                do { _ = try await operation() }
                catch { endpoint.onInputPreparationFailure?(error) }
            }
        } catch { endpoint.onInputPreparationFailure?(error) }
    }

    private func sendEndpoint(expectedSessionID: UUID) -> Endpoint? {
        guard let endpoint = activeEndpoint, endpoint.sessionID == expectedSessionID,
              expectedActiveSessionID == nil || expectedActiveSessionID == expectedSessionID,
              endpoint.isReadyToSend, !endpoint.isResponding.wrappedValue,
              endpoint.modelTemp.indices.contains(endpoint.selectedModelIndex.wrappedValue) else { return nil }
        return endpoint
    }

    private func requireCurrentEndpoint(_ endpoint: Endpoint, expectedSessionID: UUID) throws {
        guard let current = sendEndpoint(expectedSessionID: expectedSessionID),
              current.registrationToken == endpoint.registrationToken,
              current.chatRecord === endpoint.chatRecord else {
            throw HanlinComposerInputCommitError.replaced
        }
    }

    // MARK: - Original Home Input and Navigation

    var requiresNavigationPreparation: Bool { activeEndpoint?.requiresInputCommit == true }

    func requestNavigationWithRecovery(
        expectedSessionID: UUID?, validating: @escaping @MainActor () throws -> Void,
        perform: @escaping @MainActor () throws -> Void
    ) {
        // Repeated native selection/button delivery while preparing is not a
        // second destination. Only the current original request can complete.
        guard navigationPreparationID == nil else { return }
        dismissNavigationFailure()
        let endpoint = activeEndpoint
        let request = NavigationRequest(expectedSessionID: expectedSessionID,
            endpointID: endpoint?.sessionID, registration: endpoint?.registrationToken,
            row: endpoint.map { ObjectIdentifier($0.chatRecord) }, inputID: endpoint?.readInputCommit?()?.id,
            validating: validating, perform: perform)
        requestNavigation(request, choice: .save)
    }

    func retryNavigationFailure(id: UUID, choice: HanlinComposerInputCommit.LeaveChoice) {
        guard let failure = navigationFailure, failure.id == id,
              navigationPreparationID == nil else { return }
        let request = failure.request
        dismissNavigationFailure()
        requestNavigation(request, choice: choice)
    }

    func dismissNavigationFailure() {
        showsNavigationFailure = false
        navigationFailure = nil
    }

    private func requestNavigation(_ request: NavigationRequest, choice: HanlinComposerInputCommit.LeaveChoice) {
        guard (try? request.requireCurrent(self)) != nil else { return }
        requestNavigation(expectedSessionID: request.expectedSessionID, choice: choice,
            validating: { [weak self] in
                guard let self else { throw HanlinComposerInputCommitError.replaced }
                try request.requireCurrent(self)
            }, performThrowing: request.perform, onFailure: { [weak self] error in
                guard let self, (try? request.requireCurrent(self)) != nil else { return }
                navigationFailure = .init(message: error.localizedDescription, request: request)
                showsNavigationFailure = true
            })
    }

    /// Capture the original UI event before starting its task. Navigation does
    /// not require a selected model, an empty stream, or Send readiness. The
    /// caller keeps ownership of the actual route and validates it across ACKs.
    func requestNavigation(
        expectedSessionID: UUID?,
        choice: HanlinComposerInputCommit.LeaveChoice = .save,
        validating: @escaping @MainActor () throws -> Void,
        perform continuation: @escaping @MainActor () -> Void,
        onFailure: @escaping @MainActor (Error) -> Void
    ) {
        requestNavigation(expectedSessionID: expectedSessionID, choice: choice, validating: validating,
                          performThrowing: continuation, onFailure: onFailure)
    }

    private func requestNavigation(
        expectedSessionID: UUID?, choice: HanlinComposerInputCommit.LeaveChoice,
        validating: @escaping @MainActor () throws -> Void,
        performThrowing continuation: @escaping @MainActor () throws -> Void,
        onFailure: @escaping @MainActor (Error) -> Void
    ) {
        do {
            guard navigationPreparationID == nil else { throw HanlinComposerInputCommitError.busy }
            navigationCallbackID = nil
            let endpoint = activeEndpoint
            let requireRoute: @MainActor () throws -> Void = { [weak self] in
                try Task.checkCancellation()
                guard let self else { throw HanlinComposerInputCommitError.replaced }
                guard expectedActiveSessionID == nil || expectedActiveSessionID == expectedSessionID else {
                    throw HanlinComposerInputCommitError.replaced
                }
                if let endpoint {
                    guard endpoint.sessionID == expectedSessionID,
                          let current = activeEndpoint, current.sessionID == endpoint.sessionID,
                          current.registrationToken == endpoint.registrationToken,
                          current.chatRecord === endpoint.chatRecord else {
                        throw HanlinComposerInputCommitError.replaced
                    }
                    if let validateNavigationOwner = endpoint.validateNavigationOwner {
                        try validateNavigationOwner()
                    } else {
                        try endpoint.validateInputOwner?()
                    }
                } else if activeEndpoint != nil {
                    throw HanlinComposerInputCommitError.replaced
                }
                try validating()
            }
            try requireRoute()
            guard let endpoint, let input = endpoint.readInputCommit?() else {
                if let endpoint { snapshotDraft(from: endpoint) }
                let callbackID = UUID()
                navigationCallbackID = callbackID
                defer { if navigationCallbackID == callbackID { navigationCallbackID = nil } }
                do { try continuation() }
                catch {
                    // Preserve immediate legacy navigation, while preventing
                    // a cancelled or replaced callback from reopening its UI.
                    guard navigationCallbackID == callbackID,
                          (try? requireRoute()) != nil else { return }
                    onFailure(error)
                }
                return
            }
            // A legacy commit-only form is not evidence that its host can be
            // released. Fail closed instead of silently navigating around it.
            guard let leave = input.prepareToLeave else { throw HanlinComposerInputCommitError.replaced }
            let id = UUID()
            navigationPreparationID = id
            let requireInput: @MainActor () throws -> Void = { [weak self] in
                try requireRoute()
                guard self?.navigationPreparationID == id,
                      endpoint.readInputCommit?()?.id == input.id else {
                    throw HanlinComposerInputCommitError.replaced
                }
            }
            navigationPreparationTask = Task { @MainActor [weak self] in
                defer {
                    if self?.navigationPreparationID == id {
                        self?.navigationPreparationID = nil
                        self?.navigationPreparationTask = nil
                    }
                    if self?.navigationCallbackID == id { self?.navigationCallbackID = nil }
                }
                do {
                    _ = try await leave(choice, requireInput, requireInput) { [weak self] in
                        try requireInput()
                        guard let self else { throw HanlinComposerInputCommitError.replaced }
                        snapshotDraft(from: endpoint)
                        // Clear our own attempt before the original route's
                        // synchronous unregister; it must not cancel itself.
                        navigationCallbackID = id
                        navigationPreparationID = nil
                        navigationPreparationTask = nil
                        try continuation()
                        return true
                    }
                } catch {
                    // Retained failure UI belongs to the same attempt, input
                    // and route. Cancellation/replacement cannot report into
                    // the next destination or reopen an obsolete alert.
                    if self?.navigationCallbackID == id {
                        // A failed destination must not mark leave accepted.
                        // The Task no longer owns the callback's token after an
                        // unregister, explicit cancellation or newer request.
                        guard (try? requireRoute()) != nil,
                              endpoint.readInputCommit?()?.id == input.id else { return }
                    } else {
                        guard (try? requireInput()) != nil else { return }
                    }
                    onFailure(error)
                }
            }
        } catch { onFailure(error) }
    }

    func cancelNavigationPreparation() {
        navigationPreparationTask?.cancel()
        navigationPreparationTask = nil
        navigationPreparationID = nil
        navigationCallbackID = nil
        dismissNavigationFailure()
    }

    @discardableResult
    func performCancel(expectedSessionID: UUID) -> Bool {
        guard let endpoint = activeEndpoint,
              endpoint.sessionID == expectedSessionID else {
            return false
        }
        endpoint.onCancel()
        return true
    }

    // MARK: - Safe First Turn From Compact Home (§4.4)

    /// Initiates a one-time first-turn submission from the compact Home screen.
    /// Returns the created `ChatRecords.id` to navigate to, or `nil` if refused/invalid.
    @discardableResult
    func beginHomeFirstTurn(
        availableModels: [AllModels],
        createAuthorizedChat: (UUID) -> ChatRecords?
    ) -> UUID? {
        // 1. Refuse duplicate tap / keyboard Return if a submission is already in flight
        if let existing = pendingFirstTurn, existing.isPendingHandoff {
            return nil
        }

        // 2. Validate payload using ChatViewBottom.shouldEnableSend and model availability
        guard ChatViewBottom.shouldEnableSend(
            message: homeMessage,
            selectedImagesCount: homeSelectedImages.count,
            selectedDocumentsCount: homeSelectedDocumentURLs.count,
            selectedPromptsCount: homeSelectedPrompts.count,
            selectedCapabilitiesCount: homeDraft.capabilityAttachments.count,
            isResponding: false
        ) else {
            return nil
        }

        guard availableModels.indices.contains(homeSelectedModelIndex),
              !availableModels[homeSelectedModelIndex].isHidden else {
            return nil
        }
        let validModelIndex = homeSelectedModelIndex

        var submission = HanlinPendingFirstTurn(
            submissionID: UUID(),
            text: homeMessage,
            images: homeSelectedImages,
            documentURLs: homeSelectedDocumentURLs,
            selectedURLs: homeSelectedURLs,
            prompts: homeSelectedPrompts,
            selectedModelIndex: validModelIndex,
            ifSearch: homeIfSearch,
            ifKnowledge: homeIfKnowledge,
            ifToolUse: homeIfToolUse,
            ifThink: homeIfThink,
            thinkingLength: homeThinkingLength,
            ifPlanning: homeIfPlanning,
            ifAudio: homeIfAudio,
            selectedImageSize: homeSelectedImageSize,
            imageReversePrompt: homeImageReversePrompt,
            temperature: homeTemperature,
            topP: homeTopP,
            maxTokens: homeMaxTokens,
            maxMessagesNum: homeMaxMessagesNum,
            status: .created
        )
        submission.capabilityAttachments = homeDraft.capabilitySnapshot

        // 3. Invoke canonical new-chat creator once; if it fails, preserve Home draft and attachments
        guard let createdRecord = createAuthorizedChat(availableModels[validModelIndex].id),
              let targetID = createdRecord.id else {
            submission.status = .failed(reason: "New chat creation prerequisite check failed.")
            pendingFirstTurn = submission
            return nil
        }

        // The canonical creator resolved the selected stable model ID against
        // its own ordered collection; never overwrite that index from this view.
        createdRecord.selectedModelID = availableModels[validModelIndex].id
        submission.status = .awaitingEndpoint(targetChatID: targetID)
        pendingFirstTurn = submission

        // Clear Home draft fields while payload is in-flight; restored automatically if cancelled/failed before acceptance
        clearHomeDraftFields()

        fulfillPendingFirstTurnIfReady()
        return targetID
    }


    /// Uses the original first-turn state machine without modifying the user's
    /// unsent Home draft. The repair button is the explicit send action.
    @discardableResult
    func beginImportedFirstTurn(submissionID: UUID, text: String, documentURLs: [URL],
                                targetChatID: UUID, selectedModelIndex: Int) -> Bool {
        if completedSubmissionIDs.contains(submissionID) { return true }
        if let current = pendingFirstTurn, current.isPendingHandoff {
            return current.submissionID == submissionID
        }
        var submission = HanlinPendingFirstTurn(
            submissionID: submissionID, text: text, images: [], documentURLs: documentURLs,
            selectedURLs: [], prompts: [], selectedModelIndex: selectedModelIndex,
            ifSearch: false, ifKnowledge: false, ifToolUse: true, ifThink: false,
            thinkingLength: 0, ifPlanning: false, ifAudio: false,
            selectedImageSize: "square", imageReversePrompt: "", temperature: 0.8,
            topP: 0.9, maxTokens: 2048, maxMessagesNum: 20,
            status: .awaitingEndpoint(targetChatID: targetChatID))
        submission.restoresHomeDraft = false
        submission.preservesConversationSettings = true
        pendingFirstTurn = submission
        fulfillPendingFirstTurnIfReady()
        return true
    }

    private func clearHomeDraftFields() {
        homeMessage = ""
        homeDraft.clearCapabilities()
        homeSelectedImages.removeAll()
        homeSelectedDocumentURLs.removeAll()
        homeSelectedURLs.removeAll()
        homeSelectedPrompts.removeAll()
    }

    private func restoreHomeDraft(from pending: HanlinPendingFirstTurn) {
        guard pending.restoresHomeDraft else { return }
        if homeDraft.capabilityAttachments.isEmpty { homeDraft.capabilityAttachments = pending.capabilityAttachments }
        if homeMessage.isEmpty {
            homeMessage = pending.text
        }
        if homeSelectedImages.isEmpty {
            homeSelectedImages = pending.images
        }
        if homeSelectedDocumentURLs.isEmpty {
            homeSelectedDocumentURLs = pending.documentURLs
        }
        if homeSelectedURLs.isEmpty {
            homeSelectedURLs = pending.selectedURLs
        }
        if homeSelectedPrompts.isEmpty {
            homeSelectedPrompts = pending.prompts
        }
    }

    func cancelPendingFirstTurn(reason: String = "Cancelled by navigation") {
        guard var pending = pendingFirstTurn, pending.isPendingHandoff else { return }
        cancelFirstTurnInputPreparation(submissionID: pending.submissionID)
        restoreHomeDraft(from: pending)
        pending.status = .cancelled(reason: reason)
        pendingFirstTurn = pending
    }

    func failPendingFirstTurn(reason: String) {
        guard var pending = pendingFirstTurn, pending.isPendingHandoff else { return }
        cancelFirstTurnInputPreparation(submissionID: pending.submissionID)
        restoreHomeDraft(from: pending)
        pending.status = .failed(reason: reason)
        pendingFirstTurn = pending
    }

    private func fulfillPendingFirstTurnIfReady() {
        guard firstTurnInputPreparation == nil,
              let pending = pendingFirstTurn,
              case .awaitingEndpoint(let targetID) = pending.status,
              !completedSubmissionIDs.contains(pending.submissionID),
              let endpoint = activeEndpoint,
              endpoint.sessionID == targetID,
              endpoint.isReadyToSend,
              !endpoint.isResponding.wrappedValue else {
            return
        }

        // Strict model validation: never silently fall back to an unintended model if the selected index is invalid
        guard endpoint.modelTemp.indices.contains(pending.selectedModelIndex),
              !endpoint.modelTemp[pending.selectedModelIndex].isHidden else {
            if !endpoint.modelTemp.isEmpty {
                failPendingFirstTurn(reason: "Selected model index \(pending.selectedModelIndex) is unavailable in target chat.")
            }
            return
        }

        guard endpoint.requiresInputCommit else {
            dispatchPendingFirstTurn(pending, endpoint: endpoint, targetID: targetID)
            return
        }
        // Keep the original immutable handoff and endpoint token. In particular,
        // do not change the model/profile or overwrite a draft before its old
        // mounted form has finished committing its original input.
        let pendingModelID = endpoint.modelTemp[pending.selectedModelIndex].id
        let promptWitness = pending.prompts.map(PromptWitness.init)
        let operation: @MainActor () async throws -> Bool
        do {
            operation = try endpoint.inputCommitOperation(validating: { [weak self] in
                guard let self else { throw HanlinComposerInputCommitError.replaced }
                try self.requireCurrentEndpoint(endpoint, expectedSessionID: targetID)
                guard let current = self.pendingFirstTurn,
                      current.submissionID == pending.submissionID,
                      case .awaitingEndpoint(let currentTarget) = current.status,
                      currentTarget == targetID,
                      !self.completedSubmissionIDs.contains(pending.submissionID),
                      let mounted = self.activeEndpoint,
                      mounted.modelTemp.indices.contains(pending.selectedModelIndex),
                      mounted.modelTemp[pending.selectedModelIndex].id == pendingModelID else {
                    throw HanlinComposerInputCommitError.replaced
                }
                guard current.prompts.map(PromptWitness.init) == promptWitness else {
                    throw HanlinComposerInputCommitError.changedInput
                }
            }) { [weak self] in
                guard let self, let current = self.activeEndpoint else { return false }
                self.dispatchPendingFirstTurn(pending, endpoint: current, targetID: targetID)
                return self.completedSubmissionIDs.contains(pending.submissionID)
            }
        } catch {
            failPendingFirstTurn(reason: error.localizedDescription)
            endpoint.onInputPreparationFailure?(error)
            return
        }
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if self.firstTurnInputPreparation?.submissionID == pending.submissionID,
                   self.firstTurnInputPreparation?.registrationToken == endpoint.registrationToken {
                    self.firstTurnInputPreparation = nil
                }
            }
            do {
                _ = try await operation()
            } catch {
                guard let current = self.pendingFirstTurn,
                      current.submissionID == pending.submissionID,
                      case .awaitingEndpoint = current.status else { return }
                self.failPendingFirstTurn(reason: error.localizedDescription)
                endpoint.onInputPreparationFailure?(error)
            }
        }
        firstTurnInputPreparation = (pending.submissionID, endpoint.registrationToken, task)
    }

    private func cancelFirstTurnInputPreparation(submissionID: UUID) {
        guard let preparation = firstTurnInputPreparation,
              preparation.submissionID == submissionID else { return }
        firstTurnInputPreparation = nil
        preparation.task.cancel()
    }

    private func dispatchPendingFirstTurn(_ original: HanlinPendingFirstTurn, endpoint: Endpoint, targetID: UUID) {
        var pending = original
        // The catalog can change while input ACKs are in flight. Preserve the
        // original invalid-model refusal before transferring any payload.
        guard endpoint.modelTemp.indices.contains(pending.selectedModelIndex),
              !endpoint.modelTemp[pending.selectedModelIndex].isHidden else {
            failPendingFirstTurn(reason: "Selected model index \(pending.selectedModelIndex) is unavailable in target chat.")
            return
        }
        // Enter .dispatching state with the endpoint's registrationToken before invoking onSendUser
        pending.status = .dispatching(targetChatID: targetID, registrationToken: endpoint.registrationToken)
        pendingFirstTurn = pending

        // Transfer payload into the mounted ChatView's live bindings once
        let resolvedModelIndex = pending.selectedModelIndex
        if endpoint.selectedModelIndex.wrappedValue != resolvedModelIndex {
            endpoint.onSelectModel(resolvedModelIndex)
        }
        endpoint.ifToolUse.wrappedValue = pending.ifToolUse
        if !pending.preservesConversationSettings {
            endpoint.ifSearch.wrappedValue = pending.ifSearch
            endpoint.ifKnowledge.wrappedValue = pending.ifKnowledge
            endpoint.ifThink.wrappedValue = pending.ifThink
            endpoint.thinkingLength.wrappedValue = pending.thinkingLength
            endpoint.ifPlanning.wrappedValue = pending.ifPlanning
            endpoint.ifAudio.wrappedValue = pending.ifAudio
            endpoint.selectedImageSize.wrappedValue = pending.selectedImageSize
            endpoint.imageReversePrompt.wrappedValue = pending.imageReversePrompt
            endpoint.temperature.wrappedValue = pending.temperature
            endpoint.topP.wrappedValue = pending.topP
            endpoint.maxTokens.wrappedValue = pending.maxTokens
            endpoint.maxMessagesNum.wrappedValue = pending.maxMessagesNum
        }

        endpoint.message.wrappedValue = pending.text
        endpoint.selectedImages.wrappedValue = pending.images
        endpoint.selectedDocumentURLs.wrappedValue = pending.documentURLs
        endpoint.selectedURLs.wrappedValue = pending.selectedURLs
        endpoint.selectedPrompts.wrappedValue = pending.prompts
        endpoint.capabilityDraft?.capabilityAttachments = pending.capabilityAttachments

        let previousUserMessageCount = endpoint.chatTemps.wrappedValue.filter { $0.role == "user" }.count

        // Invoke the mounted ChatView's authoritative handleMessageSending(ifObservingMode: false)
        endpoint.onSendUser()

        // Verify that the send was not synchronously cancelled/unregistered and that acceptance succeeded
        guard let currentPending = pendingFirstTurn,
              currentPending.submissionID == pending.submissionID,
              case .dispatching(let activeTargetID, let token) = currentPending.status,
              activeTargetID == targetID,
              token == endpoint.registrationToken else {
            return
        }

        let isAccepted = endpoint.validateSendAcceptance?() ?? true
        guard isAccepted else {
            failPendingFirstTurn(reason: "Target ChatView rejected first-turn send.")
            return
        }

        completedSubmissionIDs.insert(pending.submissionID)
        var accepted = currentPending
        let currentUserMessages = endpoint.chatTemps.wrappedValue.filter { $0.role == "user" }
        if currentUserMessages.count > previousUserMessageCount {
            accepted.acceptedUserMessageID = currentUserMessages.last?.id
        }
        accepted.status = .dispatched(targetChatID: targetID)
        pendingFirstTurn = accepted
        snapshotDraft(from: endpoint)
    }
}
