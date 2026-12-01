import Foundation
import CoreFoundation
import Darwin
import JavaScriptCore
import HanlinScriptDeviceServices
#if os(macOS)
import AppKit
#else
import UIKit
#endif
import ImageIO
import UniformTypeIdentifiers
import CryptoKit

@objc protocol ScriptWidgetRuntimePhotosExports: JSExport {
    static func isAvailable() -> Bool
    static func authorizationStatus() -> String
    static func requestAuthorization() -> ScriptWidgetRuntimePromise
    static func items(_ options: [String: Any]?) -> ScriptWidgetRuntimePromise
}

enum ScriptWidgetPhotosError: LocalizedError {
    case invalid, denied, unavailable, changed, cacheMiss
    var errorDescription: String? {
        switch self {
        case .invalid: "[invalid_options] Invalid photo options or selection"
        case .denied: "[permission_denied] Allow Photos access and choose photos or albums in ScriptWidget Settings"
        case .unavailable: "[unavailable] Photos could not be loaded"
        case .changed: "[scope_changed] Photo access changed. Reload and try again."
        case .cacheMiss: "[cache_miss] Open this widget in ScriptWidget to prepare its photo snapshot"
        }
    }
}

/// Explicit app-owned scope. Missing settings allow no photos, including when
/// the OS grants the application full access. IDs are opaque UTF-8, not paths.
struct ScriptWidgetPhotoSelection: Equatable {
    static let fileName = "photos-access.v1.json"
    static let lockName = "ScriptWidget.PhotosAccess.v1"
    let assetIDs: [String]
    let albumIDs: [String]
    static let empty = Self(assetIDs: [], albumIDs: [])
    static func valid(_ ids: [String]) -> Bool {
        Set(ids.map { Data($0.utf8) }).count == ids.count && ids.allSatisfy {
            !$0.isEmpty && !$0.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) }
        }
    }
    var encoded: Data {
        (try? JSONSerialization.data(withJSONObject: ["formatVersion": 1, "assetIDs": assetIDs, "albumIDs": albumIDs], options: .sortedKeys)) ?? Data()
    }
    static func == (lhs: Self, rhs: Self) -> Bool { lhs.encoded == rhs.encoded }
    var identity: String { SHA256.hash(data: encoded).map { String(format: "%02x", $0) }.joined() }
    static func load(container: URL) throws -> Self {
        guard let data = ScriptWidgetPackageFiles.read(root: container, relative: fileName, maximumBytes: Int.max) else {
            var info = stat()
            if lstat(container.appendingPathComponent(fileName).path, &info) != 0 && errno == ENOENT { return .empty }
            throw ScriptWidgetPhotosError.unavailable
        }
        guard let raw = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              Set(raw.keys) == ["formatVersion", "assetIDs", "albumIDs"],
              let version = raw["formatVersion"] as? NSNumber, CFGetTypeID(version) != CFBooleanGetTypeID(), version == 1,
              let assets = raw["assetIDs"] as? [String], let albums = raw["albumIDs"] as? [String],
              valid(assets), valid(albums) else { throw ScriptWidgetPhotosError.invalid }
        return .init(assetIDs: assets, albumIDs: albums)
    }
    func save(container: URL, replacing expected: Self) throws {
        guard Self.valid(assetIDs), Self.valid(albumIDs) else { throw ScriptWidgetPhotosError.invalid }
        let result = ScriptWidgetStorageLock.withExclusiveAccess(container: container, namespace: Self.lockName) {
            Result<Void, Error> {
                guard try Self.load(container: container) == expected else { throw ScriptWidgetPhotosError.changed }
                guard ScriptWidgetPackageFiles.write(encoded, root: container, relative: Self.fileName) else { throw ScriptWidgetPhotosError.unavailable }
            }
        }
        guard let result else { throw ScriptWidgetPhotosError.unavailable }; try result.get()
    }
}

struct ScriptWidgetPhotoQuery {
    let limit: Int
    let offset: Int
    let maxAgeSeconds: Double
    init(_ options: [String: Any]?) throws {
        let values = options ?? [:]
        guard Set(values.keys).isSubset(of: ["limit", "offset", "maxAgeSeconds"]) else { throw ScriptWidgetPhotosError.invalid }
        func number(_ key: String, _ fallback: Double, _ range: ClosedRange<Double>, integer: Bool = false) throws -> Double {
            guard let value = values[key] else { return fallback }
            guard let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(), n.doubleValue.isFinite,
                  range.contains(n.doubleValue), !integer || n.doubleValue.rounded() == n.doubleValue else { throw ScriptWidgetPhotosError.invalid }
            return n.doubleValue
        }
        guard let requestedLimit = Int(exactly: try number("limit", 4, 1...Double(Int.max), integer: true)),
              let requestedOffset = Int(exactly: try number("offset", 0, 0...Double(Int.max), integer: true)) else { throw ScriptWidgetPhotosError.invalid }
        limit = requestedLimit; offset = requestedOffset
        maxAgeSeconds = try number("maxAgeSeconds", 3600, 0...Double.greatestFiniteMagnitude)
    }
    var identity: String { "\(limit):\(offset)" }
}

struct ScriptWidgetPhotoReference: Codable, Equatable {
    let id: String
    let revision: Double
    let width: Int
    let height: Int
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id.utf8.elementsEqual(rhs.id.utf8) && lhs.revision == rhs.revision && lhs.width == rhs.width && lhs.height == rhs.height
    }
}
struct ScriptWidgetPhotoBytes: Codable {
    let reference: ScriptWidgetPhotoReference
    let jpeg: Data
    var valid: Bool {
        guard ScriptWidgetPhotoSelection.valid([reference.id]), reference.revision.isFinite,
              reference.width > 0, reference.height > 0,
              let source = CGImageSourceCreateWithData(jpeg as CFData, nil), CGImageSourceGetType(source) as String? == UTType.jpeg.identifier,
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int, let h = props[kCGImagePropertyPixelHeight] as? Int else { return false }
        return w > 0 && h > 0
    }
    var object: [String: Any] { ["id": reference.id, "image": "data:image/jpeg;base64," + jpeg.base64EncodedString(), "width": reference.width, "height": reference.height] }
}
struct ScriptWidgetPhotoSnapshot: Codable {
    let formatVersion: Int
    let scope: String
    let query: String
    let authorization: String
    let references: [ScriptWidgetPhotoReference]
    let photos: [ScriptWidgetPhotoBytes]
    let fetchedAt: Double
    func matches(selection: ScriptWidgetPhotoSelection, query: ScriptWidgetPhotoQuery, status: String,
                 references: [ScriptWidgetPhotoReference], now: Date) -> Bool {
        formatVersion == 1 && scope == selection.identity && self.query == query.identity && authorization == status
            && self.references == references && references.count <= query.limit && photos.count <= references.count
            && Set(photos.map { Data($0.reference.id.utf8) }).count == photos.count
            && photos.allSatisfy { $0.valid && references.contains($0.reference) }
            && fetchedAt.isFinite && fetchedAt >= 0 && fetchedAt <= now.timeIntervalSince1970

    }
}

protocol ScriptWidgetPhotosProviding: AnyObject {
    func status() -> String
    func references(selection: ScriptWidgetPhotoSelection, query: ScriptWidgetPhotoQuery) throws -> [ScriptWidgetPhotoReference]
    func thumbnail(_ reference: ScriptWidgetPhotoReference, deadline: Date) -> ScriptWidgetPhotoBytes?
}

/// The legacy widget boundary retains its scope/session/cache ownership. Native
/// fetching, image processing and cancellation are supplied by the shared service.
final class ScriptWidgetPhotosSystemProvider: ScriptWidgetPhotosProviding, @unchecked Sendable {
    private let session: ScriptWidgetExecutionSession?
    init(session: ScriptWidgetExecutionSession? = nil) { self.session = session }
    func status() -> String { ScriptWidgetRuntimePhotos.systemAuthorizationStatus() }
    func references(selection: ScriptWidgetPhotoSelection, query: ScriptWidgetPhotoQuery) throws -> [ScriptWidgetPhotoReference] {
        var native = HanlinPhotosQuery()
        native.assetIDs = selection.assetIDs; native.albumIDs = selection.albumIDs
        native.mediaTypes = [.image]; native.hidden = false; native.includeHidden = false
        native.sort = [.init(key: .creationDate)]
        native.offset = query.offset; native.limit = query.limit
        let page = try HanlinApplePhotosService.queryAssets(native, cancellationCheck: { [session] in session?.isActive == false })
        return page.assets.map { .init(id: $0.id, revision: $0.revision, width: $0.pixelWidth, height: $0.pixelHeight) }
    }
    func thumbnail(_ reference: ScriptWidgetPhotoReference, deadline: Date) -> ScriptWidgetPhotoBytes? {
        thumbnail(reference, deadline: deadline, maximumSize: 768)
    }
    func thumbnail(_ reference: ScriptWidgetPhotoReference, deadline: Date, maximumSize: Int) -> ScriptWidgetPhotoBytes? {
        let semaphore = DispatchSemaphore(value: 0), lock = NSLock()
        var bytes: ScriptWidgetPhotoBytes?
        let task = Task.detached(priority: .userInitiated) {
            defer { semaphore.signal() }
            var options = HanlinPhotosImageOptions()
            options.width = maximumSize; options.height = maximumSize
            options.compressionQuality = 0.65; options.networkAccessAllowed = false
            do {
                let artifact = try await HanlinApplePhotosService().image(assetID: reference.id, options: options)
                guard let data = Data(base64Encoded: artifact.dataBase64) else { return }
                lock.withLock { bytes = .init(reference: reference, jpeg: data) }
            } catch { /* The existing caller reports the exact unavailable count. */ }
        }
        let cancellation = session.map(ScriptWidgetQueryCancellation.init)
        if let cancellation, !cancellation.install({ task.cancel() }) { task.cancel(); return nil }
        defer { cancellation?.complete() }
        let timeout: DispatchTime = deadline == .distantFuture ? .distantFuture : .now() + max(0, deadline.timeIntervalSinceNow)
        guard semaphore.wait(timeout: timeout) == .success else { task.cancel(); return nil }
        return lock.withLock { bytes }
    }
}

final class ScriptWidgetRuntimePhotos: NSObject, ScriptWidgetRuntimePhotosExports {
    private static let queue = DispatchQueue(label: "app.scriptwidget.photos", qos: .userInitiated)
    static func systemAuthorizationStatus() -> String { HanlinApplePhotosService.authorizationStatus(for: .readWrite) }
    private static func permitted(_ state: ScriptWidgetRunningState) -> Bool {
        guard state.previewStorage == nil, let manifest = state.package.readManifest(), manifest.permissions.contains(.photos) else { return false }
        return WidgetPackageManifestValidator.validate(manifest, package: state.package, checkEntryExists: false).isValid
    }
    private static func provider(_ state: ScriptWidgetRunningState) -> any ScriptWidgetPhotosProviding {
        #if DEBUG
        if let value = state.photosProviderForTesting { return value }
        #endif
        return ScriptWidgetPhotosSystemProvider(session: state.executionSession)
    }
    static func isAvailable() -> Bool { guard let state = JSContext.current()?.scriptWidgetRunningState else { return false }; return permitted(state) && state.isCurrentExecution }
    static func authorizationStatus() -> String { guard let state = JSContext.current()?.scriptWidgetRunningState, permitted(state), state.isCurrentExecution else { return "undeclared" }; return provider(state).status() }
    static func requestSystemAuthorization(completion: @escaping (Bool) -> Void) {
        #if !IsWidgetTarget
        guard !HanlinOriginalScriptWidgetEnvironment.isExtension else { completion(["authorized", "limited"].contains(systemAuthorizationStatus())); return }
        DispatchQueue.main.async {
            Task { @MainActor in
                do {
                    let status = try await HanlinApplePhotosService.requestAuthorization(for: .readWrite)
                    completion(status == "authorized" || status == "limited")
                } catch { completion(false) }
            }
        }
        #else
        completion(["authorized", "limited"].contains(systemAuthorizationStatus()))
        #endif
    }
    static func requestAuthorization() -> ScriptWidgetRuntimePromise {
        let state = JSContext.current()?.scriptWidgetRunningState
        return ScriptWidgetRuntimePromise { resolve, reject in
            guard let state, permitted(state), state.isCurrentExecution else { reject.call(withArguments: [ScriptWidgetPhotosError.denied.localizedDescription]); return }
            if state.isTimelineProjection || state.isLiveActivityPresentation { resolve.call(withArguments: [["authorized", "limited"].contains(provider(state).status())]); return }
            guard state.executionSession.registerDataQuery() else { reject.call(withArguments: ["[execution_cancelled] This execution is no longer active."]); return }
            requestSystemAuthorization { granted in
                state.executionSession.callbackQueue.async {
                    if state.isCurrentExecution && permitted(state) { resolve.call(withArguments: [granted]) }
                }
            }
        }
    }
    static func items(_ options: [String: Any]?) -> ScriptWidgetRuntimePromise {
        let state = JSContext.current()?.scriptWidgetRunningState
        return ScriptWidgetRuntimePromise { resolve, reject in
            guard let state, permitted(state), state.isCurrentExecution, let snapshot = state.executionSnapshot else { reject.call(withArguments: [ScriptWidgetPhotosError.denied.localizedDescription]); return }
            let query: ScriptWidgetPhotoQuery
            do { query = try .init(options) } catch { reject.call(withArguments: [ScriptWidgetPhotosError.invalid.localizedDescription]); return }
            guard state.executionSession.registerDataQuery() else { reject.call(withArguments: ["[execution_cancelled] This execution is no longer active."]); return }
            queue.async {
                let store = snapshot.context.defaults, container = snapshot.context.container
                let key = "ScriptWidget.PhotosCache.v1." + SHA256.hash(data: Data(state.storageNamespace.utf8)).map { String(format: "%02x", $0) }.joined()
                do {
                    let source = provider(state), status = source.status()
                    func validate() throws {
                        guard state.isCurrentExecution, permitted(state), ["authorized", "limited"].contains(source.status()), source.status() == status else { throw ScriptWidgetPhotosError.denied }
                    }
                    try validate()
                    let selection = try ScriptWidgetPhotoSelection.load(container: container)
                    guard !selection.assetIDs.isEmpty || !selection.albumIDs.isEmpty else { throw ScriptWidgetPhotosError.denied }
                    let references = try source.references(selection: selection, query: query), now = Date()
                    guard references.count <= query.limit, Set(references.map { Data($0.id.utf8) }).count == references.count,
                          references.allSatisfy({ ScriptWidgetPhotoSelection.valid([$0.id]) && $0.revision.isFinite && $0.width > 0 && $0.height > 0 }) else { throw ScriptWidgetPhotosError.unavailable }
                    var cached: ScriptWidgetPhotoSnapshot?
                    if let bytes = try? store.readValue(forKey: key) as? Data,
                       let decoded = try? JSONDecoder().decode(ScriptWidgetPhotoSnapshot.self, from: bytes), decoded.matches(selection: selection, query: query, status: status, references: references, now: now) { cached = decoded }
                    let readOnly = state.isTimelineProjection || state.isLiveActivityPresentation
                    var value: ScriptWidgetPhotoSnapshot
                    let fromCache: Bool
                    if let cached, readOnly || now.timeIntervalSince1970 - cached.fetchedAt <= min(query.maxAgeSeconds, cached.photos.count < references.count ? 60 : query.maxAgeSeconds) { value = cached; fromCache = true }
                    else {
                        guard !readOnly else { throw ScriptWidgetPhotosError.cacheMiss }
                        let deadline = Date.distantFuture
                        var photos: [ScriptWidgetPhotoBytes] = []
                        for reference in references {
                            try validate()
                            if let image = source.thumbnail(reference, deadline: deadline), image.valid { photos.append(image) }
                        }
                        value = .init(formatVersion: 1, scope: selection.identity, query: query.identity, authorization: status, references: references, photos: photos, fetchedAt: now.timeIntervalSince1970)
                        fromCache = false
                    }
                    try validate()
                    guard try ScriptWidgetPhotoSelection.load(container: container) == selection,
                          try source.references(selection: selection, query: query) == references else { throw ScriptWidgetPhotosError.changed }
                    if !readOnly {
                        let bytes = try JSONEncoder().encode(value)
                        try store.writeValue(bytes, forKey: key)
                    }
                    let response: [String: Any] = ["status": value.photos.isEmpty && !references.isEmpty ? "unavailable" : "ready", "items": value.photos.map(\.object), "unavailableCount": references.count - value.photos.count, "fetchedAt": ISO8601DateFormatter().string(from: Date(timeIntervalSince1970: value.fetchedAt)), "source": fromCache ? "cache" : "system", "stale": now.timeIntervalSince1970 - value.fetchedAt > query.maxAgeSeconds]
                    state.executionSession.callbackQueue.async {
                        guard state.isCurrentExecution else { return }
                        do {
                            try validate()
                            guard try ScriptWidgetPhotoSelection.load(container: container) == selection,
                                  try source.references(selection: selection, query: query) == references else { throw ScriptWidgetPhotosError.changed }
                            resolve.call(withArguments: [response])
                        } catch { try? store.removeValue(forKey: key); reject.call(withArguments: [ScriptWidgetPhotosError.changed.localizedDescription]) }
                    }
                } catch {
                    try? store.removeValue(forKey: key)
                    let message = (error as? ScriptWidgetPhotosError)?.localizedDescription ?? ScriptWidgetPhotosError.unavailable.localizedDescription
                    state.executionSession.callbackQueue.async { if state.isCurrentExecution { reject.call(withArguments: [message]) } }
                }
            }
        }
    }
}

#if !IsWidgetTarget
import SwiftUI
import WidgetKit

@MainActor
final class ScriptWidgetPhotosAccessModel: ObservableObject {
    struct Choice: Identifiable { let id: String; let title: String }
    @Published var assetIDs: [String] = []
    @Published var albumIDs: [String] = []
    @Published private(set) var assets: [Choice] = []
    @Published private(set) var albums: [Choice] = []
    @Published private(set) var message: String?
    @Published private(set) var loading = false
    private var original: ScriptWidgetPhotoSelection?
    private let container: URL?
    init(container: URL? = HanlinOriginalScriptWidgetEnvironment.containerURL) { self.container = container }
    var draft: ScriptWidgetPhotoSelection { .init(assetIDs: assetIDs, albumIDs: albumIDs) }
    var hasChanges: Bool { original != draft }
    func reload() async {
        guard !loading else { return }; loading = true; defer { loading = false }
        do {
            guard let container else { throw ScriptWidgetPhotosError.unavailable }
            let stored = try ScriptWidgetPhotoSelection.load(container: container)
            if original == nil || !hasChanges { original = stored; assetIDs = stored.assetIDs; albumIDs = stored.albumIDs }
            let result = await Task.detached { () -> ([Choice], [Choice]) in
                guard ["authorized", "limited"].contains(ScriptWidgetRuntimePhotos.systemAuthorizationStatus()) else { return ([], []) }
                var assets: [Choice] = [], albums: [Choice] = []
                let iso = ISO8601DateFormatter(); iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
                let formatter = DateFormatter(); formatter.dateStyle = .medium; formatter.timeStyle = .short
                do {
                    var query = HanlinPhotosQuery(); query.mediaTypes = [.image]; query.hidden = false
                    let page = try HanlinApplePhotosService.queryAssets(query)
                    for (index, asset) in page.assets.enumerated() {
                        assets.append(.init(id: asset.id, title: asset.creationDate.flatMap { iso.date(from: $0) }.map(formatter.string) ?? "Photo \(index + 1)"))
                    }
                    var request = HanlinPhotosOperationRequest(operation: .listAlbums); request.albumTypes = [.album]
                    let result = try await HanlinApplePhotosService().execute(request)
                    albums = result.albums.map { .init(id: $0.id, title: $0.title ?? "Untitled album") }
                } catch { return ([], []) }
                return (assets, albums)
            }.value
            assets = result.0; albums = result.1; message = nil
        } catch { message = "Photo selection could not be loaded. Access remains closed." }
    }
    func discardAndReload() async { original = nil; await reload() }
    func selected(_ id: String, album: Bool) -> Bool { (album ? albumIDs : assetIDs).contains { $0.utf8.elementsEqual(id.utf8) } }
    func select(_ id: String, album: Bool, enabled: Bool) {
        var ids = album ? albumIDs : assetIDs
        ids.removeAll { $0.utf8.elementsEqual(id.utf8) }
        if enabled { ids.append(id) }
        guard ScriptWidgetPhotoSelection.valid(ids) else { return }
        if album { albumIDs = ids } else { assetIDs = ids }
    }
    func save() {
        do {
            guard let container, let original else { throw ScriptWidgetPhotosError.unavailable }
            try draft.save(container: container, replacing: original)
            self.original = draft; message = "Photo selection saved. Open the widget in ScriptWidget to prepare its photos."
            WidgetCenter.shared.reloadAllTimelines()
        } catch { message = "Photo selection changed or could not be saved. Reload before saving again." }
    }
}

@MainActor
private struct ScriptWidgetPhotoChoicePreview: View {
    let id: String
    @State private var image: CGImage?
    var body: some View {
        Group {
            if let image { Image(decorative: image, scale: 1).resizable().scaledToFill() }
            else { Image(systemName: "photo").foregroundStyle(.secondary) }
        }.frame(width: 56, height: 40).clipped().accessibilityHidden(true)
            .task(id: id) {
                do {
                    var options = HanlinPhotosImageOptions(); options.width = 128; options.height = 128
                    options.networkAccessAllowed = false; options.compressionQuality = 0.65
                    let artifact = try await HanlinApplePhotosService().image(assetID: id, options: options)
                    guard !Task.isCancelled, ["authorized", "limited"].contains(ScriptWidgetRuntimePhotos.systemAuthorizationStatus()),
                          let bytes = Data(base64Encoded: artifact.dataBase64),
                          let source = CGImageSourceCreateWithData(bytes as CFData, nil) else { return }
                    image = CGImageSourceCreateImageAtIndex(source, 0, nil)
                } catch { image = nil }
            }
    }
}

@MainActor
struct PhotosAccessSettingsView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var model = ScriptWidgetPhotosAccessModel()
    @State private var status = ScriptWidgetRuntimePhotos.systemAuthorizationStatus()
    @State private var requesting = false
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Photos for Widgets", systemImage: "photo.on.rectangle").font(.headline)
            Text("Choose individual photos or albums. Only selected sources are available to widgets that declare photos. No photos are selected by default.").font(.footnote).foregroundStyle(.secondary)
            if ["authorized", "limited"].contains(status) {
                if status == "limited" { Text("Limited system access: only photos allowed in system settings are available. Albums may be unavailable.").font(.footnote).foregroundStyle(.secondary) }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        Text("Recent photos").font(.subheadline.bold())
                        ForEach(model.assets) { photo in
                            HStack {
                                ScriptWidgetPhotoChoicePreview(id: photo.id)
                                Toggle(photo.title, isOn: Binding(get: { model.selected(photo.id, album: false) }, set: { model.select(photo.id, album: false, enabled: $0) })).lineLimit(2)
                            }
                        }
                        Text("Albums").font(.subheadline.bold())
                        ForEach(model.albums) { album in
                            Toggle(album.title, isOn: Binding(get: { model.selected(album.id, album: true) }, set: { model.select(album.id, album: true, enabled: $0) }))
                        }
                    }
                }.frame(maxHeight: 240)
                Text("\(model.assetIDs.count) photos · \(model.albumIDs.count) albums selected. Widget previews use local image data. Download cloud-only items in Photos before preparing the widget snapshot.").font(.footnote).foregroundStyle(.secondary)
                HStack {
                    Button("Save Photo Selection") { model.save() }.disabled(model.loading || !model.hasChanges)
                    Button("Reload Selection") { Task { await model.discardAndReload() } }.disabled(model.loading)
                    Button("Select None") { model.assetIDs = []; model.albumIDs = [] }
                }
            } else {
                Button(requesting ? "Requesting Access…" : "Allow Photos Access") {
                    requesting = true
                    ScriptWidgetRuntimePhotos.requestSystemAuthorization { _ in
                        requesting = false; status = ScriptWidgetRuntimePhotos.systemAuthorizationStatus()
                        Task { await model.reload() }
                    }
                }.disabled(requesting || status == "restricted")
                if status == "denied" { Text("Review Photos access in system privacy settings, then return here.").font(.footnote) }
            }
            if let message = model.message { Text(message).font(.footnote).accessibilityLabel(message) }
        }.task(id: scenePhase) { if scenePhase == .active { status = ScriptWidgetRuntimePhotos.systemAuthorizationStatus(); await model.reload() } }
    }
}
struct PhotosAccessSheet: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form { Section("Photos") { PhotosAccessSettingsView() } }.navigationTitle("Data Access")
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        #if os(macOS)
        .frame(minWidth: 500, minHeight: 400)
        #endif
    }
}
#endif
