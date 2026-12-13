import Foundation
import AVFoundation
import CryptoKit
import Testing
import HanlinAgentActivityCore
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinScriptDeviceServices
@testable import AI_Hanlin

@MainActor
private final class SpeechHostAuthority {
    var active = true
    let context: HanlinHostCallContext
    init(_ context: HanlinHostCallContext) { self.context = context }
    func resolve() throws -> HanlinHostCallContext {
        guard active else { throw HanlinHostError.staleContext }
        return context
    }
}

@MainActor
private struct SpeechHostFixture {
    let base: HanlinHostCallContext
    let context: HanlinHostCallContext
    let access: HanlinAgentWorkspaceAccess
    let authority: SpeechHostAuthority
    let root: URL

    static func make() async throws -> Self {
        let session = HanlinHostSession(conversationID: UUID(), context: .init(
            namespace: try .init(app: "native-speech-host-tests", account: UUID().uuidString,
                workspace: "speech", space: UUID().uuidString), sceneID: UUID(), generation: UUID()))
        let base = HanlinHostCallContext.forAgent(session: session, profileID: nil, temporary: true)
        let store = ToolResultStore(workspace: try #require(base.agentWorkspace))
        let authority = SpeechHostAuthority(base)
        let access = try HanlinAgentWorkspaceAccess(context: base, store: store) { try authority.resolve() }
        let context = HanlinHostCallContext.forAgent(session: session, profileID: nil,
            temporary: true, agentWorkspaceAccess: access)
        let root = try await HanlinFileService.physicalURL(for: "AppleOutputs", area: .documents,
            scope: .agent, context: context)
        #expect(!FileManager.default.fileExists(atPath: root.path))
        // Original temporary Session storage and its actual artifact receipts
        // remain available for gate inspection; no generic recursive cleanup.
        return .init(base: base, context: context, access: access, authority: authority, root: root)
    }

    func outputFiles() throws -> [URL] {
        guard FileManager.default.fileExists(atPath: root.path) else { return [] }
        let directories = try FileManager.default.contentsOfDirectory(at: root,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        var files: [URL] = []
        for directory in directories {
            let values = try directory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard values.isDirectory == true, values.isSymbolicLink == false,
                  UUID(uuidString: directory.lastPathComponent) != nil,
                  directory.deletingLastPathComponent() == root else { continue }
            files += try FileManager.default.contentsOfDirectory(at: directory,
                includingPropertiesForKeys: [.isRegularFileKey]).filter {
                    (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
                }
        }
        return files
    }
}

private actor SpeechHostAttachmentProbe {
    var reads = 0
    func read() -> Data { reads += 1; return Data([1, 2, 3]) }
}

@Suite("Original speech synthesis Host and presentation", .serialized)
@MainActor
struct HanlinAppleSpeechSynthesisHostIntegrationTests {
    private struct HostFields: Decodable { let hostOutputs: [HanlinAppleSpeechSynthesisHostOutput]? }
    private func native(_ json: String) throws -> HanlinSpeechSynthesisResult {
        try HanlinAppleJSONValueTransport.decodedDTOData(HanlinSpeechSynthesisResult.self, from: Data(json.utf8))
    }
    private func outputs(_ json: String) throws -> [HanlinAppleSpeechSynthesisHostOutput] {
        try HanlinAppleJSONValueTransport.decodedDTOData(HostFields.self, from: Data(json.utf8)).hostOutputs ?? []
    }
    private func hash(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
    private func request(file: Bool = true) async throws -> HanlinSpeechSynthesisRequest {
        let voices = try await HanlinAppleSpeechSynthesisService().execute(.init(operation: .voices))
        let voice = try #require(voices.voices.first { $0.language == "en-US" && !$0.isNoveltyVoice })
        var request = HanlinSpeechSynthesisRequest(operation: .synthesize)
        request.text = "A local Hanlin audio fixture."
        request.voiceIdentifier = voice.identifier
        if file { request.outputMode = .file }
        return request
    }

    @Test func installedToolUsesOriginalFamilySchemaAndComposer() throws {
        let tool = AppleNativeTool(kind: .speechSynthesis)
        #expect(tool.name == "apple_speech_synthesis")
        #expect(AppleNativeTool.Kind.allCases.filter { $0 == .speechSynthesis }.count == 1)
        let function = try #require(tool.openAIToolSchema()["function"] as? [String: Any])
        let envelope = try #require(function["parameters"] as? [String: Any])
        let properties = try #require(envelope["properties"] as? [String: Any])
        let operation = try #require(properties["operationID"] as? [String: Any])
        let ids = try #require(operation["enum"] as? [String])
        #expect(Set(ids) == Set(["speechSynthesis.capabilities", "speechSynthesis.voices", "speechSynthesis.synthesize"]))
        #expect(properties["inputAttachments"] == nil && properties["audioAttachment"] == nil)
        let composer = try #require(tool.catalogEntry.composerConfiguration)
        #expect(composer.panels.flatMap(\.fields).contains { $0.key == "outputMode" })
    }

    @Test func centralBrokerDispatchesPassiveSynthesisCapabilitiesWithoutOutputStorage() async throws {
        let fixture = try await SpeechHostFixture.make()
        let json = try await HanlinHostServicesBroker.shared.systemServices.executeApple(
            operationID: "speechSynthesis.capabilities", context: fixture.context)
        let result = try native(json)
        #expect(result.operation == .capabilities && result.capabilities != nil)
        #expect(try outputs(json).isEmpty)
        #expect(!FileManager.default.fileExists(atPath: fixture.root.path))
    }

    @Test func untouchedComposerPreservesAllNativeDefaults() throws {
        let configuration = AppleNativeTool.speechSynthesisComposer
        let fields = configuration.panels.flatMap(\.fields)
        #expect(fields.allSatisfy { $0.kind != .toggle })
        #expect(fields.first { $0.key == "container" }?.defaultValue == .string("model"))
        #expect(fields.first { $0.key == "outputMode" }?.defaultValue == .string("model"))
        var parameters: HanlinObject<HanlinJSONValue> = ["text": .string("Hello")]
        try AppleNativeTool.applySpeechSynthesisComposer(configuration:
            ["container": .string("model"), "outputMode": .string("model")],
            operationID: "speechSynthesis.synthesize", parameters: &parameters)
        #expect(parameters == ["text": .string("Hello")])
        try AppleNativeTool.validateSpeechSynthesisInputs(operationID: "speechSynthesis.synthesize",
            parameters: parameters, inputCount: 0)
    }

    @Test func explicitComposerControlsPreserveZeroAndNativeLanguageChoice() throws {
        var parameters: HanlinObject<HanlinJSONValue> = ["text": .string("Hello"), "voiceIdentifier": .string("from-message")]
        try AppleNativeTool.applySpeechSynthesisComposer(configuration: [
            "language": .string("he-IL"), "rate": .number(0), "volume": .number(0),
            "pitchMultiplier": .number(0.5), "container": .string("wav"), "outputMode": .string("file")
        ], operationID: "speechSynthesis.synthesize", parameters: &parameters)
        #expect(parameters["voiceIdentifier"] == nil && parameters["language"] == .string("he-IL"))
        #expect(parameters["volume"] == .number(0) && parameters["rate"] == .number(0))
        try AppleNativeTool.validateSpeechSynthesisInputs(operationID: "speechSynthesis.synthesize", parameters: parameters, inputCount: 0)
        var read: HanlinObject<HanlinJSONValue> = [:]
        try AppleNativeTool.applySpeechSynthesisComposer(configuration: ["outputMode": .string("file"), "volume": .number(0)],
            operationID: "speechSynthesis.capabilities", parameters: &read)
        #expect(read.isEmpty)
    }

    @Test func noInputToolRejectsAttachmentsBeforeAnyLeaseRead() async {
        let probe = SpeechHostAttachmentProbe()
        let context = NativeToolExecutionContext(localeIdentifier: "en", chatID: UUID().uuidString,
            requestID: UUID().uuidString, attachmentResolver: { _ in await probe.read() })
        let tool = AppleNativeTool(kind: .speechSynthesis)
        for json in [
            #"{"operationID":"speechSynthesis.synthesize","parameters":{"text":"Hello"},"inputAttachments":["unneeded"]}"#,
            #"{"operationID":"speechSynthesis.synthesize","parameters":{"text":"Hello","outputURL":"/tmp/not-issued.wav"}}"#,
            #"{"operationID":"speechSynthesis.synthesize","parameters":{"text":"Hello","personalVoiceGrant":"forged"}}"#
        ] {
            let result = await tool.execute(argumentsJSON: json, context: context)
            #expect(result.isError)
        }
        #expect(await probe.reads == 0)
    }

    @Test func emptyVoicesRemainAnEmptyNativeFindingWithoutRawResponseCards() throws {
        let result = HanlinSpeechSynthesisResult(operation: .voices)
        let blocks = AppleNativeTool.speechSynthesisPresentationBlocks(result)
        let child = try #require(blocks.first?.children.first)
        #expect(child.items.isEmpty && child.body?.isEmpty == false)
        #expect(blocks.flatMap(\.actions).isEmpty && child.actions.isEmpty)
        #expect(blocks.allSatisfy { $0.file == nil && $0.url == nil && $0.embeddedImageBase64 == nil })
    }

    @Test func missingSynthesisReceiptCannotBecomeASuccessCard() async {
        let tool = AppleNativeTool(kind: .speechSynthesis)
        await #expect(throws: (any Error).self) {
            _ = try await tool.speechSynthesisResultBlocks(json: #"{"operation":"synthesize","voices":[]}"#)
        }
    }

    @Test func readOnlyCapabilitiesDoNotPrepareOutputDirectories() async throws {
        let fixture = try await SpeechHostFixture.make()
        let json = try await HanlinHostServicesBroker.shared.systemServices.executeSpeechSynthesisRequest(
            .init(operation: .capabilities), context: fixture.context, progress: nil)
        #expect(try native(json).capabilities != nil)
        #expect(try outputs(json).isEmpty)
        #expect(try fixture.outputFiles().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: fixture.root.path))
    }

    @Test func nativeFileUsesOriginalScopeSnapshotArtifactStoreAndPreview() async throws {
        let fixture = try await SpeechHostFixture.make()
        let json = try await HanlinHostServicesBroker.shared.systemServices.executeSpeechSynthesisRequest(
            request(), context: fixture.context, progress: nil)
        let receipt = try #require(native(json).output)
        let output = try #require(outputs(json).first), file = try #require(output.file)
        let url = try await fixture.access.resolvePreview(file)
        let bytes = try Data(contentsOf: url)
        let audio = try AVAudioFile(forReading: url)
        #expect(receipt.committed && receipt.outputMode == .file && receipt.data == nil)
        #expect(receipt.sha256 == hash(bytes) && file.sha256 == receipt.sha256)
        #expect(String(bytes.count) == receipt.byteCount && file.byteCount == bytes.count)
        #expect(String(audio.length) == receipt.frameCount && audio.length > 0)
        #expect(file.scope == .agent && file.agentWorkspace == fixture.context.agentWorkspace)
        #expect(output.registrationError == nil && !output.automaticRetryAllowed)
        let artifact = try #require(output.artifactReceipt?.artifact)
        #expect(try artifact.source.file == file && (try fixture.access.artifacts()).count == 1)
        let blocks = try await AppleNativeTool(kind: .speechSynthesis).speechSynthesisResultBlocks(json: json)
        #expect(blocks.contains { $0.file == file })
        #expect(!AppleNativeTool.speechSynthesisResultIsIncomplete(json))
        let other = try await SpeechHostFixture.make()
        await #expect(throws: (any Error).self) { _ = try await other.access.resolvePreview(file) }
        fixture.authority.active = false
        await #expect(throws: (any Error).self) { _ = try await fixture.access.resolvePreview(file) }
    }

    @Test func inlineDefaultRetainsExactBytesOnlyThroughOriginalToolArtifactHelper() async throws {
        let fixture = try await SpeechHostFixture.make()
        let json = try await HanlinHostServicesBroker.shared.systemServices.executeSpeechSynthesisRequest(
            request(file: false), context: fixture.context, progress: nil)
        let receipt = try #require(native(json).output), bytes = try #require(receipt.data)
        #expect(receipt.committed && receipt.outputMode == .inline)
        #expect(try outputs(json).isEmpty && fixture.outputFiles().isEmpty)
        let blocks = try await HanlinHostCallContext.$current.withValue(fixture.context) {
            try await AppleNativeTool(kind: .speechSynthesis).speechSynthesisResultBlocks(json: json)
        }
        let file = try #require(blocks.compactMap(\.file).first)
        let url = try await fixture.access.resolvePreview(file)
        #expect(try Data(contentsOf: url) == bytes)
        #expect(file.sha256 == receipt.sha256 && file.byteCount == bytes.count)
        #expect(!AppleNativeTool.hasCommittedSpeechSynthesisFile(json))
    }

    @Test func lateCancellationRetainsNativeFileReceiptWithoutInventingPublication() async throws {
        let fixture = try await SpeechHostFixture.make()
        let nativeRequest = try await request()
        let task = Task {
            try await HanlinHostServicesBroker.shared.systemServices.executeSpeechSynthesisRequest(
                nativeRequest, context: fixture.context) { progress in
                    if (try? JSONDecoder().decode(HanlinSpeechSynthesisProgress.self, from: Data(progress.utf8)))?.stage == "completed" {
                        withUnsafeCurrentTask { $0?.cancel() }
                    }
                }
        }
        let json = try await task.value, receipt = try #require(native(json).output)
        let output = try #require(outputs(json).first)
        #expect(receipt.committed && receipt.outputMode == .file)
        #expect(output.file == nil && output.registrationError != nil && !output.automaticRetryAllowed)
        #expect(AppleNativeTool.hasCommittedSpeechSynthesisFile(json) && AppleNativeTool.speechSynthesisResultIsIncomplete(json))
        let files = try fixture.outputFiles()
        #expect(try files.count == 1 && (try fixture.access.artifacts()).isEmpty)
        #expect(try hash(Data(contentsOf: #require(files.first))) == receipt.sha256)
    }

    @Test func missingArtifactHandleRetainsActualFileAndShowsOnlyReadableFailure() async throws {
        let fixture = try await SpeechHostFixture.make()
        let json = try await HanlinHostServicesBroker.shared.systemServices.executeSpeechSynthesisRequest(
            request(), context: fixture.base, progress: nil)
        let output = try #require(outputs(json).first), file = try #require(output.file)
        #expect(output.registrationError != nil && output.artifactReceipt?.artifact == nil)
        #expect(!output.automaticRetryAllowed && AppleNativeTool.speechSynthesisResultIsIncomplete(json))
        let blocks = try await AppleNativeTool(kind: .speechSynthesis).speechSynthesisResultBlocks(json: json)
        let card = try #require(blocks.first { $0.id == "speech-audio" })
        #expect(card.type == .error && card.file == file)
        #expect(card.body?.contains(output.registrationError ?? "unreachable") == false)
        #expect(card.body?.contains(file.virtualPath) == false)
        _ = try await fixture.access.register(file)
        _ = try await fixture.access.resolvePreview(file)
    }

    @Test func typedEnvelopePreservesFullIntegerAndFractionalArtifactMetadata() async throws {
        // Explicit codec unit fixture, not a claim of native synthesis or a file grant.
        let fixture = try await SpeechHostFixture.make()
        let format = #"{"sampleRate":24000,"channelCount":1,"commonFormat":"int16","interleaved":true,"formatID":1819304813,"formatFlags":12,"bitsPerChannel":16,"bytesPerFrame":2}"#
        let receiptJSON = #"{"committed":true,"outputMode":"file","container":"wav","contentType":"audio/wav","fileExtension":"wav","byteCount":"128","sha256":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","frameCount":"32","pcmByteCount":"64","durationSeconds":0.0013333333333333333,"format":\#(format),"inputPCMFormat":\#(format),"rate":0.5,"pitchMultiplier":1,"volume":1}"#
        let receipt = try JSONDecoder().decode(HanlinSpeechSynthesisReceipt.self, from: Data(receiptJSON.utf8))
        let file = NativeUIFileReference(virtualPath: "unit-fixture/speech.wav", area: .documents, scope: .agent,
            fileName: "speech.wav", mimeType: "audio/wav", byteCount: 128, sha256: receipt.sha256,
            agentWorkspace: fixture.context.agentWorkspace)
        let date = Date(timeIntervalSince1970: 1_800_000_000.125456)
        let artifact = HanlinAgentArtifactDescriptor(id: UUID(), version: UInt64.max,
            referenceID: "ref_" + String(repeating: "a", count: 32), owner: try #require(fixture.context.agentWorkspace),
            title: "Codec fixture", mimeType: file.mimeType, byteCount: file.byteCount, sha256: file.sha256,
            createdAt: date, updatedAt: date, source: .hostFile(file))
        var native = HanlinSpeechSynthesisResult(operation: .synthesize); native.output = receipt
        let host = HanlinAppleSpeechSynthesisHostOutput(nativeReceipt: receipt, file: file,
            artifactReceipt: .init(file: file, artifact: artifact, registrationError: nil, publicationDurable: nil),
            registrationError: nil, automaticRetryAllowed: false)
        let bytes = try HanlinAppleJSONValueTransport.encodedDTOData(
            HanlinAppleSpeechSynthesisHostResult(nativeResult: native, hostOutputs: [host]))
        let decoded = try HanlinAppleJSONValueTransport.decodedDTOData(HostFields.self, from: bytes)
        let roundTrip = try #require(decoded.hostOutputs?.first?.artifactReceipt?.artifact)
        #expect(roundTrip.version == UInt64.max)
        #expect(abs(roundTrip.createdAt.timeIntervalSince(date)) < 0.000_001)
        #expect(try JSONDecoder().decode(HanlinSpeechSynthesisResult.self, from: bytes).output?.frameCount == "32")
    }
}
