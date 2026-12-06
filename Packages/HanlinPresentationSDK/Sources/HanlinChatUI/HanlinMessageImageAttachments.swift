#if canImport(UIKit)
import SwiftUI
import UIKit
import HanlinLocalization
import HanlinPresentationKit

/// Original user/assistant attachment strips and native image menus.
/// The host retains photo-library authority and document routing.
public struct HanlinMessageImageAttachments: View {
    private let images: [UIImage]?
    private let isAssistant: Bool
    private let temporaryRecord: Bool
    private let onOpen: ((UIImage) -> Void)?
    private let copyImage: ((UIImage) -> Void)?
    private let saveImage: ((UIImage) -> Void)?
    private let inlineMaxWidth: CGFloat?

    public init(images: [UIImage], isAssistant: Bool = false, temporaryRecord: Bool = false,
                onOpen: ((UIImage) -> Void)? = nil, copyImage: ((UIImage) -> Void)? = nil,
                saveImage: ((UIImage) -> Void)? = nil, inlineMaxWidth: CGFloat? = nil) {
        self.images = images; self.isAssistant = isAssistant
        self.temporaryRecord = temporaryRecord; self.onOpen = onOpen
        self.copyImage = copyImage; self.saveImage = saveImage
        self.inlineMaxWidth = inlineMaxWidth
    }

    public var body: some View {
        if isAssistant { assistantBody }
        else if let width = inlineMaxWidth { inlineUserBody(width: width) }
        else { userBody }
    }

    private func imageActions(for image: UIImage) -> [HanlinMessageAction] {
        var actions: [HanlinMessageAction] = []
        if let copyImage {
            actions.append(.init(id: "copy-image",
                title: String(localized: "复制图片", bundle: HanlinLocalization.bundle),
                symbol: "square.on.square") { copyImage(image) })
        }
        if let saveImage {
            actions.append(.init(id: "save-image",
                title: String(localized: "保存图片", bundle: HanlinLocalization.bundle),
                symbol: "square.and.arrow.down") { saveImage(image) })
        }
        return actions
    }

    /// Natural-aspect, borderless user media. The explicit opt-in preserves
    /// the existing attachment strip contract for other SDK consumers.
    private func inlineUserBody(width: CGFloat) -> some View {
        let media = images ?? []
        let limit = max(1, min(320, width))
        let columns = media.count > 1 ? 2 : 1
        let tileWidth = (limit - CGFloat(columns - 1) * 6) / CGFloat(columns)
        return VStack(alignment: .trailing, spacing: 6) {
            ForEach(Array(stride(from: 0, to: media.count, by: columns)), id: \.self) { start in
                HStack(alignment: .top, spacing: 6) {
                    ForEach(start..<min(start + columns, media.count), id: \.self) { index in
                        let image = media[index]
                        let size = Self.inlineSize(image.size, maxWidth: tileWidth, maxHeight: 320)
                        Button { onOpen?(image) } label: {
                            Image(uiImage: image)
                                .resizable().scaledToFit()
                                .frame(width: size.width, height: size.height)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            HanlinMessageActionMenu(actions: imageActions(for: image))
                        }
                        .accessibilityLabel(String(localized: "Image", bundle: HanlinLocalization.bundle))
                        .accessibilityIdentifier("hanlin-sent-image-\(index)")
                    }
                }
            }
        }
    }

    public static func inlineSize(_ original: CGSize, maxWidth: CGFloat, maxHeight: CGFloat) -> CGSize {
        guard original.width > 0, original.height > 0,
              original.width.isFinite, original.height.isFinite else { return CGSize(width: 1, height: 1) }
        let scale = min(1, max(1, maxWidth) / original.width, max(1, maxHeight) / original.height)
        return CGSize(width: original.width * scale, height: original.height * scale)
    }

    private var userBody: some View {
        VStack(alignment: .leading, spacing: 6) {
            // 图片显示区域
            if let images = images, !images.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(images.indices, id: \.self) { index in
                            Image(uiImage: images[index])
                                .resizable()
                                .scaledToFill()
                                .frame(width: 120, height: 120)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                                .contextMenu {
                                    HanlinMessageActionMenu(actions: imageActions(for: images[index]))
                                }
                                .onTapGesture { onOpen?(images[index]) }
                        }
                    }
                }
                .frame(
                    idealWidth: CGFloat(min(Double(images.count), 2.5) * 126 - 6),
                    maxWidth: CGFloat(min(Double(images.count), 2.5) * 126 - 6)
                )
                .frame(height: 120)
                .cornerRadius(14)
            }
        }
        .padding(6)
        .background(temporaryRecord ? .primary.opacity(0.9) : Color.hanlinHLBlue.opacity(0.9))
        .clipShape(HanlinMessageCorners(topLeft: 20, topRight: 20, bottomLeft: 20, bottomRight: 5))
    }
    private var assistantBody: some View {
        VStack(alignment: .leading, spacing: 6) {
            // 图片显示区域
            if let images = images, !images.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(images.indices, id: \.self) { index in
                            Image(uiImage: images[index])
                                .resizable()
                                .scaledToFill()
                                .frame(width: 200, height: 200)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                                .contextMenu {
                                    HanlinMessageActionMenu(actions: imageActions(for: images[index]))
                                }
                                .onTapGesture { onOpen?(images[index]) }
                        }
                    }
                }
                .frame(
                    idealWidth: CGFloat(min(Double(images.count), 2.5) * 206 - 6),
                    maxWidth: CGFloat(min(Double(images.count), 2.5) * 206 - 6)
                )
                .frame(height: 200)
                .cornerRadius(14)
            }
        }
        .padding(6)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(Color.hanlinHLBluefont.opacity(0.3), lineWidth: 1)
        )
        .cornerRadius(20)
    }
}
#endif
