import Foundation
import Testing
import HanlinLocalization
import HanlinAgentActivityCore
import HanlinPlatformContracts
import HanlinScriptDeviceServices
@testable import AI_Hanlin

@Suite("Original Screen result card decoding", .serialized)
@MainActor
struct HanlinAppleScreenCaptureResultDecodingTests {

    /// Re-executes exactly the one failed original argument; passing cases retain their receipts.
    @Test
    func previouslyFailedNullHostOutputKeepsOriginalEmptyDecode() throws {
        try optionalHostOutputFieldKeepsTheOriginalEmptyDecode(1)
    }
    @Test(arguments: [
        HanlinScreenCapturePhase.idle, .selecting, .starting, .capturing, .stopping,
        .stopped, .cancelled, .failed, .cancellingSelection
    ])
    func nativePhaseClassificationMatchesTheCard(_ phase: HanlinScreenCapturePhase) throws {
        var result = Self.result()
        result.status.phase = phase
        let json = try Self.wire(result)
        let block = try Self.card(json)
        let incomplete = phase == .failed
        #expect(AppleNativeTool.screenCaptureResultIsIncomplete(json) == incomplete)
        #expect(block.type == (incomplete ? .error : .card))
        #expect(block.keyValues.first { $0.key == RuntimeL10n.appleNative("Status") }?.value ==
            RuntimeL10n.appleNative("screenCapture.phase." + phase.rawValue))
        #expect(block.children.isEmpty)
        #expect(!AppleNativeTool.hasCommittedScreenCaptureFile(json))
    }

    @Test(arguments: [0, 1, 2, 3, 4, 5])
    func outputFailuresAndEvenEmptyNativeErrorsRemainIncomplete(_ index: Int) throws {
        var result = Self.result()
        switch index {
        case 0: result.status.recording = .failed
        case 1: result.status.buffering = .failed
        case 2: result.status.lastError = "Native stop failed"
        case 3: result.status.lastError = ""
        case 4: result.status.warnings = ["A native warning"]
        default:
            result.status.recording = .active
            result.status.buffering = .stopping
        }
        let json = try Self.wire(result)
        let block = try Self.card(json)
        let incomplete = index < 4
        #expect(AppleNativeTool.screenCaptureResultIsIncomplete(json) == incomplete)
        #expect(block.type == (incomplete ? .error : .card))
        let messages = result.status.warnings + [result.status.lastError].compactMap { $0 }
        #expect(block.body == (messages.isEmpty ? nil : messages.joined(separator: "\n")))
        #expect(block.children.isEmpty)
    }

    @Test(arguments: [0, 1, 2, 3])
    func nativeReceiptMarkersNeverInventRegisteredFileActions(_ index: Int) throws {
        var result = Self.result()
        switch index {
        case 1:
            result.operation = .stopRecording
            result.recording = try Self.recording()
        case 2:
            result.operation = .captureFrame
            result.frame = try Self.frame(fileBacked: true)
        case 3:
            result.operation = .captureFrame
            result.frame = try Self.frame(fileBacked: false)
        default: break
        }
        let json = try Self.wire(result)
        let block = try Self.card(json)
        let fileMarker = index == 1 || index == 2
        #expect(AppleNativeTool.screenCaptureResultIsIncomplete(json) == fileMarker)
        #expect(block.type == (fileMarker ? .error : .card))
        #expect(AppleNativeTool.hasCommittedScreenCaptureFile(json) == fileMarker)
        #expect(block.children.isEmpty)
        #expect(block.actions.map(\.type) == [.copyText])
        #expect(block.actions.allSatisfy { $0.file == nil && $0.url == nil && $0.route == nil })
    }

    @Test(arguments: [0, 1, 2])
    func optionalHostOutputFieldKeepsTheOriginalEmptyDecode(_ shape: Int) throws {
        let value: HanlinJSONValue?
        switch shape {
        case 1: value = .null
        case 2: value = .array([])
        default: value = nil
        }
        let json = try Self.wire(Self.result(), hostValue: value)
        let decoded = try HanlinSystemServicesBroker.screenCaptureHostOutputs(json)
        let block = try Self.card(json)
        #expect(decoded.isEmpty)
        #expect(!AppleNativeTool.screenCaptureResultIsIncomplete(json))
        #expect(block.type == .card && block.children.isEmpty)
    }

    @Test(arguments: [0, 1, 2, 3, 4])
    func hostReceiptFailuresKeepAcknowledgmentsAndOnlyReturnedFileActions(_ index: Int) throws {
        let reference = Self.file(0)
        let artifact = HanlinAgentArtifactFileReceipt(file: reference, artifact: nil,
            registrationError: index == 3 ? "Artifact index failed" : nil,
            publicationDurable: index == 4 ? false : true)
        let output = try Self.output(file: index == 0 ? nil : reference,
            artifactReceipt: artifact,
            registrationError: index == 1 ? "Registration failed" : nil,
            namingError: index == 2 ? "Naming failed" : nil)
        var result = Self.result()
        result.operation = .stop
        result.status.phase = .stopped
        result.recording = try Self.recording()
        let json = try Self.wire(result, outputs: [output])
        let block = try Self.card(json)
        let decoded = try HanlinSystemServicesBroker.screenCaptureHostOutputs(json)
        let retained = try #require(decoded.first)
        let child = try #require(block.children.first)
        let incomplete = index != 4
        #expect(AppleNativeTool.screenCaptureResultIsIncomplete(json) == incomplete)
        #expect(block.type == (incomplete ? .error : .card))
        #expect(AppleNativeTool.hasCommittedScreenCaptureFile(json))
        #expect(retained.nativeReceipt == output.nativeReceipt)
        #expect(retained.artifactReceipt == artifact)
        #expect(!retained.automaticRetryAllowed)
        #expect(child.actions.map(\.type) == (index == 0 ? [] : [.previewFile, .shareFile]))
        #expect(child.actions.compactMap(\.file) == (index == 0 ? [] : [reference, reference]))
        #expect(child.actions.allSatisfy { $0.url == nil && $0.route == nil })
        #expect(child.title == (index == 0 ? RuntimeL10n.appleNative("Committed screen output") : reference.fileName))
        let issues = [output.registrationError, output.namingError].compactMap { $0 }
        #expect(child.body == (issues.isEmpty
            ? RuntimeL10n.appleNative("The native output is saved.") : issues.joined(separator: "\n")))
    }

    @Test(arguments: [0, 1, 2])
    func oneFailedOutputDoesNotDiscardOtherOrderedReceipts(_ failureIndex: Int) throws {
        var outputs: [HanlinAppleScreenCaptureHostOutput] = []
        for index in 0..<3 {
            outputs.append(try Self.output(file: Self.file(index),
                registrationError: index == failureIndex ? "Index \(index) failed" : nil))
        }
        let json = try Self.wire(Self.result(), outputs: outputs)
        let block = try Self.card(json)
        #expect(AppleNativeTool.screenCaptureResultIsIncomplete(json))
        #expect(block.type == .error && block.children.count == 3)
        #expect(block.children.compactMap(\.title) == (0..<3).map { Self.file($0).fileName })
        for (index, child) in block.children.enumerated() {
            #expect(child.actions.map(\.type) == [.previewFile, .shareFile])
            #expect(child.actions.compactMap(\.file) == [Self.file(index), Self.file(index)])
            #expect(child.body == (index == failureIndex ? "Index \(index) failed" :
                RuntimeL10n.appleNative("The native output is saved.")))
        }
        #expect(block.actions.map(\.text) == [json])
    }

    @Test
    func frameFieldsWarningsAndOriginalRawCopyArePreserved() throws {
        var result = Self.result()
        result.operation = .captureFrame
        result.status.phase = .capturing
        let session = try #require(UUID(uuidString: "E42AF47B-E8EF-4BE5-BD96-0D0D179D567C"))
        result.status.sessionID = session
        result.status.recording = .active
        result.status.frames.retainedFrames = 3
        result.status.warnings = ["First native warning", "אזהרה שנייה"]
        result.frame = try Self.frame(fileBacked: false)
        let json = try Self.wire(result)
        let block = try Self.card(json)
        let fields = Dictionary(uniqueKeysWithValues: block.keyValues.map { ($0.key, $0.value) })
        #expect(block.type == .card && !AppleNativeTool.screenCaptureResultIsIncomplete(json))
        #expect(fields[RuntimeL10n.appleNative("Operation")] == "screen_capture.capture_frame")
        #expect(fields[RuntimeL10n.appleNative("Recording")] == RuntimeL10n.appleNative("screenCapture.output.active"))
        #expect(fields[RuntimeL10n.appleNative("Retained frames")] == "3")
        #expect(fields[RuntimeL10n.appleNative("Session")] == session.uuidString)
        #expect(fields[RuntimeL10n.appleNative("Frame")] == "42")
        #expect(fields[RuntimeL10n.appleNative("Pixels")] == "2 × 3")
        #expect(fields["SHA-256"] == Self.fingerprint)
        #expect(block.body == result.status.warnings.joined(separator: "\n"))
        #expect(block.systemImage == "rectangle.dashed.badge.record")
        #expect(block.title == RuntimeL10n.appleNative("Screen capture"))
        #expect(block.allowsExpansion == true)
        let copy = try #require(block.actions.first)
        #expect(block.actions.count == 1 && copy.type == .copyText)
        #expect(copy.text == json && copy.file == nil && copy.route == nil && copy.url == nil)
    }

    @Test
    func recognitionKeepsItsOriginalSerializedChildAfterOutputCards() throws {
        let source = #"{"operation":"recognize_text","text":"שלום\nscreen","observations":[],"outputImages":[],"warnings":["Native recognition warning"]}"#
        let recognition = try JSONDecoder().decode(HanlinVisionOperationResult.self, from: Data(source.utf8))
        var result = Self.result()
        result.operation = .recognizeText
        result.frame = try Self.frame(fileBacked: false)
        result.recognition = recognition
        let reference = Self.file(0)
        let output = try Self.output(file: reference)
        let json = try Self.wire(result, outputs: [output])
        let block = try Self.card(json)
        let expectedRecognition = try HanlinSystemServicesBroker.screenCaptureJSON(recognition)
        #expect(block.type == .card && !AppleNativeTool.screenCaptureResultIsIncomplete(json))
        #expect(block.children.count == 2)
        let first = try #require(block.children.first)
        let last = try #require(block.children.last)
        #expect(first.type == .card && first.title == reference.fileName && first.systemImage == "photo")
        #expect(last.type == .text && last.title == RuntimeL10n.appleNative("Recognized screen content"))
        #expect(last.body == expectedRecognition && last.allowsExpansion == true)
        #expect(last.actions.isEmpty)
    }

    @Test(arguments: ["not-json", "{}", #"{"operation":"status"}"#])
    func malformedNativeResultsKeepTheRawFallbackAndThrowFromCards(_ json: String) {
        #expect(AppleNativeTool.screenCaptureResultIsIncomplete(json))
        #expect(!AppleNativeTool.hasCommittedScreenCaptureFile(json))
        #expect(throws: (any Error).self) {
            try AppleNativeTool.screenCaptureResultBlocks(json: json)
        }
    }

    @Test(arguments: [0, 1, 2])
    func malformedHostOutputsDoNotEraseTheSeparateNativeCommitMarker(_ shape: Int) throws {
        var result = Self.result()
        result.operation = .stopRecording
        result.recording = try Self.recording()
        let invalid: HanlinJSONValue
        switch shape {
        case 0: invalid = .string("not an output array")
        case 1: invalid = .array([.null])
        default: invalid = .array([.object([:])])
        }
        let json = try Self.wire(result, hostValue: invalid)
        #expect(AppleNativeTool.screenCaptureResultIsIncomplete(json))
        #expect(AppleNativeTool.hasCommittedScreenCaptureFile(json))
        #expect(throws: (any Error).self) {
            try AppleNativeTool.screenCaptureResultBlocks(json: json)
        }
        #expect(throws: (any Error).self) {
            try HanlinSystemServicesBroker.screenCaptureHostOutputs(json)
        }
    }

    @Test
    func boundedEmbeddedReceiptsKeepCanonicalValuesAndEveryReturnedAction() throws {
        var frame = try Self.frame(fileBacked: false)
        frame.artifact.dataBase64 = String(repeating: "A", count: 4_096)
        frame.artifact.byteCount = 3_072
        let receiptJSON = try HanlinSystemServicesBroker.screenCaptureJSON(frame)
        let receipt = try HanlinJSONValue.decodeCanonicalJSON(Data(receiptJSON.utf8), limits: .unbounded)
        var outputs: [HanlinAppleScreenCaptureHostOutput] = []
        for index in 0..<8 {
            outputs.append(try Self.output(file: Self.file(index), nativeReceipt: receipt))
        }
        let json = try Self.wire(Self.result(), outputs: outputs)
        #expect(json.utf8.count > 32_768 && json.utf8.count < 65_536)
        let decoded = try HanlinSystemServicesBroker.screenCaptureHostOutputs(json)
        let block = try Self.card(json)
        #expect(decoded.count == 8 && decoded.allSatisfy { $0.nativeReceipt == receipt })
        #expect(!AppleNativeTool.screenCaptureResultIsIncomplete(json) && block.type == .card)
        #expect(block.children.count == 8)
        #expect(block.children.flatMap(\.actions).count == 16)
        #expect(block.children.flatMap(\.actions).allSatisfy { $0.type == .previewFile || $0.type == .shareFile })
        #expect(block.actions.first?.text == json)
    }

    // These are bounded value fixtures. No source file, native capture,
    // registration, artifact store or action execution is created by the tests.
    private static let fingerprint = String(repeating: "a", count: 64)

    private static func result() -> HanlinScreenCaptureResult {
        .init(operation: .status, status: .init())
    }

    private static func file(_ index: Int) -> NativeUIFileReference {
        .init(virtualPath: "ScreenFixtures/output-\(index).mp4", area: .documents, scope: .app,
            ownerID: "screen-result-value-fixture", fileName: "output-\(index).mp4",
            mimeType: "video/mp4", byteCount: 4, sha256: fingerprint)
    }

    private static func recording() throws -> HanlinScreenCaptureRecording {
        let json = #"{"fileURL":"file:///synthetic-screen-fixture/recording.mp4","typeIdentifier":"public.mpeg-4","mimeType":"video/mp4","byteCount":4,"durationSeconds":0.125}"#
        return try JSONDecoder().decode(HanlinScreenCaptureRecording.self, from: Data(json.utf8))
    }

    private static func frame(fileBacked: Bool) throws -> HanlinScreenCaptureFrame {
        let artifactLocation = fileBacked
            ? #""fileURL":"file:///synthetic-screen-fixture/frame.png""#
            : #""dataBase64":"AA==""#
        let json = """
        {"artifact":{"typeIdentifier":"public.png","mimeType":"image/png","pixelWidth":2,"pixelHeight":3,"byteCount":1,\(artifactLocation)},"sequence":42,"presentationTimeValue":"9007199254740993","presentationTimeScale":600,"sourceOrientation":1,"sha256":"\(fingerprint)","changedFromPrevious":false}
        """
        return try JSONDecoder().decode(HanlinScreenCaptureFrame.self, from: Data(json.utf8))
    }

    private static func output(file: NativeUIFileReference?,
        artifactReceipt: HanlinAgentArtifactFileReceipt? = nil,
        registrationError: String? = nil, namingError: String? = nil,
        nativeReceipt: HanlinJSONValue? = nil) throws -> HanlinAppleScreenCaptureHostOutput {
        let receipt: HanlinJSONValue
        if let nativeReceipt { receipt = nativeReceipt }
        else {
            let json = try HanlinSystemServicesBroker.screenCaptureJSON(recording())
            receipt = try HanlinJSONValue.decodeCanonicalJSON(Data(json.utf8), limits: .unbounded)
        }
        return .init(nativeReceipt: receipt, file: file, artifactReceipt: artifactReceipt,
            registrationError: registrationError, namingError: namingError, automaticRetryAllowed: false)
    }

    private static func wire(_ result: HanlinScreenCaptureResult,
        outputs: [HanlinAppleScreenCaptureHostOutput]? = nil,
        hostValue: HanlinJSONValue? = nil) throws -> String {
        let nativeJSON = try HanlinSystemServicesBroker.screenCaptureJSON(result)
        let value = try HanlinJSONValue.decodeCanonicalJSON(Data(nativeJSON.utf8), limits: .unbounded)
        guard case var .object(object) = value else { throw FixtureError.expectedObject }
        if let outputs { object["hostOutputs"] = try HanlinSystemServicesBroker.screenCaptureHostOutputValues(outputs) }
        if let hostValue { object["hostOutputs"] = hostValue }
        return String(decoding: try HanlinJSONValue.object(object).canonicalJSONData(limits: .unbounded), as: UTF8.self)
    }

    private static func card(_ json: String) throws -> NativeUIBlock {
        let blocks = try AppleNativeTool.screenCaptureResultBlocks(json: json)
        #expect(blocks.count == 1)
        return try #require(blocks.first)
    }

    private enum FixtureError: Error { case expectedObject }
}
