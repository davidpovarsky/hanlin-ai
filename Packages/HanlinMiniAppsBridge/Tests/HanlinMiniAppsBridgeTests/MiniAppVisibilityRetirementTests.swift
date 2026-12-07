import Foundation
import Testing
@testable import HanlinMiniAppsBridge

private func visibleCatalogFixture() throws -> (URL, MiniAppBridgeStore) {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("miniapps-visible-catalog-\(UUID().uuidString)", isDirectory: true)
    return (root, try MiniAppBridgeStore(containerURL: root))
}

private func writeLegacyVisibilityPreferences(
    _ store: MiniAppBridgeStore, favorites: [String], hidden: [String], newWindow: Bool
) throws {
    let document: [String: Any] = [
        "schemaVersion": 1,
        "value": ["favorites": favorites, "hidden": hidden, "opensInNewWindow": newWindow]
    ]
    try JSONSerialization.data(withJSONObject: document, options: [.sortedKeys])
        .write(to: store.rootURL.appendingPathComponent("preferences.json"), options: .atomic)
}

private func visibleCatalogPayloadSnapshot(_ root: URL) throws -> [String: Data] {
    let rootComponents = root.resolvingSymlinksInPath().standardizedFileURL.pathComponents
    let enumerator = try #require(FileManager.default.enumerator(
        at: root, includingPropertiesForKeys: [.isRegularFileKey]
    ))
    var result: [String: Data] = [:]
    for case let url as URL in enumerator {
        guard try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { continue }
        let components = url.resolvingSymlinksInPath().standardizedFileURL.pathComponents
        try #require(components.count > rootComponents.count && components.starts(with: rootComponents))
        let relative = components.dropFirst(rootComponents.count).joined(separator: "/")
        if relative != "preferences.json" { result[relative] = try Data(contentsOf: url) }
    }
    return result
}

@Test func legacyHiddenPreferencesBecomeVisibleAndPersistAcrossColdPeers() throws {
    let (root, store) = try visibleCatalogFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let catalog = ["a", "b", "c", "d"].map { MiniAppCatalogItem(id: $0, title: $0) }
    try store.publishCatalog(catalog)
    try writeLegacyVisibilityPreferences(
        store, favorites: ["b", "a", "b", "not-installed"], hidden: ["c", "d", "later-install"], newWindow: false
    )

    let preferences = try store.preferences()
    #expect(preferences.hidden.isEmpty)
    #expect(preferences.favorites == ["b", "a", "not-installed"])
    #expect(!preferences.opensInNewWindow)
    #expect(preferences.orderedItems(try store.loadCatalog()).map(\.id) == ["b", "a", "c", "d"])

    let file = store.rootURL.appendingPathComponent("preferences.json")
    let persisted = try Data(contentsOf: file)
    let envelope = try #require(JSONSerialization.jsonObject(with: persisted) as? [String: Any])
    #expect(envelope["schemaVersion"] as? Int == 1)
    let value = try #require(envelope["value"] as? [String: Any])
    #expect(value["hidden"] as? [String] == [])
    #expect(value["favorites"] as? [String] == ["b", "a", "not-installed"])
    #expect(value["opensInNewWindow"] as? Bool == false)

    let cold = try MiniAppBridgeStore(containerURL: root)
    #expect(try cold.preferences() == preferences)
    #expect(try Data(contentsOf: file) == persisted)
    #expect(try cold.loadCatalog() == catalog)
}

@Test func visibilityMigrationPreservesCatalogRequestsResultsAndAttachmentBytes() throws {
    let (root, store) = try visibleCatalogFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let catalog = [MiniAppCatalogItem(id: "installed", title: "מקור", localizedTitles: ["en": "Original"])]
    try store.publishCatalog(catalog)
    let bytes = Data((0..<4096).map { UInt8($0 % 251) })
    let attachment = try store.writeAttachment(bytes, name: "original.bin", typeIdentifier: "public.data")
    let request = MiniAppInvocation(
        appID: "installed", source: .init(appID: "original-consumer", displayName: "Consumer"),
        inputs: [.init(kind: .text, text: "שלום 🙂"), attachment], operation: .display,
        callbacks: .init(success: URL(string: "original-consumer://complete"))
    )
    try store.enqueue(request)
    let result = MiniAppResult(requestID: request.id, items: [.init(kind: .text, text: "unchanged result")])
    try store.complete(result)
    try writeLegacyVisibilityPreferences(store, favorites: ["installed"], hidden: ["installed"], newWindow: true)
    let originalPayloads = try visibleCatalogPayloadSnapshot(store.rootURL)

    #expect(try store.preferences().hidden.isEmpty)
    let cold = try MiniAppBridgeStore(containerURL: root)
    #expect(try cold.request(id: request.id) == request)
    #expect(try cold.pendingResults(sourceAppID: request.source.appID) == [result])
    #expect(try cold.loadCatalog() == catalog)
    #expect(try Data(contentsOf: cold.attachmentURL(id: #require(attachment.attachmentID))) == bytes)
    #expect(try visibleCatalogPayloadSnapshot(store.rootURL) == originalPayloads)
}

@Test func retiredVisibilityAdapterCannotHideAnAppOrRemoveItsFavorite() throws {
    let (root, store) = try visibleCatalogFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let catalog = ["a", "b"].map { MiniAppCatalogItem(id: $0, title: $0) }
    try store.publishCatalog(catalog)
    try store.updatePreferences {
        $0.setFavorite("a", true)
        // A source-compatible legacy call must not reintroduce the retired feature.
        $0.setVisible("a", false)
        $0.setVisible("b", false)
    }
    let preferences = try store.preferences()
    #expect(preferences.favorites == ["a"])
    #expect(preferences.hidden.isEmpty)
    #expect(preferences.orderedItems(catalog).map(\.id) == ["a", "b"])
    try store.updatePreferences { $0.setFavorite("a", false) }
    let cold = try MiniAppBridgeStore(containerURL: root)
    #expect(try cold.preferences().favorites.isEmpty)
    #expect(try cold.preferences().orderedItems(catalog).map(\.id) == ["a", "b"])
    #expect(try cold.loadCatalog() == catalog)
}

@Test func concurrentPeerUpdatesPreserveFavoritesDuringLegacyVisibilityMigration() async throws {
    let (root, store) = try visibleCatalogFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    try writeLegacyVisibilityPreferences(store, favorites: ["retained"], hidden: ["legacy"], newWindow: false)
    try await withThrowingTaskGroup(of: Void.self) { group in
        for index in 0..<12 {
            group.addTask {
                let peer = try MiniAppBridgeStore(containerURL: root)
                _ = try peer.preferences()
                try peer.updatePreferences { $0.setFavorite("peer-\(index)", true) }
            }
        }
        try await group.waitForAll()
    }
    let cold = try MiniAppBridgeStore(containerURL: root)
    let preferences = try cold.preferences()
    #expect(preferences.favorites.first == "retained")
    #expect(Set(preferences.favorites) == Set(["retained"] + (0..<12).map { "peer-\($0)" }))
    #expect(preferences.favorites.count == 13)
    #expect(preferences.hidden.isEmpty)
    #expect(!preferences.opensInNewWindow)
}

@Test func unsupportedPreferencesSchemaIsNotRewrittenByVisibilityMigration() throws {
    let (root, store) = try visibleCatalogFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let file = store.rootURL.appendingPathComponent("preferences.json")
    let bytes = Data(#"{"schemaVersion":2,"value":{"favorites":["a"],"hidden":["b"],"opensInNewWindow":false}}"#.utf8)
    try bytes.write(to: file, options: .atomic)
    #expect(throws: MiniAppBridgeError.unsupportedSchema) { try store.preferences() }
    #expect(try Data(contentsOf: file) == bytes)
}

@Test func malformedLegacyPreferencesAreNotReplacedByAnEmptyCatalog() throws {
    let (root, store) = try visibleCatalogFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let catalog = [MiniAppCatalogItem(id: "retained", title: "Retained")]
    try store.publishCatalog(catalog)
    let file = store.rootURL.appendingPathComponent("preferences.json")
    let bytes = Data(#"{"schemaVersion":1,"value":{"favorites":["retained"],"hidden":"invalid","opensInNewWindow":false}}"#.utf8)
    try bytes.write(to: file, options: .atomic)
    #expect(throws: (any Error).self) { try store.preferences() }
    #expect(try Data(contentsOf: file) == bytes)
    #expect(try store.loadCatalog() == catalog)
}

@Test func decodedLegacyHiddenValuesNeverFilterInstalledCatalogItems() throws {
    let bytes = Data(#"{"favorites":["b"],"hidden":["a","c"],"opensInNewWindow":false}"#.utf8)
    var preferences = try JSONDecoder().decode(MiniAppPreferences.self, from: bytes)
    let catalog = ["a", "b", "c"].map { MiniAppCatalogItem(id: $0, title: $0) }
    #expect(preferences.orderedItems(catalog).map(\.id) == ["b", "a", "c"])
    #expect(preferences.orderedItems(catalog, includeHidden: true).map(\.id) == ["b", "a", "c"])
    preferences.normalize()
    #expect(preferences.hidden.isEmpty)
    #expect(preferences.favorites == ["b"])
    #expect(!preferences.opensInNewWindow)
}
