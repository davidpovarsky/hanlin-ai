import Foundation
import SwiftData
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
}
