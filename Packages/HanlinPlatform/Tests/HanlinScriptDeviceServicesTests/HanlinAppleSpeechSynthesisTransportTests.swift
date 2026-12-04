import Foundation
import Testing
@testable import HanlinScriptDeviceServices

@Suite("Original speech synthesis Host transport metadata")
struct HanlinAppleSpeechSynthesisTransportTests {
    @Test func projectionPreservesNativeResponseAndAuthorityMetadata() throws {
        let original = try Self.nativeDescriptor()
        let projected = HanlinAppleCapabilityCatalog.speechSynthesisHostDescriptor(original)
        var oldMetadata = try Self.object(JSONEncoder().encode(original))
        var newMetadata = try Self.object(JSONEncoder().encode(projected))
        oldMetadata.removeValue(forKey: "responseSchemaJSON")
        oldMetadata.removeValue(forKey: "limitations")
        newMetadata.removeValue(forKey: "responseSchemaJSON")
        newMetadata.removeValue(forKey: "limitations")
        let oldData = try Self.canonical(oldMetadata)
        let newData = try Self.canonical(newMetadata)
        #expect(oldData == newData)

        let native = try Self.schema(original)
        var transport = try Self.schema(projected)
        var properties = try #require(transport["properties"] as? [String: Any])
        let removedHostOutputs = properties.removeValue(forKey: "hostOutputs")
        #expect(removedHostOutputs != nil)
        transport["properties"] = properties
        let nativeData = try Self.canonical(native)
        let transportData = try Self.canonical(transport)
        #expect(nativeData == transportData)
        #expect(transport["additionalProperties"] as? Bool == false)
        #expect((transport["required"] as? [String] ?? []).contains("output"))
        #expect(!(transport["required"] as? [String] ?? []).contains("hostOutputs"))
    }

    @Test(arguments: ["capabilities", "voices"])
    func passiveOperationsAreUnmodified(_ operation: String) throws {
        let entry = try #require(HanlinAppleCapabilityCatalog.speechSynthesisOperations.first {
            $0.operationID == "speechSynthesis." + operation
        })
        let projected = HanlinAppleCapabilityCatalog.speechSynthesisHostDescriptor(entry)
        let before = try Self.canonical(Self.object(JSONEncoder().encode(entry)))
        let after = try Self.canonical(Self.object(JSONEncoder().encode(projected)))
        #expect(before == after)
    }

    @Test(arguments: ["wrongFamily", "wrongOperation", "invalidJSON", "missingOutput"])
    func nonmatchingOrMalformedDescriptorsAreUnmodified(_ kind: String) throws {
        var entry = try Self.nativeDescriptor()
        switch kind {
        case "wrongFamily": entry.family = "speech"
        case "wrongOperation": entry.operationID = "speechSynthesis.synthesize_extra"
        case "invalidJSON": entry.responseSchemaJSON = "not-json"
        default:
            var schema = try Self.schema(entry)
            var properties = try #require(schema["properties"] as? [String: Any])
            properties.removeValue(forKey: "output")
            schema["properties"] = properties
            entry.responseSchemaJSON = String(decoding: try Self.canonical(schema), as: UTF8.self)
        }
        let projected = HanlinAppleCapabilityCatalog.speechSynthesisHostDescriptor(entry)
        let before = try Self.canonical(Self.object(JSONEncoder().encode(entry)))
        let after = try Self.canonical(Self.object(JSONEncoder().encode(projected)))
        #expect(before == after)
    }

    @Test func hostReceiptReusesExactNativeOutputDefinition() throws {
        let entry = try Self.nativeDescriptor()
        let native = try Self.schema(entry)
        let nativeProperties = try #require(native["properties"] as? [String: Any])
        let output = try #require(nativeProperties["output"] as? [String: Any])
        let projected = try Self.schema(HanlinAppleCapabilityCatalog.speechSynthesisHostDescriptor(entry))
        let properties = try #require(projected["properties"] as? [String: Any])
        let host = try #require(properties["hostOutputs"] as? [String: Any])
        #expect(host["minItems"] as? Int == 1 && host["maxItems"] as? Int == 1)
        let item = try #require(host["items"] as? [String: Any])
        #expect(item["additionalProperties"] as? Bool == false)
        #expect(Set(item["required"] as? [String] ?? []) == ["nativeReceipt", "automaticRetryAllowed"])
        let fields = try #require(item["properties"] as? [String: Any])
        let receipt = try #require(fields["nativeReceipt"] as? [String: Any])
        let originalBytes = try Self.canonical(output)
        let projectedBytes = try Self.canonical(receipt)
        #expect(originalBytes == projectedBytes)
        let retry = try #require(fields["automaticRetryAllowed"] as? [String: Any])
        #expect(retry["const"] as? Bool == false)
        let file = try #require(fields["file"] as? [String: Any])
        let artifact = try #require(fields["artifactReceipt"] as? [String: Any])
        let artifactProperties = try #require(artifact["properties"] as? [String: Any])
        let artifactFile = try #require(artifactProperties["file"] as? [String: Any])
        let fileBytes = try Self.canonical(file)
        let artifactFileBytes = try Self.canonical(artifactFile)
        #expect(fileBytes == artifactFileBytes)
        #expect(Set(artifact["required"] as? [String] ?? []) == ["file"])
    }

    @Test func projectionIsIdempotent() throws {
        let original = try Self.nativeDescriptor()
        let once = HanlinAppleCapabilityCatalog.speechSynthesisHostDescriptor(original)
        let twice = HanlinAppleCapabilityCatalog.speechSynthesisHostDescriptor(once)
        let first = try Self.canonical(Self.object(JSONEncoder().encode(once)))
        let second = try Self.canonical(Self.object(JSONEncoder().encode(twice)))
        #expect(first == second)
        #expect(once.limitations.count == original.limitations.count + 1)
    }

    @Test func nativeCodableFixtureKeepsExactReceiptAndOptionalPublication() throws {
        let fixture = try Self.fixtureBundle()
        let valid = try #require(fixture["valid"] as? [[String: Any]])
        #expect(valid.count == 5)
        for entry in valid {
            let payload = try #require(entry["payload"] as? [String: Any])
            let data = try Self.canonical(payload)
            let decoded = try HanlinAppleJSONValueTransport.decodedDTOData(
                HanlinSpeechSynthesisResult.self, from: data)
            let output = try #require(decoded.output)
            #expect(decoded.operation == .synthesize)
            #expect(output.frameCount == "9007199254740993")
            #expect(output.pcmByteCount == "9223372036854775807")
            #expect(output.byteCount == "1024")
            #expect(output.committed)
            if let outputs = payload["hostOutputs"] as? [[String: Any]] {
                let host = try #require(outputs.first)
                let receipt = try #require(host["nativeReceipt"] as? [String: Any])
                let native = try #require(payload["output"] as? [String: Any])
                let nativeBytes = try Self.canonical(native)
                let hostBytes = try Self.canonical(receipt)
                #expect(nativeBytes == hostBytes)
                #expect(host["automaticRetryAllowed"] as? Bool == false)
            }
        }
    }

    /// Executes the original Swift DTO encoder and projected family descriptor.
    /// The standards validator consumes these exact bytes; this test never
    /// creates audio, calls voice discovery, issues a file grant or registers a tool.
    @Test func exportNativeSchemasAndHostReceiptFixtures() throws {
        let bundle = try Self.fixtureBundle()
        let data = try Self.canonical(bundle)
        let restored = try Self.object(data)
        #expect((restored["valid"] as? [[String: Any]])?.count == 5)
        #expect((restored["invalid"] as? [[String: Any]])?.count == 15)
        let descriptors = HanlinAppleCapabilityCatalog.speechSynthesisOperations.map {
            HanlinAppleCapabilityCatalog.speechSynthesisHostDescriptor($0)
        }
        let generated = try HanlinAppleCapabilityCatalog.typeScriptDeclarations(for: descriptors)
        #expect(generated.contains("\"speechSynthesis.synthesize\""))
        #expect(generated.contains("\"hostOutputs\""))
        #expect(generated.contains("\"automaticRetryAllowed\""))
        let fixtures = try #require(bundle["valid"] as? [[String: Any]])
        let acceptance = try Self.typeScriptFixture(fixtures)
        #expect(acceptance.components(separatedBy: "@ts-expect-error").count - 1 == 10)
        guard let output = ProcessInfo.processInfo.environment["HANLIN_SPEECH_TRANSPORT_OUTPUT"] else { return }
        let directory = URL(fileURLWithPath: output, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: directory.appendingPathComponent("speech-host-schema-fixtures.json"))
        try generated.write(to: directory.appendingPathComponent("HanlinAppleCapabilities.d.ts"),
            atomically: true, encoding: .utf8)
        try acceptance.write(to: directory.appendingPathComponent("speech-host-acceptance.ts"),
            atomically: true, encoding: .utf8)
    }

    private static func typeScriptFixture(_ fixtures: [[String: Any]]) throws -> String {
        var lines = [
            "import type { HanlinAppleResult, HanlinAppleParameters } from './HanlinAppleCapabilities';",
            "type Result = HanlinAppleResult<'speechSynthesis.synthesize'>;",
            "type Parameters = HanlinAppleParameters<'speechSynthesis.synthesize'>;",
            "type HostOutput = NonNullable<Result['hostOutputs']>[number];",
            "type FileReference = NonNullable<HostOutput['file']>;"
        ]
        for (index, fixture) in fixtures.enumerated() {
            let payload = try #require(fixture["payload"] as? [String: Any])
            let literal = String(decoding: try canonical(payload), as: UTF8.self)
            lines.append("const valid\(index): Result = \(literal);")
        }
        lines += [
            "const retryProhibited: false = valid2.hostOutputs![0]!.automaticRetryAllowed;",
            "const exactNativeFrames: string = valid2.output.frameCount;",
            "const sameNativeType: typeof valid2.output = valid2.hostOutputs![0]!.nativeReceipt;",
            "// @ts-expect-error Native publication never permits automatic replay.",
            "const invalidRetry: HostOutput['automaticRetryAllowed'] = true;",
            "// @ts-expect-error An output receipt cannot omit its native result.",
            "const missingNativeReceipt: HostOutput = { automaticRetryAllowed: false };",
            "// @ts-expect-error Original exact native counts stay decimal strings.",
            "const binary64Frames: Result['output']['frameCount'] = 9007199254740993;",
            "// @ts-expect-error FileService bounded file bytes are numeric metadata.",
            "const invalidFileBytes: FileReference = { ...valid2.hostOutputs![0]!.file!, byteCount: '1024' };",
            "// @ts-expect-error The original scope union has no unscoped grant.",
            "const invalidScope: FileReference['scope'] = 'unscoped';",
            "// @ts-expect-error The original request operation remains exact.",
            "const invalidOperation: Parameters = { operation: 'send', text: 'fixture' };",
            "// @ts-expect-error Serialized caller authority is not a request field.",
            "const forgedAuthority: Parameters = { operation: 'synthesize', text: 'fixture', userGesture: true };",
            "// @ts-expect-error Optional original file metadata is absent, not null.",
            "const nullFile: HostOutput = { nativeReceipt: valid2.output, automaticRetryAllowed: false, file: null };",
            "// @ts-expect-error Synthesis keeps the original required output receipt.",
            "const missingOutput: Result = { operation: 'synthesize', voices: [], voice: valid2.voice };",
            "// @ts-expect-error Exact optional fields cannot be explicitly undefined.",
            "const undefinedFile: HostOutput = { nativeReceipt: valid2.output, automaticRetryAllowed: false, file: undefined };",
            "void [valid0, valid1, valid2, valid3, valid4, retryProhibited, exactNativeFrames, sameNativeType];",
            ""
        ]
        return lines.joined(separator: "\n")
    }

    private static func nativeDescriptor() throws -> HanlinAppleCapabilityDescriptor {
        try #require(HanlinAppleCapabilityCatalog.speechSynthesisOperations.first {
            $0.operationID == "speechSynthesis.synthesize"
        })
    }

    private static func schema(_ descriptor: HanlinAppleCapabilityDescriptor) throws -> [String: Any] {
        try object(Data(descriptor.responseSchemaJSON.utf8))
    }

    private static func object(_ data: Data) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private static func canonical(_ value: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
    }

    /// Typed structural fixture only. The extreme counts exercise exact string
    /// transport; they are not a claim that a corresponding audio file was made.
    private static func nativeResult(outputMode: HanlinMediaOutputMode) -> HanlinSpeechSynthesisResult {
        let format = HanlinSpeechSynthesisAudioFormat(sampleRate: 44_100, channelCount: 1,
            commonFormat: "pcmFloat32", interleaved: false, formatID: 1_819_304_813,
            formatFlags: 9, bitsPerChannel: 32, bytesPerFrame: 4)
        var result = HanlinSpeechSynthesisResult(operation: .synthesize)
        result.voice = .init(identifier: "schema-fixture-voice", language: "he-IL", name: "Schema fixture",
            quality: "default", qualityRawValue: 1, gender: "unspecified", genderRawValue: 0,
            isNoveltyVoice: false)
        result.output = .init(committed: true, outputMode: outputMode, container: .caf,
            contentType: "audio/x-caf", fileExtension: "caf", byteCount: "1024",
            sha256: String(repeating: "a", count: 64), frameCount: "9007199254740993",
            pcmByteCount: "9223372036854775807", durationSeconds: 0.1, format: format,
            inputPCMFormat: format, rate: 0.5, pitchMultiplier: 1, volume: 1, data: nil)
        return result
    }

    private static func fixtureBundle() throws -> [String: Any] {
        let descriptor = HanlinAppleCapabilityCatalog.speechSynthesisHostDescriptor(try nativeDescriptor())
        let fileResult = try object(HanlinAppleJSONValueTransport.encodedDTOData(nativeResult(outputMode: .file)))
        let inlineResult = try object(HanlinAppleJSONValueTransport.encodedDTOData(nativeResult(outputMode: .inline)))
        let receipt = try #require(fileResult["output"] as? [String: Any])
        let file: [String: Any] = ["virtualPath": "AppleOutputs/schema-fixture/speech.caf", "area": "documents",
            "scope": "app", "ownerID": "schema-fixture", "fileName": "speech.caf",
            "mimeType": "audio/x-caf", "byteCount": 1024, "sha256": String(repeating: "a", count: 64)]
        let host: [String: Any] = ["nativeReceipt": receipt, "file": file, "automaticRetryAllowed": false]
        func envelope(_ output: [String: Any]) -> [String: Any] {
            var result = fileResult; result["hostOutputs"] = [output]; return result
        }
        var unindexed = host
        unindexed["registrationError"] = "Fixture indexing failure after native commit."
        unindexed["artifactReceipt"] = ["file": file, "registrationError": "Fixture indexing failure.",
                                       "publicationDurable": false]
        let unpublished: [String: Any] = ["nativeReceipt": receipt, "automaticRetryAllowed": false,
            "registrationError": "Fixture access revocation after native commit."]
        let valid: [[String: Any]] = [
            ["label": "native_inline", "payload": inlineResult],
            ["label": "native_file", "payload": fileResult],
            ["label": "host_published_file", "payload": envelope(host)],
            ["label": "host_indexing_failed", "payload": envelope(unindexed)],
            ["label": "host_publication_unavailable", "payload": envelope(unpublished)]
        ]
        var invalid: [[String: Any]] = []
        func reject(_ label: String, _ payload: [String: Any]) {
            invalid.append(["label": label, "payload": payload])
        }
        var payload = envelope(host); payload.removeValue(forKey: "output")
        reject("missing_native_output", payload)
        for key in ["nativeReceipt", "automaticRetryAllowed"] {
            var output = host; output.removeValue(forKey: key)
            reject("missing_" + key, envelope(output))
        }
        var output = host; output["automaticRetryAllowed"] = true
        reject("automatic_retry", envelope(output))
        output = host; output["nativeReceipt"] = []
        reject("wrong_receipt_type", envelope(output))
        var brokenReceipt = receipt; brokenReceipt.removeValue(forKey: "frameCount")
        output = host; output["nativeReceipt"] = brokenReceipt
        reject("incomplete_native_receipt", envelope(output))
        output = host; output["filesystemPath"] = "/not-authority"
        reject("unknown_host_output_field", envelope(output))
        for (label, key, value) in [("bad_hash", "sha256", "invalid" as Any),
                                   ("empty_file", "byteCount", 0 as Any),
                                   ("wrong_area", "area", "temporary" as Any),
                                   ("unknown_scope", "scope", "unscoped" as Any)] {
            var brokenFile = file; brokenFile[key] = value
            output = host; output["file"] = brokenFile
            reject(label, envelope(output))
        }
        output = host; output["artifactReceipt"] = ["registrationError": "file absent"]
        reject("artifact_without_file", envelope(output))
        output = host; output["file"] = NSNull()
        reject("null_optional_file", envelope(output))
        payload = fileResult; payload["hostOutputs"] = []
        reject("empty_host_outputs", payload)
        payload = fileResult; payload["hostOutputs"] = [host, host]
        reject("multiple_host_outputs", payload)
        return ["operationID": descriptor.operationID, "responseSchema": try schema(descriptor),
                "requestSchema": try object(Data(descriptor.requestSchemaJSON.utf8)),
                "valid": valid, "invalid": invalid,
                "scope": "Original native DTO encoding and direct family Host schema projection; no global registration, audio synthesis, file grant, App execution or UI claim."]
    }
}
