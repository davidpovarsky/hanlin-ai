#if canImport(UIKit)
import SwiftUI
import UIKit
import HanlinLocalization
import HanlinPresentationKit

/// Original document attachment cards; the host owns access and opening.
public struct HanlinMessageDocumentAttachments: View {
    private let documents: [URL]?
    private let temporaryRecord: Bool
    private let forkAction: HanlinMessageAction?
    private let onOpen: (() -> Void)?
    private let inlineMaxWidth: CGFloat?
    private let thumbnail: UIImage?
    @Environment(\.layoutDirection) private var direction
    public init(documents: [URL], temporaryRecord: Bool = false, inlineMaxWidth: CGFloat? = nil,
                thumbnail: UIImage? = nil, forkAction: HanlinMessageAction? = nil, onOpen: (() -> Void)? = nil) {
        self.forkAction = forkAction
        self.documents = documents; self.temporaryRecord = temporaryRecord; self.onOpen = onOpen
        self.inlineMaxWidth = inlineMaxWidth; self.thumbnail = thumbnail
    }
    public var body: some View {
        if let width = inlineMaxWidth { inlineBody(width: width) }
        else { originalBody }
    }

    private var originalBody: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let documents = documents, !documents.isEmpty {
                VStack(spacing: 6) {
                    ForEach(documents, id: \.self) { documentURL in
                        HStack(spacing: 6) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(fileColor(for: documentURL.pathExtension))
                                    .frame(width: 34, height: 34)

                                Image(systemName: fileIcon(for: documentURL.pathExtension))
                                    .renderingMode(.template)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 24, height: 24)
                                    .foregroundColor(.white)
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text(documentURL.deletingPathExtension().lastPathComponent)
                                    .font(HanlinTypography.caption)
                                    .foregroundColor(.primary)
                                    .lineLimit(1) // 限制为 1 行
                                    .truncationMode(.tail) // 文字过长时显示省略号
                                Text(documentURL.pathExtension.uppercased())
                                    .font(HanlinTypography.caption2)
                                    .foregroundColor(.primary)
                                    .lineLimit(1) // 限制为 1 行
                                    .truncationMode(.tail) // 文字过长时显示省略号
                            }
                        }
                        .padding(8)
                        .frame(minWidth: 0, idealWidth: 180, maxWidth: 180, alignment: .leading)
                        .background(Color(.systemBackground).opacity(0.9))
                        .cornerRadius(14)
                    }
                }
                .onTapGesture { onOpen?() }
                .contextMenu {
                    if let onOpen {
                        Button(action: onOpen) {
                            Label(hanlin: "文件文本", systemImage: "text.document")
                        }
                    }
                    if !temporaryRecord, let forkAction {
                        HanlinMessageActionMenu(actions: [forkAction])
                    }
                }
                .cornerRadius(14)
            }
        }
        .padding(6)
        .background(temporaryRecord ? .primary.opacity(0.8) : Color.hanlinHLBlue.opacity(0.8))
        .clipShape(HanlinMessageCorners(topLeft: 20, topRight: 20, bottomLeft: 20, bottomRight: 5))
    }

    /// Clean, individually tappable file rows; no surrounding card.
    /// Anchor both file rows and filenames to the message's physical edge.
    private func inlineBody(width: CGFloat) -> some View {
        let right: HorizontalAlignment = direction == .rightToLeft ? .leading : .trailing
        return VStack(alignment: right, spacing: 4) {
            ForEach(documents ?? [], id: \.self) { url in
                Button { onOpen?() } label: {
                    HStack(spacing: 9) {
                        Group {
                            if let thumbnail {
                                Image(uiImage: thumbnail).resizable().scaledToFit()
                            } else {
                                Image(systemName: fileIcon(for: url.pathExtension))
                                    .font(.system(size: 28))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .frame(width: 42, height: 42)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(url.lastPathComponent)
                                .font(HanlinTypography.footnote)
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Text(url.pathExtension.uppercased())
                                .font(HanlinTypography.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .layoutPriority(1)
                    }
                    .padding(.vertical, 2)
                    .frame(maxWidth: max(1, width), alignment: .leading)
                    .contentShape(Rectangle())
                    // File names and icons form a stable, physical LTR row;
                    // bidirectional text shaping remains native.
                    .environment(\.layoutDirection, .leftToRight)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(url.lastPathComponent)
                .accessibilityIdentifier("hanlin-sent-file")
                .contextMenu {
                    if let onOpen {
                        Button(action: onOpen) {
                            Label(hanlin: "文件文本", systemImage: "text.document")
                        }
                    }
                    ShareLink(item: url)
                }
            }
        }
    }

    private func fileColor(for fileExtension: String) -> Color {
        switch fileExtension.lowercased() {
        case "pdf":
            return Color.hanlinHLRed.opacity(0.9)
        case "doc", "docx":
            return Color.hanlinHLBluefont.opacity(0.9)
        case "ppt", "pptx":
            return Color.hanlinHLOrange.opacity(0.9)
        case "xls", "xlsx":
            return Color.hanlinHLGreen.opacity(0.9)
        case "txt", "md", "json":
            return Color.hanlinHLBrown.opacity(0.9)
        default:
            return Color.hanlinHLBluefont.opacity(0.9)
        }
    }

    // 文件图标
    private func fileIcon(for fileExtension: String) -> String {
        switch fileExtension.lowercased() {
        case "pdf":
            return "text.rectangle.page"
        case "doc", "docx":
            return "doc.text"
        case "ppt", "pptx":
            return "richtext.page"
        case "xls", "xlsx":
            return "chart.bar.horizontal.page"
        case "txt", "md", "json":
            return "text.page"
        default:
            return "doc" // 其他默认文档
        }
    }

}
#endif
