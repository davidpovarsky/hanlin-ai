import Foundation
import SwiftData
import SwiftUI
import Testing
import HanlinChatUI
import HanlinPresentationKit
import HanlinRichUI
@testable import AI_Hanlin

@MainActor
@Suite("Original conversation profile style", .serialized)
struct HanlinConversationProfileStyleTests {
    @Test(arguments: ["hanlin.standard", "hanlin.research"])
    func currentStyleUsesOriginalAssignmentAndShell(_ profileID: String) throws {
        let fixture = try HistoryFixture()
        fixture.presentation.select(profileID, conversation: fixture.record,
            conversationID: fixture.id, context: fixture.context, temporary: false)
        let assignment = try #require(fixture.record.presentationAssignmentData)
        let style = fixture.current()
        #expect(style.profile?.id == profileID)
        #expect(style.shell.id == profileID)
        #expect(style.shell.usesSourcesSidebar == (profileID == "hanlin.research"))
        #expect(style.issues.isEmpty)
        #expect(fixture.record.presentationAssignmentData == assignment)
        #expect(fixture.record.input == "Unsent original draft שלום")
    }

    @Test
    func originalStoredSnapshotWinsLaterConversationAssignmentWithoutRewritingHistory() throws {
        let fixture = try HistoryFixture()
        let historical = try fixture.pinnedMessage(motion: ChatMotionPreset.quietFade.rawValue)
        let before = try #require(historical.presentationSnapshotData)
        let persistentID = historical.persistentModelID
        let state = try #require(fixture.presentation.state(for: historical, conversation: fixture.record,
            conversationID: fixture.id, context: fixture.context, temporary: false))
        let context = HanlinRichMessageContext(state: state, isStreaming: false, perform: { _ in
            Issue.record("Reading presentation style must not perform an action")
            return .null
        })
        fixture.presentation.select("hanlin.standard", conversation: fixture.record,
            conversationID: fixture.id, context: fixture.context, temporary: false)
        let current = fixture.current()
        let row = HanlinConversationProfileStyle.row(historical, context: context, current: current)
        #expect(current.profile?.id == "hanlin.standard")
        #expect(current.profile?.motionPresetID == ChatMotionPreset.relaxed.rawValue)
        #expect(row.profile?.id == "hanlin.research")
        #expect(row.profile?.motionPresetID == ChatMotionPreset.quietFade.rawValue)
        #expect(row.shell.usesSourcesSidebar && row.issues.isEmpty)
        #expect(state.identity.messageID == historical.id)
        #expect(historical.presentationSnapshotData == before && historical.persistentModelID == persistentID)

        fixture.presentation.select("hanlin.research", conversation: fixture.record,
            conversationID: fixture.id, context: fixture.context, temporary: false)
        let changed = fixture.current()
        let unchangedRow = HanlinConversationProfileStyle.row(historical, context: context, current: changed)
        #expect(changed.profile?.motionPresetID == ChatMotionPreset.relaxed.rawValue)
        #expect(unchangedRow.profile == row.profile)
        #expect(historical.presentationSnapshotData == before)
        #expect(fixture.presentation.state(for: historical, conversation: fixture.record,
            conversationID: fixture.id, context: fixture.context, temporary: false) === state)

        let user = ChatMessages(role: "user", text: "Original question", record: fixture.record)
        let userStyle = HanlinConversationProfileStyle.row(user, context: nil, current: changed)
        #expect(userStyle.profile == changed.profile && userStyle.issues.isEmpty)
        #expect(user.presentationSnapshotData == nil)
    }

    @Test(arguments: ["unknown", "foreign-conversation", "malformed"])
    func unresolvedCurrentAssignmentStaysVisibleAndDoesNotReplaceBytes(_ failure: String) throws {
        let fixture = try HistoryFixture()
        let reference: PresentationReference? = failure == "malformed" ? nil
            : .init(failure == "unknown" ? "unregistered.presentation" : "hanlin.research")
        let bytes: Data
        if failure == "malformed" { bytes = Data("not a presentation assignment".utf8) }
        else {
            bytes = try JSONEncoder().encode(ConversationPresentationAssignment(
                conversationID: failure == "foreign-conversation" ? UUID() : fixture.id,
                profile: try #require(reference)))
        }
        fixture.record.presentationAssignmentData = bytes
        try fixture.context.save()
        let style = fixture.current()
        #expect(style.profile == nil)
        #expect(style.issues == [.profileUnavailable(reference)])
        #expect(style.shell.id == "hanlin.standard")
        #expect(fixture.record.presentationAssignmentData == bytes)
        #expect(fixture.record.input == "Unsent original draft שלום")
    }

    @Test(arguments: ["foreign-message", "malformed"])
    func rejectedHistoricalSnapshotNeverFallsBackToCurrentStyleOrRepins(_ failure: String) throws {
        let fixture = try HistoryFixture()
        let row = try fixture.pinnedMessage(motion: ChatMotionPreset.none.rawValue)
        if failure == "foreign-message" {
            let foreign = try fixture.pinnedMessage(motion: ChatMotionPreset.quietFade.rawValue)
            row.presentationSnapshotData = foreign.presentationSnapshotData
        } else {
            row.presentationSnapshotData = Data("not a message snapshot".utf8)
        }
        let bytes = try #require(row.presentationSnapshotData)
        try fixture.context.save()
        let state = fixture.presentation.state(for: row, conversation: fixture.record,
            conversationID: fixture.id, context: fixture.context, temporary: false)
        #expect(state == nil)
        let style = HanlinConversationProfileStyle.row(row, context: nil, current: fixture.current())
        #expect(style.profile == nil && style.issues == [.profileUnavailable(nil)])
        #expect(row.presentationSnapshotData == bytes)
    }

    @Test(arguments: ["quietFade", "v9.future"])
    func unsupportedPinnedMetadataIsReportedWithoutNormalizingSavedRow(_ identifier: String) throws {
        let fixture = try HistoryFixture()
        let row = try fixture.pinnedMessage(motion: identifier)
        let bytes = try #require(row.presentationSnapshotData)
        let state = try #require(fixture.presentation.state(for: row, conversation: fixture.record,
            conversationID: fixture.id, context: fixture.context, temporary: false))
        let context = HanlinRichMessageContext(state: state, isStreaming: false, perform: { _ in
            Issue.record("Style projection must not perform an action")
            return .null
        })
        let style = HanlinConversationProfileStyle.row(row, context: context, current: fixture.current())
        #expect(style.profile?.motionPresetID == identifier)
        #expect(style.issues == [.unsupportedMotionPreset(identifier)])
        #expect(HanlinPresentationProfileStyleResolution(profile: style.profile).motionPreset == nil)
        #expect(row.presentationSnapshotData == bytes)
    }

    @Test
    func sameOwnerEndpointStyleUpdateKeepsDraftBindingsModesAndCallbacks() throws {
        let fixture = ComposerFixture()
        defer { fixture.bridge.unregister(sessionID: fixture.sessionID, token: fixture.token) }
        let original = try #require(fixture.bridge.activeEndpoint)
        #expect(original.presentationProfile == nil)
        let assigned = fixture.profile(.quietFade)
        fixture.bridge.update(endpoint: fixture.makeEndpoint(profile: assigned))
        let mounted = try #require(fixture.bridge.activeEndpoint)
        #expect(mounted.presentationProfile == assigned)
        #expect(mounted.sessionID == original.sessionID && mounted.registrationToken == original.registrationToken)
        #expect(mounted.chatRecord === original.chatRecord && mounted.capabilityDraft === fixture.draft)
        #expect(mounted.modelTemp.map(\.id) == original.modelTemp.map(\.id))
        #expect(mounted.currentMessage == "טיוטה נשמרת English $5")
        #expect(mounted.selectedDocumentURLs.wrappedValue == fixture.documents)
        #expect(mounted.selectedURLs.wrappedValue == fixture.urls)
        #expect(mounted.isResponding.wrappedValue && mounted.ifThink.wrappedValue)
        #expect(mounted.ifPlanning.wrappedValue && mounted.ifAudio.wrappedValue && mounted.ifToolUse.wrappedValue)
        #expect(mounted.thinkingLength.wrappedValue == 23)
        #expect(fixture.sendCount == 0 && fixture.cancelCount == 0)
        mounted.message.wrappedValue += " continued"
        mounted.ifPlanning.wrappedValue = false
        #expect(fixture.draft.text == "טיוטה נשמרת English $5 continued" && !fixture.ifPlanning)
        mounted.onCancel()
        #expect(fixture.cancelCount == 1 && fixture.sendCount == 0)
        #expect(fixture.bridge.activeEndpoint?.currentMessage == fixture.draft.text)
    }

    @Test
    func staleEndpointsCannotLeakStyleAndHomeRetainsItsOwnDraft() throws {
        let fixture = ComposerFixture()
        defer { fixture.bridge.unregister(sessionID: fixture.sessionID, token: fixture.token) }
        fixture.bridge.homeMessage = "Separate Home draft"
        let selected = fixture.profile(.heightReveal)
        fixture.bridge.update(endpoint: fixture.makeEndpoint(profile: selected))
        fixture.bridge.update(endpoint: fixture.makeEndpoint(profile: fixture.profile(.none), token: UUID()))
        #expect(fixture.bridge.activeEndpoint?.presentationProfile == selected)
        fixture.bridge.update(endpoint: fixture.makeEndpoint(profile: fixture.profile(.quietFade), sessionID: UUID()))
        #expect(fixture.bridge.activeEndpoint?.presentationProfile == selected)
        fixture.bridge.unregister(sessionID: fixture.sessionID, token: UUID())
        #expect(fixture.bridge.activeEndpoint?.presentationProfile == selected)
        fixture.bridge.unregister(sessionID: fixture.sessionID, token: fixture.token)
        #expect(fixture.bridge.activeEndpoint == nil)
        #expect(fixture.bridge.homeMessage == "Separate Home draft")
        #expect(fixture.bridge.perChatDrafts[fixture.sessionID]?.message == fixture.draft.text)
        #expect(fixture.sendCount == 0 && fixture.cancelCount == 0)
    }

    /// Original model/container/state manager and original serialized snapshot.
    /// The fixture changes only known metadata on an already supported shell;
    /// it does not register new production themes or perform provider/tool work.
    @MainActor
    private final class HistoryFixture {
        let container: ModelContainer
        let id: UUID
        let record: ChatRecords
        let presentation = HanlinAppRichPresentation()
        var context: ModelContext { container.mainContext }

        init() throws {
            container = try ModelContainer(for: ChatRecords.self, ChatMessages.self,
                configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
            id = UUID()
            record = ChatRecords(id: id, name: "Original profile history", type: "chat",
                input: "Unsent original draft שלום")
            context.insert(record)
            try context.save()
        }

        func current() -> HanlinConversationProfileStyle {
            .current(conversation: record, conversationID: id, presentation: presentation)
        }

        func pinnedMessage(motion: String) throws -> ChatMessages {
            let appID = HanlinApplicationContextRegistry.configuration(for: container).appIdentifier
            let original = try OpenUICatalogs.host(appID: appID)
            let registered = try #require(original.availableProfiles.first { $0.id == "hanlin.research" })
            let savedProfile = PresentationProfile(id: registered.id, version: registered.version,
                shellID: registered.shellID, catalogIDs: registered.catalogIDs,
                themeID: registered.themeID, motionPresetID: motion,
                answerMode: registered.answerMode, capabilities: registered.capabilities,
                renderTargets: registered.renderTargets, sourcePresentation: registered.sourcePresentation)
            let host = HostPresentationDescriptor(appID: original.appID, defaultProfile: savedProfile.reference,
                availableProfiles: [savedProfile], catalogProviders: original.catalogProviders,
                shells: original.shells, hostCapabilities: original.hostCapabilities,
                renderTargets: original.renderTargets)
            let resolved = try ProfileResolver.resolve(host: host, conversationID: id)
            let row = ChatMessages(role: "assistant", text: "Original saved answer שלום", record: record)
            let snapshot = MessagePresentationSnapshot(identity: .init(appID: appID,
                conversationID: id, messageID: row.id), profile: resolved)
            row.presentationSnapshotData = try JSONEncoder().encode(snapshot)
            context.insert(row)
            try context.save()
            return row
        }
    }

    /// The actual original bridge/Endpoint, with live bindings and original draft.
    @MainActor
    private final class ComposerFixture {
        let sessionID = UUID()
        let token = UUID()
        let bridge = HanlinActiveComposerSessionBridge()
        let draft = HanlinComposerDraft()
        let record: ChatRecords
        let models = [AllModels(name: "style-fixture", displayName: "Style fixture",
            position: 0, company: "LOCAL")]
        var selectedIndex = 0
        var documents = [URL(filePath: "/original/attachment.txt")]
        var urls = ["https://example.com/original"]
        var isResponding = true
        var ifThink = true
        var ifPlanning = true
        var ifAudio = true
        var ifToolUse = true
        var thinkingLength = 23
        var sendCount = 0
        var cancelCount = 0

        init() {
            record = ChatRecords(id: sessionID, name: "Original mounted composer", type: "chat")
            draft.text = "טיוטה נשמרת English $5"
            bridge.expectedActiveSessionID = sessionID
            bridge.register(endpoint: makeEndpoint(profile: nil))
        }

        func profile(_ preset: ChatMotionPreset) -> PresentationProfile {
            .init(id: "hanlin.standard", shellID: "hanlin.standard", catalogIDs: [],
                  motionPresetID: preset.rawValue)
        }

        func makeEndpoint(profile: PresentationProfile?, sessionID: UUID? = nil,
                          token: UUID? = nil) -> HanlinActiveComposerSessionBridge.Endpoint {
            HanlinActiveComposerSessionBridge.Endpoint(
                sessionID: sessionID ?? self.sessionID, registrationToken: token ?? self.token,
                isReadyToSend: true, chatRecord: record, modelTemp: models,
                temporaryRecord: false, respondIndex: 2,
                selectedModelIndex: Binding(get: { self.selectedIndex }, set: { self.selectedIndex = $0 }),
                showScrollToBottomButton: .constant(false), needScrollToBottomButton: .constant(false),
                isMultiSelectMode: .constant(false), selectedMessageIDs: .constant([]), chatTemps: .constant([]),
                showTemperatureSlider: .constant(false), temperature: .constant(0.7),
                showTopPSlider: .constant(false), topP: .constant(0.95),
                showMaxTokensSlider: .constant(false), maxTokens: .constant(2048),
                showMaxMessagesNumSlider: .constant(false), maxMessagesNum: .constant(12),
                message: Binding(get: { self.draft.text }, set: { self.draft.text = $0 }),
                selectedImages: .constant([]),
                selectedDocumentURLs: Binding(get: { self.documents }, set: { self.documents = $0 }),
                selectedURLs: Binding(get: { self.urls }, set: { self.urls = $0 }),
                selectedPrompts: .constant([]), showPhotoSourceOptions: .constant(false),
                showModelSuggestions: .constant(false), filteredModels: .constant([]),
                isResponding: Binding(get: { self.isResponding }, set: { self.isResponding = $0 }),
                isFeedBack: .constant(false), ifKnowledge: .constant(false), ifSearch: .constant(false),
                ifToolUse: Binding(get: { self.ifToolUse }, set: { self.ifToolUse = $0 }),
                ifThink: Binding(get: { self.ifThink }, set: { self.ifThink = $0 }),
                ifAudio: Binding(get: { self.ifAudio }, set: { self.ifAudio = $0 }),
                ifPlanning: Binding(get: { self.ifPlanning }, set: { self.ifPlanning = $0 }),
                thinkingLength: Binding(get: { self.thinkingLength }, set: { self.thinkingLength = $0 }),
                showKnowledgeAlert: .constant(false), knowledgeAlertMessage: .constant(""),
                showSearchAlert: .constant(false), selectedImageSize: .constant("square"),
                imageReversePrompt: .constant(""), onSelectModel: { self.selectedIndex = $0 },
                onSendUser: { self.sendCount += 1 }, onSendObserve: {},
                onCancel: { self.cancelCount += 1 }, readCurrentMessageState: { self.draft.snapshot },
                capabilityDraft: draft, presentationProfile: profile)
        }
    }
}
