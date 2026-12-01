import Foundation
import AVFoundation
import CoreVideo
import CoreGraphics
import ImageIO
import CryptoKit
import Testing
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinScriptDeviceServices
@testable import AI_Hanlin

@MainActor
private final class MediaOutputAuthority {
    var active = true
    let context: HanlinHostCallContext
    init(_ context: HanlinHostCallContext) { self.context = context }
    func resolve() throws -> HanlinHostCallContext {
        guard active else { throw HanlinHostError.staleContext }
        return context
    }
}

@MainActor
private struct MediaOutputFixture {
    let session: HanlinHostSession
    let context: HanlinHostCallContext
    let access: HanlinAgentWorkspaceAccess
    let authority: MediaOutputAuthority
    let store: ToolResultStore
    let root: URL
    let sourceDirectory: URL

    static func make() async throws -> Self {
        let session = HanlinHostSession(conversationID: UUID(), context: .init(
            namespace: try .init(app: "native-media-output-tests", account: UUID().uuidString,
                workspace: "media", space: UUID().uuidString), sceneID: UUID(), generation: UUID()))
        let base = HanlinHostCallContext.forAgent(session: session, profileID: nil, temporary: true)
        let store = ToolResultStore(workspace: try #require(base.agentWorkspace))
        let authority = MediaOutputAuthority(base)
        let access = try HanlinAgentWorkspaceAccess(context: base, store: store) { try authority.resolve() }
        let context = HanlinHostCallContext.forAgent(session: session, profileID: nil, temporary: true,
            agentWorkspaceAccess: access)
        let root = try await HanlinFileService.physicalURL(for: "AppleOutputs", area: .documents,
            scope: .agent, context: context)
        let source = FileManager.default.temporaryDirectory.appendingPathComponent("HanlinHostMedia-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: false)
        return .init(session: session, context: context, access: access, authority: authority, store: store, root: root, sourceDirectory: source)
    }

    func cleanUp() {
        try? FileManager.default.removeItem(at: root)
        try? FileManager.default.removeItem(at: store.directory)
        try? FileManager.default.removeItem(at: sourceDirectory)
    }

    func audio() throws -> URL {
        let url = sourceDirectory.appendingPathComponent(UUID().uuidString + ".wav")
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 96_000))
        buffer.frameLength = 96_000
        let samples = try #require(buffer.floatChannelData?[0])
        for index in 0..<96_000 { samples[index] = Float(sin(Double(index) * 2 * .pi * 440 / 48_000) * 0.2) }
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        try file.write(from: buffer)
        return url
    }

    // The real AVAssetWriter fixture used by HanlinAppleMediaTests, through the
    // installed native pixel-buffer receiver. No prerecorded or synthetic receipt.
    func video() async throws -> URL {
        let url = sourceDirectory.appendingPathComponent(UUID().uuidString + ".mov")
        let settings: [String: Any] = [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 64, AVVideoHeightKey: 48]
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        guard writer.canApply(outputSettings: settings, forMediaType: .video) else { throw HanlinHostError.invalidRecord }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        let attributes = CVPixelBufferCreationAttributes(pixelFormatType: .init(rawValue: kCVPixelFormatType_32BGRA),
            size: .init(width: 64, height: 48))
        let receiver = writer.inputPixelBufferReceiver(for: input, pixelBufferAttributes: attributes)
        try writer.start(); writer.startSession(atSourceTime: .zero)
        defer { if writer.status != .completed { writer.cancelWriting() } }
        for frame in 0..<4 {
            let buffer = try CVMutablePixelBuffer(attributes)
            try buffer.withUnsafeBuffer { native in
                guard CVPixelBufferLockBaseAddress(native, []) == kCVReturnSuccess,
                      let base = CVPixelBufferGetBaseAddress(native) else { throw HanlinHostError.invalidRecord }
                defer { CVPixelBufferUnlockBaseAddress(native, []) }
                let stride = CVPixelBufferGetBytesPerRow(native), bytes = base.assumingMemoryBound(to: UInt8.self)
                for y in 0..<48 {
                    for x in 0..<64 {
                        let offset = y * stride + x * 4
                        bytes[offset] = frame < 2 ? 0 : 255
                        bytes[offset + 1] = 0
                        bytes[offset + 2] = frame < 2 ? 255 : 0
                        bytes[offset + 3] = 255
                    }
                }
            }
            try await receiver.append(CVReadOnlyPixelBuffer(buffer), with: CMTime(value: Int64(frame), timescale: 2))
        }
        writer.endSession(atSourceTime: CMTime(value: 4, timescale: 2))
        receiver.finish()
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? HanlinHostError.invalidRecord }
        return url
    }
}

private actor MediaOutputReadProbe {
    var count = 0
    func read() -> Data { count += 1; return Data([1, 2, 3]) }
}

@Suite("Original Apple media output and artifact binding", .serialized)
@MainActor
struct HanlinAppleMediaOutputBindingTests {
    private struct OutputEnvelope: Decodable { let hostOutputs: [HanlinAppleMediaHostOutput] }
    private func outputs(_ json: String) throws -> [HanlinAppleMediaHostOutput] {
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(OutputEnvelope.self, from: Data(json.utf8)).hostOutputs
    }
    private func result(_ json: String) throws -> HanlinMediaResult {
        try JSONDecoder().decode(HanlinMediaResult.self, from: Data(json.utf8))
    }
    private func sha(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }

    @Test func nativeFileExportUsesOriginalScopedStorageAndArtifactRegistry() async throws {
        let fixture = try await MediaOutputFixture.make()
        defer { fixture.cleanUp() }
        let source = try fixture.audio(), original = try Data(contentsOf: source)
        let json = try await HanlinHostServicesBroker.shared.systemServices.executeApple(operationID: "media.export_asset",
            context: fixture.context, inputs: [.fileURL(source)])
        let native = try #require(result(json).export)
        let output = try #require(outputs(json).first), file = try #require(output.file)
        let url = try await NativeUIRetainedFileResolver.resolve(file, context: fixture.context)
        let actual = try Data(contentsOf: url)
        #expect(native.committed && native.outputMode == .file && native.data == nil)
        #expect(output.nativeReceipt == (try HanlinJSONValue.decodeCanonicalJSON(JSONEncoder().encode(native), limits: .unbounded)))
        #expect(file.sha256 == sha(actual) && file.sha256 == native.sha256)
        #expect(file.byteCount == actual.count && String(actual.count) == native.byteCount)
        #expect(url.pathExtension == native.fileExtension)
        #expect(file.scope == .agent && file.agentWorkspace == fixture.context.agentWorkspace)
        #expect(output.registrationError == nil && output.namingError == nil && !output.automaticRetryAllowed)
        let artifact = try #require(output.artifactReceipt?.artifact)
        #expect(try fixture.access.artifacts().map(\.referenceID) == [artifact.referenceID])
        #expect(artifact.source.file == file)
        let duration = try await AVURLAsset(url: url).load(.duration).seconds
        #expect(abs(duration - 2) < 0.05)
        #expect(try Data(contentsOf: source) == original)
        let other = try await MediaOutputFixture.make()
        defer { other.cleanUp() }
        await #expect(throws: (any Error).self) {
            _ = try await NativeUIRetainedFileResolver.resolve(file, context: other.context)
        }
    }

    @Test func cancellationBeforePublicationLeavesNoOutput() async throws {
        let fixture = try await MediaOutputFixture.make()
        defer { fixture.cleanUp() }
        let source = try fixture.audio()
        let task = Task {
            try await HanlinHostServicesBroker.shared.systemServices.executeApple(operationID: "media.export_asset",
                context: fixture.context, inputs: [.fileURL(source)]) { json in
                    if (try? JSONDecoder().decode(HanlinMediaProgress.self, from: Data(json.utf8)))?.stage == "committing" {
                        withUnsafeCurrentTask { $0?.cancel() }
                    }
                }
        }
        do { _ = try await task.value; Issue.record("Native cancellation before publication must throw") }
        catch is CancellationError {}
        let contents = (try? FileManager.default.contentsOfDirectory(atPath: fixture.root.path)) ?? []
        #expect(contents.isEmpty)
    }

    @Test func lateCancellationPreservesFileAndAllowsMetadataOnlyRecovery() async throws {
        let fixture = try await MediaOutputFixture.make()
        defer { fixture.cleanUp() }
        let source = try fixture.audio()
        let task = Task {
            try await HanlinHostServicesBroker.shared.systemServices.executeApple(operationID: "media.export_asset",
                context: fixture.context, inputs: [.fileURL(source)]) { json in
                    if (try? JSONDecoder().decode(HanlinMediaProgress.self, from: Data(json.utf8)))?.stage == "completed" {
                        withUnsafeCurrentTask { $0?.cancel() }
                    }
                }
        }
        let json = try await task.value
        let output = try #require(outputs(json).first), file = try #require(output.file)
        #expect(try result(json).export?.committed == true)
        #expect(output.registrationError != nil && output.artifactReceipt?.artifact == nil)
        #expect(!output.automaticRetryAllowed)
        let url = try await NativeUIRetainedFileResolver.resolve(file, context: fixture.context)
        let before = try Data(contentsOf: url)
        #expect(try fixture.access.artifacts().isEmpty)
        let registered = try await fixture.access.register(file)
        let repeated = try await fixture.access.register(file)
        #expect(registered.referenceID == repeated.referenceID)
        #expect(try fixture.access.artifacts().count == 1)
        #expect(try Data(contentsOf: url) == before)
    }

    @Test func revokedWorkspaceCannotRegisterOrPreviewACompletedOutput() async throws {
        let fixture = try await MediaOutputFixture.make()
        defer { fixture.cleanUp() }
        let source = try fixture.audio()
        let authority = fixture.authority
        let json = try await HanlinHostServicesBroker.shared.systemServices.executeApple(operationID: "media.extract_audio",
            context: fixture.context, inputs: [.fileURL(source)]) { json in
                if (try? JSONDecoder().decode(HanlinMediaProgress.self, from: Data(json.utf8)))?.stage == "completed" {
                    await MainActor.run { authority.active = false }
                }
            }
        let output = try #require(outputs(json).first), file = try #require(output.file)
        #expect(try result(json).export?.committed == true)
        #expect(output.registrationError != nil && output.artifactReceipt?.artifact == nil)
        await #expect(throws: (any Error).self) { _ = try await fixture.access.resolvePreview(file) }
        fixture.authority.active = true
        let url = try await fixture.access.resolvePreview(file)
        #expect(try sha(Data(contentsOf: url)) == file.sha256)
    }

    @Test func framesKeepRequestedOrderActualPixelsAndPartialCancellationReceipts() async throws {
        let fixture = try await MediaOutputFixture.make()
        defer { fixture.cleanUp() }
        let source = try await fixture.video()
        let broker = HanlinHostServicesBroker.shared.systemServices
        let json = try await broker.executeApple(operationID: "media.extract_frames",
            parametersJSON: #"{"times":[{"seconds":1},{"seconds":0}],"toleranceBefore":{"seconds":0},"toleranceAfter":{"seconds":0}}"#,
            context: fixture.context, inputs: [.fileURL(source)])
        let full = try result(json), saved = try outputs(json)
        #expect(full.completionStatus == "completed" && full.frames.count == 2)
        #expect(saved.map(\.requestIndex) == [0, 1])
        var colors: [(red: Int, blue: Int)] = []
        for output in saved {
            let file = try #require(output.file)
            let url = try await NativeUIRetainedFileResolver.resolve(file, context: fixture.context)
            let imageSource = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
            let image = try #require(CGImageSourceCreateImageAtIndex(imageSource, 0, nil))
            #expect(image.width == 64 && image.height == 48)
            var pixel = [UInt8](repeating: 0, count: 4)
            try pixel.withUnsafeMutableBytes { bytes in
                let context = try #require(CGContext(data: bytes.baseAddress, width: 1, height: 1, bitsPerComponent: 8,
                    bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            }
            colors.append((Int(pixel[0]), Int(pixel[2])))
        }
        #expect(colors[0].blue > 200 && colors[0].red < 50)
        #expect(colors[1].red > 200 && colors[1].blue < 50)
        let task = Task {
            try await broker.executeApple(operationID: "media.extract_frames",
                parametersJSON: #"{"times":[{"seconds":0},{"seconds":0.5},{"seconds":1}]}"#,
                context: fixture.context, inputs: [.fileURL(source)]) { json in
                    if (try? JSONDecoder().decode(HanlinMediaProgress.self, from: Data(json.utf8)))?.stage == "frame" {
                        withUnsafeCurrentTask { $0?.cancel() }
                    }
                }
        }
        let partialJSON = try await task.value, partial = try result(partialJSON)
        let partialOutputs = try outputs(partialJSON)
        #expect(partial.completionStatus == "cancelled" && partial.cancelled)
        #expect(partial.frames.count == 1 && partial.frames[0].committed)
        #expect(partialOutputs.count == 1 && partialOutputs[0].requestIndex == 0)
        let file = try #require(partialOutputs[0].file)
        _ = try await NativeUIRetainedFileResolver.resolve(file, context: fixture.context)
    }

    @Test func concurrentExportsAndCompositionUseDistinctOriginalDestinations() async throws {
        let fixture = try await MediaOutputFixture.make()
        defer { fixture.cleanUp() }
        let source = try fixture.audio()
        let broker = HanlinHostServicesBroker.shared.systemServices
        async let first = broker.executeApple(operationID: "media.export_asset", context: fixture.context, inputs: [.fileURL(source)])
        async let second = broker.executeApple(operationID: "media.compose",
            parametersJSON: #"{"clips":[{"inputIndex":0},{"inputIndex":1}]}"#,
            context: fixture.context, inputs: [.fileURL(source), .fileURL(source)])
        let values = try await [first, second]
        let one = try #require(outputs(values[0]).first?.file), two = try #require(outputs(values[1]).first?.file)
        #expect(one.virtualPath != two.virtualPath)
        #expect(try fixture.access.artifacts().count == 2)
        let url = try await NativeUIRetainedFileResolver.resolve(two, context: fixture.context)
        let duration = try await AVURLAsset(url: url).load(.duration).seconds
        #expect(abs(duration - 4) < 0.05)
        #expect(try result(values[1]).export?.committed == true)
    }

    @Test func swiftExpoAndNativeScriptKeepOriginalMiniAppOutputScope() async throws {
        let fixture = try await MediaOutputFixture.make()
        defer { fixture.cleanUp() }
        let source = try fixture.audio(), bytes = try Data(contentsOf: source)
        let encoded = bytes.base64EncodedString()
        let appID = try HanlinAppID(validating: "media-output-" + UUID().uuidString.lowercased())
        let swift = SwiftMiniAppHostServicesAdapter(appID: appID)
        let expo = ExpoHostServicesAdapter(appID: appID, grantedCapabilities: ["media", "files"])
        let native = NativeScriptHostServicesAdapter(appID: appID, grantedCapabilities: ["media", "files"])
        let first = try await swift.invokeApple(operationID: "media.export_asset",
            parametersJSON: #"{"inputBase64":["\#(encoded)"]}"#)
        let second = try await expo.invoke(operation: "apple.invoke",
            payloadJSON: #"{"operationID":"media.extract_audio","parameters":{"inputBase64":["\#(encoded)"]}}"#)
        let third: String = try await withCheckedThrowingContinuation { continuation in
            native.sendRequest("hanlin.host-services", action: "apple.invoke", capability: "media",
                payloadJSON: #"{"operationID":"media.compose","parameters":{"inputBase64":["\#(encoded)","\#(encoded)"],"clips":[{"inputIndex":0},{"inputIndex":1}]}}"#) { response, error in
                    if let response { continuation.resume(returning: response) }
                    else { continuation.resume(throwing: NSError(domain: "MediaOutputBridge", code: 1,
                        userInfo: [NSLocalizedDescriptionKey: error ?? "Missing original native response"])) }
                }
        }
        var paths = Set<String>()
        for json in [first, second, third] {
            let output = try #require(outputs(json).first), file = try #require(output.file)
            #expect(try result(json).export?.committed == true)
            #expect(file.scope == .app && file.ownerID == appID.rawValue && file.agentWorkspace == nil)
            #expect(output.artifactReceipt == nil && output.registrationError == nil)
            let url = try await HanlinFileService.physicalURL(for: file.virtualPath,
                area: .documents, scope: .app(appID))
            defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
            #expect(try sha(Data(contentsOf: url)) == file.sha256)
            paths.insert(file.virtualPath)
        }
        #expect(paths.count == 3)
        #expect(try Data(contentsOf: source) == bytes)
    }

    @Test func invalidMediaContractsNeverResolveAttachmentBytes() async throws {
        let probe = MediaOutputReadProbe()
        let context = NativeToolExecutionContext(localeIdentifier: "en", chatID: UUID().uuidString,
            requestID: UUID().uuidString, attachmentResolver: { _ in await probe.read() })
        let tool = AppleNativeTool(kind: .media)
        for json in [
            #"{"operationID":"media.export_asset","inputAttachments":[]}"#,
            #"{"operationID":"media.export_asset","inputAttachments":["owned"],"parameters":{"inputBase64":["AQID"]}}"#,
            #"{"operationID":"media.extract_frames","inputAttachments":["owned"],"parameters":{"times":[]}}"#,
            #"{"operationID":"media.export_asset","inputAttachments":["owned"],"parameters":{"outputURL":"/tmp/forged.mp4"}}"#,
            #"{"operationID":"media.export_asset","inputAttachments":["owned"],"parameters":{"operation":"inspect_asset"}}"#,
            #"{"operationID":"media.compose","inputAttachments":["owned"],"parameters":{"clips":[{"inputIndex":1}]}}"#,
            #"{"operationID":"media.export_asset","inputAttachments":["owned"],"parameters":{"allowsParallelizedExport":true}}"#,
            #"{"operationID":"media.export_asset","inputAttachments":["owned"],"workspace":"forged"}"#
        ] {
            let actual = await tool.execute(argumentsJSON: json, context: context)
            #expect(actual.isError)
        }
        #expect(await probe.count == 0)
    }

    @Test func builtinMediaToolReturnsOriginalFileActionsAndNativeSchema() async throws {
        let fixture = try await MediaOutputFixture.make()
        defer { fixture.cleanUp() }
        let bytes = try Data(contentsOf: fixture.audio())
        let tool = AppleNativeTool(kind: .media)
        #expect(tool.name == "apple_media")
        let context = NativeToolExecutionContext(localeIdentifier: "en", chatID: UUID().uuidString,
            requestID: UUID().uuidString, attachmentResolver: { _ in bytes })
        let actual = await HanlinHostCallContext.$current.withValue(fixture.context) {
            await tool.execute(argumentsJSON: #"{"operationID":"media.export_asset","inputAttachments":["issued-audio"]}"#, context: context)
        }
        #expect(!actual.isError && actual.isStoreEligible)
        let output = try #require(outputs(actual.modelText).first), file = try #require(output.file)
        let actions = actual.uiBlocks.flatMap(\.children).flatMap(\.actions)
        #expect(actions.contains { $0.type == .previewFile && $0.file == file })
        #expect(actions.contains { $0.type == .shareFile && $0.file == file })
        _ = try await fixture.access.resolvePreview(file)
        let catalog = try await HanlinHostServicesBroker.shared.systemServices.invokeApple(operation: "apple.catalog",
            payloadJSON: #"{"family":"media","consumer":"builtinTool"}"#, context: fixture.context)
        let entries = try JSONDecoder().decode([HanlinAppleCapabilityDescriptor].self, from: Data(catalog.utf8))
        #expect(entries.count == 8 && entries.allSatisfy { $0.toolIDs == ["apple_media"] })
        for entry in entries {
            let schema = try #require(JSONSerialization.jsonObject(with: Data(entry.responseSchemaJSON.utf8)) as? [String: Any])
            #expect((schema["properties"] as? [String: Any])?["hostOutputs"] != nil)
        }
    }

    @Test func inlineOutputPreservesNativeBytesWithoutHostFilePublication() async throws {
        let fixture = try await MediaOutputFixture.make()
        defer { fixture.cleanUp() }
        let source = try fixture.audio()
        let json = try await HanlinHostServicesBroker.shared.systemServices.executeApple(operationID: "media.extract_audio",
            parametersJSON: #"{"outputMode":"inline"}"#, context: fixture.context, inputs: [.fileURL(source)])
        let export = try #require(result(json).export), bytes = try #require(export.data)
        #expect(export.committed && export.outputMode == .inline && export.sha256 == sha(bytes))
        let object = try #require(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        #expect(object["hostOutputs"] == nil)
        #expect(try fixture.access.artifacts().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: fixture.root.path))
    }

    @Test func cancelledOriginalFileLeaseKeepsCommittedMediaAcknowledgment() async throws {
        let fixture = try await MediaOutputFixture.make()
        defer { fixture.cleanUp() }
        let source = try fixture.audio()
        let registry = AuthorizedAttachmentRegistry()
        let session = fixture.session, requestID = UUID().uuidString
        let metadata = try await registry.registerFile(source, mediaType: "audio/wav",
            chatID: session.conversationID.uuidString, requestID: requestID,
            context: fixture.context, validateAuthority: {})
        let reference = try await registry.reference(forLegacyHandle: metadata.handle, session: session, requestID: requestID)
        let fileAccess = try await registry.fileAccess(reference: reference, session: session, validateAuthority: {})
        let context = NativeToolExecutionContext(localeIdentifier: "en", chatID: session.conversationID.uuidString,
            requestID: requestID, attachmentFileResolver: { handle in
                guard handle == metadata.handle else { throw HanlinHostError.invalidArguments }
                return fileAccess
            }, progressHandler: { message in
                if message == RuntimeL10n.string("Native media output saved") {
                    withUnsafeCurrentTask { $0?.cancel() }
                }
            })
        let task = Task { @MainActor in
            let actual = await HanlinHostCallContext.$current.withValue(fixture.context) {
                await AppleNativeTool(kind: .media).execute(argumentsJSON:
                    #"{"operationID":"media.export_asset","inputAttachments":["\#(metadata.handle)"]}"#,
                    context: context)
            }
            let hasFileAction = actual.uiBlocks.flatMap(\.actions).contains { $0.type == .previewFile || $0.type == .shareFile }
            return (actual.isError, actual.isStoreEligible, actual.fullResultPayload, actual.modelText, hasFileAction)
        }
        let (isError, isStoreEligible, fullResultPayload, modelText, hasFileAction) = await task.value
        await registry.clearAll()
        #expect(isError && isStoreEligible)
        let acknowledged = try #require(fullResultPayload)
        #expect(try result(acknowledged).export?.committed == true)
        let output = try #require(outputs(acknowledged).first), file = try #require(output.file)
        _ = try await fixture.access.resolvePreview(file)
        let envelope = try #require(JSONSerialization.jsonObject(with: Data(modelText.utf8)) as? [String: Any])
        #expect(envelope["automaticRetryAllowed"] as? Bool == false)
        #expect(!hasFileAction)
    }
}
