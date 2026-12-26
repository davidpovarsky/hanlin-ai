import Foundation
import SwiftData
import SwiftUI
import Testing
@testable import AI_Hanlin

@MainActor
@Suite("Original CoreAI catalog selection")
struct HanlinCoreAIModelSelectionPresentationTests {
    private func model(_ name: String, position: Int, company: String = "REMOTE",
                       hidden: Bool = false, identity: String = "model") -> AllModels {
        AllModels(name: name, displayName: name, identity: identity, position: position,
                  company: company, isHidden: hidden)
    }

    private func container(_ models: [AllModels]) throws -> ModelContainer {
        let container = try ModelContainer(for: AllModels.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        for model in models { container.mainContext.insert(model) }
        try container.mainContext.save()
        return container
    }

    private func catalog(_ container: ModelContainer) throws -> [AllModels] {
        try container.mainContext.fetch(FetchDescriptor<AllModels>(
            sortBy: [SortDescriptor(\AllModels.position, order: .forward)]))
    }

    @Test
    func aCustomProviderHeadsItsModelsWithItsNameAndNotItsIdentifier() {
        let custom = APIKeys(name: "ספק לדוגמה", company: "AI.CUSTOM.1111", isHidden: false, from: .custom)
        let nameless = APIKeys(name: " ", company: "ai.custom.2222", isHidden: false, from: .custom)
        #expect(HanlinModelPickerPopover.groupTitle("AI.CUSTOM.1111", providers: [custom, nameless]) == "ספק לדוגמה")
        #expect(HanlinModelPickerPopover.groupTitle("AI.CUSTOM.2222", providers: [custom, nameless]) == "AI.CUSTOM.2222")
        #expect(HanlinModelPickerPopover.groupTitle("OPENAI", providers: [custom]) == "OPENAI")
    }

    @Test
    func nativeVisibilityPreservesOriginalIndicesWithoutInventingAProvider() {
        let models = [
            model("Remote", position: 0),
            model("Core", position: 3, company: "COREAI"),
            model("Hidden", position: 1, company: "COREAI", hidden: true),
            model("Agent", position: 2, company: "coreai", identity: "agent")
        ]
        #expect(HanlinModelPickerPopover.visibleModelIndices(models,
            nativeID: nil, nativeAvailable: false, providers: []) == [3, 1])
        #expect(models[3].identity == "agent")
    }

    @Test
    func nativeExceptionDoesNotAdmitMissingDisabledOrDuplicateRemoteProviders() {
        let models = [model("Core", position: 0, company: "COREAI"),
                      model("Remote", position: 1)]
        let provider = APIKeys(company: "REMOTE", isHidden: false)
        #expect(HanlinModelPickerPopover.visibleModelIndices(models,
            nativeID: nil, nativeAvailable: false, providers: []) == [0])
        #expect(HanlinModelPickerPopover.visibleModelIndices(models,
            nativeID: nil, nativeAvailable: false, providers: [provider]) == [0, 1])
        provider.isHidden = true
        #expect(HanlinModelPickerPopover.visibleModelIndices(models,
            nativeID: nil, nativeAvailable: false, providers: [provider]) == [0])
        provider.isHidden = false
        let duplicate = APIKeys(company: "REMOTE", isHidden: false)
        #expect(HanlinModelPickerPopover.visibleModelIndices(models,
            nativeID: nil, nativeAvailable: false, providers: [provider, duplicate]) == [0])
    }

    @Test
    func appleAvailabilityAndDeduplicationRemainIndependentOfCoreAI() {
        let apple = model("Apple", position: 0, company: "APPLE")
        let duplicate = AllModels(id: apple.id, name: "Apple duplicate",
            displayName: "Apple duplicate", position: 1, company: "APPLE")
        let models = [apple, duplicate, model("Core", position: 2, company: "COREAI")]
        #expect(HanlinModelPickerPopover.visibleModelIndices(models, nativeID: apple.id,
            nativeAvailable: true, providers: []) == [0, 2])
        #expect(HanlinModelPickerPopover.visibleModelIndices(models, nativeID: apple.id,
            nativeAvailable: false, providers: []) == [2])
    }

    @Test
    func compactPickerKeepsSelectedOriginalIndexAndOneAppleEntry() {
        var models = (0..<6).map { model("Remote \($0)", position: $0) }
        models.append(model("Core", position: 6, company: "COREAI"))
        let apple = model("Apple", position: 7, company: "APPLE")
        models.append(apple)
        let provider = APIKeys(company: "REMOTE", isHidden: false)
        #expect(HanlinModelPickerPopover.compactFeaturedIndices(models, selectedModelIndex: 6,
            nativeID: apple.id, nativeAvailable: true, providers: [provider]) == [6, 0, 1, 2, 7])
        #expect(HanlinModelPickerPopover.compactFeaturedIndices(models, selectedModelIndex: 6,
            nativeID: apple.id, nativeAvailable: false, providers: [provider]) == [6, 0, 1, 2])
    }

    @Test
    func missingCoreAIRuntimeDisablesNativeActionsWithoutClaimingOtherModelReadiness() {
        let core = model("Core", position: 0, company: "COREAI")
        let agent = model("Agent", position: 1, company: "coreai", identity: "agent")
        let remote = model("Remote", position: 2)
        #expect(!HanlinModelPickerPopover.coreAISelectionIsEnabled(for: core, runtimeAvailable: false))
        #expect(!HanlinModelPickerPopover.coreAISelectionIsEnabled(for: agent, runtimeAvailable: false))
        #expect(HanlinModelPickerPopover.coreAISelectionIsEnabled(for: core, runtimeAvailable: true))
        // This local UI gate does not replace canonical remote/provider admission.
        #expect(HanlinModelPickerPopover.coreAISelectionIsEnabled(for: remote, runtimeAvailable: false))
    }

    @Test
    func committedImportPreservesSelectedUUIDAndFullOriginalCatalog() throws {
        let first = model("First", position: 1)
        let selected = model("Selected", position: 2)
        let container = try container([first, selected])
        var cache = try catalog(container)
        var index = 1
        let imported = model("Imported", position: 0, company: "COREAI")
        container.mainContext.insert(imported)
        try container.mainContext.save()
        let updated = try catalog(container)
        HanlinModelCatalogSelection.refresh(models: &cache, selectedModelIndex: &index,
            selectedModelID: selected.id, from: updated)
        #expect(cache.map(\.id) == [imported.id, first.id, selected.id])
        #expect(index == 2 && cache[index].id == selected.id)
    }

    @Test
    func positionChangesRemapTheSavedUUIDBeforeUsingTheOldIndex() throws {
        let first = model("First", position: 0)
        let selected = model("Selected", position: 1)
        let container = try container([first, selected])
        var cache = try catalog(container)
        var index = 1
        selected.position = -1
        try container.mainContext.save()
        HanlinModelCatalogSelection.refresh(models: &cache, selectedModelIndex: &index,
            selectedModelID: selected.id, from: try catalog(container))
        #expect(index == 0 && cache[index].id == selected.id)
        #expect(cache.map(\.id) == [selected.id, first.id])
    }

    @Test
    func savedUUIDWinsOverAnUnrelatedValidCachedIndex() {
        let first = model("First", position: 0)
        let selected = model("Selected", position: 1)
        var cache = [first, selected]
        var index = 0
        HanlinModelCatalogSelection.refresh(models: &cache, selectedModelIndex: &index,
            selectedModelID: selected.id, from: [first, selected])
        #expect(index == 1 && cache[index].id == selected.id)
    }

    @Test
    func deletedSelectionDoesNotChooseTheRowThatReusesItsIndex() throws {
        let removed = model("Removed", position: 0)
        let other = model("Other", position: 1)
        let selectedID = removed.id
        let container = try container([removed, other])
        var cache = try catalog(container)
        var index = 0
        container.mainContext.delete(removed)
        try container.mainContext.save()
        HanlinModelCatalogSelection.refresh(models: &cache, selectedModelIndex: &index,
            selectedModelID: selectedID, from: try catalog(container))
        #expect(cache.map(\.id) == [other.id])
        #expect(index == -1)
    }

    @Test
    func legacySelectionIsCapturedBeforeCacheReplacement() {
        let first = model("First", position: 0)
        let selected = model("Selected", position: 1)
        let imported = model("Imported", position: -1, company: "COREAI")
        var cache = [first, selected]
        var index = 1
        HanlinModelCatalogSelection.refresh(models: &cache, selectedModelIndex: &index,
            selectedModelID: nil, from: [imported, first, selected])
        #expect(index == 2 && cache[index].id == selected.id)
    }

    @Test
    func anImportDoesNotCreateASelectionWhenNoneWasPresent() {
        var cache: [AllModels] = []
        var index = -1
        let imported = model("Imported", position: 0, company: "COREAI")
        HanlinModelCatalogSelection.refresh(models: &cache, selectedModelIndex: &index,
            selectedModelID: nil, from: [imported])
        #expect(cache.map(\.id) == [imported.id])
        #expect(index == -1)
    }

    @Test
    func invalidLegacyIndexDoesNotAdoptANewModelAtThatIndex() {
        let original = model("Original", position: 0)
        let imported = model("Imported", position: 1, company: "COREAI")
        var cache = [original]
        var index = 1
        HanlinModelCatalogSelection.refresh(models: &cache, selectedModelIndex: &index,
            selectedModelID: nil, from: [original, imported])
        #expect(index == -1)
    }

    @Test
    func missingSavedUUIDNeverFallsBackToLegacyIndexOrFirstModel() {
        let existing = model("Existing", position: 0)
        var cache = [existing]
        var index = 0
        HanlinModelCatalogSelection.refresh(models: &cache, selectedModelIndex: &index,
            selectedModelID: UUID(), from: [existing])
        #expect(index == -1)
        HanlinModelCatalogSelection.refresh(models: &cache, selectedModelIndex: &index,
            selectedModelID: existing.id, from: [])
        #expect(cache.isEmpty && index == -1)
    }

    @Test
    func appendedModelReachesTheMountedEndpointWithoutChangingSelectedIndex() throws {
        let selected = model("Selected", position: 0)
        let imported = model("Imported", position: 1, company: "COREAI")
        let fixture = MountedCatalogFixture(models: [selected])
        defer { fixture.bridge.unregister(sessionID: fixture.sessionID, token: fixture.token) }
        HanlinModelCatalogSelection.refresh(models: &fixture.models,
            selectedModelIndex: &fixture.selectedIndex, selectedModelID: selected.id,
            from: [selected, imported])
        #expect(fixture.selectedIndex == 0)
        // Reproduce the former gap: a live selected-index Binding alone does
        // not refresh the original endpoint's value-type catalog.
        #expect(fixture.bridge.activeEndpoint?.modelTemp.map(\.id) == [selected.id])
        HanlinModelCatalogSelection.refreshMountedEndpoint(in: fixture.bridge,
            sessionID: fixture.sessionID, registrationToken: fixture.token,
            catalog: fixture.models, isReadyToSend: true)
        let endpoint = try #require(fixture.bridge.activeEndpoint)
        #expect(endpoint.modelTemp.map(\.id) == [selected.id, imported.id])
        #expect(endpoint.selectedModelIndex.wrappedValue == 0)
        #expect(endpoint.registrationToken == fixture.token)
        #expect(endpoint.capabilityDraft === fixture.draft)
        #expect(endpoint.currentMessage == fixture.draft.text)
        #expect(endpoint.selectedDocumentURLs.wrappedValue == fixture.documents)
        #expect(endpoint.selectedURLs.wrappedValue == fixture.urls)
        #expect(endpoint.ifThink.wrappedValue && endpoint.ifPlanning.wrappedValue)
        #expect(endpoint.ifAudio.wrappedValue && endpoint.ifToolUse.wrappedValue)
        #expect(endpoint.thinkingLength.wrappedValue == 23)
        #expect(endpoint.isResponding.wrappedValue)
        #expect(fixture.sendCount == 0 && fixture.cancelCount == 0)
        fixture.draft.text += " live"
        #expect(endpoint.currentMessage == fixture.draft.text)
        endpoint.onSelectModel(1)
        #expect(fixture.selectedIDs == [imported.id])
    }

    @Test
    func reorderedUnselectedRowsUseTheDisplayedMountedOptionUUID() throws {
        let selected = model("Selected", position: 0)
        let first = model("First", position: 1)
        let second = model("Second", position: 2)
        let fixture = MountedCatalogFixture(models: [selected, first, second])
        defer { fixture.bridge.unregister(sessionID: fixture.sessionID, token: fixture.token) }
        HanlinModelCatalogSelection.refresh(models: &fixture.models,
            selectedModelIndex: &fixture.selectedIndex, selectedModelID: selected.id,
            from: [selected, second, first])
        #expect(fixture.selectedIndex == 0)
        #expect(fixture.bridge.activeEndpoint?.modelTemp.map(\.id) == [selected.id, first.id, second.id])
        HanlinModelCatalogSelection.refreshMountedEndpoint(in: fixture.bridge,
            sessionID: fixture.sessionID, registrationToken: fixture.token,
            catalog: fixture.models, isReadyToSend: true)
        let endpoint = try #require(fixture.bridge.activeEndpoint)
        let displayedID = endpoint.modelTemp[1].id
        #expect(displayedID == second.id)
        // Invoke the actual endpoint consumed by HanlinMountedComposerContent.
        // Its callback still resolves the mounted chat's current full array.
        endpoint.onSelectModel(1)
        #expect(fixture.selectedIDs == [displayedID])
        #expect(endpoint.registrationToken == fixture.token)
        #expect(endpoint.currentMessage == fixture.draft.text)
        #expect(endpoint.isResponding.wrappedValue)
        #expect(fixture.sendCount == 0 && fixture.cancelCount == 0)
    }

    @Test
    func catalogPublicationCannotReplaceAnotherEndpointOwner() {
        let original = model("Original", position: 0)
        let imported = model("Imported", position: 1, company: "COREAI")
        let fixture = MountedCatalogFixture(models: [original])
        defer { fixture.bridge.unregister(sessionID: fixture.sessionID, token: fixture.token) }
        HanlinModelCatalogSelection.refreshMountedEndpoint(in: fixture.bridge,
            sessionID: fixture.sessionID, registrationToken: UUID(),
            catalog: [imported], isReadyToSend: false)
        #expect(fixture.bridge.activeEndpoint?.modelTemp.map(\.id) == [original.id])
        #expect(fixture.bridge.activeEndpoint?.isReadyToSend == true)
        HanlinModelCatalogSelection.refreshMountedEndpoint(in: fixture.bridge,
            sessionID: UUID(), registrationToken: fixture.token,
            catalog: [imported], isReadyToSend: false)
        #expect(fixture.bridge.activeEndpoint?.modelTemp.map(\.id) == [original.id])
        fixture.bridge.expectedActiveSessionID = UUID()
        HanlinModelCatalogSelection.refreshMountedEndpoint(in: fixture.bridge,
            sessionID: fixture.sessionID, registrationToken: fixture.token,
            catalog: [imported], isReadyToSend: false)
        #expect(fixture.bridge.activeEndpoint?.modelTemp.map(\.id) == [original.id])
        #expect(fixture.bridge.activeEndpoint?.registrationToken == fixture.token)
        #expect(fixture.sendCount == 0 && fixture.cancelCount == 0)
    }

    /// Uses the original bridge/Endpoint and live bindings. No provider,
    /// alternate store, composer implementation or native test app is created.
    @MainActor
    private final class MountedCatalogFixture {
        let sessionID: UUID
        let token = UUID()
        let record: ChatRecords
        let bridge = HanlinActiveComposerSessionBridge()
        let draft = HanlinComposerDraft()
        var models: [AllModels]
        var selectedIndex = 0
        var selectedIDs: [UUID] = []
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

        init(models: [AllModels]) {
            let id = UUID()
            sessionID = id
            record = ChatRecords(id: id, name: "Mounted catalog", type: "chat", lastEdited: Date())
            self.models = models
            record.selectedModelID = models.first?.id
            draft.text = "טיוטה נשמרת English $5"
            bridge.expectedActiveSessionID = id
            bridge.register(endpoint: makeEndpoint())
        }

        private func makeEndpoint() -> HanlinActiveComposerSessionBridge.Endpoint {
            HanlinActiveComposerSessionBridge.Endpoint(
                sessionID: sessionID, registrationToken: token, isReadyToSend: true,
                chatRecord: record, modelTemp: models, temporaryRecord: false, respondIndex: 2,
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
                imageReversePrompt: .constant(""),
                onSelectModel: { index in
                    guard self.models.indices.contains(index) else { return }
                    self.selectedIDs.append(self.models[index].id)
                },
                onSendUser: { self.sendCount += 1 }, onSendObserve: {},
                onCancel: { self.cancelCount += 1 },
                readCurrentMessageState: { self.draft.snapshot },
                capabilityDraft: draft)
        }
    }
}
