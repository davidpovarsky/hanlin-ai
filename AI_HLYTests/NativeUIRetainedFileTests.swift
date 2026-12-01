import Foundation
import CryptoKit
import Testing
@testable import AI_Hanlin

@Suite("Native result retained files and compatible card contracts")
struct NativeUIRetainedFileTests {
    private func reference(_ data: Data) -> NativeUIFileReference {
        .init(virtualPath: "AppleOutputs/12345678-1234-1234-1234-123456789ABC/document.pdf", fileName: "מסמך.pdf",
              mimeType: "application/pdf", byteCount: data.count,
              sha256: SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined())
    }

    @Test func verifiesExactBytesAndRejectsTamperingOfTheSameLength() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appending(path: "fixture.pdf")
        let bytes = Data("%PDF-1.7\nשלום\n%%EOF".utf8)
        let metadata = reference(bytes)
        try bytes.write(to: file)
        try NativeUIRetainedFileResolver.verifyBytes(metadata, at: file)
        var changed = bytes; changed[0] = 0
        try changed.write(to: file)
        #expect(throws: NativeUIRetainedFileResolver.Failure.metadataMismatch) {
            try NativeUIRetainedFileResolver.verifyBytes(metadata, at: file)
        }
    }

    @Test func rejectsWrongByteCountAndMalformedHash() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appending(path: "fixture")
        let bytes = Data("actual bytes".utf8); try bytes.write(to: file)
        var metadata = reference(bytes); metadata.byteCount += 1
        #expect(throws: NativeUIRetainedFileResolver.Failure.metadataMismatch) {
            try NativeUIRetainedFileResolver.verifyBytes(metadata, at: file)
        }
        metadata = reference(bytes); metadata.sha256 = String(repeating: "g", count: 64)
        #expect(throws: NativeUIRetainedFileResolver.Failure.invalidMetadata) {
            try NativeUIRetainedFileResolver.validateMetadata(metadata)
        }
        metadata = reference(bytes); metadata.byteCount = -1
        #expect(throws: NativeUIRetainedFileResolver.Failure.invalidMetadata) {
            try NativeUIRetainedFileResolver.validateMetadata(metadata)
        }
    }

    @Test func serializedMetadataCannotSelectAnotherStorageOwnerOrNamespace() throws {
        let original = reference(Data())
        try NativeUIRetainedFileResolver.validateChatReference(original)
        var exported = original
        exported.virtualPath = exported.virtualPath.replacingOccurrences(of: "AppleOutputs/", with: "AgentArtifacts/")
        try NativeUIRetainedFileResolver.validateChatReference(exported)
        for scope: NativeUIFileScope in [.app, .package, .shared, .system] {
            var file = original; file.scope = scope; file.ownerID = "another-owner"
            #expect(throws: NativeUIRetainedFileResolver.Failure.untrustedReference) {
                try NativeUIRetainedFileResolver.validateChatReference(file)
            }
        }
        for area: NativeUIFileArea in [.data, .state, .cache] {
            var file = original; file.area = area
            #expect(throws: NativeUIRetainedFileResolver.Failure.untrustedReference) {
                try NativeUIRetainedFileResolver.validateChatReference(file)
            }
        }
        var file = original; file.ownerID = "spoofed"
        #expect(throws: NativeUIRetainedFileResolver.Failure.untrustedReference) {
            try NativeUIRetainedFileResolver.validateChatReference(file)
        }
        for path in ["Knowledge/private.json", "AppleOutputs/not-a-generated-id/document.pdf",
                     "AppleOutputs/12345678-1234-1234-1234-123456789ABC/../private.json",
                     "AgentArtifacts/not-an-id/file.pdf",
                     "AgentArtifacts/12345678-1234-1234-1234-123456789ABC/../private.json"] {
            file = original; file.virtualPath = path
            #expect(throws: NativeUIRetainedFileResolver.Failure.untrustedReference) {
                try NativeUIRetainedFileResolver.validateChatReference(file)
            }
        }
    }

    @Test func originalPathPolicyRejectsTraversalBeforeResolvingTheArtifact() throws {
        for path in ["../outside.pdf", "AppleOutputs/../../outside.pdf", "/private/outside.pdf", "AppleOutputs/\0.pdf"] {
            #expect(throws: (any Error).self) { try HanlinFileService.validatePath(path) }
        }
    }

    @Test func aDirectoryAndSymlinkAreNeverPreviewedAsRetainedFiles() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appending(path: "original"), link = root.appending(path: "link")
        let bytes = Data("owned".utf8); try bytes.write(to: file)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: file)
        #expect(throws: NativeUIRetainedFileResolver.Failure.notRegularFile) {
            try NativeUIRetainedFileResolver.verifyBytes(reference(bytes), at: link)
        }
        #expect(throws: NativeUIRetainedFileResolver.Failure.notRegularFile) {
            try NativeUIRetainedFileResolver.verifyBytes(reference(bytes), at: root)
        }
    }

    @Test func newFileActionsRoundTripAndOriginalCardsDecodeWithoutFileFields() throws {
        let original = NativeUIBlock(type: .card, title: "Contacts",
            items: [.init(id: "one", title: "אחת", actions: [.init(type: .copyText, title: "Copy", text: "one")]),
                    .init(id: "two", title: "Two")])
        let encoder = JSONEncoder(), decoder = JSONDecoder()
        let originalData = try encoder.encode(original)
        let object = try #require(JSONSerialization.jsonObject(with: originalData) as? [String: Any])
        #expect(object["file"] == nil)
        let decoded = try decoder.decode(NativeUIBlock.self, from: originalData)
        #expect(decoded.items == original.items && decoded.file == nil)
        let file = reference(Data("artifact".utf8))
        let artifact = NativeUIBlock(type: .card, actions: [
            .init(type: .previewFile, title: "Preview", file: file),
            .init(type: .shareFile, title: "Share", file: file)
        ], file: file)
        #expect(try decoder.decode(NativeUIBlock.self, from: encoder.encode(artifact)) == artifact)
    }
}
