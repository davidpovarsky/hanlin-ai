import Foundation
#if !HANLIN_YOUTUBE_PREVIEW_PORTABLE_RUNNER
import Testing
import HanlinA2UI
#endif

private enum YouTubePreviewCheckFailure: Error { case rejected(String) }

private enum YouTubePreviewChecks {
    static func require(_ condition: @autoclosure () -> Bool, _ context: String) throws {
        if !condition() { throw YouTubePreviewCheckFailure.rejected(context) }
    }

    static func suppliedPreviewPreservesURLAndUnicodeText() throws {
        let raw = "https://cdn.example.com/poster?signature=opaque%2Bvalue&size=large"
        let caption = "שָׁלוֹם — Preview 👩🏽‍💻"
        guard let preview = HanlinYouTubePreview(posterURL: raw, caption: caption) else {
            throw YouTubePreviewCheckFailure.rejected("Valid supplied preview rejected")
        }
        try require(preview.posterURL?.absoluteString == raw, "Opaque source bytes changed")
        try require(preview.caption == caption, "Unicode caption changed")
        try require(HanlinYouTubePreview()?.posterURL == nil, "Absent poster inferred")
        try require(HanlinYouTubePreview()?.caption == nil, "Absent caption inferred")
        try require(HanlinYouTubePreview(posterURL: "", caption: " \n ")?.caption == nil, "Empty caption retained")
        try require(HanlinYouTubePreview(caption: caption)?.posterURL == nil, "Caption inferred a poster")
        try require(HanlinYouTubePreview(posterURL: raw)?.caption == nil, "Poster inferred attribution")
    }

    static func suppliedPreviewRetainsOriginalAdmissionAndBounds() throws {
        for url in ["file:///private/poster.png", "https://user:secret@cdn.example.com/a", "https://127.0.0.1/a"] {
            try require(HanlinYouTubePreview(posterURL: url, caption: "Source caption") == nil,
                "Preview bypassed original URL admission")
        }
        let prefix = "https://cdn.example.com/"
        let maximum = prefix + String(repeating: "a", count: 2048 - prefix.utf8.count)
        try require(HanlinYouTubePreview(posterURL: maximum) != nil, "Maximum poster URL rejected")
        try require(HanlinYouTubePreview(posterURL: maximum + "a") == nil, "Oversized poster URL admitted")
        try require(HanlinYouTubePreview(caption: String(repeating: "a", count: 2048)) != nil, "Maximum caption rejected")
        try require(HanlinYouTubePreview(caption: String(repeating: "a", count: 2049)) == nil, "Oversized caption admitted")
        let hebrew = String(repeating: "ש", count: 1024)
        try require(HanlinYouTubePreview(caption: hebrew)?.caption == hebrew, "Valid UTF8 boundary changed")
        try require(HanlinYouTubePreview(caption: hebrew + "ש") == nil, "Oversized Unicode caption was truncated")
    }
}

#if HANLIN_YOUTUBE_PREVIEW_PORTABLE_RUNNER
@main
enum YouTubePreviewPortableRunner {
    static func main() throws {
        try YouTubePreviewChecks.suppliedPreviewPreservesURLAndUnicodeText()
        print("EXECUTED_PASS suppliedPreviewPreservesURLAndUnicodeText")
        try YouTubePreviewChecks.suppliedPreviewRetainsOriginalAdmissionAndBounds()
        print("EXECUTED_PASS suppliedPreviewRetainsOriginalAdmissionAndBounds")
    }
}
#else
@Suite("Source-supplied YouTube preview metadata")
struct HanlinYouTubePreviewTests {
    @Test func suppliedPreviewPreservesURLAndUnicodeText() throws {
        try YouTubePreviewChecks.suppliedPreviewPreservesURLAndUnicodeText()
    }
    @Test func suppliedPreviewRetainsOriginalAdmissionAndBounds() throws {
        try YouTubePreviewChecks.suppliedPreviewRetainsOriginalAdmissionAndBounds()
    }
}
#endif
