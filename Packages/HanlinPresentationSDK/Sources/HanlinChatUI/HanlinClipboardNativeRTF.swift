#if canImport(UIKit) || canImport(AppKit)
import Foundation
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// Semantic runs from the existing clipboard Markdown AST traversal. No HTML
/// import, network request, serialized OpenUI program or view snapshot.
struct HanlinClipboardStyledRun: Equatable, Sendable {
    var text: String
    var bold = false
    var italic = false
    var strike = false
    var code = false
    var heading: Int?
    var link: String?

    init(_ text: String) { self.text = text }
}

enum HanlinClipboardNativeRTF {
    // Keep the synchronous system pasteboard operation bounded. HTML/plain
    // remain available for longer answers and whenever the native writer fails.
    static let maximumTextBytes = 256 * 1024
    static let maximumRuns = 20_000

    @MainActor
    static func data(plainText: String, runs: [HanlinClipboardStyledRun]) -> Data? {
        guard !plainText.isEmpty, plainText.utf8.count <= maximumTextBytes,
              !runs.isEmpty, runs.count <= maximumRuns else { return nil }

        struct FontKey: Hashable {
            let bold: Bool
            let italic: Bool
            let code: Bool
            let heading: Int?
        }
        #if canImport(UIKit)
        var fonts: [FontKey: UIFont] = [:]
        #else
        var fonts: [FontKey: NSFont] = [:]
        #endif
        let output = NSMutableAttributedString(string: "")
        for run in runs where !run.text.isEmpty {
            let key = FontKey(bold: run.bold, italic: run.italic, code: run.code, heading: run.heading)
            let typeface = fonts[key] ?? font(for: run)
            fonts[key] = typeface
            var attributes: [NSAttributedString.Key: Any] = [.font: typeface]
            if run.strike { attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
            if let destination = run.link, let url = URL(string: destination),
               ["http", "https", "mailto"].contains(url.scheme?.lowercased() ?? ""),
               url.user == nil, url.password == nil {
                attributes[.link] = url
            }
            output.append(NSAttributedString(string: run.text, attributes: attributes))
        }

        // The AST export's plainText trims only outer whitespace. Crop the
        // styled text at the identical boundary; never export divergent text.
        let string = output.string
        let range: NSRange
        if string == plainText {
            range = NSRange(location: 0, length: output.length)
        } else {
            guard string.trimmingCharacters(in: .whitespacesAndNewlines) == plainText else { return nil }
            range = (string as NSString).range(of: plainText, options: [.literal])
            guard range.location != NSNotFound else { return nil }
        }
        let trimmed = output.attributedSubstring(from: range)
        return try? trimmed.data(from: NSRange(location: 0, length: trimmed.length),
                                 documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
    }

    #if canImport(UIKit)
    private static func font(for run: HanlinClipboardStyledRun) -> UIFont {
        let size: CGFloat = run.heading.map { max(15, 25 - CGFloat(min(6, max(1, $0))) * 2) } ?? 14
        let weight: UIFont.Weight = run.bold || run.heading != nil ? .bold : .regular
        let base = run.code ? UIFont.monospacedSystemFont(ofSize: size, weight: weight)
                            : UIFont.systemFont(ofSize: size, weight: weight)
        guard run.italic,
              let descriptor = base.fontDescriptor.withSymbolicTraits(
                base.fontDescriptor.symbolicTraits.union(.traitItalic)) else { return base }
        return UIFont(descriptor: descriptor, size: size)
    }
    #else
    private static func font(for run: HanlinClipboardStyledRun) -> NSFont {
        let size: CGFloat = run.heading.map { max(15, 25 - CGFloat(min(6, max(1, $0))) * 2) } ?? 14
        let weight: NSFont.Weight = run.bold || run.heading != nil ? .bold : .regular
        let base = run.code ? NSFont.monospacedSystemFont(ofSize: size, weight: weight)
                            : NSFont.systemFont(ofSize: size, weight: weight)
        return run.italic ? NSFontManager.shared.convert(base, toHaveTrait: .italicFontMask) : base
    }
    #endif
}
#endif
