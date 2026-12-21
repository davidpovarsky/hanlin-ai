import Foundation
import HanlinScriptUI

public enum HanlinScriptingLiveActivityAction: String, Sendable {
    case start
    case update
    case end
    case areActivitiesEnabled = "are_activities_enabled"
}

public struct HanlinScriptingLiveActivityRequest: Sendable {
    public let action: HanlinScriptingLiveActivityAction
    public let name: String?
    public let activityID: String?
    public let stateJSON: Data?
    public let root: HanlinScriptUINode?
    public let staleDate: Date?
    public let relevanceScore: Double?
    public let dismissTimeInterval: Double?

    public init(
        action: HanlinScriptingLiveActivityAction,
        name: String? = nil,
        activityID: String? = nil,
        stateJSON: Data? = nil,
        root: HanlinScriptUINode? = nil,
        staleDate: Date? = nil,
        relevanceScore: Double? = nil,
        dismissTimeInterval: Double? = nil
    ) {
        self.action = action
        self.name = name
        self.activityID = activityID
        self.stateJSON = stateJSON
        self.root = root
        self.staleDate = staleDate
        self.relevanceScore = relevanceScore
        self.dismissTimeInterval = dismissTimeInterval
    }
}

public enum HanlinScriptingLiveActivityResult: Sendable {
    case started(activityID: String)
    case success(Bool)

    func nativeObject() -> Any {
        switch self {
        case let .started(activityID): ["activityId": activityID]
        case let .success(value): value
        }
    }
}

public typealias HanlinScriptingLiveActivityLoader = @MainActor @Sendable (
    HanlinScriptingLiveActivityRequest
) async throws -> HanlinScriptingLiveActivityResult

public enum HanlinScriptingUnavailableLiveActivityLoader {
    public static func load(
        _ request: HanlinScriptingLiveActivityRequest
    ) async throws -> HanlinScriptingLiveActivityResult {
        _ = request
        throw HanlinScriptingNativeError(
            name: "Error",
            code: "live_activity_unavailable",
            message: "The Live Activity service is unavailable."
        )
    }
}

public enum HanlinScriptingAssistantRequestKind: String, Sendable {
    case streaming
    case structuredData = "structured_data"
}

public enum HanlinScriptingAssistantProvider: Hashable, Sendable {
    case builtIn(String)
    case custom(String)
}

public struct HanlinScriptingAssistantRequest: Sendable {
    public let kind: HanlinScriptingAssistantRequestKind
    public let prompt: String?
    public let images: [String]
    public let schemaJSON: Data?
    public let systemPrompt: String?
    public let messagesJSON: Data?
    public let provider: HanlinScriptingAssistantProvider?
    public let modelID: String?

    public init(
        kind: HanlinScriptingAssistantRequestKind,
        prompt: String? = nil,
        images: [String] = [],
        schemaJSON: Data? = nil,
        systemPrompt: String? = nil,
        messagesJSON: Data? = nil,
        provider: HanlinScriptingAssistantProvider? = nil,
        modelID: String? = nil
    ) {
        self.kind = kind
        self.prompt = prompt
        self.images = images
        self.schemaJSON = schemaJSON
        self.systemPrompt = systemPrompt
        self.messagesJSON = messagesJSON
        self.provider = provider
        self.modelID = modelID
    }
}

public struct HanlinScriptingAssistantUsage: Hashable, Sendable {
    public let totalCost: Double?
    public let cacheReadTokens: Int?
    public let cacheWriteTokens: Int?
    public let inputTokens: Int
    public let outputTokens: Int

    public init(
        totalCost: Double? = nil,
        cacheReadTokens: Int? = nil,
        cacheWriteTokens: Int? = nil,
        inputTokens: Int,
        outputTokens: Int
    ) {
        self.totalCost = totalCost
        self.cacheReadTokens = cacheReadTokens
        self.cacheWriteTokens = cacheWriteTokens
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
    }
}

public enum HanlinScriptingAssistantChunk: Sendable {
    case text(String)
    case reasoning(String)
    case usage(HanlinScriptingAssistantUsage)
    case structuredJSON(Data)
}

public typealias HanlinScriptingAssistantLoader = @MainActor @Sendable (
    HanlinScriptingAssistantRequest
) async throws -> AsyncThrowingStream<HanlinScriptingAssistantChunk, Error>

public enum HanlinScriptingUnavailableAssistantLoader {
    public static func load(
        _ request: HanlinScriptingAssistantRequest
    ) async throws -> AsyncThrowingStream<HanlinScriptingAssistantChunk, Error> {
        _ = request
        throw HanlinScriptingNativeError(
            name: "Error",
            code: "assistant_unavailable",
            message: "The Assistant service is unavailable."
        )
    }
}

public struct HanlinScriptingFetchRequest: Decodable, Sendable {
    public let url: String
    public let method: String
    public let headers: [String: String]
    public let bodyBase64: String?
    public let timeout: Double?
    public let allowInsecureRequest: Bool
}

public struct HanlinScriptingFetchResponse: Sendable {
    public let url: String
    public let status: Int
    public let headers: [String: String]
    public let body: Data

    public init(url: String, status: Int, headers: [String: String], body: Data) {
        self.url = url
        self.status = status
        self.headers = headers
        self.body = body
    }
}

public typealias HanlinScriptingNetworkLoader = @Sendable (
    HanlinScriptingFetchRequest
) async throws -> HanlinScriptingFetchResponse

public enum HanlinScriptingURLSessionLoader {
    public static func load(_ request: HanlinScriptingFetchRequest) async throws -> HanlinScriptingFetchResponse {
        guard let url = URL(string: request.url), let scheme = url.scheme?.lowercased(),
              scheme == "https" || (scheme == "http" && request.allowInsecureRequest) else {
            throw HanlinScriptingNativeError(
                name: "TypeError",
                code: "invalid_url",
                message: "The URL is malformed or its scheme is not permitted."
            )
        }
        guard request.method.utf8.count <= 32,
              request.headers.count <= 128,
              request.headers.allSatisfy({ $0.key.utf8.count <= 8_192 && $0.value.utf8.count <= 32_768 }) else {
            throw HanlinScriptingNativeError(
                name: "TypeError",
                code: "invalid_request",
                message: "The network request exceeds the supported limits."
            )
        }
        var nativeRequest = URLRequest(url: url)
        nativeRequest.httpMethod = request.method.uppercased()
        request.headers.forEach { nativeRequest.setValue($0.value, forHTTPHeaderField: $0.key) }
        if let bodyBase64 = request.bodyBase64 {
            guard let body = Data(base64Encoded: bodyBase64), body.count <= 16 * 1_024 * 1_024 else {
                throw HanlinScriptingNativeError(
                    name: "TypeError",
                    code: "invalid_body",
                    message: "The request body is not valid base64 data or is too large."
                )
            }
            nativeRequest.httpBody = body
        }
        if let timeout = request.timeout {
            guard timeout.isFinite, timeout > 0, timeout <= 300 else {
                throw HanlinScriptingNativeError(
                    name: "TypeError",
                    code: "invalid_timeout",
                    message: "The timeout must be between 0 and 300 seconds."
                )
            }
            nativeRequest.timeoutInterval = timeout
        }

        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        do {
            let (body, response) = try await session.data(for: nativeRequest)
            try Task.checkCancellation()
            guard body.count <= 16 * 1_024 * 1_024,
                  let httpResponse = response as? HTTPURLResponse else {
                throw HanlinScriptingNativeError(
                    name: "TypeError",
                    code: "invalid_response",
                    message: "The network response is invalid or too large."
                )
            }
            let headers = httpResponse.allHeaderFields.reduce(into: [String: String]()) { result, item in
                guard let name = item.key as? String else { return }
                result[name] = String(describing: item.value)
            }
            return HanlinScriptingFetchResponse(
                url: httpResponse.url?.absoluteString ?? request.url,
                status: httpResponse.statusCode,
                headers: headers,
                body: body
            )
        } catch is CancellationError {
            throw HanlinScriptingNativeError(
                name: "AbortError",
                code: "cancelled",
                message: "The operation was cancelled."
            )
        } catch let error as HanlinScriptingNativeError {
            throw error
        } catch {
            throw HanlinScriptingNativeError(
                name: "TypeError",
                code: "network_failure",
                message: "The network request failed."
            )
        }
    }
}

enum HanlinScriptingAssistantPayloadDecoder {
    private static let builtInProviders: Set<String> = [
        "openai", "gemini", "anthropic", "deepseek", "openrouter",
    ]

    static func decode(_ json: String) throws -> HanlinScriptingAssistantRequest {
        guard json.utf8.count <= 8 * 1_024 * 1_024 else {
            throw invalid("The Assistant request is too large.")
        }
        let payload = try HanlinScriptingNativeJSON.decodeObject(json)
        guard let rawKind = payload["kind"] as? String,
              let kind = HanlinScriptingAssistantRequestKind(rawValue: rawKind) else {
            throw invalid("The Assistant request kind is invalid.")
        }
        let provider = try decodeProvider(payload["provider"])
        let modelID = try optionalString(payload["modelId"], name: "modelId", maximumBytes: 512)

        switch kind {
        case .streaming:
            let systemPrompt = try optionalString(
                payload["systemPrompt"],
                name: "systemPrompt",
                maximumBytes: 1_048_576,
                allowsNull: true
            )
            guard let rawMessages = payload["messages"], !(rawMessages is NSNull),
                  JSONSerialization.isValidJSONObject([rawMessages]) else {
                throw invalid("Assistant streaming messages are required.")
            }
            let messagesJSON = try JSONSerialization.data(
                withJSONObject: rawMessages,
                options: [.sortedKeys]
            )
            guard messagesJSON.count <= 6 * 1_024 * 1_024 else {
                throw invalid("Assistant streaming messages are too large.")
            }
            return .init(
                kind: kind,
                systemPrompt: systemPrompt,
                messagesJSON: messagesJSON,
                provider: provider,
                modelID: modelID
            )
        case .structuredData:
            guard let prompt = payload["prompt"] as? String,
                  !prompt.isEmpty,
                  prompt.utf8.count <= 1_048_576 else {
                throw invalid("A non-empty Assistant prompt is required.")
            }
            guard let schema = payload["schema"] as? [String: Any],
                  JSONSerialization.isValidJSONObject(schema) else {
                throw invalid("A JSON object schema is required.")
            }
            let schemaJSON = try JSONSerialization.data(
                withJSONObject: schema,
                options: [.sortedKeys]
            )
            guard schemaJSON.count <= 1_048_576 else {
                throw invalid("The Assistant schema is too large.")
            }
            let images = try decodeImages(payload["images"])
            return .init(
                kind: kind,
                prompt: prompt,
                images: images,
                schemaJSON: schemaJSON,
                provider: provider,
                modelID: modelID
            )
        }
    }

    private static func decodeProvider(_ value: Any?) throws -> HanlinScriptingAssistantProvider? {
        guard let value, !(value is NSNull) else { return nil }
        if let value = value as? String, builtInProviders.contains(value) {
            return .builtIn(value)
        }
        if let object = value as? [String: Any], object.count == 1,
           let custom = object["custom"] as? String,
           !custom.isEmpty, custom.utf8.count <= 2_048 {
            return .custom(custom)
        }
        throw invalid("The Assistant provider is invalid.")
    }

    private static func decodeImages(_ value: Any?) throws -> [String] {
        guard let value, !(value is NSNull) else { return [] }
        guard let images = value as? [String], images.count <= 16 else {
            throw invalid("Assistant images must be a bounded array of data URIs.")
        }
        var byteCount = 0
        for image in images {
            byteCount += image.utf8.count
            guard image.hasPrefix("data:image/"), image.contains(";base64,"),
                  image.utf8.count <= 4 * 1_024 * 1_024,
                  byteCount <= 8 * 1_024 * 1_024 else {
                throw invalid("An Assistant image data URI is invalid or too large.")
            }
        }
        return images
    }

    private static func optionalString(
        _ value: Any?,
        name: String,
        maximumBytes: Int,
        allowsNull: Bool = false
    ) throws -> String? {
        guard let value else { return nil }
        if value is NSNull, allowsNull { return nil }
        guard let string = value as? String, string.utf8.count <= maximumBytes else {
            throw invalid("The Assistant \(name) value is invalid.")
        }
        return string
    }

    private static func invalid(_ message: String) -> HanlinScriptingNativeError {
        .init(name: "TypeError", code: "invalid_assistant_request", message: message)
    }
}

extension HanlinScriptingAssistantChunk {
    func nativeObject() throws -> [String: Any] {
        switch self {
        case let .text(content):
            return ["type": "text", "content": content]
        case let .reasoning(content):
            return ["type": "reasoning", "content": content]
        case let .usage(usage):
            guard usage.inputTokens >= 0, usage.outputTokens >= 0,
                  usage.cacheReadTokens.map({ $0 >= 0 }) ?? true,
                  usage.cacheWriteTokens.map({ $0 >= 0 }) ?? true,
                  usage.totalCost.map(\.isFinite) ?? true else {
                throw HanlinScriptingNativeError(
                    name: "TypeError",
                    code: "invalid_assistant_chunk",
                    message: "The Assistant usage chunk is invalid."
                )
            }
            return [
                "type": "usage",
                "content": [
                    "totalCost": usage.totalCost.map { $0 as Any } ?? NSNull(),
                    "cacheReadTokens": usage.cacheReadTokens.map { $0 as Any } ?? NSNull(),
                    "cacheWriteTokens": usage.cacheWriteTokens.map { $0 as Any } ?? NSNull(),
                    "inputTokens": usage.inputTokens,
                    "outputTokens": usage.outputTokens,
                ],
            ]
        case let .structuredJSON(data):
            guard data.count <= 8 * 1_024 * 1_024 else {
                throw HanlinScriptingNativeError(
                    name: "TypeError",
                    code: "invalid_assistant_chunk",
                    message: "The Assistant structured result is too large."
                )
            }
            let value = try JSONSerialization.jsonObject(with: data)
            guard JSONSerialization.isValidJSONObject([value]) else {
                throw HanlinScriptingNativeError(
                    name: "TypeError",
                    code: "invalid_assistant_chunk",
                    message: "The Assistant structured result is not valid JSON."
                )
            }
            return ["type": "structured", "content": value]
        }
    }
}
