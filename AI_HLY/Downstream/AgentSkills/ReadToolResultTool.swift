import Foundation

public enum ReadToolResultTool {
    public static let toolName = "read_tool_result"
    static let presentationIdentity = "hanlin.meta.read_tool_result"

    public static var schema: [String: Any] {
        [
            "type": "function",
            "function": [
                "name": toolName,
                "description": "Read paginated or sliced content from a stored large tool result using its opaque reference ID.",
                "parameters": [
                    "type": "object",
                    "properties": [
                        "reference": [
                            "type": "string",
                            "description": "The opaque reference ID of the stored tool result (e.g. 'ref_...')."
                        ],
                        "offset": [
                            "type": "integer",
                            "description": "The character/byte offset to start reading from (default: 0)."
                        ],
                        "limit": [
                            "type": "integer",
                            "description": "The requested number of bytes to read (default: 4096). Explicit lengths are limited only by the remaining bytes and actual host/provider capacity."
                        ]
                    ],
                    "required": ["reference"]
                ]
            ]
        ]
    }

    public struct Arguments: Decodable, Sendable {
        public let reference: String
        public let offset: Int?
        public let limit: Int?
    }

    @MainActor
    public static func execute(
        argumentsJSON: String,
        session: AssistantCapabilitySession
    ) -> String {
        guard let data = argumentsJSON.data(using: .utf8),
              let args = try? JSONDecoder().decode(Arguments.self, from: data) else {
            return "Error: Invalid arguments for read_tool_result. Expected JSON with 'reference'."
        }

        let ref = args.reference.trimmingCharacters(in: .whitespacesAndNewlines)
        let offset = args.offset ?? 0
        let limit = args.limit ?? ToolResultStore.defaultReadLimit
        guard offset >= 0, limit > 0 else { return "Error: offset must be nonnegative and limit must be positive." }

        guard let slice = session.resultStore.read(reference: ref, offset: offset, limit: limit) else {
            return "Error: Tool result reference '\(ref)' not found or has expired."
        }

        var header = "Result slice for `\(ref)` [offset: \(slice.offset), bytes: \(slice.sliceLength)/\(slice.totalLength)]:\n\n"
        header += slice.text
        if slice.hasMore {
            let nextOffset = slice.offset + slice.sliceLength
            header += "\n\n[... \(slice.totalLength - nextOffset) more bytes available. Call `read_tool_result(reference: \"\(ref)\", offset: \(nextOffset))` to read more.]"
        }
        return header
    }

    static func failureSummary(language: String) -> String {
        if language.hasPrefix("zh") { return "无法读取已保存的工具结果。" }
        if language.hasPrefix("he") { return "לא ניתן לקרוא את תוצאת הכלי השמורה." }
        return "Could not read the saved tool result."
    }

    public static func userFacingSummary(
        argumentsJSON: String,
        result: String,
        language: String = "zh"
    ) -> String {
        let isZh = language.hasPrefix("zh")
        let isHe = language.hasPrefix("he")
        if result.hasPrefix("Error:") { return failureSummary(language: language) }
        if let data = argumentsJSON.data(using: .utf8),
           let args = try? JSONDecoder().decode(Arguments.self, from: data) {
            let ref = args.reference.trimmingCharacters(in: .whitespacesAndNewlines)
            if isZh {
                return "已读取工具结果片段 (\(ref))"
            } else if isHe {
                return "נקרא קטע מתוצאת הכלי (\(ref))"
            } else {
                return "Read tool result slice (\(ref))"
            }
        } else if let data = argumentsJSON.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let ref = (obj["reference"] as? String) ?? (obj["call_id"] as? String) ?? (obj["callId"] as? String) {
            if isZh {
                return "已读取工具结果片段 (\(ref))"
            } else if isHe {
                return "נקרא קטע מתוצאת הכלי (\(ref))"
            } else {
                return "Read tool result slice (\(ref))"
            }
        }
        let firstLine = result.components(separatedBy: .newlines).first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !firstLine.isEmpty && !firstLine.contains("###") {
            return firstLine.replacingOccurrences(of: ":", with: "")
        }
        if isZh {
            return "已读取工具结果片段"
        } else if isHe {
            return "נקרא קטע מתוצאת הכלי"
        } else {
            return "Read tool result slice"
        }
    }
}
