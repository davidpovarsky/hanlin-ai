import Foundation

/// Library lines carry HTML markup: vowel styling, footnotes, commentary anchors.
/// This is the text a person reads, without the markup.
public enum TorahDisplayText {
    private static let entities = [
        "nbsp": "\u{00A0}", "thinsp": "\u{2009}", "ensp": "\u{2002}", "emsp": "\u{2003}",
        "zwj": "\u{200D}", "zwnj": "\u{200C}", "lrm": "\u{200E}", "rlm": "\u{200F}",
        "quot": "\"", "apos": "'", "lt": "<", "gt": ">", "amp": "&"
    ]

    public static func plain(_ markup: String) -> String {
        guard markup.contains("<") || markup.contains("&") else { return markup }
        var text = markup
        for (pattern, replacement) in [
            (#"<br\s*/?>|</(?:p|div|h[1-6]|li)>"#, "\n"),
            (#"<!--[\s\S]*?-->|</?[A-Za-z][^<>]*>"#, "")
        ] {
            text = text.replacingOccurrences(of: pattern, with: replacement,
                                             options: [.regularExpression, .caseInsensitive])
        }
        return decodingEntities(text).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// One pass, so that "&amp;lt;" stays "&lt;".
    private static func decodingEntities(_ text: String) -> String {
        var result = ""
        var rest = text[...]
        while let start = rest.firstIndex(of: "&") {
            result += rest[..<start]
            let body = rest[rest.index(after: start)...]
            if let end = body.prefix(10).firstIndex(of: ";"), let character = character(named: body[..<end]) {
                result += character
                rest = body[body.index(after: end)...]
            } else {
                result += "&"
                rest = body
            }
        }
        return result + rest
    }

    private static func character(named name: Substring) -> String? {
        guard name.first == "#" else { return entities[String(name)] }
        let digits = name.dropFirst()
        let value = digits.first == "x" || digits.first == "X" ? UInt32(digits.dropFirst(), radix: 16) : UInt32(digits)
        return value.flatMap(UnicodeScalar.init).map { String(Character($0)) }
    }
}

extension StudySource {
    /// The reference a person reads, such as "בראשית, א, א". A line number is
    /// only an address inside the library file, so it is never shown.
    public var displayReference: String? {
        guard locator.positionKind == .line || locator.positionKind == .lineRange else { return locator.positionValue }
        guard let reference = versionMetadata.versionTitleInHebrew, !reference.isEmpty else { return nil }
        return reference
    }
}
