import HanlinLocalization
import Foundation
import HanlinHostContracts
import SwiftData
import SwiftUI

/// A route into the original conversation UI. Library callbacks retain their
/// original source-selection provenance, so citations reveal the same passage.
public struct HanlinConversationDestination: Identifiable {
    public let id: UUID
    public let conversationID: UUID
    public let messageID: UUID?
    let source: ChatSourceDestination?

    public init(conversationID: UUID, messageID: UUID? = nil) {
        self.id = UUID()
        self.conversationID = conversationID
        self.messageID = messageID
        self.source = nil
    }

    init(_ selection: HanlinConversationSelection) {
        id = selection.id
        conversationID = selection.conversationID
        messageID = selection.messageID
        source = selection.source
    }
}

/// The original complete ChatView: composer, transcript, reasoning, tool
/// activity, citations, OpenUI/A2UI, attachments, animations and interactions.
/// Place it in the host's navigation/layout and apply ordinary SwiftUI
/// modifiers. It creates no second renderer, engine or conversation store.
@MainActor
public struct HanlinConversationView: View {
    private let context: HanlinApplicationContext
    private let destination: HanlinConversationDestination
    private let lifetime: HanlinConversationLifetime?
    private let presentation: HanlinConversationPresentation?

    public init(context: HanlinApplicationContext, conversationID: UUID,
                matchedMessageID: UUID? = nil) {
        self.context = context
        self.destination = .init(conversationID: conversationID, messageID: matchedMessageID)
        self.lifetime = nil
        self.presentation = nil
    }

    public init(context: HanlinApplicationContext, destination: HanlinConversationDestination) {
        self.context = context
        self.destination = destination
        self.lifetime = nil
        self.presentation = nil
    }

    /// Embeds the original UI with an explicit owner retirement boundary.
    /// The caller supplies its actual scene/source and retains this handle across
    /// transient presentations. No headless controller or second Session is made.
    public init(lifetime: HanlinConversationLifetime, matchedMessageID: UUID? = nil) {
        self.context = lifetime.context
        self.destination = .init(conversationID: lifetime.conversationID, messageID: matchedMessageID)
        self.lifetime = lifetime
        self.presentation = nil
    }

    /// Exposes the same full ChatView's original Composer through a presentation.
    /// The host retains both handles; this creates no second draft or controller.
    public init(lifetime: HanlinConversationLifetime,
                presentation: HanlinConversationPresentation,
                matchedMessageID: UUID? = nil) throws {
        guard presentation.context === lifetime.context,
              presentation.conversationID == lifetime.conversationID else {
            throw HanlinHostError.staleContext
        }
        try lifetime.validateSource()
        self.context = lifetime.context
        self.destination = .init(conversationID: lifetime.conversationID, messageID: matchedMessageID)
        self.lifetime = lifetime
        self.presentation = presentation
    }

    public var body: some View {
        Group {
            if let presentation {
                HanlinResolvedConversationView(destination: destination, lifetime: lifetime)
                    .environment(\.hanlinComposerSessionBridge, presentation.bridge)
            } else {
                HanlinResolvedConversationView(destination: destination, lifetime: lifetime)
            }
        }
        .hanlinApplicationContext(context)
    }
}

@MainActor
struct HanlinResolvedConversationView: View {
    @Environment(\.hanlinAIExecutionSceneID) private var executionSceneID
    let destination: HanlinConversationDestination
    let surface: HanlinConversationSurface
    let externalComposerBottomInset: CGFloat?
    let availableComposerWorkspaceSize: CGSize?
    let lifetime: HanlinConversationLifetime?
    @Query private var records: [ChatRecords]

    init(destination: HanlinConversationDestination, surface: HanlinConversationSurface = .full,
         externalComposerBottomInset: CGFloat? = nil, availableComposerWorkspaceSize: CGSize? = nil,
         lifetime: HanlinConversationLifetime? = nil) {
        self.lifetime = lifetime
        self.destination = destination
        self.surface = surface
        self.externalComposerBottomInset = externalComposerBottomInset
        self.availableComposerWorkspaceSize = availableComposerWorkspaceSize
        let identifier: UUID? = destination.conversationID
        _records = Query(filter: #Predicate<ChatRecords> { $0.id == identifier })
    }

    var body: some View {
        if records.count == 1, let record = records.first {
            ChatView(chatRecord: record, surface: surface, externalComposerBottomInset: externalComposerBottomInset,
                availableComposerWorkspaceSize: availableComposerWorkspaceSize, matchedMessageID: destination.messageID,
                executionSceneID: executionSceneID ?? lifetime?.executionSceneID, lifetime: lifetime)
                .environment(\.chatSourceDestination, destination.source)
                .id(lifetime.map { AnyHashable(ObjectIdentifier($0)) } ?? AnyHashable(destination.conversationID))
        } else {
            ContentUnavailableView(hanlin: "Conversation unavailable", systemImage: "bubble.left",
                description: Text(records.isEmpty
                    ? String(localized: "This conversation is no longer available in this application context.",
                        table: "ConversationUIErrors", bundle: HanlinLocalization.bundle)
                    : String(localized: "More than one stored conversation has this identifier.",
                        table: "ConversationUIErrors", bundle: HanlinLocalization.bundle)))
        }
    }
}
