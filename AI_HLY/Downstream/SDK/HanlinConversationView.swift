import HanlinLocalization
import Foundation
import SwiftData
import SwiftUI

extension EnvironmentValues {
    @Entry var hanlinHostedSceneID: UUID? = nil
}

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
    private let mount: HanlinHostedConversation?

    public init(hostedConversation: HanlinHostedConversation) {
        self.context = hostedConversation.application
        self.destination = .init(conversationID: hostedConversation.session.conversationID)
        self.mount = hostedConversation
    }

    public init(context: HanlinApplicationContext, conversationID: UUID,
                matchedMessageID: UUID? = nil) {
        self.context = context
        self.mount = nil
        self.destination = .init(conversationID: conversationID, messageID: matchedMessageID)
    }

    public init(context: HanlinApplicationContext, destination: HanlinConversationDestination) {
        self.context = context
        self.mount = nil
        self.destination = destination
    }

    public var body: some View {
        if let mount {
            if !mount.revoked {
                HanlinResolvedConversationView(destination: destination)
                    .safeAreaInset(edge: .top, spacing: 0) {
                        HanlinHostedModelReadiness(context: context)
                    }
                    .environment(\.hanlinHostedSceneID, mount.session.context.sceneID)
                    .hanlinApplicationContext(context)
                    .id(mount.session.id)
            }
        } else {
            HanlinResolvedConversationView(destination: destination)
                .hanlinApplicationContext(context)
        }
    }
}

/// The original composer remains mounted while an empty catalog is repaired.
/// Re-evaluate through the creation policy when either original table changes.
@MainActor
private struct HanlinHostedModelReadiness: View {
    let context: HanlinApplicationContext
    @Environment(\.locale) private var locale
    @Query(sort: \AllModels.position, order: .forward) private var models: [AllModels]
    @Query private var providers: [APIKeys]
    @State private var showModels = false
    @State private var showProviders = false

    var body: some View {
        let hebrew = locale.language.languageCode?.identifier == "he"
        Group {
            if HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: providers) == nil {
                Menu {
                    Button(hebrew ? "ספקים" : "Providers") { showProviders = true }
                    Button(hebrew ? "מודלים" : "Models") { showModels = true }
                } label: {
                    Label(hebrew ? "אין מודל זמין. הגדרת מודלים וספקים"
                        : "No model is ready. Set up models and providers", systemImage: "gearshape")
                        .font(.callout)
                        .multilineTextAlignment(.leading)
                        .padding(.vertical, 8)
                }
                .accessibilityIdentifier("hanlin.conversation.setup")
            }
        }
        .sheet(isPresented: $showModels) {
            HanlinApplicationPanelView(context: context, panel: .models, isPresentedInSheet: true)
        }
        .sheet(isPresented: $showProviders) {
            NavigationStack {
                HanlinApplicationPanelView(context: context, panel: .providers)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(hebrew ? "סיום" : "Done") { showProviders = false }
                        }
                    }
            }
        }
    }
}

@MainActor
struct HanlinResolvedConversationView: View {
    let destination: HanlinConversationDestination
    let surface: HanlinConversationSurface
    let externalComposerBottomInset: CGFloat?
    let availableComposerWorkspaceSize: CGSize?
    @Query private var records: [ChatRecords]
    @Environment(\.hanlinHostedSceneID) private var hostedSceneID

    init(destination: HanlinConversationDestination, surface: HanlinConversationSurface = .full,
         externalComposerBottomInset: CGFloat? = nil, availableComposerWorkspaceSize: CGSize? = nil) {
        self.destination = destination
        self.surface = surface
        self.externalComposerBottomInset = externalComposerBottomInset
        self.availableComposerWorkspaceSize = availableComposerWorkspaceSize
        let identifier: UUID? = destination.conversationID
        _records = Query(filter: #Predicate<ChatRecords> { $0.id == identifier })
    }

    var body: some View {
        if records.count == 1, let record = records.first,
           (record.hostedScopeDigest == nil) == (hostedSceneID == nil) {
            ChatView(chatRecord: record, surface: surface, externalComposerBottomInset: externalComposerBottomInset,
                availableComposerWorkspaceSize: availableComposerWorkspaceSize, matchedMessageID: destination.messageID)
                .environment(\.chatSourceDestination, destination.source)
                .id(destination.conversationID)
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
