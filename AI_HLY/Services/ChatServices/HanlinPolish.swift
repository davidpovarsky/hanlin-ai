import Foundation

enum HanlinPolish {
    struct Request: Identifiable {
        let id = UUID()
        let context: String
        let owner: UUID
        let revision: UUID
        let text: String
        let selection: NSRange

        private var range: Range<String.Index>? {
            selection.length == 0 ? text.startIndex..<text.endIndex : Range(selection, in: text)
        }

        var input: String { range.map { String(text[$0]) } ?? "" }

        func edit(_ replacement: String, context: String, owner: UUID, revision: UUID)
            -> (text: String, selection: NSRange)? {
            guard self.context == context, self.owner == owner, self.revision == revision,
                  let range, !replacement.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            let cursor = text[..<range.lowerBound].utf16.count + replacement.utf16.count
            return (text.replacingCharacters(in: range, with: replacement), NSRange(location: cursor, length: 0))
        }
    }

    struct Review {
        private(set) var generation: UUID?
        private(set) var result: String?

        mutating func begin() -> UUID? {
            guard generation == nil else { return nil }
            result = nil
            generation = UUID()
            return generation
        }

        mutating func invalidate() {
            generation = nil
            result = nil
        }

        mutating func complete(_ id: UUID, output: String) {
            guard generation == id else { return }
            generation = nil
            if !output.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { result = output }
        }

        mutating func take() -> String? {
            defer { result = nil }
            return result
        }

        @MainActor
        mutating func apply(_ callback: @MainActor (String) throws -> Void) rethrows {
            guard let result = take() else { return }
            try callback(result)
        }
    }

    /// EOF is transport termination, not proof that a replacement is complete.
    static func stream<Lines: AsyncSequence & Sendable>(_ lines: Lines) -> AsyncThrowingStream<String, Error>
        where Lines.Element == String {
        AsyncThrowingStream { continuation in
            let producer = Task {
                do {
                    for try await line in lines {
                        try Task.checkCancellation()
                        guard line.hasPrefix("data:") else { continue }
                        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                        if payload == "[DONE]" { continuation.finish(); return }
                        guard let event = try? JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [String: Any],
                              event["error"] == nil,
                              let choices = event["choices"] as? [[String: Any]] else {
                            throw URLError(.cannotParseResponse)
                        }
                        guard let choice = choices.first else { continue }
                        // A later stop or [DONE] cannot repair a missing fragment or a refusal.
                        if let raw = choice["delta"], !(raw is NSNull) {
                            guard let delta = raw as? [String: Any] else {
                                throw URLError(.cannotParseResponse)
                            }
                            if let refusal = delta["refusal"], !(refusal is NSNull),
                               (refusal as? String) != "" {
                                throw URLError(.badServerResponse)
                            }
                            if let content = delta["content"], !(content is NSNull) {
                                guard let text = content as? String else {
                                    throw URLError(.cannotParseResponse)
                                }
                                continuation.yield(text)
                            }
                        }
                        if let reason = choice["finish_reason"], !(reason is NSNull) {
                            guard (reason as? String) == "stop" else { throw URLError(.badServerResponse) }
                            continuation.finish()
                            return
                        }
                    }
                    try Task.checkCancellation()
                    throw URLError(.networkConnectionLost)
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in producer.cancel() }
        }
    }
}
