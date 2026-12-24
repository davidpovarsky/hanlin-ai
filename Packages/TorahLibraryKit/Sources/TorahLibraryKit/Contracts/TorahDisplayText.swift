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

extension TorahLinkedSource {
    private static let typeLabels = [
        "commentary": "פירוש", "super_commentary": "פירוש", "parshanut": "פירוש", "explication": "פירוש",
        "elucidation": "ביאור", "dibur_hamatchil": "פירוש", "footnotes": "הערות", "targum": "תרגום",
        "midrash": "מדרש", "source": "מקור", "reference": "הפניה", "quotation": "ציטוט",
        "mesorat_hashas": "מסורת הש״ס", "ein_mishpat": "עין משפט", "mishnah_in_talmud": "משנה בתלמוד",
        "sifrei_mitzvot": "ספרי מצוות"
    ]
    private static let categoryLabels = [
        "commentary": "פירוש", "quoting commentary": "מפרשים", "targum": "תרגום", "midrash": "מדרש",
        "halakhah": "הלכה", "tanakh": "תנ״ך", "mishnah": "משנה", "talmud": "תלמוד", "tosefta": "תוספתא",
        "kabbalah": "קבלה", "liturgy": "תפילה", "jewish thought": "מחשבת ישראל", "chasidut": "חסידות",
        "musar": "מוסר", "responsa": "שו״ת", "reference": "ספרי עזר", "second temple": "ספרות בית שני"
    ]

    /// How a person names this connection. The libraries' other names, such as
    /// "linker", say only that the two passages are connected.
    public var typeLabel: String {
        Self.typeLabels[type.lowercased().replacingOccurrences(of: " ", with: "_")] ?? "קישור"
    }

    /// The shelf of the linked book, unless it only repeats the connection.
    public var categoryLabel: String? {
        let label = Self.categoryLabels[category.lowercased()] ?? category
        return label.isEmpty || label == typeLabel || label == "Other" ? nil : label
    }

    /// The book and the place in it. A place that is only a line number of the
    /// library file is left out.
    public var displayReference: String {
        let title = hebrewCollectiveTitle ?? collectiveTitle
        // The library itself writes some references with a double space.
        guard let reference = sourceHebrewRef?.replacingOccurrences(of: " {2,}", with: " ", options: .regularExpression),
              !reference.isEmpty else { return title ?? sourceRef }
        guard let title, !title.isEmpty else { return reference }
        guard reference.hasPrefix(title) else { return "\(title), \(reference)" }
        let place = reference.dropFirst(title.count).trimmingCharacters(in: .whitespaces)
        return provenance == "otzaria_local_sqlite" && Int(place) != nil ? title : reference
    }
}

extension Array where Element == TorahLinkedSource {
    /// The library can connect the same passage twice, once by name and once
    /// only as "other". Each passage is listed once for each named connection.
    public func withoutRepeatedPassages() -> [TorahLinkedSource] {
        let named = Set(filter { $0.typeLabel != "קישור" }.map(\.sourceRef))
        var listed = Set<String>()
        return filter { link in
            if link.typeLabel == "קישור", named.contains(link.sourceRef) { return false }
            return listed.insert("\(link.sourceRef)|\(link.typeLabel)").inserted
        }
    }
}
