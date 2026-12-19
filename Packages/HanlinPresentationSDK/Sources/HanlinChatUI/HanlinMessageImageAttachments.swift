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
    private let forkAction: HanlinMessageAction?
    private let onOpen: ((UIImage) -> Void)?
    private let copyImage: ((UIImage) -> Void)?
    private let saveImage: ((UIImage) -> Void)?
    private let inlineMaxWidth: CGFloat?
    private let sendFrameKeys: [String]
    private let sendFrameStore: HanlinSendFrameStore?
    @Environment(\.layoutDirection) private var direction

    public init(images: [UIImage], isAssistant: Bool = false, temporaryRecord: Bool = false,
                onOpen: ((UIImage) -> Void)? = nil, copyImage: ((UIImage) -> Void)? = nil,
                saveImage: ((UIImage) -> Void)? = nil, inlineMaxWidth: CGFloat? = nil, sendFrameKeys: [String] = [], sendFrameStore: HanlinSendFrameStore? = nil,
                forkAction: HanlinMessageAction? = nil) {
        self.forkAction = forkAction
        self.images = images; self.isAssistant = isAssistant
        self.temporaryRecord = temporaryRecord; self.onOpen = onOpen
        self.copyImage = copyImage; self.saveImage = saveImage
        self.inlineMaxWidth = inlineMaxWidth
        self.sendFrameKeys = sendFrameKeys; self.sendFrameStore = sendFrameStore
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
        if !isAssistant, !temporaryRecord, let forkAction { actions.append(forkAction) }
        return actions
    }

    /// Single images retain their aspect ratio. Multiple images form a
    /// compact, right-anchored gallery of equal square previews, with the
    /// original uncropped image available through the existing open action.
    private func inlineUserBody(width: CGFloat) -> some View {
        let media = images ?? []
        let right: HorizontalAlignment = direction == .rightToLeft ? .leading : .trailing
        let columns = min(3, max(1, media.count))
        let gap: CGFloat = 5
        let limit = max(1, min(420, width))
        let side = max(1, min(136, (limit - CGFloat(columns - 1) * gap) / CGFloat(columns)))
        let galleryWidth = CGFloat(columns) * side + CGFloat(columns - 1) * gap
        return VStack(alignment: right, spacing: gap) {
            if media.count == 1, let image = media.first {
                inlineImage(image, index: 0,
                    size: Self.inlineSize(image.size, maxWidth: min(240, limit), maxHeight: 272), crop: false)
            } else {
                ForEach(Array(stride(from: 0, to: media.count, by: columns)), id: \.self) { start in
                    HStack(spacing: gap) {
                        ForEach(start..<min(start + columns, media.count), id: \.self) { index in
                            inlineImage(media[index], index: index,
                                size: CGSize(width: side, height: side), crop: true)
                        }
                    }
                    .frame(width: galleryWidth, alignment: Alignment(horizontal: right, vertical: .center))
                }
            }
        }
    }

    private func inlineImage(_ image: UIImage, index: Int, size: CGSize, crop: Bool) -> some View {
        Button { onOpen?(image) } label: {
            // A fixed, independent layout surface owns both the clip and
            // the touch/VoiceOver rectangle. The oversized aspect-fill
            // image is only an overlay; it cannot enlarge the button.
            Color.clear
                .frame(width: size.width, height: size.height)
                .overlay {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: crop ? .fill : .fit)
                        .frame(width: size.width, height: size.height)
                        .clipped()
                        .accessibilityHidden(true)
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hanlinSendFrame(sendFrameKeys.indices.contains(index) ? sendFrameKeys[index] : nil, store: sendFrameStore)
        .contextMenu {
            HanlinMessageActionMenu(actions: imageActions(for: image))
        }
        .accessibilityLabel(String(localized: "Image", bundle: HanlinLocalization.bundle))
        .accessibilityIdentifier("hanlin-sent-image-\(index)")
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
