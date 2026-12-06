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

    // Require substantial deliberate upward travel even for a one-item
    // drawer. Ordinary height adjustment stays in the rear layer.
    static func morphProgress(upward: CGFloat, start: CGFloat, maximum: CGFloat) -> CGFloat {
        let onset = max(90, min(160, maximum - start))
        return min(1, max(0, (upward - onset) / 96))
    }

    static func displayedHeight(available: CGFloat, input: CGFloat, natural: CGFloat,
                                manual: CGFloat?, progress: CGFloat) -> CGFloat {
        let base = height(available: available, input: input, natural: natural, manual: manual)
        return min(maximum(available, input: input), base + 48 * progress)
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

/// Content/handle only. The original extracted OrganizerDock SDK host owns
/// both the rear material and the foreground composer. No independent card.
/// Natural-size measurement preserves the approved continuous height rules.
struct LabActiveDrawerViewport<Content: View>: View {
    let hebrew: Bool
    let available: CGFloat
    let inputHeight: CGFloat
    let count: Int
    let estimatedNatural: CGFloat
    @Binding var naturalHeight: CGFloat
    @Binding var manualHeight: CGFloat?
    @Binding var morphProgress: CGFloat
    let onMorphOpen: () -> Void
    @ViewBuilder let content: () -> Content
    @State private var dragStart: CGFloat?
    @GestureState private var dragging = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var natural: CGFloat { max(LabDrawerGeometry.handle, naturalHeight > 0 ? naturalHeight : estimatedNatural) }
    private var height: CGFloat { LabDrawerGeometry.displayedHeight(available: available, input: inputHeight, natural: natural, manual: manualHeight, progress: morphProgress) }
    private var maxHeight: CGFloat { min(natural, LabDrawerGeometry.maximum(available, input: inputHeight)) }
    private var autoHeight: CGFloat { LabDrawerGeometry.height(available: available, input: inputHeight, natural: natural, manual: nil) }
    private var collapsed: Bool { height <= LabDrawerGeometry.handle + 1 }
    private var overflowing: Bool { natural > height + 1 }

    var body: some View {
        VStack(spacing: 0) {
            handle
            if height > LabDrawerGeometry.handle + 1 {
                if manualHeight != nil && height >= maxHeight - 1 {
                    ScrollView(.vertical, showsIndicators: overflowing) { measuredContent }
                        .scrollBounceBehavior(.basedOnSize)
                        .frame(height: max(0, height - LabDrawerGeometry.handle), alignment: .top)
                } else {
                    measuredContent
                        .frame(height: max(0, height - LabDrawerGeometry.handle), alignment: .top)
                        .clipped()
                        .contentShape(Rectangle())
                }
            } else {
                // Keep layout measurement alive while closed, without exposing
                // hidden descendants to touch or VoiceOver.
                measuredContent
                    .frame(height: 0).clipped().hidden()
                    .accessibilityHidden(true).allowsHitTesting(false)
            }
        }
        .frame(height: height, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("lab-active-drawer")
    }

    private var measuredContent: some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { proxy in proxy.size.height } action: { value in
                let total = value + LabDrawerGeometry.handle
                if total.isFinite, total >= LabDrawerGeometry.handle, abs(total - naturalHeight) > 0.5 {
                    naturalHeight = total
                }
            }
    }

    private var handle: some View {
        Button(action: toggle) {
            ZStack {
                Capsule().fill(Color.primary.opacity(0.24))
                    .frame(width: 36, height: 4)
                if collapsed || overflowing {
                    HStack {
                        Spacer()
                        Text(collapsed ? (hebrew ? "\(count) פריטים" : "\(count) items") : (hebrew ? "גרור להרחבה" : "Drag to expand"))
                            .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .padding(.horizontal, 13)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: LabDrawerGeometry.handle)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .highPriorityGesture(DragGesture(minimumDistance: 7, coordinateSpace: .global)
            .updating($dragging) { _, state, _ in state = true }
            .onChanged { value in
                guard abs(value.translation.height) >= abs(value.translation.width) else { return }
                let start = dragStart ?? height
                if dragStart == nil { dragStart = start }
                let upward = -value.translation.height
                manualHeight = min(maxHeight, max(LabDrawerGeometry.handle, start + upward))
                morphProgress = LabDrawerGeometry.morphProgress(upward: upward, start: start, maximum: maxHeight)
            }
            .onEnded { value in
                let start = dragStart ?? height
                let progress = LabDrawerGeometry.morphProgress(upward: -value.translation.height, start: start, maximum: maxHeight)
                dragStart = nil
                withAnimation(reduceMotion ? nil : .spring(response: 0.48, dampingFraction: 0.87)) {
                    if progress >= 0.65 && abs(value.translation.height) >= abs(value.translation.width) {
                        onMorphOpen()
                    }
                    morphProgress = 0
                }
            })
        .onChange(of: dragging) { _, active in
            if !active {
                dragStart = nil
                if morphProgress > 0 {
                    withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.85)) { morphProgress = 0 }
                }
            }
        }
        .accessibilityLabel(hebrew ? "ידית מגירת פריטים פעילים" : "Active items drawer handle")
        .accessibilityValue("\(Int(height.rounded())) pt")
        .accessibilityHint(hebrew ? "גרור למעלה להרחבה, גרור משמעותית לפתיחת פריטים פעילים במרכז הפעולות." : "Drag up to resize; pull further to open active items in the action center.")
        .accessibilityIdentifier("lab-drawer-handle")
        .accessibilityAction(named: Text(hebrew ? "פתח פריטים פעילים" : "Open active items")) { onMorphOpen() }
        .accessibilityAdjustableAction { adjustment in
            switch adjustment {
            case .increment: manualHeight = min(maxHeight, height + 72)
            case .decrement: manualHeight = max(LabDrawerGeometry.handle, height - 72)
            @unknown default: break
            }
        }
    }

    private func toggle() {
        withAnimation(reduceMotion ? nil : .spring(response: 0.48, dampingFraction: 0.87)) {
            if collapsed { manualHeight = nil }
            else if height < maxHeight - 1 { manualHeight = maxHeight }
            else { manualHeight = LabDrawerGeometry.handle }
            // In a keyboard-constrained viewport, auto can already be collapsed.
            if collapsed && autoHeight <= LabDrawerGeometry.handle + 1 { manualHeight = maxHeight }
        }
    }
}
