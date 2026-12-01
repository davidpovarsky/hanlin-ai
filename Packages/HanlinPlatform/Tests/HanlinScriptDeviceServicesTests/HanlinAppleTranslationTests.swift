import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(Translation) && (os(iOS) || os(macOS))
@preconcurrency import Translation
#endif

struct HanlinAppleTranslationTests {
    @Test(arguments: [
        #"{"operation":"translate_text","sourceLanguage":"en","text":"Hello","mode":null}"#,
        #"{"operation":"translate_text","sourceLanguage":"en","text":"Hello","mode":"unknown"}"#,
        #"{"operation":"translate_text","text":"Hello"}"#,
        #"{"operation":"translate_text","sourceLanguage":"en","text":""}"#,
        #"{"operation":"translate_text","sourceLanguage":"en US","text":"Hello"}"#,
        #"{"operation":"translate_text","sourceLanguage":"en","text":"Hello","spans":null}"#,
        #"{"operation":"translate_text","sourceLanguage":"en","text":"Hello","spans":[{"utf16Location":0,"utf16Length":5,"skipsTranslation":null}]}"#,
        #"{"operation":"translate_text","sourceLanguage":"en","text":"Hello","spans":[{"utf16Location":0,"utf16Length":5,"skipsTranslation":true,"extra":1}]}"#,
        #"{"operation":"translate_text","sourceLanguage":"en","text":"Hello","spans":[{"utf16Location":0,"utf16Length":5,"inlineIntents":["code","code"]}]}"#,
        #"{"operation":"translate_text","sourceLanguage":"en","text":"🙂","spans":[{"utf16Location":0,"utf16Length":1,"skipsTranslation":true}]}"#,
        #"{"operation":"translate_text","sourceLanguage":"en","text":"🙂","spans":[{"utf16Location":1,"utf16Length":1,"skipsTranslation":true}]}"#,
        #"{"operation":"translate_text","sourceLanguage":"en","text":"Hello","spans":[{"utf16Location":9223372036854775807,"utf16Length":1,"skipsTranslation":true}]}"#,
        #"{"operation":"translate_text","sourceLanguage":"en","text":"Hello","spans":[{"utf16Location":0,"utf16Length":0,"skipsTranslation":true}]}"#,
        #"{"operation":"translate_text","sourceLanguage":"en","text":"Hello","spans":[{"utf16Location":0,"utf16Length":1}]}"#,
        #"{"operation":"translate_text","sourceLanguage":"en","text":"Hello","spans":[{"utf16Location":0,"utf16Length":1,"link":""}]}"#,
        #"{"operation":"translate_text","sourceLanguage":"en","text":"Hello","items":[]}"#,
        #"{"operation":"translate_batch","sourceLanguage":"en","items":[]}"#,
        #"{"operation":"translate_batch","sourceLanguage":"en","items":[{"text":"Hello","extra":true}]}"#,
        #"{"operation":"translate_batch","sourceLanguage":"en","items":[{"text":"Hello","clientIdentifier":null}]}"#,
        #"{"operation":"prepare_languages","mode":"installed","sourceLanguage":"en"}"#,
        #"{"operation":"language_pair_status","targetLanguage":"es"}"#,
        #"{"operation":"supported_languages","sourceLanguage":"en"}"#,
        #"{"operation":"text_language_status","text":"Hello","sourceLanguage":"en"}"#,
        #"{"operation":"translate_text","sourceLanguage":"en","text":"Hello","preferredStrategy":"cloud"}"#
    ])
    func rejectsInvalidRequestsBeforeNativeSideEffects(_ json: String) {
        #expect(throws: (any Error).self) { try HanlinTranslationRequest.decode(json) }
    }

    @Test
    func utf16SpansPreserveEmojiAndMixedRTLWithoutScalarTruncation() throws {
        let text = "A🙂שלום e\u{301}"
        let emoji = HanlinAppleTranslationSpan(utf16Location: 1, utf16Length: 2, skipsTranslation: true)
        let emojiRange = try emoji.range(in: text)
        #expect(String(text[emojiRange]) == "🙂")
        let hebrew = HanlinAppleTranslationSpan(utf16Location: 3, utf16Length: 4, inlineIntents: [.stronglyEmphasized])
        let hebrewRange = try hebrew.range(in: text)
        #expect(String(text[hebrewRange]) == "שלום")
        let combining = HanlinAppleTranslationSpan(utf16Location: 9, utf16Length: 1, skipsTranslation: true)
        let combiningRange = try combining.range(in: text)
        #expect(String(text[combiningRange]) == "\u{301}")
    }

    @Test
    func callerBatchSizeAndIdentifiersHaveNoArtificialQuota() throws {
        var request = HanlinTranslationRequest(operation: .translateBatch)
        request.sourceLanguage = "en"; request.targetLanguage = "es"
        request.items = (0..<4097).map { .init(text: "Hello \($0)", clientIdentifier: "same-caller-id") }
        try request.validate()
        let decoded = try HanlinTranslationRequest.decode(String(decoding: JSONEncoder().encode(request), as: UTF8.self))
        #expect(decoded.items?.count == 4097)
        #expect(decoded.items?.last?.clientIdentifier == "same-caller-id")
        let interactive = try HanlinTranslationRequest.decode(#"{"operation":"translate_text","mode":"interactive","text":"Hello"}"#)
        #expect(interactive.sourceLanguage == nil)
        #expect(interactive.effectiveMode == .interactive)
    }

    @Test
    func catalogSchemasDescribeEveryImplementedOperationAndExactResultKeys() throws {
        let records = HanlinAppleCapabilityCatalog.search(.init(family: "translation"))
        #expect(Set(records.map(\.operationID)) == Set(HanlinTranslationOperation.allCases.map { "translation." + $0.rawValue }))
        for operation in HanlinTranslationOperation.allCases {
            let descriptor = try #require(records.first { $0.operationID == "translation." + operation.rawValue })
            let requestObject = try JSONSerialization.jsonObject(with: Data(descriptor.requestSchemaJSON.utf8))
            let request = try #require(requestObject as? [String: Any])
            let properties = try #require(request["properties"] as? [String: Any])
            #expect(Set(properties.keys) == operation.requestKeys)
            let responseObject = try JSONSerialization.jsonObject(with: Data(descriptor.responseSchemaJSON.utf8))
            let response = try #require(responseObject as? [String: Any])
            let responseProperties = try #require(response["properties"] as? [String: Any])
            let value = HanlinTranslationResult(operation: operation)
            let encodedObject = try JSONSerialization.jsonObject(with: JSONEncoder().encode(value))
            let encoded = try #require(encodedObject as? [String: Any])
            #expect(Set(encoded.keys).isSubset(of: Set(responseProperties.keys)))
            #expect(encoded["completionStatus"] as? String == "completed")
            #expect(descriptor.exposure["swift"] == "exposed")
            #expect(descriptor.exposure["builtinTool"] == "notExposed")
            #expect(descriptor.verification["simulator"] == "NOT_RUN")
        }
    }

    #if canImport(Translation) && (os(iOS) || os(macOS))
    @Test @MainActor
    func nativeAvailabilityMatchesAppleWithoutInstallingModels() async throws {
        let native = LanguageAvailability()
        let nativeLanguages = await native.supportedLanguages.map(\.minimalIdentifier)
        let response = try await HanlinAppleTranslationService().execute(.init(operation: .supportedLanguages))
        #expect(Set(response.supportedLanguages?.map(\.identifier) ?? []) == Set(nativeLanguages))
        var pair = HanlinTranslationRequest(operation: .languagePairStatus)
        pair.sourceLanguage = "en"; pair.targetLanguage = "es"
        let expected = await native.status(from: .init(identifier: "en"), to: .init(identifier: "es"))
        let actual = try await HanlinAppleTranslationService().execute(pair)
        let expectedName: String
        switch expected { case .installed: expectedName = "installed"; case .supported: expectedName = "supported"; case .unsupported: expectedName = "unsupported"; @unknown default: expectedName = "unknown" }
        #expect(actual.languageAvailability == expectedName)
        #expect(actual.responses.isEmpty)
    }

    @Test @MainActor
    func nativeInteractiveConfigurationPreservesSourceTargetAndStrategy() throws {
        var request = HanlinTranslationRequest(operation: .prepareLanguages)
        request.sourceLanguage = "en"; request.targetLanguage = "es"
        let configuration = try HanlinAppleTranslationService.interactiveConfiguration(for: request)
        #expect(configuration.source?.languageCode?.identifier == "en")
        #expect(configuration.target?.languageCode?.identifier == "es")
        if #available(iOS 26.4, macOS 26.4, *) {
            request.preferredStrategy = .highFidelity
            let preferred = try HanlinAppleTranslationService.interactiveConfiguration(for: request)
            #expect(preferred.preferredStrategy == .highFidelity)
        }
    }

    @Test @MainActor
    func interactiveOperationRequiresAnActualDownloadCapableSession() async {
        var request = HanlinTranslationRequest(operation: .prepareLanguages)
        request.sourceLanguage = "en"; request.targetLanguage = "es"
        await #expect(throws: HanlinAppleTranslationError.self) {
            try await HanlinAppleTranslationService().execute(request)
        }
        let installed = TranslationSession(installedSource: .init(identifier: "en"), target: .init(identifier: "es"))
        #expect(installed.canRequestDownloads == false)
        await #expect(throws: HanlinAppleTranslationError.self) {
            try await HanlinAppleTranslationService().execute(request, session: installed)
        }
    }

    @Test @MainActor
    func nativeAttributedRunsKeepOverlappingStylesLinksAndSkipFlags() throws {
        guard #available(iOS 26.4, macOS 26.4, *) else {
            Issue.record("Native formatted-translation fixture requires OS26.4 or later; formatting was not exercised.")
            return
        }
        let input = HanlinAppleTranslationInput(text: "Hi 🙂 שלום Hanlin", spans: [
            .init(utf16Location: 0, utf16Length: 5, inlineIntents: [.stronglyEmphasized]),
            .init(utf16Location: 3, utf16Length: 2, inlineIntents: [.emphasized], skipsTranslation: true),
            .init(utf16Location: 6, utf16Length: 4, link: "https://example.invalid/שלום"),
            .init(utf16Location: 11, utf16Length: 6, inlineIntents: [.code], skipsTranslation: true)
        ])
        let attributed = try HanlinAppleTranslationService.makeAttributedText(input)
        let spans = HanlinAppleTranslationService.spanValues(attributed)
        #expect(spans.contains { $0.utf16Location == 3 && $0.utf16Length == 2 &&
            Set($0.inlineIntents ?? []) == Set([.stronglyEmphasized, .emphasized]) && $0.skipsTranslation == true })
        #expect(spans.contains { $0.utf16Location == 6 && $0.utf16Length == 4 && $0.link != nil })
        let rebuilt = try HanlinAppleTranslationService.makeAttributedText(.init(text: input.text, spans: spans))
        #expect(rebuilt == attributed)
        // A DTO mapping test using a native response value, not a model execution.
        let native = TranslationSession.Response(sourceLanguage: .init(identifier: "en"), targetLanguage: .init(identifier: "es"),
            sourceAttributedText: attributed, targetAttributedText: attributed, clientIdentifier: "0")
        let mapped = HanlinAppleTranslationService.responseValue(native, input: .init(text: input.text, clientIdentifier: "caller-identity"), index: 8)
        #expect(mapped.requestIndex == 8 && mapped.clientIdentifier == "caller-identity")
        #expect(mapped.sourceSpans == spans && mapped.targetSpans == spans)
    }

    @Test @MainActor
    func preCancelledInvocationDoesNotPrepareOrTranslate() async {
        let task = Task {
            try Task.checkCancellation()
            var request = HanlinTranslationRequest(operation: .translateText)
            request.mode = .interactive; request.text = "Hello"
            return try await HanlinAppleTranslationService().execute(request)
        }
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
    }
    #endif
}
