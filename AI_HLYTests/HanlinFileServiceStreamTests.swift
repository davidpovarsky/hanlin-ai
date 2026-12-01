import Foundation
import Darwin
import CryptoKit
import Testing
import HanlinAgentActivityCore
import HanlinHostContracts
import HanlinPlatformContracts
@testable import AI_Hanlin

private actor FilePublicationChunks {
    let chunk: Data
    let count: Int
    let cancelAfterFirst: Bool
    private var emitted = 0
    init(chunk: Data, count: Int, cancelAfterFirst: Bool = false) {
        self.chunk = chunk; self.count = count; self.cancelAfterFirst = cancelAfterFirst
    }
    func next() -> Data? {
        if cancelAfterFirst && emitted == 1 { withUnsafeCurrentTask { $0?.cancel() } }
        guard emitted < count else { return nil }
        emitted += 1; return chunk
    }
}


private actor FileImportMutation {
    let source: URL
    let targetDirectory: URL
    private(set) var changed = false
    init(source: URL, targetDirectory: URL) {
        self.source = source; self.targetDirectory = targetDirectory
    }
    func inspectStagingAndChangeSource() throws {
        guard !changed,
              let files = try? FileManager.default.contentsOfDirectory(at: targetDirectory,
                includingPropertiesForKeys: [.fileSizeKey]) else { return }
        guard files.contains(where: { url in
            url.lastPathComponent.hasPrefix(".hanlin-write-")
                && ((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) >= 65_536
        }) else { return }
        let file = try FileHandle(forWritingTo: source)
        defer { try? file.close() }
        _ = try file.seekToEnd()
        try file.write(contentsOf: Data([0x7F]))
        try file.synchronize()
        changed = true
    }
}

@MainActor
struct HanlinFileServiceStreamTests {
    private func context() throws -> HanlinHostCallContext {
        let session = HanlinHostSession(conversationID: UUID(), context: .init(
            namespace: try .init(app: "file-stream-tests", account: UUID().uuidString,
                workspace: "test", space: UUID().uuidString), sceneID: UUID(), generation: UUID()))
        return .forAgent(session: session, profileID: nil, temporary: true)
    }

    private func stream(_ source: FilePublicationChunks) -> AsyncThrowingStream<Data, Error> {
        AsyncThrowingStream(unfolding: { await source.next() })
    }

    #if compiler(>=6.2)
    @concurrent
    #endif
    nonisolated private static func actualFingerprint(_ url: URL) async throws -> (Int, String) {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var count = 0, hash = SHA256()
        while let chunk = try handle.read(upToCount: 65_536), !chunk.isEmpty {
            count += chunk.count; hash.update(data: chunk)
        }
        return (count, hash.finalize().map { String(format: "%02x", $0) }.joined())
    }

    @Test func streamedFilePublishesExactBytesAndRegistrationRechecksAuthority() async throws {
        let owner = try context(), chunk = Data(repeating: 0x5A, count: 65_536), count = 256
        let path = "AgentArtifacts/" + UUID().uuidString.lowercased() + "/stream.bin"
        let destination = try await HanlinFileService.physicalURL(for: path, area: .documents, scope: .agent, context: owner)
        defer { try? FileManager.default.removeItem(at: destination.deletingLastPathComponent()) }
        let source = FilePublicationChunks(chunk: chunk, count: count)
        let receipt = try await HanlinFileService.writeStream(stream(source), virtualPath: path,
            area: .documents, context: owner, expectedByteCount: chunk.count * count)
        let measured = try await Self.actualFingerprint(destination)
        #expect(receipt.byteCount == chunk.count * count && receipt.byteCount == measured.0)
        #expect(receipt.sha256 == measured.1)
        let identity = try #require(owner.agentWorkspace)
        let store = ToolResultStore(workspace: identity)
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let file = NativeUIFileReference(virtualPath: path, fileName: "stream.bin", mimeType: "application/octet-stream",
            byteCount: receipt.byteCount, sha256: receipt.sha256, agentWorkspace: identity)
        do {
            _ = try await store.registerRetainedFile(file, context: owner,
                validateAuthority: { throw HanlinHostError.staleContext })
            Issue.record("Authority revoked after hashing still committed artifact metadata")
        } catch HanlinHostError.staleContext {}
        #expect(try store.artifacts().isEmpty)
        #expect(try await Self.actualFingerprint(destination).1 == receipt.sha256)
    }

    @Test func cancellationAndFingerprintFailureLeaveNoPublishedFileOrStagingPayload() async throws {
        let owner = try context()
        let path = "AgentArtifacts/" + UUID().uuidString.lowercased() + "/cancelled.bin"
        let destination = try await HanlinFileService.physicalURL(for: path, area: .documents, scope: .agent, context: owner)
        defer { try? FileManager.default.removeItem(at: destination.deletingLastPathComponent()) }
        let source = FilePublicationChunks(chunk: Data(repeating: 0x41, count: 65_536), count: 2, cancelAfterFirst: true)
        let chunks = stream(source)
        let task = Task {
            try await HanlinFileService.writeStream(chunks, virtualPath: path, area: .documents, context: owner)
        }
        do { _ = try await task.value; Issue.record("Cancelled stream published a destination") }
        catch is CancellationError {}
        #expect(!Task.isCancelled)
        #expect(!FileManager.default.fileExists(atPath: destination.path))
        let badSource = FilePublicationChunks(chunk: Data("different content".utf8), count: 1)
        do {
            _ = try await HanlinFileService.writeStream(stream(badSource), virtualPath: path,
                area: .documents, context: owner, expectedSHA256: String(repeating: "0", count: 64))
            Issue.record("Fingerprint mismatch published a destination")
        } catch HanlinHostServiceError.invalidRequest(_) {}
        #expect(!FileManager.default.fileExists(atPath: destination.path))
        let contents = try FileManager.default.contentsOfDirectory(atPath: destination.deletingLastPathComponent().path)
        #expect(contents.isEmpty)
    }

    @Test func competingWritersPublishOnceWithoutOverwritingTheWinner() async throws {
        let owner = try context()
        let path = "AgentArtifacts/" + UUID().uuidString.lowercased() + "/winner.bin"
        let destination = try await HanlinFileService.physicalURL(for: path, area: .documents, scope: .agent, context: owner)
        defer { try? FileManager.default.removeItem(at: destination.deletingLastPathComponent()) }
        let a = stream(FilePublicationChunks(chunk: Data(repeating: 0x41, count: 65_536), count: 4))
        let b = stream(FilePublicationChunks(chunk: Data(repeating: 0x42, count: 65_536), count: 4))
        let receipts = await withTaskGroup(of: HanlinFilePublicationReceipt?.self) { group in
            for source in [a, b] {
                group.addTask {
                    do { return try await HanlinFileService.writeStream(source, virtualPath: path, area: .documents, context: owner) }
                    catch {
                        let error = error as NSError
                        #expect(error.domain == NSPOSIXErrorDomain && error.code == Int(EEXIST))
                        return nil
                    }
                }
            }
            var values: [HanlinFilePublicationReceipt] = []
            for await receipt in group { if let receipt { values.append(receipt) } }
            return values
        }
        #expect(receipts.count == 1)
        let measured = try await Self.actualFingerprint(destination)
        #expect(receipts.first?.byteCount == measured.0 && receipts.first?.sha256 == measured.1)
        #expect(try FileManager.default.contentsOfDirectory(atPath: destination.deletingLastPathComponent().path) == ["winner.bin"])
    }

    @Test func streamedPublicationRejectsDirectorySymlinkToAnotherWorkspace() async throws {
        let a = try context(), b = try context()
        let component = UUID().uuidString.lowercased()
        let aPath = "AgentArtifacts/" + component + "/a.bin"
        let bPath = "AgentArtifacts/" + component + "/b.bin"
        let aURL = try await HanlinFileService.physicalURL(for: aPath, area: .documents, scope: .agent, context: a)
        let bURL = try await HanlinFileService.physicalURL(for: bPath, area: .documents, scope: .agent, context: b)
        let original = Data("other owner".utf8)
        try FileManager.default.createDirectory(at: bURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try original.write(to: bURL)
        try FileManager.default.createDirectory(at: aURL.deletingLastPathComponent().deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: aURL.deletingLastPathComponent(),
            withDestinationURL: bURL.deletingLastPathComponent())
        defer {
            try? FileManager.default.removeItem(at: aURL.deletingLastPathComponent())
            try? FileManager.default.removeItem(at: bURL.deletingLastPathComponent())
        }
        do {
            _ = try await HanlinFileService.writeStream(stream(FilePublicationChunks(chunk: Data("wrong".utf8), count: 1)),
                virtualPath: aPath, area: .documents, context: a)
            Issue.record("Stream publication followed another workspace's directory")
        } catch {}
        #expect(try Data(contentsOf: bURL) == original)
        #expect(!FileManager.default.fileExists(atPath: bURL.deletingLastPathComponent().appending(path: "a.bin").path))
    }
    @Test func importDetectsRealSourceChangeBeforeAtomicPublication() async throws {
        let owner = try context()
        let source = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".bin")
        defer { try? FileManager.default.removeItem(at: source) }
        #expect(FileManager.default.createFile(atPath: source.path, contents: nil))
        let writer = try FileHandle(forWritingTo: source)
        let chunk = Data(repeating: 0x23, count: 65_536)
        for _ in 0..<64 { try writer.write(contentsOf: chunk) }
        try writer.close()
        let path = "AgentArtifacts/" + UUID().uuidString.lowercased() + "/changed.bin"
        let destination = try await HanlinFileService.physicalURL(for: path, area: .documents, scope: .agent, context: owner)
        defer { try? FileManager.default.removeItem(at: destination.deletingLastPathComponent()) }
        let mutation = FileImportMutation(source: source, targetDirectory: destination.deletingLastPathComponent())
        do {
            _ = try await HanlinFileService.importFile(source, virtualPath: path, area: .documents, context: owner,
                validateAuthority: { try await mutation.inspectStagingAndChangeSource() })
            Issue.record("A document changed during import but the mixed/stale copy was published")
        } catch HanlinHostServiceError.invalidRequest(_) {}
        #expect(await mutation.changed)
        #expect(!FileManager.default.fileExists(atPath: destination.path))
        #expect(try FileManager.default.contentsOfDirectory(atPath: destination.deletingLastPathComponent().path).isEmpty)
        #expect(try source.resourceValues(forKeys: [.fileSizeKey]).fileSize == 64 * chunk.count + 1)
    }

}
