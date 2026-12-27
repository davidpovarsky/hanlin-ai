import Combine
import Foundation
import SwiftData
import Testing
@testable import AI_Hanlin

/// A host that saves SwiftData from a background actor posts `ModelContext.didSave`
/// off the main thread. The application save observer must deliver it on the main
/// actor instead of trapping on an isolation check.
@MainActor
@Suite("Application save observer")
struct HanlinApplicationSaveObserverTests {
    @MainActor private final class Count {
        var value = 0
        var onMain = true
    }

    @Test func aSavePostedOffTheMainThreadRunsOnTheMainActor() async throws {
        let count = Count()
        let observer = HanlinApplicationLifecycleState.observeModelSaves {
            count.value += 1
            count.onMain = count.onMain && Thread.isMainThread
        }
        let postedOffMain = await Task.detached { () -> Bool in
            // Thread.isMainThread is unavailable in async code; this asks the same question of the current thread.
            let offMain = pthread_main_np() == 0
            NotificationCenter.default.post(name: ModelContext.didSave, object: nil)
            return offMain
        }.value
        #expect(postedOffMain)
        for _ in 0..<200 where count.value == 0 {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(count.value == 1)
        #expect(count.onMain)
        observer.cancel()
    }
}

extension HanlinApplicationSaveObserverTests {
    @Test func saveDuringRuntimePreparationIsAlreadyObserved() async throws {
        let center = NotificationCenter()
        let state = HanlinApplicationLifecycleState()
        let count = Count()
        defer { state.saveObserver?.cancel() }
        await state.observeDuringPreparation(center: center, onSave: {
            count.value += 1
            count.onMain = count.onMain && Thread.isMainThread
        }) {
            #expect(state.saveObserver != nil)
            await Task.detached {
                center.post(name: ModelContext.didSave, object: nil)
            }.value
            for _ in 0..<200 where count.value == 0 {
                try? await Task.sleep(for: .milliseconds(10))
            }
            #expect(count.value > 0 && count.onMain)
        }
    }
}

extension HanlinApplicationSaveObserverTests {
    private func makeStore() throws -> ModelContainer {
        let configuration = ModelConfiguration(UUID().uuidString, schema: AppDataManager.schema,
            isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: AppDataManager.schema, configurations: [configuration])
        container.mainContext.autosaveEnabled = false
        return container
    }

    @Test func realSavesUseStoreAndEntityAcrossContexts() throws {
        let container = try makeStore()
        let writer = ModelContext(container)
        writer.autosaveEnabled = false
        let foreign = try makeStore()
        var decisions: [Bool] = []
        let subscription = NotificationCenter.default.publisher(for: ModelContext.didSave, object: writer)
            .sink { notification in
                decisions.append(HanlinApplicationLifecycleState.isRelevantSave(notification, in: container))
                #expect(!HanlinApplicationLifecycleState.isRelevantSave(notification, in: foreign))
            }
        defer { subscription.cancel() }

        let unrelated = UserInfo()
        writer.insert(unrelated)
        try writer.save()
        unrelated.name = "edited"
        try writer.save()
        writer.delete(unrelated)
        try writer.save()
        #expect(decisions == [false, false, false])

        let key = APIKeys(company: "Fixture", key: "sample")
        writer.insert(key)
        try writer.save()
        key.key = nil
        try writer.save()
        writer.delete(key)
        try writer.save()
        let model = AllModels(name: "Fixture", displayName: "Fixture", position: 0, company: "Fixture")
        writer.insert(model)
        try writer.save()
        model.position = 1
        try writer.save()
        model.isHidden = true
        try writer.save()
        model.identity = "agent"
        try writer.save()
        writer.insert(PromptRepo(name: "Fixture"))
        try writer.save()
        writer.delete(model)
        try writer.save()
        #expect(decisions == [false, false, false] + Array(repeating: true, count: 9))
    }

    @Test func scopedObserverFiltersBeforeMainActorDelivery() async throws {
        let container = try makeStore()
        let other = try makeStore()
        let user = UserInfo()
        let key = APIKeys()
        let foreign = APIKeys()
        container.mainContext.insert(user)
        container.mainContext.insert(key)
        other.mainContext.insert(foreign)
        try container.mainContext.save()
        try other.mainContext.save()
        let userID = user.persistentModelID
        let keyID = key.persistentModelID
        let foreignID = foreign.persistentModelID
        let center = NotificationCenter()
        let count = Count()
        let observer = HanlinApplicationLifecycleState.observeModelSaves(center: center, container: container) {
            count.value += 1
            count.onMain = count.onMain && Thread.isMainThread
        }
        defer { observer.cancel() }
        await Task.detached {
            for id in [userID, foreignID, keyID] {
                center.post(name: ModelContext.didSave, object: nil,
                    userInfo: [ModelContext.NotificationKey.deletedIdentifiers: [id]])
            }
            center.post(name: ModelContext.didSave, object: nil)
        }.value
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(count.value == 2)
        #expect(count.onMain)
    }

    @Test func mixedKeysInvalidationsAndMalformedSaves() throws {
        let container = try makeStore()
        let context = container.mainContext
        let user = UserInfo()
        let key = APIKeys()
        context.insert(user)
        context.insert(key)
        try context.save()
        typealias Key = ModelContext.NotificationKey
        func relevant(_ info: [AnyHashable: Any]?) -> Bool {
            let note = Notification(name: ModelContext.didSave, object: nil, userInfo: info)
            return HanlinApplicationLifecycleState.isRelevantSave(note, in: container)
        }
        let unrelated = [user.persistentModelID]
        #expect(!relevant([Key.updatedIdentifiers.rawValue: unrelated]))
        #expect(!relevant([Key.insertedIdentifiers: Set(unrelated)]))
        #expect(relevant([Key.updatedIdentifiers: unrelated, Key.deletedIdentifiers: Set([key.persistentModelID])]))
        #expect(relevant([Key.updatedIdentifiers: unrelated, Key.deletedIdentifiers.rawValue: "malformed"]))
        #expect(relevant([Key.updatedIdentifiers: unrelated, Key.invalidatedAllIdentifiers: true]))
        #expect(relevant([Key.deletedIdentifiers: [PersistentIdentifier]()]))
        #expect(relevant(nil))
    }

    @Test func successfulPreloadIsSharedAndAColdPassOverCurrentRowsDoesNotSave() throws {
        let container = try makeStore()
        let context = container.mainContext
        let manager = AppDataManager(modelContainer: container)
        let count = Count()
        let saves = NotificationCenter.default.publisher(for: ModelContext.didSave, object: context)
            .sink { _ in count.value += 1 }
        defer { saves.cancel() }

        manager.preloadDataIfNeeded()
        try #require(count.value > 0)
        let searches = try context.fetch(FetchDescriptor<SearchKeys>())
        #expect(searches.contains { $0.company == AutomaticSearchMigration.automaticCompany && $0.isUsing })
        count.value = 0
        manager.preloadDataIfNeeded()
        AppDataManager(modelContainer: container).preloadDataIfNeeded()
        #expect(count.value == 0)
        #expect(!context.hasChanges)

        // A second catalog pass would restore this system field.
        let models = try context.fetch(FetchDescriptor<AllModels>())
        let row = try #require(models.first { $0.systemProvision })
        row.price = -1
        try context.save()
        count.value = 0
        manager.preloadDataIfNeeded()
        #expect(row.price == -1)
        #expect(count.value == 0)
    }

    @Test func failedRegistrationRetriesAfterTheConflictIsRemoved() throws {
        let container = try makeStore()
        let context = container.mainContext
        let manager = AppDataManager(modelContainer: container)
        let invalid = AllModels(id: HanlinAppleModelCatalogAdapter.catalogID, name: "Invalid",
            displayName: nil, position: 0, company: "Fixture", systemProvision: false)
        context.insert(invalid)
        manager.preloadDataIfNeeded()
        // Later stages still run synchronously on a failed pass.
        #expect(try context.fetchCount(FetchDescriptor<APIKeys>()) > 0)
        #expect(try context.fetchCount(FetchDescriptor<PromptRepo>()) > 0)
        let models = try context.fetch(FetchDescriptor<AllModels>())
        let model = try #require(models.first { $0.systemProvision })
        model.price = -1
        try context.save()
        manager.preloadDataIfNeeded()
        #expect(model.price != -1)
        context.delete(invalid)
        try context.save()
        manager.preloadDataIfNeeded()
        let rows = try context.fetch(FetchDescriptor<AllModels>())
        #expect(rows.filter { HanlinAppleModelCatalogAdapter.isNative($0) }.count == 1)
    }

    @Test func clearedCatalogsAndNewContainersSeedAgain() throws {
        let first = try makeStore()
        let manager = AppDataManager(modelContainer: first)
        manager.preloadDataIfNeeded()
        let writer = ModelContext(first)
        for key in try writer.fetch(FetchDescriptor<APIKeys>()) { writer.delete(key) }
        try writer.save()
        manager.preloadDataIfNeeded()
        #expect(try ModelContext(first).fetchCount(FetchDescriptor<APIKeys>()) > 0)

        for model in try writer.fetch(FetchDescriptor<AllModels>()) { writer.delete(model) }
        try writer.save()
        manager.preloadDataIfNeeded()
        #expect(try ModelContext(first).fetchCount(FetchDescriptor<AllModels>()) > 0)

        try first.erase()
        try #require(try ModelContext(first).fetchCount(FetchDescriptor<AllModels>()) == 0)
        manager.preloadDataIfNeeded()
        #expect(try ModelContext(first).fetchCount(FetchDescriptor<AllModels>()) > 0)
        #expect(try ModelContext(first).fetchCount(FetchDescriptor<APIKeys>()) > 0)
        #expect(try ModelContext(first).fetchCount(FetchDescriptor<PromptRepo>()) > 0)

        let second = try makeStore()
        AppDataManager(modelContainer: second).preloadDataIfNeeded()
        #expect(try ModelContext(second).fetchCount(FetchDescriptor<APIKeys>()) > 0)
        #expect(try ModelContext(second).fetchCount(FetchDescriptor<AllModels>()) > 0)
    }
}
