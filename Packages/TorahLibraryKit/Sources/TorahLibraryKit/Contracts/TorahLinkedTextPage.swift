import Foundation

public enum TorahLinkFilter {
    /// "all", an empty value and nil keep every link. Providers put the names
    /// a reader would ask for ("Halakhah") in the category or in the type.
    public static func matches(_ link: TorahLinkedSource, type: String?) -> Bool {
        guard let wanted = type?.trimmingCharacters(in: .whitespacesAndNewlines),
              !wanted.isEmpty, wanted.lowercased() != "all" else { return true }
        return link.type.localizedCaseInsensitiveContains(wanted)
            || link.category.localizedCaseInsensitiveContains(wanted)
    }
}

public enum TorahLinkedTextError: LocalizedError, Equatable, Sendable {
    case staleCursor

    public var errorDescription: String? {
        "This continuation no longer matches the list of commentaries. Start again without a cursor."
    }
}

/// The commentaries on one passage, in whole texts and in pages of a bounded
/// size. A text is never shortened silently: one that does not fit continues on
/// the next page, and every page says what is left.
public struct TorahLinkedTextPage: Equatable, Sendable {
    public struct Commentator: Equatable, Sendable {
        public let name: String
        public let category: String
        public let count: Int
    }

    public struct Entry: Equatable, Sendable {
        public let link: TorahLinkedSource
        /// The part of the text on this page.
        public let text: String
        /// Characters of this text that earlier pages already gave.
        public let offset: Int
        public let totalCharacters: Int
        public var reachesEnd: Bool { offset + text.count >= totalCharacters }
    }

    /// Everyone who comments on the passage, also those outside this page.
    public let commentators: [Commentator]
    public let entries: [Entry]
    /// How many texts the request matched in all pages together.
    public let matchingCount: Int
    /// Pass it back to continue; nil when everything was given.
    public let nextCursor: String?

    public static let defaultMaximumCharacters = 12_000

    public init(
        links: [TorahLinkedSource],
        commentators wanted: [String] = [],
        cursor: String? = nil,
        maximumCharacters: Int = defaultMaximumCharacters
    ) throws {
        var order: [String] = []
        var groups: [String: (name: String, category: String, count: Int)] = [:]
        for link in links {
            let name = link.commentatorName
            let key = "\(link.category)|\(name)"
            if groups[key] == nil { order.append(key) }
            groups[key, default: (name, link.category, 0)].count += 1
        }
        commentators = order.compactMap { groups[$0] }.map { Commentator(name: $0.name, category: $0.category, count: $0.count) }

        let names = wanted.map(Self.searchable).filter { !$0.isEmpty }
        let matching = names.isEmpty ? links : links.filter { link in
            let own = [link.hebrewCollectiveTitle, link.collectiveTitle, link.sourceHebrewRef, link.sourceRef]
                .compactMap { $0 }.map(Self.searchable)
            return names.contains { name in own.contains { $0.contains(name) } }
        }
        matchingCount = matching.count

        let fingerprint = Self.fingerprint(matching)
        var index = 0
        var offset = 0
        if let cursor {
            let parts = cursor.split(separator: ".")
            guard parts.count == 3, parts[0] == fingerprint,
                  let savedIndex = Int(parts[1]), let savedOffset = Int(parts[2]),
                  matching.indices.contains(savedIndex), savedOffset >= 0,
                  savedOffset == 0 || savedOffset < matching[savedIndex].primaryText.count else {
                throw TorahLinkedTextError.staleCursor
            }
            index = savedIndex
            offset = savedOffset
        }

        let limit = max(200, maximumCharacters)
        var remaining = limit
        var page: [Entry] = []
        while index < matching.count, remaining > 0 {
            let text = matching[index].primaryText
            let total = text.count
            let left = total - offset
            // A text that would fit on a page of its own is not split.
            if left > remaining, left <= limit, !page.isEmpty { break }
            let part = String(text.dropFirst(offset).prefix(remaining))
            page.append(Entry(link: matching[index], text: part, offset: offset, totalCharacters: total))
            remaining -= max(part.count, 1)
            if offset + part.count < total {
                offset += part.count
            } else {
                index += 1
                offset = 0
            }
        }
        entries = page
        nextCursor = index < matching.count ? "\(fingerprint).\(index).\(offset)" : nil
    }

    /// Names are compared without vowels, quotation marks and letter case.
    private static func searchable(_ value: String) -> String {
        HebrewTextNormalizer.normalize(text: value, preserveGershayim: false).normalizedText.lowercased()
    }

    private static func fingerprint(_ links: [TorahLinkedSource]) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for link in links {
            for byte in "\(link.id)|\(link.primaryText.count)\n".utf8 { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3 }
        }
        return String(hash, radix: 36)
    }
}

public extension TorahLinkedSource {
    /// The name a learner knows the commentary by, in Hebrew when there is one.
    var commentatorName: String { hebrewCollectiveTitle ?? collectiveTitle ?? sourceHebrewRef ?? sourceRef }
}

public extension TorahLinkedTextPage {
    /// What the agent reads. It states what is partial and what is left, so that
    /// an explanation is never built on the opening words of a commentary.
    func modelText(for passage: String) -> String {
        guard !commentators.isEmpty else {
            return "The provider returned no commentaries or related sources for \(passage)."
        }
        var lines = ["Commentaries and related sources for \(passage):"]
        lines += commentators.map { "- \($0.name) (\($0.category)): \($0.count)" }
        if entries.isEmpty {
            lines.append("None of them matches the requested commentators.")
        }
        for entry in entries {
            lines.append("")
            lines.append("## \(entry.link.commentatorName), \(entry.link.sourceHebrewRef ?? entry.link.sourceRef)")
            lines.append("Locator: \(entry.link.sourceRef)")
            if entry.totalCharacters == 0 {
                lines.append("[The provider gave no text for this source. Read it with torah_get_section.]")
                continue
            }
            if entry.offset > 0 { lines.append("[Continued from character \(entry.offset).]") }
            lines.append(entry.text)
            if !entry.reachesEnd {
                lines.append("[Not the whole text: \(entry.offset + entry.text.count) of \(entry.totalCharacters) characters so far.]")
            }
        }
        lines.append("")
        if let nextCursor {
            lines.append("There is more text. Call again with the same arguments and cursor \"\(nextCursor)\", "
                + "or name the commentators you need.")
        } else {
            lines.append("This is the end of the \(matchingCount) requested texts.")
        }
        return lines.joined(separator: "\n")
    }
}
