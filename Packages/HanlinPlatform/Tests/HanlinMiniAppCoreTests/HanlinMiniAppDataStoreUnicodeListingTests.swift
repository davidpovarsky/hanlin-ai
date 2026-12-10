import Foundation
import HanlinMiniAppCore
import HanlinPlatformContracts
import Testing

@Suite("Mini App storage preserves Unicode filenames")
struct HanlinMiniAppDataStoreUnicodeListingTests {
    @Test("Leading combining marks round-trip without aliasing an unmarked sibling", arguments: HanlinMiniAppDataArea.allCases)
    func leadingCombiningMarkRoundTrips(area: HanlinMiniAppDataArea) async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        let appID = try HanlinAppID(validating: "demo.unicode-listing")
        let store = try HanlinMiniAppDataStore(root: root)
        let context = HanlinMiniAppStorageContext(appID: appID, store: store)
        let marked = "\u{0301}entry.txt"
        let unmarked = "entry.txt"
        let markedData = Data("marked payload".utf8)
        let unmarkedData = Data("unmarked payload".utf8)

        try await context.write(markedData, area: area, path: marked)
        try await context.write(unmarkedData, area: area, path: unmarked)

        let recreated = HanlinMiniAppStorageContext(appID: appID, store: try HanlinMiniAppDataStore(root: root))
        let listed = try await recreated.list(area: area)
        #expect(listed.count == 2)
        let listedMarked = try #require(listed.first { $0.utf8.elementsEqual(marked.utf8) })
        let listedUnmarked = try #require(listed.first { $0.utf8.elementsEqual(unmarked.utf8) })
        #expect(try await recreated.read(area: area, path: listedMarked) == markedData)
        #expect(try await recreated.read(area: area, path: listedUnmarked) == unmarkedData)

        try await recreated.remove(area: area, path: listedMarked)
        #expect(try await recreated.read(area: area, path: marked) == nil)
        #expect(try await recreated.read(area: area, path: unmarked) == unmarkedData)
        let remaining = try await recreated.list(area: area)
        #expect(remaining.map { Array($0.utf8) } == [Array(unmarked.utf8)])
    }

    @Test("Native-created files retain their full relative spelling", arguments: ["\u{05B0}מסמך.txt", "\u{0301}folder/child.txt"])
    func listsNativeCreatedNames(path: String) async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        let appID = try HanlinAppID(validating: "demo.native-unicode-listing")
        let store = try HanlinMiniAppDataStore(root: root)
        let directories = try await store.prepareContainer(for: appID)
        let nativeFile = directories.documents.appending(path: path)
        try FileManager.default.createDirectory(at: nativeFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        let payload = Data("native file payload".utf8)
        try payload.write(to: nativeFile)

        let context = HanlinMiniAppStorageContext(appID: appID, store: store)
        let listed = try await context.list(area: .documents)
        #expect(listed.map { Array($0.utf8) } == [Array(path.utf8)])
        let listedPath = try #require(listed.first)
        #expect(try await context.read(area: .documents, path: listedPath) == payload)
        try await context.remove(area: .documents, path: listedPath)
        #expect(!FileManager.default.fileExists(atPath: nativeFile.path(percentEncoded: false)))
        #expect(try await context.list(area: .documents).isEmpty)
    }
}
