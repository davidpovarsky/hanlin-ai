import SwiftUI
import UIKit
import QuickLook
import HanlinChatUI
import HanlinPresentationKit
import HanlinPlatformContracts

// The original OrganizerDock had a back layer under the composer and a
// separate handle. Keep that relationship but use measured accessory content.
enum LabDrawerGeometry {
    static let handle: CGFloat = 32

    static func automaticLimit(_ available: CGFloat) -> CGFloat {
        min(160, max(0, available) * 0.25)
    }

    static func maximum(_ available: CGFloat, input: CGFloat) -> CGFloat {
        max(0, min(available * 0.65, available - input - 62))
    }

    static func height(available: CGFloat, input: CGFloat, natural: CGFloat, manual: CGFloat?) -> CGFloat {
        let maxHeight = maximum(available, input: input)
        return max(0, min(maxHeight, max(handle, min(natural, manual ?? automaticLimit(available)))))
    }
}

struct LabImageAttachment: Identifiable {
    let id = UUID()
    let image: UIImage
}

struct LabFileAttachment: Identifiable {
    let id: UUID
    let url: URL
    let name: String
    let directory: URL

    static func localCopy(_ source: URL) throws -> Self {
        let id = UUID()
        let granted = source.startAccessingSecurityScopedResource()
        defer { if granted { source.stopAccessingSecurityScopedResource() } }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("HanlinLabAttachments", isDirectory: true).appendingPathComponent(id.uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let destination = folder.appendingPathComponent(source.lastPathComponent)
        do {
            try FileManager.default.copyItem(at: source, to: destination)
            return .init(id: id, url: destination, name: source.lastPathComponent, directory: folder)
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
    }

    func retire() { try? FileManager.default.removeItem(at: directory) }
}

enum LabAttachmentPreview: Identifiable {
    case image(LabImageAttachment)
    case file(LabFileAttachment)

    var id: UUID {
        switch self {
        case .image(let value): value.id
        case .file(let value): value.id
        }
    }
}

struct LabQuickLook: UIViewControllerRepresentable {
    let file: URL
    func makeCoordinator() -> Coordinator { Coordinator(file: file) }
    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return controller
    }
    func updateUIViewController(_ controller: QLPreviewController, context: Context) {
        context.coordinator.file = file
        controller.reloadData()
    }
    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        var file: URL
        init(file: URL) { self.file = file }
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem { file as NSURL }
    }
}

struct LabImageViewer: View {
    let image: UIImage
    let hebrew: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1
    @GestureState private var zoom: CGFloat = 1
    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                ScrollView([.horizontal, .vertical]) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .scaleEffect(scale * zoom)
                        .frame(width: geo.size.width * scale, height: geo.size.height * scale)
                        .gesture(MagnifyGesture().updating($zoom) { value, state, _ in
                            state = value.magnification
                        }.onEnded { value in
                            scale = min(5, max(1, scale * value.magnification))
                        })
                        .onTapGesture(count: 2) { scale = scale > 1 ? 1 : 2 }
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .background(Color.black)
            .navigationTitle(hebrew ? "תמונה" : "Image")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(hebrew ? "סגור" : "Done") { dismiss() }
                }
            }
        }
    }
}

/// Images and files retain the production ChatViewBottom presentation:
/// 80pt rounded thumbnails, red remove control, trailing add-image tile,
/// horizontal document capsules and original SDK capability strips.
struct LabActiveDrawerContent: View {
    let hebrew: Bool
    let images: [LabImageAttachment]
    let files: [LabFileAttachment]
    let store: LabPluginStore
    let width: CGFloat
    let onPreview: (LabAttachmentPreview) -> Void
    let removeImage: (UUID) -> Void
    let removeFile: (UUID) -> Void
    let addPhoto: () -> Void
    let addCamera: () -> Void
    let editCapability: (HanlinCapabilityAttachment) -> Void
    let editMode: (String) -> Void

    private var modeChips: [HanlinDetachedCapability] {
        var values: [HanlinDetachedCapability] = []
        if store.searchEnabled { values.append(.search) }
        if store.thinkingEnabled { values.append(.thinking) }
        if store.creationEnabled { values.append(.creative) }
        return values
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !images.isEmpty { imageRow }
            if !files.isEmpty { documentRow }
            if !store.attachments.isEmpty {
                HanlinCapabilityAttachmentChips(attachments: store.attachments,
                    capabilities: store.descriptors, onEdit: editCapability,
                    onRemove: store.removeAttachment)
            }
            if !modeChips.isEmpty {
                HanlinDetachedCapabilityChips(capabilities: modeChips, availableWidth: width,
                    canDisable: { _ in true },
                    actionTitle: { _ in hebrew ? "כבה" : "Turn off" },
                    open: { editMode(page($0)) },
                    disable: {
                        switch $0 {
                        case .search: store.searchEnabled = false
                        case .thinking: store.thinkingEnabled = false
                        case .creative: store.creationEnabled = false
                        default: break
                        }
                    })
                    .padding(.horizontal, 12)
            }
            if store.parametersChanged {
                Button { editMode("parameters") } label: {
                    Label(hebrew ? "פרמטרים" : "Parameters", systemImage: "slider.horizontal.3")
                        .font(HanlinTypography.caption2.weight(.medium))
                        .foregroundStyle(HanlinMorphStyle.blue)
                        .padding(.horizontal, 10)
                        .frame(height: 32)
                        .background(HanlinMorphStyle.blue.opacity(0.13), in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 12)
                .contextMenu {
                    Button(hebrew ? "איפוס" : "Reset", role: .destructive) { store.resetParameters() }
                }
                .accessibilityIdentifier("lab-active-parameters")
            }
        }
        .padding(.vertical, 3)
    }

    private func page(_ mode: HanlinDetachedCapability) -> String {
        switch mode {
        case .search: "search"
        case .thinking: "thinking"
        default: "creation"
        }
    }

    private var imageRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(images) { item in
                    ZStack(alignment: .topTrailing) {
                        Button { onPreview(.image(item)) } label: {
                            Image(uiImage: item.image)
                                .resizable().scaledToFill()
                                .frame(width: 80, height: 80)
                                .clipShape(RoundedRectangle(cornerRadius: 15))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(hebrew ? "הצגת תמונה" : "Preview image")
                        .accessibilityIdentifier("lab-preview-image-" + item.id.uuidString)
                        Button { removeImage(item.id) } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 20))
                                .foregroundStyle(Color(uiColor: .systemRed))
                                .background(.background, in: Circle())
                                .frame(width: 44, height: 44, alignment: .topTrailing)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(hebrew ? "הסר תמונה" : "Remove image")
                        .accessibilityIdentifier("lab-remove-image-" + item.id.uuidString)
                    }
                    .accessibilityElement(children: .contain)
                }
                Menu {
                    Button(action: addCamera) { Label(hebrew ? "מצלמה" : "Camera", systemImage: "camera") }
                    Button(action: addPhoto) { Label(hebrew ? "תמונות" : "Photos", systemImage: "photo") }
                } label: {
                    Image(systemName: "plus.circle")
                        .font(.system(size: 30))
                        .foregroundStyle(HanlinMorphStyle.azure)
                        .frame(width: 80, height: 80)
                        .background(HanlinMorphStyle.blue.opacity(0.1), in: RoundedRectangle(cornerRadius: 20))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("lab-drawer-add-photo")
            }
            .padding(6)
        }
        .background(Color(uiColor: .systemBackground).opacity(0.6), in: RoundedRectangle(cornerRadius: 20))
        .padding(.horizontal, 12)
    }

    private var documentRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(files) { file in
                    HStack(spacing: 6) {
                        Button { onPreview(.file(file)) } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "doc.text").foregroundStyle(HanlinMorphStyle.azure)
                                Text(file.name).foregroundStyle(.secondary)
                                    .lineLimit(1).truncationMode(.middle)
                            }
                            .font(HanlinTypography.footnote)
                            .frame(minHeight: 32)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("lab-preview-file-" + file.id.uuidString)
                        Button { removeFile(file.id) } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(Color(uiColor: .systemRed))
                                .frame(width: 32, height: 32)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(hebrew ? "הסר " + file.name : "Remove " + file.name)
                        .accessibilityIdentifier("lab-remove-file-" + file.id.uuidString)
                    }
                    .padding(6)
                    .background(Color(uiColor: .systemBackground).opacity(0.6), in: RoundedRectangle(cornerRadius: 20))
                }
            }
        }
        .padding(.horizontal, 12)
    }
}
