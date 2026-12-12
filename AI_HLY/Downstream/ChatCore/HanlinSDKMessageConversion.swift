import Foundation
import HanlinChatCore

@MainActor
enum HanlinSDKMessageConversion {
    static func convertFormattedMessagesToSDKMessages(
        _ formattedMessages: [[String: Any]]
    ) -> (baseSystemPrompt: String?, messages: [HanlinAISDKMessage]) {
        var systemParts: [String] = []
        var sdkMessages: [HanlinAISDKMessage] = []

        for msg in formattedMessages {
            let role = (msg["role"] as? String ?? "").lowercased()
            let parts = extractMessageParts(from: msg["content"])

            if role == "system" || role == "developer" {
                let text = parts.compactMap { part -> String? in
                    if case .text(let value) = part { return value }
                    return nil
                }.joined(separator: "\n")
                if !text.isEmpty && !systemParts.contains(text) {
                    // The generated prompt's first block contains stable
                    // instructions; subsequent system blocks retain their
                    // authority and distinct provider-cache boundaries.
                    sdkMessages.append(HanlinAISDKMessage(
                        role: .system, text: text, cacheBreakpoint: systemParts.isEmpty
                    ))
                    systemParts.append(text)
                }
            } else if role == "assistant" {
                let text = parts.compactMap { part -> String? in
                    if case .text(let value) = part { return value }
                    return nil
                }.joined(separator: "\n")
                sdkMessages.append(HanlinAISDKMessage(role: .assistant, text: text))
            } else {
                guard !parts.isEmpty else { continue }
                sdkMessages.append(HanlinAISDKMessage(role: .user, parts: parts))
            }
        }

        if !sdkMessages.contains(where: { $0.role != .system }) {
            sdkMessages.append(HanlinAISDKMessage(role: .user, text: ""))
        }

        // nil selects the shared engine's structured system-message path.
        // Collapsing these blocks back to one string loses the stable boundary.
        return (nil, sdkMessages)
    }

    private static func extractMessageParts(from rawContent: Any?) -> [HanlinAISDKMessagePart] {
        if let stringContent = rawContent as? String {
            return [.text(stringContent)]
        }

        guard let arrayContent = rawContent as? [[String: Any]] else {
            return []
        }

        var parts: [HanlinAISDKMessagePart] = []
        for item in arrayContent {
            let itemType = (item["type"] as? String ?? "").lowercased()
            if itemType == "text", let text = item["text"] as? String {
                parts.append(.text(text))
            } else if itemType == "image_url" {
                let urlString: String?
                if let dict = item["image_url"] as? [String: Any] {
                    urlString = dict["url"] as? String
                } else {
                    urlString = item["image_url"] as? String
                }
                guard let rawURL = urlString?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !rawURL.isEmpty else { continue }

                if rawURL.lowercased().hasPrefix("data:") {
                    // Format: data:image/jpeg;base64,<payload>
                    let withoutPrefix = String(rawURL.dropFirst("data:".count))
                    let segments = withoutPrefix.components(separatedBy: ";base64,")
                    if segments.count == 2,
                       let data = Data(base64Encoded: segments[1], options: .ignoreUnknownCharacters) {
                        let mediaType = segments[0].isEmpty ? "image/jpeg" : segments[0]
                        parts.append(.imageData(data, mediaType: mediaType))
                    }
                } else if rawURL.lowercased().hasPrefix("http://") || rawURL.lowercased().hasPrefix("https://"),
                          let url = URL(string: rawURL) {
                    parts.append(.imageURL(url, mediaType: nil))
                } else if let data = Data(base64Encoded: rawURL, options: .ignoreUnknownCharacters) {
                    parts.append(.imageData(data, mediaType: "image/jpeg"))
                }
            }
        }
        return parts
    }
}
