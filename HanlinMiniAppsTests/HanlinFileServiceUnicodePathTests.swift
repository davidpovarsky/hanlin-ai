import Foundation
import Testing
@testable import HanlinMiniApps
import HanlinPlatformContracts
import HanlinMiniAppCore

@Suite("File service uses literal Unicode path bytes", .serialized)
@MainActor
struct HanlinFileServiceUnicodePathTests {
    @Test("Leading combining names remain inside their original package", arguments: ["\u{0301}entry.bin", "\u{05B0}מסמך.bin"])
    func resolvesCombiningNames(path: String) async throws {
        let fixture = try Self.makeFixture()
        defer { Self.removeFixture(fixture) }
        let bytes = Data("owned Unicode file".utf8)
        for area in HanlinMiniAppDataArea.allCases {
            let url = try await HanlinFileService.physicalURL(for: path, area: area,
                scope: fixture.adapter.context.storageScope, context: fixture.adapter.context)
            let expected = fixture.root.appending(path: area.rawValue).appending(path: path)
            #expect(Array(url.path(percentEncoded: false).utf8)
                == Array(expected.path(percentEncoded: false).utf8))
            try bytes.write(to: url)
            #expect(try await HanlinHostServicesBroker.shared.readFile(virtualPath: path,
                area: area, context: fixture.adapter.context) == bytes)
            try await HanlinHostServicesBroker.shared.deleteFile(virtualPath: path,
                area: area, context: fixture.adapter.context)
            #expect(!FileManager.default.fileExists(atPath: expected.path(percentEncoded: false)))
        }
    }

    @Test("Stream publication counts literal slash components", arguments: ["folder/\u{0301}child/entry.bin", "folder/\u{05B0}מסמך.bin"])
    func streamsIntoCombiningDirectories(path: String) async throws {
        let fixture = try Self.makeFixture()
        defer { Self.removeFixture(fixture) }
        let bytes = Data([0, 1, 128, 255])
        let chunks = AsyncThrowingStream<Data, Error> { continuation in
            continuation.yield(bytes)
            continuation.finish()
        }
        let receipt = try await HanlinFileService.writeStream(chunks, virtualPath: path,
            area: .documents, context: fixture.adapter.context, expectedByteCount: bytes.count)
        #expect(receipt.byteCount == bytes.count)
        let expected = fixture.root.appending(path: "Documents").appending(path: path)
        #expect(try Data(contentsOf: expected) == bytes)
        #expect(try await HanlinHostServicesBroker.shared.readFile(virtualPath: path,
            area: .documents, context: fixture.adapter.context) == bytes)
        try await HanlinFileService.removeOwnedFile(virtualPath: path, area: .documents,
            context: fixture.adapter.context)
        #expect(!FileManager.default.fileExists(atPath: expected.path(percentEncoded: false)))
    }

    @Test("Leading filesystem separators are recognized before I/O", arguments: ["/\u{0301}owned.txt", "\\\u{0301}owned.txt"])
    func rejectsLiteralLeadingSeparators(path: String) throws {
        #expect(throws: HanlinHostServiceError.self) {
            try HanlinFileService.validatePath(path)
        }
    }

    private struct Fixture {
        let adapter: NativeScriptHostServicesAdapter
        let root: URL
    }

    private static func makeFixture() throws -> Fixture {
        let nonce = UUID().uuidString.lowercased()
        let appID = try HanlinAppID(validating: "unicode-file-service-\(nonce)")
        let packageID = try HanlinInstalledPackageID(validating: "unicode-file-service-\(nonce)")
        let support = try FileManager.default.url(for: .applicationSupportDirectory,
            in: .userDomainMask, appropriateFor: nil, create: true)
        let root = support.appending(path: "HanlinPackages", directoryHint: .isDirectory)
            .appending(path: packageID.rawValue, directoryHint: .isDirectory)
        try #require(!FileManager.default.fileExists(atPath: root.path(percentEncoded: false)))
        return Fixture(adapter: NativeScriptHostServicesAdapter(appID: appID,
            installedPackageID: packageID, grantedCapabilities: [], canPresentUI: false), root: root)
    }

    private static func removeFixture(_ fixture: Fixture) {
        fixture.adapter.invalidateRuntimeRequests()
        try? FileManager.default.removeItem(at: fixture.root)
    }
}
