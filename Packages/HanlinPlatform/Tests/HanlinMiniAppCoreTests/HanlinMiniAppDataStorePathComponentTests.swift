import Foundation
import HanlinMiniAppCore
import HanlinPlatformContracts
import Testing

@Suite("Mini App storage validates literal path components")
struct HanlinMiniAppDataStorePathComponentTests {
    @Test("Combining scalars do not hide invalid separator bytes", arguments: [
        "/\u{0301}entry.bin",
        "folder//\u{0301}entry.bin",
        "folder\\\u{0301}entry.bin"
    ])
    func rejectsInvalidLiteralSeparators(path: String) async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        let appID = try HanlinAppID(validating: "demo.literal-components")
        let store = try HanlinMiniAppDataStore(root: root)
        let context = HanlinMiniAppStorageContext(appID: appID, store: store)

        await #expect(throws: HanlinMiniAppDataError.invalidPath(path)) {
            try await context.write(Data("owned fixture".utf8), area: .documents, path: path)
        }
        await #expect(throws: HanlinMiniAppDataError.invalidPath(path)) {
            _ = try await context.read(area: .documents, path: path)
        }
        await #expect(throws: HanlinMiniAppDataError.invalidPath(path)) {
            try await context.remove(area: .documents, path: path)
        }
        #expect(try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil).isEmpty)
    }
}
