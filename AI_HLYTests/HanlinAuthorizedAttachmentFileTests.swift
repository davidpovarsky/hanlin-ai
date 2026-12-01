import CryptoKit
import Foundation
import HanlinHostContracts
import HanlinPlatformContracts
import Testing
@testable import AI_Hanlin

@MainActor
struct HanlinAuthorizedAttachmentFileTests {
    private func identity(account: String = "attachment-fixture") throws -> HanlinHostSession {
        let conversation = UUID()
        let namespace = try HanlinConversationNamespace(app: "hanlin-attachment-tests", account: account,
            workspace: "original-store", space: conversation.uuidString)
        return .init(conversationID: conversation, context: .init(namespace: namespace, sceneID: UUID(), generation: UUID()))
    }

    @Test func originalByteStoreAcceptsBinaryTypesAndExplicitBudgetsNeverEvictAnotherTurn() async throws {
        let registry = AuthorizedAttachmentRegistry(), session = try identity()
        let payloads = [
            ("application/pdf", Data("%PDF-1.7\nattachment transport fixture\n%%EOF".utf8)),
            ("audio/wav", Data("RIFF....WAVEfmt attachment transport fixture".utf8)),
            ("video/mp4", Data([0, 0, 0, 20, 102, 116, 121, 112, 105, 115, 111, 109])),
            ("application/octet-stream", Data([0, 255, 1, 254])),
            ("application/octet-stream", Data())
        ]
        for (type, bytes) in payloads {
            let reference = try await registry.importData(bytes, mediaType: type, session: session)
            #expect(reference.mediaType == type && reference.byteCount == bytes.count)
            #expect(try await registry.read(reference, session: session) == bytes)
        }
        // More than the former fixed record quota. This exercises the actual original
        // store, not an alternate admission model. Native codec validity is not asserted.
        var first: String?
        for index in 0..<501 {
            let handle = try await registry.register(data: Data([UInt8(index % 256)]), mimeType: "application/octet-stream",
                chatID: "long-lived-original", requestID: "request", ttl: 172_800)
            if index == 0 { first = handle }
        }
        let firstHandle = try #require(first)
        #expect(try await registry.resolve(handle: firstHandle, chatID: "long-lived-original", requestID: "request") == Data([0]))
        let limited = AuthorizedAttachmentRegistry(budget: .init(maxRecords: 2, maxTotalBytes: 3, maxAttachmentBytes: 2))
        let original = try await limited.register(data: Data([1, 2]), mimeType: "application/octet-stream", chatID: "a", requestID: "original")
        _ = try await limited.register(data: Data([3]), mimeType: "application/octet-stream", chatID: "a", requestID: "second")
        do {
            _ = try await limited.register(data: Data([4]), mimeType: "application/octet-stream", chatID: "a", requestID: "third")
            Issue.record("A caller-selected physical budget was exceeded")
        } catch { #expect(error as? HanlinHostError == .storageLimitExceeded) }
        #expect(try await limited.resolve(handle: original, chatID: "a", requestID: "original") == Data([1, 2]))
        await limited.clearAll(); await registry.clearAll()
    }

    @Test func streamedFileExceedsOldImageLimitAndRetainsSnapshotWithoutSourceOrWholeDataRead() async throws {
        let registry = AuthorizedAttachmentRegistry(), session = try identity()
        let context = HanlinHostCallContext.forAgent(session: session, profileID: nil, temporary: true)
        let source = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".bin")
        #expect(FileManager.default.createFile(atPath: source.path, contents: nil))
        defer { try? FileManager.default.removeItem(at: source) }
        let writer = try FileHandle(forWritingTo: source)
        let chunk = Data((0..<65_536).map { UInt8($0 % 251) })
        var expectedHasher = SHA256()
        for _ in 0..<337 { try writer.write(contentsOf: chunk); expectedHasher.update(data: chunk) }
        try writer.close()
        let expectedCount = chunk.count * 337
        #expect(expectedCount > 20 * 1024 * 1024)
        let metadata = try await registry.registerFile(source, chatID: session.conversationID.uuidString,
            requestID: "actual-turn", context: context, validateAuthority: {})
        #expect(metadata.byteCount == expectedCount && metadata.mediaType == "application/octet-stream")
        try Data("replaced source".utf8).write(to: source, options: .atomic)
        try FileManager.default.removeItem(at: source)
        let reference = try await registry.reference(forLegacyHandle: metadata.handle, session: session, requestID: "actual-turn")
        let stream = try await registry.readStream(reference, session: session, chunkSize: 131_071)
        var count = 0, actualHasher = SHA256()
        for try await bytes in stream {
            #expect(bytes.count <= 131_071)
            count += bytes.count; actualHasher.update(data: bytes)
        }
        #expect(count == expectedCount)
        #expect(Array(actualHasher.finalize()) == Array(expectedHasher.finalize()))
        let foreign = HanlinHostSession(conversationID: session.conversationID,
            context: .init(namespace: try .init(app: "hanlin-attachment-tests", account: "foreign",
                workspace: "original-store", space: session.context.namespace.space), sceneID: UUID(), generation: UUID()))
        do { _ = try await registry.reference(forLegacyHandle: metadata.handle, session: foreign, requestID: "actual-turn"); Issue.record("Foreign scope adopted a file") }
        catch { #expect(error as? HanlinHostError == .staleContext) }
        await registry.clearAll()
    }

    @Test func nativePublicationReceiptSurvivesInputRevocationAndFileLeaseCleansAfterCallback() async throws {
        let registry = AuthorizedAttachmentRegistry(), session = try identity()
        let context = HanlinHostCallContext.forAgent(session: session, profileID: nil, temporary: true)
        let reference = try await registry.importData(Data("original document".utf8), mediaType: "application/pdf", session: session)
        let access = try await registry.fileAccess(reference: reference, session: session, validateAuthority: {})
        let outputPath = "AttachmentReceipts/\(UUID().uuidString)/committed.txt"
        let output = Data("actual committed file".utf8)
        let result = try await access.withAuthorizedFile { url, type, count in
            #expect(type == "application/pdf" && count == 17)
            #expect(try Data(contentsOf: url) == Data("original document".utf8))
            let chunks = AsyncThrowingStream<Data, Error> { continuation in continuation.yield(output); continuation.finish() }
            let receipt = try await HanlinFileService.writeStream(chunks, virtualPath: outputPath,
                area: .cache, context: context, expectedByteCount: output.count)
            await registry.revoke(handle: AuthorizedAttachmentRegistry.handle(for: reference.handle))
            #expect(FileManager.default.fileExists(atPath: url.path), "The native callback still holds its original input resource")
            do { _ = try await access.read(); Issue.record("A revoked callback lease authorized a new read") } catch {}
            return (receipt.sha256, url)
        }
        #expect(!result.authorityValidAfterAccess)
        #expect(result.value.0 == SHA256.hash(data: output).map { String(format: "%02x", $0) }.joined())
        #expect(!FileManager.default.fileExists(atPath: result.value.1.path))
        let published = try await HanlinHostServicesBroker.shared.readFile(virtualPath: outputPath, area: .cache, context: context)
        #expect(published == output, "Already-published native output must not be hidden or replayed after input revocation")
        try await HanlinFileService.removeOwnedFile(virtualPath: outputPath, area: .cache, context: context)
    }

    @Test func streamStopsAfterRevocationAndCallerBudgetFailureLeavesExistingReferenceReadable() async throws {
        let registry = AuthorizedAttachmentRegistry(budget: .init(maxTotalBytes: 32, maxAttachmentBytes: 32))
        let session = try identity(), bytes = Data((0..<32).map(UInt8.init))
        let reference = try await registry.importData(bytes, mediaType: "application/octet-stream", session: session)
        let stream = try await registry.readStream(reference, session: session, chunkSize: 8)
        var iterator = stream.makeAsyncIterator()
        let first = try await iterator.next()
        #expect(first == bytes.prefix(8))
        do { _ = try await registry.importData(Data([33]), mediaType: "audio/wav", session: session); Issue.record("Byte budget admitted another payload") }
        catch { #expect(error as? HanlinHostError == .storageLimitExceeded) }
        let second = try await iterator.next()
        #expect(second == bytes[8..<16])
        await registry.revoke(handle: AuthorizedAttachmentRegistry.handle(for: reference.handle))
        do { _ = try await iterator.next(); Issue.record("A revoked stream delivered another chunk") }
        catch { #expect(error as? HanlinHostError == .staleContext) }
        await registry.clearAll()
    }
}
