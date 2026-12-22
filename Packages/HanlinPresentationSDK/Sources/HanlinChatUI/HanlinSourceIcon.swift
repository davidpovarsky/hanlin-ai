#if canImport(SwiftUI)
import Foundation
import HanlinPlatformContracts
import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// The same bounded favicon surface is used by source badges, lists and tools.
public struct HanlinSourceIcon: View {
    public let url: URL?
    @State private var imageData: Data?

    public init(url: URL?) { self.url = url }

    public var body: some View {
        Group {
            if let image {
                image.resizable().scaledToFit()
            } else {
                Image(systemName: "globe").hanlinSecondaryForeground()
            }
        }
        .frame(width: 16, height: 16)
        .accessibilityHidden(true)
        .task(id: url) {
            imageData = nil
            guard let url, url.scheme?.lowercased() == "https" else { return }
            let data = try? await HanlinIconThumbnailLoader.png(from: url)
            guard !Task.isCancelled else { return }
            imageData = data
        }
    }

    private var image: Image? {
        guard let imageData else { return nil }
        #if canImport(UIKit)
        return UIImage(data: imageData).map { Image(uiImage: $0) }
        #elseif canImport(AppKit)
        return NSImage(data: imageData).map { Image(nsImage: $0) }
        #else
        return nil
        #endif
    }
}
#endif
