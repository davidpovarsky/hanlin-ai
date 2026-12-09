import CoreFoundation
import Foundation
import Testing
@testable import HanlinChatCore

struct HanlinJSONBOMStringPreservationTests {
    enum StringForm: String, CaseIterable, Sendable {
        case rawUTF8
        case escapedJSON
    }

    enum AnthropicDelta: String, CaseIterable, Sendable {
        case text = "text_delta"
        case thinking = "thinking_delta"
        case toolArguments = "input_json_delta"
    }

    enum Provider: String, CaseIterable, Sendable {
        case openAI = "OpenAI"
        case anthropic = "Anthropic"
        case gemini = "Gemini"
    }

    enum Escaping: String, CaseIterable, Sendable {
        case quote
        case backslashRuns
    }

    enum InvalidPayload: String, CaseIterable, Sendable {
        case truncatedString
        case unescapedControl
        case rootArray
        case rootNumber
    }

    private static let content = "\u{FEFF}inside\u{FEFF}text"
    private static let contentBytes: [UInt8] = [239, 187, 191, 105, 110, 115, 105, 100, 101,
                                                239, 187, 191, 116, 101, 120, 116]

    @Test(arguments: StringForm.allCases)
    func openAIContentReasoningAndRefusalPreserveUTF8(_ form: StringForm) throws {
        let value = Self.quotedContent(form)
        let payload = "{\"choices\":[{\"delta\":{\"content\":\(value),\"reasoning_content\":\(value),\"refusal\":\(value)}}]}"
        let parser = HanlinChatStreamParser()
        let event = try #require(parser.parse(line: "data: " + payload))
        let content = try #require(event.content)
        let reasoning = try #require(event.reasoning)
        let refusal = try #require(event.refusal)
        #expect(Array(content.utf8) == Self.contentBytes)
        #expect(Array(reasoning.utf8) == Self.contentBytes)
        #expect(Array(refusal.utf8) == Self.contentBytes)
        #expect(event.finishReason == nil)
        #expect(!event.isDone)
    }

    @Test(arguments: AnthropicDelta.allCases)
    func anthropicDeltasPreserveUTF8(_ kind: AnthropicDelta) throws {
        let parser = HanlinChatStreamParser(apiType: "Anthropic")
        let value = Self.quotedContent(.escapedJSON)
        if kind == .toolArguments {
            let start = "{\"type\":\"content_block_start\",\"index\":0,\"content_block\":{\"type\":\"tool_use\",\"id\":\(value),\"name\":\(value)}}"
            let event = try #require(parser.parse(line: "data: " + start))
            let call = try #require(event.toolCalls?.first)
            let identifier = try #require(call["id"] as? String)
            let function = try #require(call["function"] as? [String: Any])
            let name = try #require(function["name"] as? String)
            #expect(Array(identifier.utf8) == Self.contentBytes)
            #expect(Array(name.utf8) == Self.contentBytes)
        }
        let field = kind == .text ? "text" : kind == .thinking ? "thinking" : "partial_json"
        let payload = "{\"type\":\"content_block_delta\",\"index\":0,\"delta\":{\"type\":\"\(kind.rawValue)\",\"\(field)\":\(value)}}"
        let event = try #require(parser.parse(line: "data: " + payload))
        switch kind {
        case .text:
            let text = try #require(event.content)
            #expect(Array(text.utf8) == Self.contentBytes)
        case .thinking:
            let text = try #require(event.reasoning)
            #expect(Array(text.utf8) == Self.contentBytes)
        case .toolArguments:
            let call = try #require(event.toolCalls?.first)
            let function = try #require(call["function"] as? [String: Any])
            let arguments = try #require(function["arguments"] as? String)
            #expect(Array(arguments.utf8) == Self.contentBytes)
        }
        #expect(!event.isDone)
    }

    @Test
    func geminiPartsAndFunctionArgumentsPreserveUTF8() throws {
        let value = Self.quotedContent(.rawUTF8)
        let payload = "{\"candidates\":[{\"content\":{\"parts\":[{\"text\":\(value)},{\"text\":\(value),\"thought\":true},{\"functionCall\":{\"name\":\(value),\"args\":{\"value\":\(value),\"number\":9007199254740993,\"flag\":true,\"nilValue\":null,\"array\":[\(value)]}}}]}}]}"
        let event = try #require(HanlinChatStreamParser(apiType: "Gemini").parse(line: "data: " + payload))
        let content = try #require(event.content)
        let reasoning = try #require(event.reasoning)
        #expect(Array(content.utf8) == Self.contentBytes)
        #expect(Array(reasoning.utf8) == Self.contentBytes)
        let call = try #require(event.toolCalls?.first)
        let function = try #require(call["function"] as? [String: Any])
        let name = try #require(function["name"] as? String)
        let arguments = try #require(function["arguments"] as? String)
        let decoded = try JSONDecoder().decode(GeminiArguments.self, from: Data(arguments.utf8))
        #expect(Array(name.utf8) == Self.contentBytes)
        #expect(Array(decoded.value.utf8) == Self.contentBytes)
        #expect(decoded.number == 9_007_199_254_740_993)
        #expect(decoded.flag)
        #expect(decoded.nilValue == nil)
        #expect(decoded.array.map { Array($0.utf8) } == [Self.contentBytes])
        #expect(event.finishReason == "tool_calls")
        #expect(!event.isDone)
    }

    @Test(arguments: Provider.allCases)
    func liveProviderErrorsPreserveStringFields(_ provider: Provider) throws {
        let value = Self.quotedContent(.escapedJSON)
        let payload: String
        switch provider {
        case .openAI:
            payload = "{\"error\":{\"message\":\(value),\"type\":\(value),\"code\":\(value)},\"choices\":[{\"delta\":{\"content\":\"must not win\"}}]}"
        case .anthropic:
            payload = "{\"type\":\"error\",\"error\":{\"message\":\(value),\"type\":\(value)}}"
        case .gemini:
            payload = "{\"error\":{\"message\":\(value),\"status\":\(value),\"code\":503},\"candidates\":[{\"finishReason\":\"STOP\"}]}"
        }
        let parser = HanlinChatStreamParser(apiType: provider.rawValue)
        var failure: (any Error)?
        do {
            _ = try parser.parseLive(line: "data: " + payload)
        } catch {
            failure = error
        }
        let observed = try #require(failure)
        switch provider {
        case .openAI:
            let error = try #require(observed as? HanlinOpenAIStreamError)
            let message = try #require(error.providerMessage)
            let type = try #require(error.providerErrorType)
            #expect(Array(message.utf8) == Self.contentBytes)
            #expect(Array(type.utf8) == Self.contentBytes)
            let providerCode = try #require(error.providerErrorCode)
            guard case .string(let code) = providerCode else {
                Issue.record("Expected the original String code case")
                return
            }
            #expect(Array(code.utf8) == Self.contentBytes)
        case .anthropic:
            let error = try #require(observed as? HanlinAnthropicStreamError)
            let message = try #require(error.providerMessage)
            let type = try #require(error.providerErrorType)
            #expect(Array(message.utf8) == Self.contentBytes)
            #expect(Array(type.utf8) == Self.contentBytes)
        case .gemini:
            let error = try #require(observed as? HanlinGeminiStreamError)
            let message = try #require(error.providerMessage)
            let status = try #require(error.providerErrorStatus)
            #expect(Array(message.utf8) == Self.contentBytes)
            #expect(Array(status.utf8) == Self.contentBytes)
            #expect(error.providerErrorCode == 503)
        }
        #expect(parser.finishLive() == nil)
    }

    @Test
    func toolAndAudioPayloadsRetainAllJSONValueTypes() throws {
        let numbers = #"{"signed":9223372036854775807,"unsigned":18446744073709551615,"beyond53":9007199254740993,"fraction":0.125,"exponent":1.25e10,"negativeZero":-0.0,"trueValue":true,"falseValue":false,"nullValue":null,"mixed":[null,false,42,1.5,{"nested":9007199254740993}]}"#
        let value = Self.quotedContent(.escapedJSON)
        let object = "{\"numbers\":\(numbers),\"text\":\(value)}"
        let payload = "{\"choices\":[{\"delta\":{\"tool_calls\":[{\"payload\":\(object)}],\"audio\":{\"payload\":\(object)}}}]}"
        let event = try #require(HanlinChatStreamParser().parse(line: "data: " + payload))
        let call = try #require(event.toolCalls?.first)
        let toolPayload = try #require(call["payload"] as? [String: Any])
        let audio = try #require(event.audioDelta)
        let audioPayload = try #require(audio["payload"] as? [String: Any])
        let baseline = try JSONSerialization.jsonObject(with: Data(numbers.utf8))
        for item in [toolPayload, audioPayload] {
            let actualNumbers = try #require(item["numbers"])
            try Self.expectOriginalJSONTypes(actualNumbers, baseline)
            let text = try #require(item["text"] as? String)
            #expect(Array(text.utf8) == Self.contentBytes)
        }
    }

    @Test
    func keysEmptyStringsAndLeadingCombiningScalarsRoundTrip() throws {
        let key = "\u{FEFF}k"
        let bomOnly = "\u{FEFF}"
        let combiningKey = "\u{0301}key"
        let combining = "\u{0301}combining"
        let object = "{\(try Self.quote(key)):\(try Self.quote(combining)),\"k\":\"plain-key\",\"\":\"\",\(try Self.quote(bomOnly)):\"bom-only-key\",\(try Self.quote(combiningKey)):\(try Self.quote(combining)),\"text\":\(Self.quotedContent(.escapedJSON))}"
        let payload = "{\"choices\":[{\"delta\":{\"tool_calls\":[{\"payload\":\(object)}]}}]}"
        let event = try #require(HanlinChatStreamParser().parse(line: "data: " + payload))
        let call = try #require(event.toolCalls?.first)
        let actual = try #require(call["payload"] as? [String: Any])
        #expect(actual.count == 6)
        let actualKey = try #require(actual.keys.first { Array($0.utf8) == Array(key.utf8) })
        let actualCombining = try #require(actual[actualKey] as? String)
        #expect(Array(actualCombining.utf8) == Array(combining.utf8))
        #expect(actual["k"] as? String == "plain-key")
        #expect(actual[""] as? String == "")
        let actualBOMOnly = try #require(actual.keys.first { Array($0.utf8) == Array(bomOnly.utf8) })
        #expect(actual[actualBOMOnly] as? String == "bom-only-key")
        let actualCombiningKey = try #require(actual.keys.first { Array($0.utf8) == Array(combiningKey.utf8) })
        let combiningValue = try #require(actual[actualCombiningKey] as? String)
        #expect(Array(combiningValue.utf8) == Array(combining.utf8))
        let text = try #require(actual["text"] as? String)
        #expect(Array(text.utf8) == Self.contentBytes)
    }

    @Test(arguments: Escaping.allCases)
    func escapedQuotesAndBackslashesDoNotBecomeTokenBoundaries(_ kind: Escaping) throws {
        let value: String
        switch kind {
        case .quote:
            value = "\u{FEFF}quoted \"data\": \"{[] }\" \u{FEFF}"
        case .backslashRuns:
            value = "\u{FEFF}one\\two\\\\three\\\\\\\"end\u{FEFF}"
        }
        let payload = "{\"choices\":[{\"delta\":{\"content\":\(try Self.quote(value))}}]}"
        let event = try #require(HanlinChatStreamParser().parse(line: "data: " + payload))
        let actual = try #require(event.content)
        #expect(Array(actual.utf8) == Array(value.utf8))
    }

    @Test(arguments: InvalidPayload.allCases)
    func malformedAndNonObjectJSONRetainOriginalRefusal(_ invalid: InvalidPayload) throws {
        let payload: String
        switch invalid {
        case .truncatedString:
            payload = "{\"choices\":[{\"delta\":{\"content\":\"unterminated}}]}"
        case .unescapedControl:
            payload = "{\"choices\":[{\"delta\":{\"content\":\"unescaped\nnewline\"}}]}"
        case .rootArray:
            payload = "[{\"content\":\"value\"}]"
        case .rootNumber:
            payload = "1"
        }
        let parser = HanlinChatStreamParser()
        #expect(parser.parse(line: "data: " + payload) == nil)
        #expect(try parser.parseLive(line: "data: " + payload) == nil)
    }

    private struct GeminiArguments: Decodable {
        let value: String
        let number: UInt64
        let flag: Bool
        let nilValue: String?
        let array: [String]
    }

    private static func quotedContent(_ form: StringForm) -> String {
        switch form {
        case .rawUTF8:
            "\"" + content + "\""
        case .escapedJSON:
            #""\uFEFFinside\uFEFFtext""#
        }
    }

    private static func quote(_ value: String) throws -> String {
        String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
    }

    private static func expectOriginalJSONTypes(_ actual: Any, _ expected: Any) throws {
        if let object = expected as? [String: Any] {
            let other = try #require(actual as? [String: Any])
            #expect(Set(other.keys) == Set(object.keys))
            for (key, value) in object {
                try expectOriginalJSONTypes(try #require(other[key]), value)
            }
        } else if let array = expected as? [Any] {
            let other = try #require(actual as? [Any])
            #expect(other.count == array.count)
            for (left, right) in zip(other, array) {
                try expectOriginalJSONTypes(left, right)
            }
        } else if let number = expected as? NSNumber {
            let other = try #require(actual as? NSNumber)
            #expect(CFGetTypeID(other) == CFGetTypeID(number))
            #expect(String(cString: other.objCType) == String(cString: number.objCType))
            #expect(other.stringValue == number.stringValue)
            #expect(other.doubleValue.sign == number.doubleValue.sign)
        } else if expected is NSNull {
            #expect(actual is NSNull)
        } else if let text = expected as? String {
            let other = try #require(actual as? String)
            #expect(Array(other.utf8) == Array(text.utf8))
        } else {
            Issue.record("Unexpected original JSON primitive type")
        }
    }
}
