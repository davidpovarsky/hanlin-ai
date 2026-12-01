import Foundation
import Testing
import HanlinPlatformContracts
import HanlinScriptDeviceServices
@testable import AI_Hanlin

@Suite("Natural Language through original native tool and broker")
@MainActor
struct HanlinAppleNaturalLanguageToolTests {
    @Test func catalogAndToolUseEverySharedNativeOperation() async throws {
        let json = try await HanlinSystemServicesBroker().invokeApple(
            operation: "apple.catalog", payloadJSON: #"{"family":"natural_language"}"#,
            context: .forAgent(isFreeCode: true))
        let entries = try JSONDecoder().decode([HanlinAppleCapabilityDescriptor].self,
            from: Data(json.utf8))
        #expect(Set(entries.map(\.operationID)) == Set(HanlinNaturalLanguageOperation.allCases.map {
            "natural_language." + $0.rawValue
        }))
        #expect(entries.allSatisfy { $0.toolIDs == ["apple_natural_language"] &&
            $0.exposure["agentFreeCode"] == "exposed" && $0.exposure["expo"] == "exposed" &&
            $0.exposure["nativescript"] == "exposed" })
    }

    @Test func actualLanguageResponseFlowsThroughTheExistingTool() async throws {
        let result = await AppleNativeTool(kind: .naturalLanguage).execute(argumentsJSON:
            #"{"operationID":"natural_language.detect_language","parameters":{"text":"This is a complete English sentence written to test the native language recognition service on the device.","maximumCount":3}}"#,
            context: .init(localeIdentifier: "en"))
        #expect(result.outcome == .succeeded, "\(result.modelText)")
        let native = try JSONDecoder().decode(HanlinNaturalLanguageResult.self,
            from: Data(result.modelText.utf8))
        #expect(native.dominantLanguage == "en")
        #expect(result.uiBlocks.first?.children.isEmpty == false)
        #expect(result.isStoreEligible && result.fullResultMIMEType == "application/json")
    }

    @Test func actualTokenRangesRenderWithTheOriginalCardComponents() async throws {
        let result = await AppleNativeTool(kind: .naturalLanguage).execute(argumentsJSON:
            #"{"operationID":"natural_language.tokenize","parameters":{"text":"שלום עולם. Hello world!","unit":"word"}}"#,
            context: .init(localeIdentifier: "he"))
        #expect(result.outcome == .succeeded, "\(result.modelText)")
        let native = try JSONDecoder().decode(HanlinNaturalLanguageResult.self,
            from: Data(result.modelText.utf8))
        let items = result.uiBlocks.flatMap(\.children).flatMap(\.items)
        #expect(items.contains { $0.title == "שלום" })
        #expect(items.count == native.tokens?.count)
    }

    @Test func mismatchedOrNullOperationParametersFailWithoutInventedResults() async {
        for json in [
            #"{"operationID":"natural_language.tokenize","parameters":{"operation":"detect_language","text":"Hello"}}"#,
            #"{"operationID":"natural_language.tokenize","parameters":{"text":"Hello","unit":null}}"#,
            #"{"operationID":"natural_language.token_range","parameters":{"text":"🌍","indexUTF16":1}}"#
        ] {
            let result = await AppleNativeTool(kind: .naturalLanguage).execute(
                argumentsJSON: json, context: .init(localeIdentifier: "en"))
            #expect(result.isError)
            #expect(result.fullResultPayload == nil)
        }
    }
}
