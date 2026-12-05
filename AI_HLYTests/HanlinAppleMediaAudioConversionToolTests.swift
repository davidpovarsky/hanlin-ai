import Foundation
import Testing
import HanlinLocalization
import HanlinAgentActivityCore
import HanlinPlatformContracts
import HanlinScriptDeviceServices
@testable import AI_Hanlin

private actor AudioConversionAttachmentReadProbe {
    var reads = 0
    func read() -> Data { reads += 1; return Data([1, 2, 3]) }
}

@MainActor
private final class AudioConversionProgressRecorder {
    var messages: [String] = []
}

@Suite("Original audio conversion Tool and actual receipt presentation", .serialized)
@MainActor
struct HanlinAppleMediaAudioConversionToolTests {
    @Test(arguments: ["media.audio_conversion_capabilities", "media.convert_audio"], [false, true])
    func toolAndDirectHostUseTheSameNativeAdmission(_ id: String, _ inline: Bool) throws {
        let parameters = AudioConversionHostFixtures.parameters(inline: inline)
        let attachments: HanlinJSONValue? = inline ? nil : .array([.string("issued-original-handle")])
        let handles = try AppleNativeTool.validateMediaAudioConversionInputs(
            operationID: id, parameters: parameters, attachments: attachments)
        #expect(handles == (inline ? [] : ["issued-original-handle"]))
        let request = try HanlinAppleMediaAudioConversionHostRequest.decode(operationID: id,
            parametersJSON: AudioConversionHostFixtures.json(.object(parameters)), inputCount: handles.count)
        #expect(request.operation.rawValue == String(id.dropFirst("media.".count)))
        #expect(request.targetFormat.channelCount == 2 && request.outputMode == nil)
    }

    @Test(arguments: [HanlinJSONValue.null, .array([]), .array([.string("")]),
        .string("unissued"), .array([.string("one"), .string("two")]), .array([.number(1)])])
    func malformedAttachmentEnvelopesNeverBecomeNativeResources(_ attachments: HanlinJSONValue) {
        #expect(throws: HanlinHostServiceError.self) {
            _ = try AppleNativeTool.validateMediaAudioConversionInputs(operationID: "media.convert_audio",
                parameters: AudioConversionHostFixtures.parameters(inline: false), attachments: attachments)
        }
    }

    @Test(arguments: ["foreign", "ambiguous", "format", "null", "extra"])
    func installedToolRejectsInvalidRequestsBeforeAttachmentResolution(_ scenario: String) async throws {
        // Requires the original owner's real catalog composition. This explicit
        // assertion prevents an unknown-operation failure from posing as typed
        // input-admission coverage when this App gate is eventually run.
        let tool = AppleNativeTool(kind: .media)
        let function = try #require(tool.openAIToolSchema()["function"] as? [String: Any])
        let schema = try #require(function["parameters"] as? [String: Any])
        let properties = try #require(schema["properties"] as? [String: Any])
        let operation = try #require(properties["operationID"] as? [String: Any])
        let ids = try #require(operation["enum"] as? [String])
        try #require(ids.contains("media.convert_audio") && ids.contains("media.audio_conversion_capabilities"))

        var parameters = AudioConversionHostFixtures.parameters(inline: false)
        switch scenario {
        case "foreign": parameters["outputURL"] = .string("/not-issued/audio.wav")
        case "ambiguous": parameters["inputBase64"] = .array([.string("AQ==")])
        case "format": parameters["targetFormat"] = .object(["sampleRate": .number(48_000)])
        case "null": parameters["dither"] = .null
        default: parameters["operation"] = .string("inspect_asset")
        }
        let probe = AudioConversionAttachmentReadProbe()
        let context = NativeToolExecutionContext(localeIdentifier: "en", chatID: UUID().uuidString,
            requestID: UUID().uuidString, attachmentResolver: { _ in await probe.read() })
        let envelope: HanlinJSONValue = .object(["operationID": .string("media.convert_audio"),
            "parameters": .object(parameters), "inputAttachments": .array([.string("original-handle")])])
        let reply = await tool.execute(argumentsJSON: try AudioConversionHostFixtures.json(envelope), context: context)
        #expect(reply.isError)
        #expect(await probe.reads == 0)
    }

    @Test func converterAvailabilityDoesNotClaimFileWriterOrCreateActions() throws {
        let result = try AudioConversionHostFixtures.capabilityResult()
        #expect(result.capabilities.converterAvailable && !result.capabilities.fileWriterVerified)
        let json = try HanlinSystemServicesBroker.mediaJSON(result)
        let cards = try AppleNativeTool.mediaAudioConversionResultBlocks(json: json)
        let main = try #require(cards.first)
        #expect(main.type == .card && main.body == RuntimeL10n.appleNative("audioConversion.converterOnly"))
        #expect(main.keyValues.first { $0.id == "writer-verified" }?.value == RuntimeL10n.appleNative("No"))
        #expect(allBlocks(cards).allSatisfy { $0.file == nil && $0.actions.isEmpty && $0.url == nil })
        #expect(!AppleNativeTool.hasCommittedMediaAudioConversionFile(json))
    }

    @Test func actualNativeRequestedProcessingAndStoredFormatsRemainSeparate() throws {
        let result = try AudioConversionHostFixtures.fileResult()
        let cards = try AppleNativeTool.mediaAudioConversionResultBlocks(json: outputJSON(result))
        let children = try #require(cards.first?.children)
        let source = try #require(children.first { $0.id == "audio-source-format" })
        let target = try #require(children.first { $0.id == "audio-target-processing" })
        let stored = try #require(children.first { $0.id == "audio-stored-format" })
        #expect(source.keyValues.first { $0.id == "channels" }?.value == "6")
        #expect(target.keyValues.first { $0.id == "interleaved" }?.value == RuntimeL10n.appleNative("No"))
        #expect(stored.keyValues.first { $0.id == "interleaved" }?.value == RuntimeL10n.appleNative("Yes"))
        #expect(stored.keyValues.first { $0.id == "bits" }?.value == "32")
        #expect(children.contains { $0.id == "audio-requested-format" })
        let visible = visibleText(cards)
        #expect(!visible.contains("hostOutputs") && !visible.contains("BgB5AAAAAAAAAAAA"))
        #expect(!visible.contains("AppleOutputs/") && !visible.contains("dataBase64"))
    }

    @Test func matchingHostFileUsesOnlyOriginalPreviewAndShare() throws {
        let result = try AudioConversionHostFixtures.fileResult()
        let receipt = try #require(result.receipt)
        let reference = try AudioConversionHostFixtures.reference(receipt)
        let json = try outputJSON(result)
        let cards = try AppleNativeTool.mediaAudioConversionResultBlocks(json: json)
        let output = try #require(cards.first?.children.first { $0.id == "audio-conversion-output" })
        #expect(output.type == .card && output.file == reference)
        #expect(Set(output.actions.map(\.type)) == Set([.previewFile, .shareFile]))
        #expect(output.actions.allSatisfy { $0.file == reference && $0.url == nil && $0.route == nil })
        #expect(AppleNativeTool.hasCommittedMediaAudioConversionFile(json))
    }

    @Test(arguments: ["hash", "bytes", "mime", "receipt", "scope", "owner", "index", "retry", "name"])
    func unmatchedHostMetadataCannotIssueAnAudioAction(_ change: String) throws {
        let result = try AudioConversionHostFixtures.fileResult()
        let receipt = try #require(result.receipt)
        var file = try AudioConversionHostFixtures.reference(receipt)
        var native = try HanlinSystemServicesBroker.mediaValue(receipt)
        var requestIndex: Int?
        var retry = false
        switch change {
        case "hash": file.sha256 = String(repeating: "a", count: 64)
        case "bytes": file.byteCount += 1
        case "mime": file.mimeType = "audio/not-returned-by-native"
        case "scope": file.scope = .agent // No original conversation identity.
        case "owner": file.ownerID = nil
        case "index": requestIndex = 0
        case "retry": retry = true
        case "name": file.fileName = ""
        default:
            if case var .object(value) = native { value["sha256"] = .string("changed"); native = .object(value) }
        }
        let output = HanlinAppleMediaHostOutput(requestIndex: requestIndex, nativeReceipt: native,
            file: file, artifactReceipt: nil, registrationError: nil, namingError: nil, automaticRetryAllowed: retry)
        let json = try hostJSON(result, outputs: [output])
        let cards = try AppleNativeTool.mediaAudioConversionResultBlocks(json: json)
        #expect(cards.first?.type == .error)
        #expect(allBlocks(cards).allSatisfy { $0.file == nil && $0.actions.isEmpty })
        #expect(AppleNativeTool.hasCommittedMediaAudioConversionFile(json))
        #expect(cards.first?.keyValues.first { $0.id == "output-bytes" }?.value == receipt.byteCount)
    }

    @Test(arguments: [0, 2])
    func missingOrSurplusPublicationRowsRetainCommitWithoutActions(_ count: Int) throws {
        let result = try AudioConversionHostFixtures.fileResult()
        let output = try output(result)
        let json = try hostJSON(result, outputs: Array(repeating: output, count: count))
        let cards = try AppleNativeTool.mediaAudioConversionResultBlocks(json: json)
        #expect(cards.first?.type == .error && AppleNativeTool.hasCommittedMediaAudioConversionFile(json))
        #expect(allBlocks(cards).allSatisfy { $0.file == nil && $0.actions.isEmpty })
    }

    @Test(arguments: ["registration", "naming"])
    func publicationFailurePreservesMatchingFileAndNeverRepeatsNativeWork(_ kind: String) throws {
        let result = try AudioConversionHostFixtures.fileResult()
        let receipt = try #require(result.receipt)
        let file = try AudioConversionHostFixtures.reference(receipt)
        let message = "original failure at /private/test-only/path"
        let output = HanlinAppleMediaHostOutput(requestIndex: nil,
            nativeReceipt: try HanlinSystemServicesBroker.mediaValue(receipt), file: file,
            artifactReceipt: nil, registrationError: kind == "registration" ? message : nil,
            namingError: kind == "naming" ? message : nil, automaticRetryAllowed: false)
        let json = try hostJSON(result, outputs: [output])
        let cards = try AppleNativeTool.mediaAudioConversionResultBlocks(json: json)
        let child = try #require(cards.first?.children.first { $0.id == "audio-conversion-output" })
        #expect(cards.first?.type == .error && child.type == .error)
        #expect(child.file == file && child.actions.count == 2)
        #expect(!visibleText(cards).contains("/private/test-only/path"))
        #expect(AppleNativeTool.hasCommittedMediaAudioConversionFile(json))
    }

    @Test func actualInlineBytesRemainInlineWithoutInventedFileActions() throws {
        let result = try AudioConversionHostFixtures.inlineResult()
        let receipt = try #require(result.receipt)
        #expect(!receipt.committed && receipt.outputMode == .inline && receipt.data != nil)
        let json = try HanlinSystemServicesBroker.mediaJSON(result)
        let cards = try AppleNativeTool.mediaAudioConversionResultBlocks(json: json)
        #expect(cards.first?.type == .card)
        #expect(allBlocks(cards).allSatisfy { $0.file == nil && $0.actions.isEmpty && $0.embeddedImageBase64 == nil })
        #expect(!AppleNativeTool.hasCommittedMediaAudioConversionFile(json))
        let bytes = try #require(receipt.data)
        #expect(!visibleText(cards).contains(bytes.base64EncodedString()))
    }

    @Test(arguments: ["hash", "bytes", "payload", "commit"])
    func inlineMismatchCannotBecomeAReadyAudioResult(_ change: String) throws {
        var result = try AudioConversionHostFixtures.inlineResult()
        var receipt = try #require(result.receipt)
        switch change {
        case "hash": receipt.sha256 = String(repeating: "0", count: 64)
        case "bytes": receipt.byteCount = "0"
        case "commit": receipt.committed = true
        default: receipt.data = Data([0])
        }
        result.receipt = receipt
        let json = try HanlinSystemServicesBroker.mediaJSON(result)
        let cards = try AppleNativeTool.mediaAudioConversionResultBlocks(json: json)
        #expect(cards.first?.type == .error)
        #expect(allBlocks(cards).allSatisfy { $0.file == nil && $0.actions.isEmpty })
        #expect(!AppleNativeTool.hasCommittedMediaAudioConversionFile(json))
    }

    @Test func inlinePayloadCannotBorrowAnUnrelatedFilePublication() throws {
        let inline = try AudioConversionHostFixtures.inlineResult()
        let file = try AudioConversionHostFixtures.fileResult()
        let json = try hostJSON(inline, outputs: [output(file)])
        let cards = try AppleNativeTool.mediaAudioConversionResultBlocks(json: json)
        #expect(cards.first?.type == .error && !AppleNativeTool.hasCommittedMediaAudioConversionFile(json))
        #expect(allBlocks(cards).allSatisfy { $0.file == nil && $0.actions.isEmpty })
    }

    @Test func decimalStringCountsAreNotRoundedByPresentation() throws {
        var result = try AudioConversionHostFixtures.capabilityResult()
        result.capabilities.sourceFrameCount = "9007199254740993"
        let cards = try AppleNativeTool.mediaAudioConversionResultBlocks(json: HanlinSystemServicesBroker.mediaJSON(result))
        #expect(cards.first?.keyValues.first { $0.id == "source-frames" }?.value == "9007199254740993")
    }

    @Test func conversionWithoutReceiptCannotBecomeASuccess() throws {
        var result = try AudioConversionHostFixtures.fileResult()
        result.receipt = nil
        let json = try HanlinSystemServicesBroker.mediaJSON(result)
        let cards = try AppleNativeTool.mediaAudioConversionResultBlocks(json: json)
        #expect(cards.first?.type == .error && !AppleNativeTool.hasCommittedMediaAudioConversionFile(json))
        #expect(allBlocks(cards).allSatisfy { $0.actions.isEmpty && $0.file == nil })
    }

    @Test(arguments: ["reading_inputs", "converting_audio", "audio_ready_to_commit", "completed"])
    func progressUsesTheActualOriginalNativeStages(_ stage: String) throws {
        let recorder = AudioConversionProgressRecorder()
        let json = try HanlinSystemServicesBroker.mediaJSON(HanlinMediaProgress(stage: stage,
            completedUnitCount: 127, totalUnitCount: 127))
        AppleNativeTool.deliverMediaAudioConversionProgress(json) { recorder.messages.append($0) }
        #expect(recorder.messages.count == 1)
        #expect(recorder.messages[0] != RuntimeL10n.appleNative("audioConversion.fileReady"))
    }

    @Test(arguments: ["converting", "committing", "unknown"])
    func otherMediaStagesDoNotInventAudioProgress(_ stage: String) throws {
        let recorder = AudioConversionProgressRecorder()
        let json = try HanlinSystemServicesBroker.mediaJSON(HanlinMediaProgress(stage: stage))
        AppleNativeTool.deliverMediaAudioConversionProgress(json) { recorder.messages.append($0) }
        #expect(recorder.messages.isEmpty)
    }

    private func output(_ result: HanlinMediaAudioConversionResult) throws -> HanlinAppleMediaHostOutput {
        let receipt = try #require(result.receipt)
        return .init(requestIndex: nil, nativeReceipt: try HanlinSystemServicesBroker.mediaValue(receipt),
            file: try AudioConversionHostFixtures.reference(receipt), artifactReceipt: nil,
            registrationError: nil, namingError: nil, automaticRetryAllowed: false)
    }

    private func outputJSON(_ result: HanlinMediaAudioConversionResult) throws -> String {
        try hostJSON(result, outputs: [output(result)])
    }

    private func hostJSON(_ result: HanlinMediaAudioConversionResult,
        outputs: [HanlinAppleMediaHostOutput]) throws -> String {
        try HanlinSystemServicesBroker.mediaJSON(HanlinAppleMediaAudioConversionHostResult(
            nativeResult: result, hostOutputs: outputs))
    }

    private func allBlocks(_ blocks: [NativeUIBlock]) -> [NativeUIBlock] {
        blocks.flatMap { [$0] + allBlocks($0.children) }
    }

    private func visibleText(_ blocks: [NativeUIBlock]) -> String {
        allBlocks(blocks).flatMap { block in
            [block.title, block.subtitle, block.body, block.footnote].compactMap { $0 } +
                block.keyValues.flatMap { [$0.key, $0.value] }
        }.joined(separator: "\n")
    }
}
