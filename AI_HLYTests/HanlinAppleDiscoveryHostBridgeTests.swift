import Foundation
import Testing
import HanlinPlatformContracts
import HanlinScriptDeviceServices
#if canImport(AI_Hanlin)
import MusicKit
import HanlinHostContracts
@testable import AI_Hanlin
#endif

@Suite("Apple discovery original input and composer boundary")
struct HanlinAppleDiscoveryInputContractTests {
    private func parameters(_ json: String) throws -> HanlinObject<HanlinJSONValue> {
        guard case .object(let value) = try HanlinJSONValue.decodeCanonicalJSON(Data(json.utf8), limits: .unbounded) else {
            throw HanlinContractError.invalidSchema(reason: "Test parameters must be an object.")
        }
        return value
    }

    @Test(arguments: ["shazam.generate_signature", "music_understanding.analyze"])
    func typedAudioUsesTheOriginalIssuedHandle(_ operation: String) throws {
        let input = operation.hasPrefix("music_understanding.")
            ? try parameters(#"{"analyses":["loudness","rhythm"]}"#) : [:]
        let handles = try HanlinAppleDiscoveryInputs.validateAppleAudioAnalysisInputs(
            operationID: operation, parameters: input, attachment: .string("issued-audio"))
        #expect(handles == ["issued-audio"])
        // Validation is metadata-only: a handle is not a URL and is not opened here.
    }

    @Test(arguments: [
        #"{"operationID":"shazam.signature_info","parameters":{"signatureBase64":"AQID"}}"#,
        #"{"operationID":"shazam.generate_signature","parameters":{"audioBase64":"AQID"}}"#,
        #"{"operationID":"shazam.generate_signature","parameters":{"operation":"match_audio"}}"#,
        #"{"operationID":"shazam.match_audio","parameters":{"catalog":"shazam","timeoutSeconds":0}}"#,
        #"{"operationID":"music_understanding.capabilities","parameters":{}}"#,
        #"{"operationID":"music_understanding.analyze","parameters":{"analyses":[]}}"#,
        #"{"operationID":"music_understanding.analyze","parameters":{"analyses":["key","key"]}}"#,
        #"{"operationID":"music_understanding.analyze","parameters":{"analyses":["key"],"fileURL":"/unissued.wav"}}"#
    ])
    func invalidAudioContractsAreRejectedBeforeLeasing(_ json: String) throws {
        let envelope = try parameters(json)
        guard case .string(let operation)? = envelope["operationID"],
              case .object(let values)? = envelope["parameters"] else { Issue.record("Invalid fixture"); return }
        #expect(throws: (any Error).self) {
            _ = try HanlinAppleDiscoveryInputs.validateAppleAudioAnalysisInputs(
                operationID: operation, parameters: values, attachment: .string("issued-audio"))
        }
    }

    @Test(arguments: [
        #"{}"#,
        #"{"sourceIdentifier":" "}"#,
        #"{"sourceIdentifier":"source","videoBase64":"AQID"}"#,
        #"{"sourceIdentifier":"source","operation":"highlights"}"#,
        #"{"sourceIdentifier":"source","fileURL":"/unissued.mov"}"#
    ])
    func videoCorrelationDoesNotGrantAResource(_ json: String) throws {
        #expect(throws: (any Error).self) {
            _ = try HanlinAppleDiscoveryInputs.validateAppleVideoAnalysisInputs(
                operationID: "media_intelligence.key_frame", parameters: parameters(json),
                attachment: .string("issued-video"))
        }
    }

    @Test func videoAndImageContractsPreserveTheIssuedOrdering() throws {
        #expect(try HanlinAppleDiscoveryInputs.validateAppleVideoAnalysisInputs(
            operationID: "media_intelligence.highlights",
            parameters: parameters(#"{"sourceIdentifier":"correlation-only"}"#),
            attachment: .string("issued-video")) == ["issued-video"])
        let image = try parameters(#"{"edits":[{"kind":"composite","rect":{"x":0,"y":0,"width":2,"height":2},"overlayInputIndex":1},{"kind":"composite","rect":{"x":1,"y":1,"width":2,"height":2},"overlayInputIndex":0}]}"#)
        #expect(try HanlinAppleDiscoveryInputs.validateImageEditingInputs(
            operationID: "image.render", parameters: image, primary: .string("primary"),
            overlays: .array([.string("overlay-0"), .string("overlay-1")])) == ["primary", "overlay-0", "overlay-1"])
        #expect(try HanlinAppleDiscoveryInputs.validateImageEditingInputs(
            operationID: "image.capabilities", parameters: [:], primary: nil, overlays: nil).isEmpty)
    }

    @Test(arguments: [
        #"{"edits":[{"kind":"rotate","degrees":90}]}"#,
        #"{"edits":[{"kind":"composite","rect":{"x":0,"y":0,"width":2,"height":2},"overlayInputIndex":2}]}"#,
        #"{"imageBase64":"AQID","edits":[{"kind":"rotate","degrees":90}]}"#,
        #"{"edits":[{"kind":"flip","horizontal":false,"vertical":false}]}"#
    ])
    func unusedOrAmbiguousImageInputsFailClosed(_ json: String) throws {
        #expect(throws: (any Error).self) {
            _ = try HanlinAppleDiscoveryInputs.validateImageEditingInputs(
                operationID: "image.render", parameters: parameters(json), primary: .string("primary"),
                overlays: .array([.string("overlay-0")]))
        }
    }

    @Test func originalComposerDefinitionsKeepModelDefaultsAndTypedSelections() throws {
        let configurations = [
            HanlinAppleDiscoveryInputs.musicDiscoveryComposer(),
            HanlinAppleDiscoveryInputs.shazamDiscoveryComposer(),
            HanlinAppleDiscoveryInputs.musicUnderstandingComposer(),
            HanlinAppleDiscoveryInputs.imageEditingComposer()
        ]
        for configuration in configurations {
            try configuration.validateDefinition()
            #expect(configuration.validationIssues(for: configuration.defaultValues).isEmpty)
        }
        let analyses = HanlinAppleDiscoveryInputs.musicUnderstandingComposer()
        #expect(analyses.defaultValues == .object([:]))
        #expect(analyses.validationIssues(for: .object(["analyses": .array([.string("key"), .string("rhythm")])])).isEmpty)
        #expect(!analyses.validationIssues(for: .object(["analyses": .array([.string("key"), .string("key")])])).isEmpty)
        #expect(!analyses.validationIssues(for: .object(["analyses": .array([.string("invented-analysis")])])).isEmpty)
        let localized = HanlinAppleDiscoveryInputs.musicUnderstandingComposer(localize: { "he:" + $0 })
        #expect(localized.panels.flatMap(\.fields).flatMap(\.options).allSatisfy { $0.title.hasPrefix("he:") })
    }

    @Test func composerOverridesPreserveFalseZeroAndUnrelatedNativeFields() throws {
        var music = try parameters(#"{"kind":"song","offset":8,"downloadedOnly":true}"#)
        try HanlinAppleDiscoveryInputs.applyAppleDiscoveryComposer(family: .music,
            configuration: ["offset": .integer(0), "downloadedOnly": .bool(false)],
            operationID: "music.library_items", parameters: &music)
        #expect(music["offset"] == .integer(0) && music["downloadedOnly"] == .bool(false))
        #expect(music["kind"] == .string("song"))
        var image = try parameters(#"{"edits":[{"kind":"rotate","degrees":90}],"encoding":{"typeIdentifier":"public.png","colorSpace":"sRGB"},"metadata":{"artist":"מקור","preserveSource":true}}"#)
        try HanlinAppleDiscoveryInputs.applyAppleDiscoveryComposer(family: .imageEditing,
            configuration: ["typeIdentifier": .string("model"), "compressionQuality": .number(0),
                "preserveSource": .bool(false), "removeLocation": .bool(true)],
            operationID: "image.render", parameters: &image)
        guard case .object(let encoding)? = image["encoding"], case .object(let metadata)? = image["metadata"] else {
            Issue.record("Native nested objects were lost"); return
        }
        #expect(encoding["typeIdentifier"] == .string("public.png"))
        #expect(encoding["colorSpace"] == .string("sRGB") && encoding["compressionQuality"] == .number(0))
        #expect(metadata["artist"] == .string("מקור") && metadata["preserveSource"] == .bool(false))
        #expect(metadata["removeLocation"] == .bool(true))
    }

    @Test func configurationNeverAddsIrrelevantNativeRequestFields() throws {
        var music: HanlinObject<HanlinJSONValue> = [:]
        try HanlinAppleDiscoveryInputs.applyAppleDiscoveryComposer(family: .music,
            configuration: ["term": .string("query"), "offset": .integer(0)],
            operationID: "music.authorization_status", parameters: &music)
        #expect(music.isEmpty)
        var image: HanlinObject<HanlinJSONValue> = [:]
        try HanlinAppleDiscoveryInputs.applyAppleDiscoveryComposer(family: .imageEditing,
            configuration: ["compressionQuality": .number(0), "removeLocation": .bool(true)],
            operationID: "image.capabilities", parameters: &image)
        #expect(image.isEmpty)
        var analysis: HanlinObject<HanlinJSONValue> = ["analyses": .array([.string("loudness")])]
        try HanlinAppleDiscoveryInputs.applyAppleDiscoveryComposer(family: .musicUnderstanding,
            configuration: [:], operationID: "music_understanding.analyze", parameters: &analysis)
        #expect(analysis["analyses"] == .array([.string("loudness")]))
        try HanlinAppleDiscoveryInputs.applyAppleDiscoveryComposer(family: .musicUnderstanding,
            configuration: ["analyses": .array([.string("key"), .string("pace")])],
            operationID: "music_understanding.analyze", parameters: &analysis)
        #expect(analysis["analyses"] == .array([.string("key"), .string("pace")]))
        #expect(throws: (any Error).self) {
            try HanlinAppleDiscoveryInputs.applyAppleDiscoveryComposer(family: .music,
                configuration: [:], operationID: "image.render", parameters: &image)
        }
    }
}

#if canImport(AI_Hanlin)
private actor AppleDiscoveryAttachmentProbe {
    var reads = 0
    func read() -> Data { reads += 1; return Data([1, 2, 3]) }
}

@Suite("Original Apple discovery Host and builtin integration", .serialized)
@MainActor
struct HanlinAppleDiscoveryHostBridgeTests {
    private func originalContext() throws -> HanlinHostCallContext {
        let session = HanlinHostSession(conversationID: UUID(), context: .init(
            namespace: try .init(app: "apple-discovery-tests", account: UUID().uuidString,
                workspace: "native", space: UUID().uuidString), sceneID: UUID(), generation: UUID()))
        return .forAgent(session: session, profileID: nil, temporary: true)
    }

    @Test func passiveCatalogAndStatusUseTheOriginalAuthorization() async throws {
        let before = MusicAuthorization.currentStatus
        let broker = HanlinSystemServicesBroker()
        let context = try originalContext()
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        for (family, tool) in [("music", "apple_music"), ("shazam", "apple_shazam"),
                               ("music_understanding", "apple_music_understanding"),
                               ("media_intelligence", "apple_media_intelligence"), ("image", "apple_image")] {
            let query = String(decoding: try JSONEncoder().encode(HanlinAppleCapabilityQuery(family: family, consumer: "agent")), as: UTF8.self)
            let json = try await broker.invokeApple(operation: "apple.catalog", payloadJSON: query, context: context)
            let entries = try decoder.decode([HanlinAppleCapabilityDescriptor].self, from: Data(json.utf8))
            #expect(!entries.isEmpty)
            #expect(entries.allSatisfy { $0.toolIDs == [tool] && $0.exposure["builtinTool"] == "exposed" })
        }
        let json = try await broker.executeApple(operationID: "music.authorization_status", context: context)
        let status = try decoder.decode(HanlinMusicResult.self, from: Data(json.utf8))
        #expect(status.operation == .authorizationStatus && status.authorizationStatus != nil)
        #expect(MusicAuthorization.currentStatus == before)
        await #expect(throws: (any Error).self) {
            _ = try await broker.executeApple(operationID: "music.request_authorization", context: context)
        }
        #expect(MusicAuthorization.currentStatus == before)
    }

    @Test func invalidNativeToolInputDoesNotReadAnyAttachment() async throws {
        let probe = AppleDiscoveryAttachmentProbe()
        let context = NativeToolExecutionContext(localeIdentifier: "he", chatID: UUID().uuidString,
            requestID: UUID().uuidString, attachmentResolver: { _ in await probe.read() })
        for (kind, json): (AppleNativeTool.Kind, String) in [
            (.shazam, #"{"operationID":"shazam.generate_signature","parameters":{"audioBase64":"AQID"},"audioAttachment":"issued"}"#),
            (.shazam, #"{"operationID":"shazam.signature_info","parameters":{"signatureBase64":"AQID"},"audioAttachment":"issued"}"#),
            (.musicUnderstanding, #"{"operationID":"music_understanding.analyze","parameters":{"analyses":[]},"audioAttachment":"issued"}"#),
            (.mediaIntelligence, #"{"operationID":"media_intelligence.key_frame","videoAttachment":"issued"}"#),
            (.imageEditing, #"{"operationID":"image.capabilities","imageAttachment":"issued"}"#),
            (.imageEditing, #"{"operationID":"image.render","parameters":{"edits":[{"kind":"rotate","degrees":90}]},"imageAttachment":"issued","overlayImageAttachments":["unused"]}"#)
        ] {
            #expect(await AppleNativeTool(kind: kind).execute(argumentsJSON: json, context: context).isError)
        }
        #expect(await probe.reads == 0)
    }

    @Test func brokerRejectsWrongRevisionResourcesAndCallerCapability() async throws {
        let broker = HanlinSystemServicesBroker()
        let context = try originalContext()
        await #expect(throws: (any Error).self) {
            _ = try await broker.executeApple(operationID: "image.capabilities", schemaRevision: 999, context: context)
        }
        await #expect(throws: (any Error).self) {
            _ = try await broker.executeApple(operationID: "music.authorization_status", context: context, inputs: [.data(Data([1, 2, 3]))])
        }
        let app = try HanlinAppID(validating: "native-discovery-denial")
        let restricted = HanlinHostCallContext.forMiniApp(appID: app, origin: .nativeModule,
            capabilities: [], canPresentUI: false)
        await #expect(throws: (any Error).self) {
            _ = try await broker.executeApple(operationID: "image.capabilities", context: restricted)
        }
    }
}
#endif
