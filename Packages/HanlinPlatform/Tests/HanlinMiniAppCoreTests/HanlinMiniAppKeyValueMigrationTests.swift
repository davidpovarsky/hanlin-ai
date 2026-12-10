import Foundation
import HanlinPlatformContracts
import Testing
@testable import HanlinMiniAppCore

@Suite("Legacy Mini App KV marker boundaries")
struct HanlinMiniAppKeyValueMigrationTests {
    @Test(arguments: ["\u{0301}record", "\u{200D}record"])
    func unopenedBinaryMigrationPreservesLeadingScalars(_ key: String) throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let appID = try HanlinAppID(validating: "unicode-migration")
        let packageID = try HanlinInstalledPackageID(validating: "legacy-\(UUID().uuidString.lowercased())")
        let identity = HanlinMiniAppKeyValueStore.legacyScriptingStorageIdentity(for: packageID)
        let defaults = try #require(UserDefaults(suiteName: identity))
        defer { defaults.removePersistentDomain(forName: identity) }
        let binary = Data([0, 127, 128, 255])
        let legacyKey = "__hanlin_data__:" + key
        defaults.setPersistentDomain([legacyKey: binary, "ordinary": "\"kept\""], forName: identity)

        try HanlinMiniAppKeyValueStore.migrateUnopenedScriptingStorage(
            root: root, appID: appID, installedPackageID: packageID)

        let reopened = try HanlinMiniAppKeyValueStore(root: root, appID: appID)
        let stored = try #require(try reopened.value(for: key))
        #expect(stored.kind == .data)
        #expect(Data(base64Encoded: stored.content) == binary)
        let keys = try reopened.keys()
        #expect(keys.count == 2)
        #expect(keys.contains { Array($0.utf8) == Array(key.utf8) })
        #expect(try reopened.value(for: "record") == nil)
        #expect(try reopened.value(for: legacyKey) == nil)
        #expect(try reopened.value(for: "ordinary") == .init(kind: .json, content: "\"kept\""))
        #expect(defaults.persistentDomain(forName: identity)?[legacyKey] as? Data == binary)
    }

    @Test func decodedUnicodeCollisionRollsBackAndCanBeCorrected() throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let appID = try HanlinAppID(validating: "unicode-collision")
        let store = try HanlinMiniAppKeyValueStore(root: root, appID: appID)
        let key = "\u{0301}record"
        let legacyKey = "__hanlin_data__:" + key
        let binary = Data([0, 255, 1])
        let identity = "unicode-collision-suite"
        let legacy: [String: Any] = [
            "a-valid": "123", legacyKey: binary, key: "\"conflicting\""
        ]

        do {
            try store.migrateLegacy(legacy, identity: identity)
            Issue.record("A binary alias and JSON value for the same decoded key must not both migrate.")
        } catch HanlinMiniAppKeyValueError.invalidLegacyValue(let rejectedKey) {
            // The binary marker was decoded; the later logical-key collision
            // must be rejected without committing an earlier record or marker.
            #expect(Array(rejectedKey.utf8) == Array(key.utf8))
        }
        #expect(try store.keys().isEmpty)
        #expect(legacy[legacyKey] as? Data == binary)

        try store.migrateLegacy(["a-valid": "123", legacyKey: binary], identity: identity)
        #expect(try store.value(for: key) == .init(kind: .data, content: binary.base64EncodedString()))
        #expect(try store.value(for: "a-valid")?.content == "123")
        #expect(try store.keys().count == 2)
    }

    private func temporaryRoot() -> URL {
        FileManager.default.temporaryDirectory.appending(
            path: "hanlin-kv-unicode-\(UUID().uuidString)", directoryHint: .isDirectory)
    }
}
