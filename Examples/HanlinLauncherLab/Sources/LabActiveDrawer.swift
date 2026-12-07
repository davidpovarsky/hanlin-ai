import SwiftUI
import UIKit
import QuickLook
import QuickLookThumbnailing
import UniformTypeIdentifiers
import ZIPFoundation
import ImageIO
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
    // Capture the original provider's icon before the security scope ends.
    // It is local presentation data, not a persisted provider URL.
    var providerIcon: UIImage? = nil
    // Decode a bounded image preview once at import; retain the original file.
    var imagePreview: UIImage? = nil

    @MainActor static func importedCopy(_ source: URL) async throws -> Self {
        let granted = source.startAccessingSecurityScopedResource()
        defer { if granted { source.stopAccessingSecurityScopedResource() } }
        var copy = try localCopy(source)
        if source.pathExtension.lowercased() == "ipa" {
            copy.providerIcon = await LabIPAFilePresentation.providerIcon(for: source)
        }
        return copy
    }

    @MainActor static func localCopy(_ source: URL) throws -> Self {
        let id = UUID()
        let granted = source.startAccessingSecurityScopedResource()
        defer { if granted { source.stopAccessingSecurityScopedResource() } }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("HanlinLabAttachments", isDirectory: true).appendingPathComponent(id.uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let destination = folder.appendingPathComponent(source.lastPathComponent)
        do {
            try FileManager.default.copyItem(at: source, to: destination)
            return .init(id: id, url: destination, name: source.lastPathComponent, directory: folder,
                         imagePreview: imagePreview(at: destination))
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
    }

    @MainActor static func imagePreview(at url: URL) -> UIImage? {
        guard let type = UTType(filenameExtension: url.pathExtension), type.conforms(to: .image),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 2048,
                kCGImageSourceCreateThumbnailWithTransform: true
              ] as CFDictionary) else { return nil }
        return UIImage(cgImage: thumbnail)
    }

    @MainActor func retire() { LabFileThumbnailCache.shared.remove(id); try? FileManager.default.removeItem(at: directory) }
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

/// Present Apple's own preview controller in a full-screen navigation
/// controller, including its standard preview/share controls and a Done
/// button that dismisses the fullScreenCover.
struct LabQuickLook: UIViewControllerRepresentable {
    let file: URL
    let hebrew: Bool
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator {
        Coordinator(file: file, onDone: { dismiss() })
    }
    func makeUIViewController(context: Context) -> UINavigationController {
        let preview = QLPreviewController()
        preview.dataSource = context.coordinator
        let done = UIBarButtonItem(image: UIImage(systemName: "xmark"), style: .plain,
                                   target: context.coordinator, action: #selector(Coordinator.close))
        done.tintColor = .label
        done.accessibilityLabel = hebrew ? "סגור" : "Close"
        done.accessibilityIdentifier = "lab-quicklook-done"
        preview.navigationItem.leftBarButtonItem = done
        let controller = UINavigationController(rootViewController: preview)
        controller.modalPresentationStyle = .fullScreen
        return controller
    }
    func updateUIViewController(_ controller: UINavigationController, context: Context) {
        guard context.coordinator.file != file,
              let preview = controller.viewControllers.first as? QLPreviewController else { return }
        context.coordinator.file = file
        preview.reloadData()
    }
    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        var file: URL
        let onDone: () -> Void
        init(file: URL, onDone: @escaping () -> Void) {
            self.file = file
            self.onDone = onDone
        }
        @objc func close() { onDone() }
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

/// Resolve the actual bundled icon from an IPA using the repository's
/// existing ZIPFoundation dependency. Only a bounded plist and candidate
/// image entries are read; nothing is installed or expanded to disk.
enum LabIPAIcon {
    private static let maximumImageBytes = 8 * 1024 * 1024
    private static let maximumPlistBytes = 2 * 1024 * 1024

    nonisolated static func imageData(at url: URL) -> Data? {
        guard let archive = try? Archive(url: url, accessMode: .read) else { return nil }
        var entries: [Entry] = []
        for entry in archive {
            if Task.isCancelled || entries.count >= 30_000 { return nil }
            entries.append(entry)
        }
        let roots = entries.filter { entry in
            let path = entry.path.split(separator: "/", omittingEmptySubsequences: false)
            return entry.type == .file && path.count == 3 && path[0] == "Payload"
                && path[1].hasSuffix(".app") && path[2] == "Info.plist"
        }
        guard roots.count == 1, let root = roots.first,
              let plist = read(root, from: archive, limit: maximumPlistBytes),
              let info = (try? PropertyListSerialization.propertyList(from: plist, format: nil)) as? [String: Any] else { return nil }
        let prefix = String(root.path.dropLast("Info.plist".count))
        var names = Set<String>()
        func collect(_ dictionary: [String: Any]) {
            for name in dictionary["CFBundleIconFiles"] as? [String] ?? [] { names.insert(name) }
            for key in ["CFBundleIconFile", "CFBundleIconName"] {
                if let name = dictionary[key] as? String { names.insert(name) }
            }
        }
        collect(info)
        for key in ["CFBundleIcons~ipad", "CFBundleIcons"] {
            if let icons = info[key] as? [String: Any],
               let primary = icons["CFBundlePrimaryIcon"] as? [String: Any] { collect(primary) }
        }
        let bases = names.map { ($0 as NSString).lastPathComponent }
            .map { $0.lowercased().hasSuffix(".png") ? String($0.dropLast(4)) : $0 }
            .filter { !$0.isEmpty }
        var candidates: [(Entry, Int)] = []
        for entry in entries where entry.type == .file && entry.path.hasPrefix(prefix) {
            let name = String(entry.path.dropFirst(prefix.count))
            guard !name.contains("/"), name.lowercased().hasSuffix(".png"),
                  entry.uncompressedSize <= UInt64(maximumImageBytes) else { continue }
            let stem = String(name.dropLast(4)).lowercased()
            let declared = bases.contains { base in
                let b = base.lowercased()
                return stem == b || stem.hasPrefix(b + "@") || stem.hasPrefix(b + "~")
                    || (stem.hasPrefix(b) && stem.dropFirst(b.count).first?.isNumber == true)
            }
            let standard = stem.hasPrefix("appicon") || stem.hasPrefix("icon")
            guard declared || standard else { continue }
            candidates.append((entry, (declared ? 100 : 0) + (stem.contains("@3x") ? 6 : stem.contains("@2x") ? 4 : 2)))
        }
        for entry in entries where entry.type == .file && ["iTunesArtwork", "iTunesArtwork@2x", "iTunesArtwork.png"].contains(entry.path) {
            candidates.append((entry, 1))
        }
        let sorted = candidates.sorted { $0.1 == $1.1
            ? $0.0.uncompressedSize > $1.0.uncompressedSize : $0.1 > $1.1 }
        for (entry, _) in sorted.prefix(12) {
            if Task.isCancelled { return nil }
            guard let data = read(entry, from: archive, limit: maximumImageBytes),
                  let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  let width = properties[kCGImagePropertyPixelWidth] as? Int,
                  let height = properties[kCGImagePropertyPixelHeight] as? Int,
                  width > 0, height > 0, width <= 4096, height <= 4096,
                  abs(width - height) <= max(width,height) / 10,
                  let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceThumbnailMaxPixelSize: 240,
                    kCGImageSourceCreateThumbnailWithTransform: true
                  ] as CFDictionary) else { continue }
            let result = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(result, UTType.png.identifier as CFString, 1, nil) else { continue }
            CGImageDestinationAddImage(destination, thumbnail, nil)
            if CGImageDestinationFinalize(destination) { return result as Data }
        }
        return nil
    }

    nonisolated private static func read(_ entry: Entry, from archive: Archive, limit: Int) -> Data? {
        guard entry.type == .file, entry.uncompressedSize <= UInt64(limit) else { return nil }
        var output = Data()
        do {
            let crc = try archive.extract(entry, bufferSize: 65_536, skipCRC32: false) { chunk in
                guard !Task.isCancelled, chunk.count <= limit - output.count else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                output.append(chunk)
            }
            return crc == entry.checksum ? output : nil
        } catch { return nil }
    }
}

/// The Files document association and an app's embedded icon are
/// different things. Public Quick Look APIs may return only a generic
/// grey representation. Prefer the original provider's usable artwork,
/// then the actual bundled icon, then this lab's chosen IPA type artwork.
@MainActor
private enum LabIPAFilePresentation {
    static func providerIcon(for source: URL) async -> UIImage? {
        let request = QLThumbnailGenerator.Request(fileAt: source,
            size: CGSize(width: 80, height: 80), scale: 3, representationTypes: .icon)
        request.iconMode = true
        if let type = try? source.resourceValues(forKeys: [.contentTypeKey]).contentType {
            request.contentType = type
        }
        if let representation = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request),
           hasArtwork(representation.uiImage) {
            return representation.uiImage
        }
        let controller = UIDocumentInteractionController(url: source)
        return controller.icons.sorted {
            $0.size.width * $0.size.height > $1.size.width * $1.size.height
        }.first(where: hasArtwork)
    }

    // A grey generic placeholder must not win over the real icon or
    // the deliberate file-type fallback. This test is only for provider
    // representations, never for an explicitly declared bundled icon.
    private static func hasArtwork(_ image: UIImage) -> Bool {
        guard let cg = image.cgImage else { return false }
        var pixels = [UInt8](repeating: 0, count: 16 * 16 * 4)
        let created = pixels.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(data: raw.baseAddress, width: 16, height: 16,
                bitsPerComponent: 8, bytesPerRow: 16 * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(cg, in: CGRect(x: 0, y: 0, width: 16, height: 16))
            return true
        }
        guard created else { return false }
        var colored = 0
        for i in stride(from: 0, to: pixels.count, by: 4) where pixels[i+3] > 128 {
            let rgb = [Int(pixels[i]), Int(pixels[i+1]), Int(pixels[i+2])]
            if (rgb.max() ?? 0) - (rgb.min() ?? 0) > 40 { colored += 1 }
        }
        return colored >= 15
    }

    // Explicit display-only IPA association fallback requested for the
    // lab. Extracted from official SideStore 0.7.0-alpha (prior QA).
    // This does not assert SideStore is installed or the system default.
    static var handlerArtwork: UIImage? { UIImage(named: "IPAHandlerSideStore") }
}

/// Cache actual system-produced representations, keyed by the immutable
/// local attachment ID. Morphing never starts another thumbnail request.
@MainActor
final class LabFileThumbnailCache {
    static let shared = LabFileThumbnailCache()
    @MainActor final class Entry: NSObject {
        let image: UIImage
        let source: String
        init(_ image: UIImage, _ source: String) {
            self.image = image
            self.source = source
        }
    }
    private let images = NSCache<NSUUID, Entry>()
    private var requests: [UUID: Task<Entry?, Never>] = [:]
    private init() { images.totalCostLimit = 20 * 1024 * 1024 }

    func cached(_ id: UUID) -> Entry? { images.object(forKey: id as NSUUID) }

    func remove(_ id: UUID) {
        requests.removeValue(forKey: id)?.cancel()
        images.removeObject(forKey: id as NSUUID)
    }

    func thumbnail(_ file: LabFileAttachment) async -> Entry? {
        if let entry = cached(file.id) { return entry }
        if let task = requests[file.id] { return await task.value }
        let task = Task { @MainActor () -> Entry? in
            let type = UTType(filenameExtension: file.url.pathExtension)
            let preview = type?.conforms(to: .pdf) == true || type?.conforms(to: .image) == true
            let request = QLThumbnailGenerator.Request(fileAt: file.url,
                size: CGSize(width: 80, height: 80), scale: 3,
                representationTypes: .all)
            request.iconMode = !preview
            let entry: Entry?
            if file.url.pathExtension.lowercased() == "ipa", let providerIcon = file.providerIcon {
                entry = Entry(providerIcon, "ipa-provider-icon")
            } else if file.url.pathExtension.lowercased() == "ipa" {
                let url = file.url
                let extraction = Task.detached(priority: .utility) { LabIPAIcon.imageData(at: url) }
                let iconData = await withTaskCancellationHandler {
                    await extraction.value
                } onCancel: { extraction.cancel() }
                if let iconData, let icon = UIImage(data: iconData) {
                    entry = Entry(icon, "ipa-app-icon")
                } else if let handler = LabIPAFilePresentation.handlerArtwork {
                    entry = Entry(handler, "ipa-handler-fallback")
                } else {
                    entry = UIImage(systemName: "doc.zipper").map { Entry($0, "system-glyph") }
                }
            } else {
                do {
                    let representation = try await QLThumbnailGenerator.shared.generateBestRepresentation(for: request)
                    entry = Entry(representation.uiImage, representation.type == .icon ? "system-icon" : "quick-look-thumbnail")
                } catch {
                    let controller = UIDocumentInteractionController(url: file.url)
                    let icon = controller.icons.max { a,b in
                        a.size.width * a.size.height < b.size.width * b.size.height
                    }
                    entry = icon.map { Entry($0, "system-icon") }
                }
            }
            guard !Task.isCancelled, FileManager.default.fileExists(atPath: file.url.path) else { return nil }
            if let entry {
                let cost = (entry.image.cgImage?.bytesPerRow ?? 320) * (entry.image.cgImage?.height ?? 240)
                images.setObject(entry, forKey: file.id as NSUUID, cost: cost)
            }
            return entry
        }
        requests[file.id] = task
        let result = await task.value
        requests.removeValue(forKey: file.id)
        return result
    }
}

/// Fixed-size tile content shared by the normal drawer and the expanded
/// native glass surface; system thumbnail arrival does not change layout.
private struct LabFileTile: View {
    let file: LabFileAttachment
    let hebrew: Bool
    let onPreview: () -> Void
    let onRemove: () -> Void
    var sendFrameStore: HanlinSendFrameStore? = nil
    @State private var entry: LabFileThumbnailCache.Entry?
    @State private var thumbnailFinished = false

    var body: some View {
        VStack(spacing: 4) {
            ZStack(alignment: .topTrailing) {
                Button(action: onPreview) {
                    Group {
                        if let thumbnail = entry?.image {
                            Image(uiImage: thumbnail).resizable().scaledToFit()
                                .clipShape(RoundedRectangle(cornerRadius: file.url.pathExtension.lowercased() == "ipa" ? 12 : 0))
                                .padding(entry?.source == "system-glyph" ? 20 : 5)
                        } else {
                            // Native system glyph only if the file provider
                            // has not returned a representation yet.
                            Image(systemName: "doc").font(.system(size: 37, weight: .light)).foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: 80, height: 80)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(file.name)
                .accessibilityValue(ProcessInfo.processInfo.arguments.contains("-LabDrawerGeometryQA")
                    ? (entry?.source ?? (thumbnailFinished ? "system-glyph" : "pending"))
                    : (hebrew ? "קובץ מצורף" : "Attached file"))
                .accessibilityIdentifier("lab-preview-file-" + file.id.uuidString)
                .hanlinSendFrame("source:" + file.id.uuidString, store: sendFrameStore)
                Button(action: onRemove) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(Color(uiColor: .systemRed))
                        .background(.background, in: Circle())
                        .frame(width: 44, height: 44, alignment: .topTrailing)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(hebrew ? "הסר " + file.name : "Remove " + file.name)
                .accessibilityIdentifier("lab-remove-file-" + file.id.uuidString)
            }
            Text(file.name)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: 80, height: 16)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain)
        .task(id: file.id) {
            if let cached = LabFileThumbnailCache.shared.cached(file.id) { entry = cached; thumbnailFinished = true; return }
            let result = await LabFileThumbnailCache.shared.thumbnail(file)
            guard !Task.isCancelled else { return }
            entry = result
            thumbnailFinished = true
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
    let addFile: () -> Void
    let editCapability: (HanlinCapabilityAttachment) -> Void
    let editMode: (String) -> Void
    var sendFrameStore: HanlinSendFrameStore? = nil

    private var modeChips: [HanlinDetachedCapability] {
        var values: [HanlinDetachedCapability] = []
        if store.searchEnabled { values.append(.search) }
        if store.thinkingEnabled { values.append(.thinking) }
        if store.creationEnabled { values.append(.creative) }
        return values
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !images.isEmpty || !files.isEmpty { attachmentRow }
            if !store.attachments.isEmpty {
                HanlinCapabilityAttachmentChips(attachments: store.attachments,
                    capabilities: store.descriptors, onEdit: editCapability,
                    onRemove: store.removeAttachment, onChipFrame: { id, frame in
                        sendFrameStore?.record(frame, for: "source:capability:" + id.uuidString)
                    })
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

    private var attachmentRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 8) {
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
                        .hanlinSendFrame("source:" + item.id.uuidString, store: sendFrameStore)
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
                ForEach(files) { file in
                    LabFileTile(file: file, hebrew: hebrew,
                        onPreview: { onPreview(.file(file)) },
                        onRemove: { removeFile(file.id) }, sendFrameStore: sendFrameStore)
                }
                Menu {
                    Button(action: addFile) { Label(hebrew ? "קבצים" : "Files", systemImage: "doc") }.disabled(files.count >= 5)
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
        .padding(.horizontal, 12)
    }
}

/// Adapter for the canonical SDK's borderless sent-document presentation.
struct LabSentFileRow: View {
    let file: LabFileAttachment
    let width: CGFloat
    let onOpen: () -> Void
    @State private var thumbnail: UIImage?

    var body: some View {
        HanlinMessageDocumentAttachments(documents: [file.url], inlineMaxWidth: width,
            thumbnail: thumbnail, onOpen: onOpen)
            .task(id: file.id) {
                if let cached = LabFileThumbnailCache.shared.cached(file.id) {
                    thumbnail = cached.image
                } else {
                    let result = await LabFileThumbnailCache.shared.thumbnail(file)
                    if !Task.isCancelled { thumbnail = result?.image }
                }
            }
    }
}
