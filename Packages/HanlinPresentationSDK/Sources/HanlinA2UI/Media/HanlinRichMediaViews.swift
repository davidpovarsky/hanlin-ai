import HanlinLocalization
#if canImport(UIKit)
import A2UICore
import HanlinPresentationKit
import SwiftUI
import UIKit
import QuickLook

func hanlinRichMediaString(_ key: String) -> String {
    String(localized: String.LocalizationValue(key), table: "RichMediaUI", bundle: HanlinLocalization.bundle)
}

public struct HanlinGalleryImage: Identifiable, Hashable {
    public let id: String
    public let image: URL
    public let source: URL
    public let title: String
    public let description: String

    public init(id: String, image: URL, source: URL, title: String, description: String) {
        self.id = id
        self.image = image
        self.source = source
        self.title = title
        self.description = description
    }

    @MainActor
    public static func items(in node: Node) -> [Self] {
        guard let values = node.array(for: "items"), !values.isEmpty, values.count <= 10 else { return [] }
        var result: [Self] = []
        for value in values {
            guard let dictionary = value as? ResolvedDictionary else { return [] }
            let item = Node(id: node.id, type: "GalleryItem", properties: dictionary.storage)
            guard let id = item.string(for: "id"), !id.isEmpty, id.utf8.count <= 128,
                  let rawImage = item.string(for: "url"), let image = HanlinRemoteMediaURL(rawImage)?.url,
                  let rawSource = item.string(for: "sourceUrl"), let source = HanlinRemoteMediaURL(rawSource)?.url,
                  let description = item.string(for: "description"), !description.isEmpty,
                  description.utf8.count <= 2048, !result.contains(where: { $0.id == id }) else { return [] }
            result.append(Self(id: id, image: image, source: source,
                title: String((item.string(for: "title") ?? description).prefix(512)), description: description))
        }
        return result
    }
}

public struct HanlinSourceCardDescriptor: Hashable {
    public let source: URL
    public let title: String?
    public let summary: String?
    public let thumbnail: URL?

    @MainActor
    public init?(node: Node) {
        guard let raw = node.string(for: "url"), let source = HanlinRemoteMediaURL(raw)?.url else { return nil }
        self.source = source
        title = node.string(for: "title").map { String($0.prefix(512)) }
        summary = node.string(for: "description").map { String($0.prefix(2048)) }
        if let raw = node.string(for: "thumbnailUrl"), !raw.isEmpty {
            guard let thumbnail = HanlinRemoteMediaURL(raw)?.url else { return nil }
            self.thumbnail = thumbnail
        } else { thumbnail = nil }
    }
}

@MainActor
public struct HanlinImageGallery: View {
    public let items: [HanlinGalleryImage]

    public init(items: [HanlinGalleryImage]) { self.init(items: items, store: .shared) }

    // The original view and actor are also used by the mounted lifetime fixture.
    init(items: [HanlinGalleryImage], store: HanlinRichMediaStore) {
        self.items = items
        self.store = store
        _admissions = State(initialValue: items.reduce(into: [ImageIdentity: UUID]()) {
            $0[ImageIdentity($1)] = UUID()
        })
    }

    private struct ImageIdentity: Hashable {
        let id: String
        let image: URL
        init(_ item: HanlinGalleryImage) { id = item.id; image = item.image }
    }

    private let store: HanlinRichMediaStore
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.scenePhase) private var scenePhase
    @State private var requested = false
    @State private var files: [ImageIdentity: HanlinRichMediaStore.ImagePresentationLease] = [:]
    @State private var admissions: [ImageIdentity: UUID]
    @State private var appearanceID: UUID?
    @State private var isVisible = false
    @State private var selected: URL?

    private var active: Bool { isEnabled && scenePhase == .active }
    private var orderedFiles: [URL] { items.compactMap { files[ImageIdentity($0)]?.file.url } }
    private var previewSelection: Binding<URL?> {
        Binding(get: { selected }, set: { value in
            guard value == nil || files.values.contains(where: { $0.file.url == value }) else { return }
            selected = value
        })
    }

    public var body: some View {
        let appearance = appearanceID
        VStack(alignment: .leading, spacing: 12) {
            if !requested {
                Button { requested = true } label: {
                    Label(hanlinRichMediaString("Load images"), systemImage: "photo.on.rectangle")
                        .frame(minHeight: 44)
                }
                    .buttonStyle(.bordered)
                    .disabled(!active)
            }
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 16) {
                    ForEach(items) { item in
                        let identity = ImageIdentity(item)
                        let admission = admissions[identity]
                        VStack(alignment: .leading, spacing: 6) {
                            HanlinRichMediaThumbnail(url: item.image, description: item.description,
                                requested: requested && active && appearance != nil && admission != nil,
                                onResourceLoaded: { resource in
                                    guard accepts(identity, admission: admission, appearance: appearance) else { return }
                                    files[identity] = resource
                                }, onResourceOpen: { resource in
                                    guard accepts(identity, admission: admission, appearance: appearance),
                                          files[identity]?.file.url == resource.file.url else { return }
                                    selected = resource.file.url
                                }, store: store)
                                .id(identity)
                            Text(item.title).font(HanlinTypography.subheadline).lineLimit(3)
                            Link(destination: item.source) {
                                Label(item.source.host ?? hanlinRichMediaString("Source"), systemImage: "link")
                                    .font(HanlinTypography.caption)
                            }
                            .accessibilityLabel(Text("Open source: \(item.title)", tableName: "RichMediaUI", bundle: HanlinLocalization.bundle))
                        }
                        .frame(width: 180, alignment: .leading)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .accessibilityLabel(Text(hanlinRichMediaString("Image gallery")))
        }
        .quickLookPreview(previewSelection, in: orderedFiles)
        .onAppear {
            isVisible = true
            reconcile(items.map(ImageIdentity.init))
            appearanceID = active ? UUID() : nil
        }
        .onChange(of: items.map(ImageIdentity.init)) { _, current in reconcile(current) }
        .onChange(of: active) { _, active in
            appearanceID = active && isVisible ? UUID() : nil
            if !active { reset() }
        }
        .onDisappear {
            isVisible = false
            appearanceID = nil
            if selected == nil { reset() }
        }
    }

    private func accepts(_ identity: ImageIdentity, admission: UUID?, appearance: UUID?) -> Bool {
        guard let admission, let appearance, isVisible, requested,
              appearanceID == appearance, admissions[identity] == admission else { return false }
        return true
    }

    private func reconcile(_ current: [ImageIdentity]) {
        let retained = Set(current)
        admissions = current.reduce(into: [:]) { $0[$1] = admissions[$1] ?? UUID() }
        files = files.filter { retained.contains($0.key) }
        if let selected, !files.values.contains(where: { $0.file.url == selected }) { self.selected = nil }
    }

    private func reset() {
        requested = false
        selected = nil
        files.removeAll()
    }
}

@MainActor
public struct HanlinSourceCard: View {
    public let descriptor: HanlinSourceCardDescriptor

    public init(descriptor: HanlinSourceCardDescriptor) { self.descriptor = descriptor }
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.scenePhase) private var scenePhase
    @State private var attempt = 0
    @State private var metadata: HanlinRichMediaStore.LinkMetadata?
    @State private var failed = false
    @State private var preview: HanlinRichMediaStore.ImagePresentationLease?

    private var active: Bool { isEnabled && scenePhase == .active }
    private var title: String { metadata?.title ?? descriptor.title ?? descriptor.source.host ?? hanlinRichMediaString("Source") }
    private var summary: String { metadata?.summary ?? descriptor.summary ?? "" }
    private var thumbnail: URL? { metadata?.thumbnail ?? descriptor.thumbnail }
    private var previewURL: Binding<URL?> {
        Binding(get: { preview?.file.url }, set: { if $0 == nil { preview = nil } })
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let thumbnail {
                HanlinRichMediaThumbnail(url: thumbnail, description: title,
                    requested: attempt > 0 && active,
                    onResourceLoaded: { _ in }, onResourceOpen: { preview = $0 })
                    .id(thumbnail)
            }
            Text(title).font(HanlinTypography.headline).textSelection(.enabled)
            if !summary.isEmpty { Text(summary).font(HanlinTypography.subheadline).lineLimit(4).textSelection(.enabled) }
            if let siteName = metadata?.siteName {
                LabeledContent {
                    Text(verbatim: siteName).textSelection(.enabled)
                } label: {
                    Text(hanlinRichMediaString("Site"))
                }
                .font(HanlinTypography.caption)
                .foregroundStyle(.secondary)
            }
            Link(destination: descriptor.source) {
                Label(descriptor.source.host ?? hanlinRichMediaString("Open source"), systemImage: "link")
                    .font(HanlinTypography.caption)
            }
            .accessibilityLabel(Text(hanlinRichMediaString("Open linked source")))
            if attempt == 0 || failed {
                Button {
                    failed = false
                    attempt += 1
                } label: {
                    Label(hanlinRichMediaString(failed ? "Retry preview" : "Load link preview"),
                        systemImage: "arrow.down.doc")
                        .frame(minHeight: 44)
                }
                .buttonStyle(.bordered)
                .disabled(!active)
            } else if metadata == nil {
                ProgressView(hanlinRichMediaString("Loading link preview"))
            }
            if failed { Text(hanlinRichMediaString("Preview unavailable. You can still open the source.")).font(HanlinTypography.caption).foregroundStyle(.secondary) }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 14))
        .quickLookPreview(previewURL)
        .task(id: active && attempt > 0 ? attempt : nil) {
            guard active, attempt > 0 else { return }
            do {
                let result = try await HanlinRichMediaStore.shared.metadata(for: descriptor.source)
                try Task.checkCancellation()
                metadata = result
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
        .onChange(of: active) { _, active in if !active { reset() } }
        .onDisappear { if preview == nil { reset() } }
    }

    private func reset() {
        attempt = 0
        preview = nil
        metadata = nil
        failed = false
    }
}

@MainActor
struct HanlinRichMediaThumbnail: View {
    let url: URL
    let description: String
    let requested: Bool
    let width: CGFloat?
    let height: CGFloat
    let openHint: String
    let onResourceLoaded: (HanlinRichMediaStore.ImagePresentationLease) -> Void
    let onResourceOpen: (HanlinRichMediaStore.ImagePresentationLease) -> Void
    private let store: HanlinRichMediaStore

    init(url: URL, description: String, requested: Bool,
         width: CGFloat? = 180, height: CGFloat = 132,
         openHint: String = hanlinRichMediaString("Open full-size image"),
         onLoaded: @escaping (URL) -> Void, onOpen: @escaping (URL) -> Void) {
        self.init(url: url, description: description, requested: requested,
            width: width, height: height, openHint: openHint,
            onResourceLoaded: { onLoaded($0.file.url) },
            onResourceOpen: { onOpen($0.file.url) })
    }

    init(url: URL, description: String, requested: Bool,
         width: CGFloat? = 180, height: CGFloat = 132,
         openHint: String = hanlinRichMediaString("Open full-size image"),
         onResourceLoaded: @escaping (HanlinRichMediaStore.ImagePresentationLease) -> Void,
         onResourceOpen: @escaping (HanlinRichMediaStore.ImagePresentationLease) -> Void,
         store: HanlinRichMediaStore = .shared) {
        self.url = url
        self.description = description
        self.requested = requested
        self.width = width
        self.height = height
        self.openHint = openHint
        self.onResourceLoaded = onResourceLoaded
        self.onResourceOpen = onResourceOpen
        self.store = store
    }
    @State private var file: HanlinRichMediaStore.ImagePresentationLease?
    @State private var image: UIImage?
    @State private var failed = false
    @State private var retry = 0

    private struct Request: Hashable { let url: URL; let retry: Int }

    var body: some View {
        Group {
            if let image, file != nil {
                Button {
                    // A retained native button must not itself keep a retired
                    // file lease alive after the original State is cleared.
                    guard let current = file else { return }
                    onResourceOpen(current)
                } label: {
                    Image(uiImage: image).resizable().scaledToFit()
                        .frame(width: width, height: height)
                        .frame(maxWidth: width == nil ? .infinity : nil)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(description)
                .accessibilityHint(Text(openHint))
            } else if requested {
                if failed {
                    VStack(spacing: 8) {
                        Image(systemName: "photo.badge.exclamationmark").foregroundStyle(.secondary)
                        Button(hanlinRichMediaString("Retry image")) { failed = false; retry += 1 }
                            .frame(minHeight: 44)
                    }
                    .accessibilityLabel(Text(hanlinRichMediaString("Image unavailable")))
                } else { ProgressView(hanlinRichMediaString("Loading image")) }
            } else {
                Image(systemName: "photo").font(HanlinTypography.largeTitle).foregroundStyle(.secondary)
                    .accessibilityLabel(description)
            }
        }
        .frame(width: width, height: height)
                        .frame(maxWidth: width == nil ? .infinity : nil)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 10))
        .clipped()
        .task(id: requested ? Request(url: url, retry: retry) : nil) {
            guard requested else { clear(); return }
            do {
                let result = try await store.imageForPresentation(for: url)
                try Task.checkCancellation()
                guard let loaded = UIImage(contentsOfFile: result.file.url.path) else {
                    throw HanlinRichMediaStore.Failure.unsupportedContent
                }
                file = result
                image = loaded
                failed = false
                onResourceLoaded(result)
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
        .onDisappear { clear() }
    }

    private func clear() {
        image = nil
        file = nil
        failed = false
    }
}
#endif
