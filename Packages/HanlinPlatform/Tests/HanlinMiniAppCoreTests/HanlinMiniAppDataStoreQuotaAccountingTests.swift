import Foundation
import HanlinMiniAppCore
import HanlinPlatformContracts
import Testing

struct HanlinMiniAppDataStoreQuotaAccountingTests {
    @Test("Dot-prefixed files remain charged after reopening the store", arguments: [
        "Data", "Documents", "State", "Cache"
    ])
    func dotPrefixedFilesConsumeTheirAreaBudget(_ areaName: String) async throws {
        let area = try #require(HanlinMiniAppDataArea(rawValue: areaName))
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let retained = Data(repeating: 1, count: 6)
        try await fixture.store.write(retained, appID: fixture.appID, area: area, path: ".settings.bin")

        let reopened = try HanlinMiniAppDataStore(root: fixture.root, limits: limits)
        await #expect(throws: HanlinMiniAppDataError.quotaExceeded(area)) {
            try await reopened.write(Data(repeating: 2, count: 3), appID: fixture.appID,
                                     area: area, path: "new.bin")
        }
        #expect(try await reopened.read(appID: fixture.appID, area: area, path: ".settings.bin") == retained)
        #expect(try await reopened.read(appID: fixture.appID, area: area, path: "new.bin") == nil)
        // Accounting includes hidden data; the existing list presentation stays unchanged.
        #expect(try await reopened.list(appID: fixture.appID, area: area) == [])
    }

    @Test("Files inside a dot-prefixed directory contribute to the shared persistent budget")
    func hiddenDirectoryContentsConsumePersistentBudget() async throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let retained = Data(repeating: 3, count: 6)
        try await fixture.store.write(retained, appID: fixture.appID, area: .data,
                                      path: ".settings/content.bin")
        // Cache continues to have its own budget, independent of persistent data.
        try await fixture.store.write(Data(repeating: 4, count: 8), appID: fixture.appID,
                                      area: .cache, path: "cached.bin")
        await #expect(throws: HanlinMiniAppDataError.quotaExceeded(.documents)) {
            try await fixture.store.write(Data(repeating: 5, count: 3), appID: fixture.appID,
                                          area: .documents, path: "new.bin")
        }
        #expect(try await fixture.store.read(appID: fixture.appID, area: .data,
                                            path: ".settings/content.bin") == retained)
        #expect(try await fixture.store.read(appID: fixture.appID, area: .documents,
                                            path: "new.bin") == nil)
    }

    @Test("Replacing a dot-prefixed file charges the replacement exactly and preserves failed writes")
    func hiddenFileReplacementUsesExactStoredTotal() async throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let original = Data(repeating: 6, count: 6)
        let visible = Data(repeating: 7, count: 2)
        try await fixture.store.write(original, appID: fixture.appID, area: .cache, path: ".cache.bin")
        try await fixture.store.write(visible, appID: fixture.appID, area: .cache, path: "visible.bin")

        await #expect(throws: HanlinMiniAppDataError.quotaExceeded(.cache)) {
            try await fixture.store.write(Data(repeating: 8, count: 7), appID: fixture.appID,
                                          area: .cache, path: ".cache.bin")
        }
        #expect(try await fixture.store.read(appID: fixture.appID, area: .cache, path: ".cache.bin") == original)
        #expect(try await fixture.store.read(appID: fixture.appID, area: .cache, path: "visible.bin") == visible)

        let smaller = Data(repeating: 9, count: 5)
        try await fixture.store.write(smaller, appID: fixture.appID, area: .cache, path: ".cache.bin")
        try await fixture.store.write(Data([10]), appID: fixture.appID, area: .cache, path: "last.bin")
        await #expect(throws: HanlinMiniAppDataError.quotaExceeded(.cache)) {
            try await fixture.store.write(Data([11]), appID: fixture.appID,
                                          area: .cache, path: "over.bin")
        }
        #expect(try await fixture.store.read(appID: fixture.appID, area: .cache, path: ".cache.bin") == smaller)
        #expect(try await fixture.store.read(appID: fixture.appID, area: .cache, path: "last.bin") == Data([10]))
        #expect(try await fixture.store.read(appID: fixture.appID, area: .cache, path: "over.bin") == nil)
    }

    private var limits: HanlinMiniAppDataLimits {
        .init(maximumFileBytes: 16, maximumPersistentBytes: 8, maximumCacheBytes: 8)
    }

    private func makeFixture() throws -> (root: URL, store: HanlinMiniAppDataStore, appID: HanlinAppID) {
        let root = FileManager.default.temporaryDirectory
            .appending(path: "miniapp-quota-" + UUID().uuidString, directoryHint: .isDirectory)
        return (root, try HanlinMiniAppDataStore(root: root, limits: limits),
                try HanlinAppID(validating: "demo.quota.accounting"))
    }
}
