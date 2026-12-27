import AISDKProvider
import HanlinChatCore
import HanlinLocalization
import Foundation
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinPresentationKit
import SwiftData
import SwiftUI

extension EnvironmentValues {
    @Entry var hanlinHostedSceneID: UUID? = nil
    /// Nil outside a hosted chat, where the application guides model setup.
    @Entry var hanlinHostedModelReady: Bool? = nil
    /// Opens the providers screen of a hosted chat. Nil in the application, whose settings have it.
    @Entry var hanlinOpenProviders: HanlinProvidersOpener? = nil
    @Entry var hanlinSourceOpener: HanlinSourceOpener? = nil
    @Entry var hanlinConversationBar: HanlinConversationBar? = nil
}

struct HanlinProvidersOpener {
    let open: @MainActor () -> Void
}

struct HanlinConversationBar {
    let assistantName: String
    let combinesOptions: Bool
}

/// A link or source the reader tapped in a chat. A plain link has only its URL.
public struct HanlinTappedSource: Hashable, Sendable {
    public let url: URL?
    public let title: String?
    /// The place inside a work, as the source itself names it.
    public let reference: String?

    public init(url: URL?, title: String? = nil, reference: String? = nil) {
        self.url = url
        self.title = title
        self.reference = reference
    }

    init(_ source: HanlinSourceReference) {
        // Only web addresses and host schemes are destinations; a library title is not.
        self.init(url: source.url?.scheme == nil ? nil : source.url, title: source.title)
    }
}

struct HanlinSourceOpener {
    let hostHandles: @MainActor (HanlinTappedSource) -> Bool
}

private struct HanlinSourceHandlerModifier: ViewModifier {
    let handler: @MainActor (HanlinTappedSource) -> Bool
    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        let next = openURL
        content
            .environment(\.hanlinSourceOpener, HanlinSourceOpener(hostHandles: handler))
            // Tool cards and activity rows open links through the system action.
            .environment(\.openURL, OpenURLAction { url in
                if !handler(.init(url: url)) { next(url) }
                return .handled
            })
    }
}

public extension View {
    /// Lets the host open a tapped link or source itself, such as a passage in
    /// its own reader. Return true when it was opened; on false the SDK opens it
    /// as usual. Apply it to an SDK chat view. The address and title may come
    /// from the model, so check them like any other outside input. A source that
    /// was not handled may be offered a second time by its address alone.
    @MainActor
    func hanlinOpenSource(_ handler: @escaping @MainActor (HanlinTappedSource) -> Bool) -> some View {
        modifier(HanlinSourceHandlerModifier(handler: handler))
    }

    /// Lets the chat's own bar be the host's only one. The assistant's name heads it, and
    /// the chat's title stands under it once the chat has a real one. The host adds its
    /// buttons with an ordinary `toolbar` around the conversation.
    ///
    /// - Parameter combinesOptions: moves the model and history options into the "…" menu,
    ///   for a narrow column where a further button would leave no room for the name.
    func hanlinConversationBar(assistantName: String, combinesOptions: Bool = false) -> some View {
        environment(\.hanlinConversationBar, .init(assistantName: assistantName, combinesOptions: combinesOptions))
    }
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
                    .modifier(HanlinHostedModelReadiness(context: context))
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
private struct HanlinHostedModelReadiness: ViewModifier {
    let context: HanlinApplicationContext
    @Query(sort: \AllModels.position, order: .forward) private var models: [AllModels]
    @Query private var providers: [APIKeys]
    @State private var showProviders = false

    func body(content: Content) -> some View {
        let ready = HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: providers) != nil
        content
            .environment(\.hanlinHostedModelReady, ready)
            // The row below goes away once a model is ready, but a refused key or a
            // second account still needs the same screen.
            .environment(\.hanlinOpenProviders, HanlinProvidersOpener { showProviders = true })
            .safeAreaInset(edge: .top, spacing: 0) {
                if !ready { HanlinConnectModelRow { showProviders = true } }
            }
            .sheet(isPresented: $showProviders) {
                NavigationStack {
                    HanlinApplicationPanelView(context: context, panel: .providers)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button(hanlin: "完成") { showProviders = false }
                            }
                        }
                }
            }
    }
}

/// One action, not a menu of providers and models: a model cannot work before
/// its provider is connected, so there is nothing to choose here yet.
private struct HanlinConnectModelRow: View {
    let connect: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                message
                Spacer(minLength: 0)
                button
            }
            VStack(alignment: .leading, spacing: 12) {
                message
                button
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(HanlinHostStyle.surface(or: Color(uiColor: .secondarySystemBackground)),
            in: RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private var message: some View {
        Text(HanlinHostedText.string("Connect a model to start chatting"))
            .font(HanlinTypography.subheadline)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var button: some View {
        Button(HanlinHostedText.string("Connect"), action: connect)
            .font(HanlinTypography.subheadline.weight(.semibold))
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .accessibilityIdentifier("hanlin.conversation.connect")
    }
}

enum HanlinHostedText {
    static func string(_ key: String.LocalizationValue) -> String {
        String(localized: key, table: "HostedConversations", bundle: HanlinLocalization.bundle)
    }

    /// Foundation describes a Swift error that has no text of its own by its type and number,
    /// such as "HanlinHostSchemaValidation.Failure error 2", which tells a reader nothing.
    static func message(for error: any Error) -> String {
        if let text = providerRefusal(error) { return text }
        if let text = (error as? any LocalizedError)?.errorDescription { return text }
        // Errors of the system, such as no connection, have a localized text.
        if error is any CustomNSError || type(of: error) is NSError.Type { return error.localizedDescription }
        return string("Something went wrong inside the app. You can try again.")
    }

    /// Providers answer in English, and some repeat a part of the key they refused.
    private static func providerRefusal(_ error: any Error) -> String? {
        // The engine of OpenAI-compatible providers reports the whole answer body as its error text.
        switch error as? HanlinChatError {
        case .serverError(let status, let body)?: return refusal(status: status) ?? providerMessage(in: body)
        case .networkFailure?: return string("The connection to the provider was cut off. You can try again.")
        default: break
        }
        guard let call = error as? APICallError else {
            // A request that was tried more than once arrives inside another error.
            return (error as? any AISDKError)?.cause.flatMap(providerRefusal)
        }
        return refusal(status: call.statusCode)
    }

    /// The provider's own sentence, without the JSON around it.
    private static func providerMessage(in body: String) -> String? {
        let answer = (try? JSONSerialization.jsonObject(with: Data(body.utf8))) as? [String: Any]
        return (answer?["error"] as? [String: Any])?["message"] as? String
    }

    private static func refusal(status: Int?) -> String? {
        switch status {
        case 401?, 403?: return string("The provider did not accept the key. Check the account on the providers screen.")
        case 402?: return string("The provider's account has no credit left.")
        case 404?: return string("This model is not available from the provider. Another model can be chosen.")
        case 429?: return string("The provider is limiting requests right now. You can try again in a little while.")
        case let code? where code >= 500: return string("The provider's service is not available right now. You can try again.")
        // Any other answer is about the request itself, and only the provider can explain it.
        default: return nil
        }
    }
}

/// The saved chats of one host, newest first. Chats of other hosts and of the
/// application itself never appear. The host supplies navigation and a title,
/// and opens the chosen chat with `openHostedConversation` under its ID.
@MainActor
public struct HanlinHostedConversationListView: View {
    private let context: HanlinApplicationContext
    private let namespace: HanlinConversationNamespace
    private let selectedID: UUID?
    private let onOpen: (UUID) -> Void
    private let onDelete: (UUID) -> Void

    /// `onDelete` runs after the chat is gone. If it was open, it is closed first.
    public init(context: HanlinApplicationContext, namespace: HanlinConversationNamespace,
                selectedID: UUID? = nil, onOpen: @escaping (UUID) -> Void,
                onDelete: @escaping (UUID) -> Void = { _ in }) {
        self.context = context
        self.namespace = namespace
        self.selectedID = selectedID
        self.onOpen = onOpen
        self.onDelete = onDelete
    }

    public var body: some View {
        HanlinHostedConversationList(context: context, namespace: namespace, selectedID: selectedID,
            onOpen: onOpen, onDelete: onDelete)
            .hanlinApplicationContext(context)
    }
}

private struct HanlinHostedConversationList: View {
    let context: HanlinApplicationContext
    let namespace: HanlinConversationNamespace
    let selectedID: UUID?
    let onOpen: (UUID) -> Void
    let onDelete: (UUID) -> Void
    @Query private var records: [ChatRecords]
    @State private var renaming: HanlinConversationSummary?
    @State private var newTitle = ""
    @State private var deleting: HanlinConversationSummary?
    @State private var failure: String?

    init(context: HanlinApplicationContext, namespace: HanlinConversationNamespace, selectedID: UUID?,
         onOpen: @escaping (UUID) -> Void, onDelete: @escaping (UUID) -> Void) {
        self.context = context
        self.namespace = namespace
        self.selectedID = selectedID
        self.onOpen = onOpen
        self.onDelete = onDelete
        let owner: Data? = HanlinHostedConversation.ownerDigest(namespace)
        _records = Query(filter: #Predicate<ChatRecords> { $0.hostedScopeDigest == owner },
            sort: \ChatRecords.lastEdited, order: .reverse)
    }

    var body: some View {
        let chats = records.filter(\.isListedInHostedHistory).map(HanlinConversationSummary.init)
        HanlinHostList {
            ForEach(chats) { chat in
                Button { onOpen(chat.id) } label: { row(chat) }
                    .foregroundStyle(.primary)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        // Without the destructive role, which would remove the row
                        // before the reader has confirmed.
                        Button { deleting = chat } label: { Label(hanlin: "删除", systemImage: "trash") }
                            .tint(.red)
                        Button { beginRenaming(chat) } label: { renameLabel }
                    }
                    .contextMenu {
                        Button { beginRenaming(chat) } label: { renameLabel }
                        Button(role: .destructive) { deleting = chat } label: {
                            Label(hanlin: "删除", systemImage: "trash")
                        }
                    }
            }
        }
        .overlay {
            if chats.isEmpty {
                ContentUnavailableView(HanlinHostedText.string("No saved chats yet"),
                    systemImage: "bubble.left.and.bubble.right")
            }
        }
        .alert(HanlinHostedText.string("Rename chat"), isPresented: isPresented($renaming), presenting: renaming) { chat in
            TextField(HanlinHostedText.string("Chat name"), text: $newTitle)
            Button(hanlin: "取消", role: .cancel) {}
            Button(hanlin: "保存") {
                do { try context.renameHostedConversation(chat.id, in: namespace, title: newTitle) }
                catch { failure = HanlinHostedText.string("The chat could not be renamed.") }
            }
            .disabled(newTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .alert(HanlinHostedText.string("Delete this chat?"), isPresented: isPresented($deleting), presenting: deleting) { chat in
            Button(hanlin: "取消", role: .cancel) {}
            Button(hanlin: "删除", role: .destructive) {
                Task {
                    do {
                        try await context.deleteHostedConversation(chat.id, in: namespace)
                        onDelete(chat.id)
                    } catch { failure = HanlinHostedText.string("The chat could not be deleted.") }
                }
            }
        } message: { chat in
            Text(chat.title)
        }
        .alert(failure ?? "", isPresented: isPresented($failure)) {
            Button(hanlin: "OK", role: .cancel) {}
        }
    }

    private var renameLabel: some View {
        Label(HanlinHostedText.string("Rename"), systemImage: "pencil")
    }

    private func row(_ chat: HanlinConversationSummary) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(chat.title)
                    .font(HanlinTypography.body)
                    .lineLimit(2)
                Text(chat.lastEdited, format: .relative(presentation: .named))
                    .font(HanlinTypography.footnote)
                    .hanlinSecondaryForeground()
            }
            Spacer(minLength: 0)
            if chat.id == selectedID {
                Image(systemName: "checkmark").foregroundStyle(.tint).accessibilityHidden(true)
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(chat.id == selectedID ? .isSelected : [])
    }

    private func beginRenaming(_ chat: HanlinConversationSummary) {
        newTitle = chat.title
        renaming = chat
    }

    private func isPresented<Value>(_ item: Binding<Value?>) -> Binding<Bool> {
        Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } })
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
