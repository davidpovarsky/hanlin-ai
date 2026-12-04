#if canImport(SwiftUI) && canImport(UIKit) && canImport(WebKit)
import A2UICore
import Foundation
import HanlinLocalization
import SwiftUI

/// Resolves only source-supplied strings through the original SDK bindings. The
/// original DTO validates URLs and byte bounds; no media identity is synthesized.
@MainActor
struct HanlinA2UIYouTubePreviewContent {
    let video: HanlinYouTubeVideo
    let preview: HanlinYouTubePreview

    init?(node: Node) {
        let values = ResolvedDictionary(node.properties)
        guard let source = values.string(for: "url"), source.utf8.count <= 2048,
              let url = URL(string: source), let video = HanlinYouTubeVideo(url: url) else { return nil }
        let poster = values.string(for: "posterUrl")
        let caption = values.string(for: "caption")
        // A supplied but unresolved or non-string value is unavailable. An
        // absent value or an explicit empty string keeps the DTO's nil meaning.
        guard (values["posterUrl"] == nil || poster != nil),
              (values["caption"] == nil || caption != nil),
              let preview = HanlinYouTubePreview(posterURL: poster, caption: caption) else { return nil }
        self.video = video
        self.preview = preview
    }
}

@MainActor
struct HanlinA2UIYouTubePreview: View {
    let node: Node

    var body: some View {
        HanlinA2UILocalMedia {
            if let content = HanlinA2UIYouTubePreviewContent(node: node) {
                // The original player owns video identity and the separate
                // poster consent identity. Metadata updates do not reset it here.
                HanlinYouTubePlayerView(video: content.video, preview: content.preview)
            } else {
                ContentUnavailableView(hanlin: "Video unavailable", systemImage: "video.slash",
                    description: Text("This video link is not supported.", bundle: HanlinLocalization.bundle))
            }
        }
    }
}
#endif
