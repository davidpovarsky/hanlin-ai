import CryptoKit
import Foundation
import SwiftData
import SwiftUI
import HanlinPresentationKit

/// A personal bookmark, deliberately independent of KnowledgeRecords and agent memory.
/// Scalar source IDs keep the snapshot after the original conversation is deleted.
@Model
final class ChatSavedExcerpt {
    var id: UUID = UUID()
    var chatRecordID: UUID?
    var messageID: UUID?
    var groupID: UUID?
    var runID: UUID?
    var createdAt: Date = Date()
    var sourceTitle: String = ""
    var sourceMarkdown: String = ""
    var sourceDigest: String = ""
    var quote: String = ""
    var prefix: String = ""
    var suffix: String = ""
    var renderedText: String?
    var renderedLocation: Int?
    var renderedLength: Int?
    var sourceBlockID: String?
    var utf16Location: Int?
    var utf16Length: Int?

    init(source: ChatExcerptSource, markdown: String, quote: String, selection: ChatTextQuote? = nil) {
        renderedText = selection?.renderedText
        renderedLocation = selection?.range.location
        renderedLength = selection?.range.length
        sourceBlockID = selection?.sourceBlockID
        chatRecordID = source.chatRecordID
        messageID = source.messageID
        groupID = source.groupID
        runID = source.runID
        sourceTitle = source.title
        sourceMarkdown = markdown
        sourceDigest = Self.digest(markdown)
        self.quote = quote
        // A renderer supplies selected *visible* text, which need not be contiguous Markdown.
        // Store offsets only when the source has one exact match; never invent an ambiguous range.
        if let range = Self.uniqueQuoteRange(quote, in: markdown) {
            let nsRange = NSRange(range, in: markdown)
            utf16Location = nsRange.location
            utf16Length = nsRange.length
            prefix = String(markdown[..<range.lowerBound].suffix(48))
            suffix = String(markdown[range.upperBound...].prefix(48))
        }
    }

    static func uniqueQuoteRange(
        _ quote: String, in source: String, prefix: String = "", suffix: String = ""
    ) -> Range<String.Index>? {
        guard !quote.isEmpty else { return nil }
        let sourceText = source as NSString
        var offset = 0
        var match: Range<String.Index>?
        while offset < sourceText.length {
            let found = sourceText.range(of: quote, options: .literal,
                range: NSRange(location: offset, length: sourceText.length - offset))
            guard found.location != NSNotFound else { break }
            // Advance one UTF-16 unit so overlapping occurrences count too.
            offset = found.location + 1
            guard sourceText.rangeOfComposedCharacterSequences(for: found) == found,
                  let candidate = Range(found, in: source),
                  source[..<candidate.lowerBound].utf16.suffix(prefix.utf16.count).elementsEqual(prefix.utf16),
                  source[candidate.upperBound...].utf16.prefix(suffix.utf16.count).elementsEqual(suffix.utf16) else { continue }
            guard match == nil else { return nil }
            match = candidate
        }
        return match
    }

    var isWholeMessage: Bool {
        renderedLocation == nil && quote.utf16.elementsEqual(sourceMarkdown.utf16)
    }

    static func digest(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    @MainActor
    @discardableResult
    static func save(source: ChatExcerptSource, markdown: String, quote: String, selection: ChatTextQuote? = nil, in context: ModelContext) throws -> ChatSavedExcerpt {
        let chatID = source.chatRecordID
        let messageID = source.messageID
        let digest = digest(markdown)
        let candidates = try context.fetch(FetchDescriptor<ChatSavedExcerpt>(predicate: #Predicate {
            $0.chatRecordID == chatID && $0.messageID == messageID && $0.sourceDigest == digest && $0.quote == quote
        }))
        // Swift String equality folds canonical equivalents. Rendered offsets
        // belong to the exact UTF-16 snapshot, even after a streaming update.
        func sameSnapshot(_ lhs: String?, _ rhs: String?) -> Bool {
            guard let lhs, let rhs else { return lhs == nil && rhs == nil }
            return lhs.utf16.elementsEqual(rhs.utf16)
        }
        if let existing = candidates.first(where: {
            $0.sourceBlockID == selection?.sourceBlockID && $0.renderedLocation == selection?.range.location
                && $0.renderedLength == selection?.range.length && sameSnapshot($0.renderedText, selection?.renderedText)
                && $0.quote.utf16.elementsEqual(quote.utf16)
        }) { return existing }
        let excerpt = ChatSavedExcerpt(source: source, markdown: markdown, quote: quote, selection: selection)
        context.insert(excerpt)
        do { try context.save() }
        catch { context.delete(excerpt); throw error }
        return excerpt
    }
}

struct ChatExcerptSource: Sendable {
    let chatRecordID: UUID?
    let messageID: UUID
    let groupID: UUID?
    let runID: UUID?
    let title: String
}

extension EnvironmentValues {
    @Entry var chatExcerptSource: ChatExcerptSource? = nil
    @Entry var chatAttachReplyQuote: (@MainActor @Sendable (String, ChatTextQuote?) -> Void)? = nil
    @Entry var chatSourceDestination: ChatSourceDestination? = nil
    @Entry var chatOpenSavedSource: (@MainActor (ChatRecords, ChatSourceDestination) -> Void)? = nil
    @Entry var chatMarkdownSelectionActivity: (@MainActor @Sendable (UUID, Bool) -> Void)? = nil
    @Entry var chatMarkdownDidRender: (@MainActor @Sendable (UUID) -> Void)? = nil
}

/// Rendered offsets are never confused with Markdown-source offsets.
struct ChatTextQuote: Sendable, Equatable {
    let text: String
    let renderedText: String
    let range: NSRange
    let sourceBlockID: String?

    var isExactRenderedRange: Bool {
        let rendered = renderedText as NSString
        guard !text.isEmpty, range.location >= 0, range.length > 0, range.location <= rendered.length,
              range.length <= rendered.length - range.location,
              rendered.rangeOfComposedCharacterSequences(for: range) == range else { return false }
        return rendered.substring(with: range).utf16.elementsEqual(text.utf16)
    }
}

struct ChatSourceDestination: Sendable, Equatable, Identifiable {
    let id = UUID()
    let chatRecordID: UUID
    let messageID: UUID
    let quote: String
    let sourceDigest: String
    let selection: ChatTextQuote?
    private let prefix: String
    private let suffix: String

    enum Surface {
        case original
        case translation
    }

    init(replyQuote: HanlinMessageQuote, markdown: String) {
        chatRecordID = replyQuote.conversationID
        messageID = replyQuote.messageID
        quote = replyQuote.text
        sourceDigest = ChatSavedExcerpt.digest(markdown)
        prefix = ""
        suffix = ""
        if let rendered = replyQuote.renderedText, let range = replyQuote.range {
            let candidate = ChatTextQuote(text: replyQuote.text, renderedText: rendered,
                range: range, sourceBlockID: replyQuote.sourceBlockID)
            selection = candidate.isExactRenderedRange ? candidate : nil
        } else { selection = nil }
    }

    init?(excerpt: ChatSavedExcerpt) {
        guard let chatID = excerpt.chatRecordID, let messageID = excerpt.messageID else { return nil }
        self.chatRecordID = chatID
        self.messageID = messageID
        quote = excerpt.quote
        sourceDigest = excerpt.sourceDigest
        prefix = excerpt.prefix
        suffix = excerpt.suffix
        if let rendered = excerpt.renderedText, let location = excerpt.renderedLocation,
           let length = excerpt.renderedLength, location >= 0, length > 0, location <= rendered.utf16.count,
           length <= rendered.utf16.count - location {
            let saved = ChatTextQuote(text: excerpt.quote, renderedText: rendered,
                range: NSRange(location: location, length: length), sourceBlockID: excerpt.sourceBlockID)
            selection = saved.isExactRenderedRange ? saved : nil
        } else { selection = nil }
    }


    /// Revalidate the exact captured rows at action time; UUID lookup alone cannot
    /// authorize a replacement object or a message moved into another conversation.
    @MainActor
    @discardableResult
    func openOriginalSource(
        excerpt: ChatSavedExcerpt,
        record: ChatRecords,
        message: ChatMessages,
        in context: ModelContext,
        perform: @MainActor (ChatRecords, ChatSourceDestination) -> Void
    ) throws -> Bool {
        guard excerpt.modelContext === context, !excerpt.isDeleted,
              record.modelContext === context, !record.isDeleted,
              message.modelContext === context, !message.isDeleted else { return false }

        let excerptID = excerpt.id
        let selectedRecordID: UUID? = chatRecordID
        let selectedMessageID = messageID
        guard excerpt.chatRecordID == selectedRecordID, excerpt.messageID == selectedMessageID,
              record.id == selectedRecordID, message.id == selectedMessageID else { return false }

        var excerpts = FetchDescriptor<ChatSavedExcerpt>(predicate: #Predicate { $0.id == excerptID })
        var records = FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == selectedRecordID })
        var messages = FetchDescriptor<ChatMessages>(predicate: #Predicate { $0.id == selectedMessageID })
        excerpts.fetchLimit = 2
        records.fetchLimit = 2
        messages.fetchLimit = 2
        let currentExcerpts = try context.fetch(excerpts)
        let currentRecords = try context.fetch(records)
        let currentMessages = try context.fetch(messages)
        guard currentExcerpts.count == 1, currentExcerpts.first === excerpt,
              currentRecords.count == 1, currentRecords.first === record,
              currentMessages.count == 1, currentMessages.first === message,
              excerpt.modelContext === context, !excerpt.isDeleted,
              record.modelContext === context, !record.isDeleted,
              message.modelContext === context, !message.isDeleted,
              excerpt.chatRecordID == selectedRecordID, excerpt.messageID == selectedMessageID,
              record.id == selectedRecordID, message.id == selectedMessageID,
              message.record === record,
              record.messages?.contains(where: { $0 === message }) == true else { return false }

        perform(record, self)
        return true
    }

    func matchingSurface(original: String, translation: String) -> Surface? {
        if matchesSnapshot(original) { return .original }
        if !translation.isEmpty, matchesSnapshot(translation) { return .translation }
        let originalMatches = containsContextualQuote(in: original)
        let translationMatches = containsContextualQuote(in: translation)
        guard originalMatches != translationMatches else { return nil }
        return originalMatches ? .original : .translation
    }

    func permitsStoredSelection(in markdown: String) -> Bool {
        selection != nil && (matchesSnapshot(markdown) || containsContextualQuote(in: markdown))
    }

    private func matchesSnapshot(_ markdown: String) -> Bool {
        ChatSavedExcerpt.digest(markdown) == sourceDigest
    }

    private func containsContextualQuote(in markdown: String) -> Bool {
        guard selection != nil, !prefix.isEmpty || !suffix.isEmpty else { return false }
        return ChatSavedExcerpt.uniqueQuoteRange(quote, in: markdown, prefix: prefix, suffix: suffix) != nil
    }
}
