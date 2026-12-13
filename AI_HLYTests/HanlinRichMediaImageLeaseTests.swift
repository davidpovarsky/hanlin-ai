#if canImport(UIKit)
import Foundation
import Observation
import QuickLook
import SwiftUI
import UIKit
import Synchronization
import Testing
@testable import HanlinA2UI

@Suite("Original rich-media image presentation leases", .serialized, .timeLimit(.minutes(1)))
struct HanlinRichMediaImageLeaseTests {
    @Test("A visible image and its copied preview owner survive expiry and eviction")
    func retainedImageSurvivesExpiryAndEvictionUntilFinalReference() async throws {
        let fixture = ImageLeaseFixture()
        let store = fixture.makeStore()
        let source = try leaseSource("visible")
        do {
            fixture.owners.hold(try await store.imageForPresentation(for: source), as: "thumbnail")
            fixture.owners.copy("thumbnail", to: "preview")
            let original = try #require(fixture.owners.file("preview"))
            fixture.clock.advance(301)
            for index in 0..<24 {
                _ = try await store.image(for: leaseSource("pressure-\(index)"))
                fixture.clock.advance(1)
            }
            #expect(try Data(contentsOf: original.url) == ImageLeaseTransport.output(source, generation: 1))
            #expect(try fixture.files().count == 20)

            fixture.owners.release("thumbnail")
            _ = try await store.image(for: leaseSource("more-pressure"))
            #expect(try Data(contentsOf: original.url) == ImageLeaseTransport.output(source, generation: 1))
            fixture.owners.release("preview")
            try await leaseWaitUntil { !FileManager.default.fileExists(atPath: original.url.path) }

            fixture.owners.hold(try await store.imageForPresentation(for: source), as: "replacement")
            let replacement = try #require(fixture.owners.file("replacement"))
            #expect(replacement.url != original.url)
            #expect(try Data(contentsOf: replacement.url) == ImageLeaseTransport.output(source, generation: 2))
            #expect(try fixture.files().count <= 20)
        } catch { await fixture.finish(); throw error }
        await fixture.finish()
    }

    @Test("The original twenty-file limit includes every retained presentation")
    func pinnedFilesEnforceOriginalEntryLimit() async throws {
        let fixture = ImageLeaseFixture()
        let store = fixture.makeStore()
        do {
            for index in 0..<20 {
                fixture.owners.hold(try await store.imageForPresentation(for: leaseSource("entry-\(index)")),
                    as: "\(index)")
            }
            let retained = fixture.owners.files()
            try #require(retained.count == 20)
            let extra = try leaseSource("entry-extra")
            try await requireLeaseBusy { _ = try await store.imageForPresentation(for: extra) }
            #expect(try fixture.files().count == 20)
            for file in retained { #expect(FileManager.default.fileExists(atPath: file.url.path)) }

            let released = try #require(fixture.owners.file("0"))
            fixture.clock.advance(301)
            fixture.owners.release("0")
            try await leaseWaitUntil { !FileManager.default.fileExists(atPath: released.url.path) }
            fixture.owners.hold(try await store.imageForPresentation(for: extra), as: "extra")
            #expect(try fixture.files().count == 20)
            for file in retained where file.url != released.url {
                #expect(FileManager.default.fileExists(atPath: file.url.path))
            }
            let added = try #require(fixture.owners.file("extra"))
            #expect(try Data(contentsOf: added.url) == ImageLeaseTransport.output(extra, generation: 2))
        } catch { await fixture.finish(); throw error }
        await fixture.finish()
    }

    @Test("Expired pinned bytes still consume the original forty-eight MiB budget")
    func expiredPinnedBytesEnforceOriginalByteLimit() async throws {
        let size = 4 * 1_024 * 1_024
        let fixture = ImageLeaseFixture(outputBytes: size)
        let store = fixture.makeStore()
        do {
            for index in 0..<12 {
                fixture.owners.hold(try await store.imageForPresentation(for: leaseSource("bytes-\(index)")),
                    as: "\(index)")
            }
            let retained = fixture.owners.files()
            try #require(retained.count == 12)
            #expect(try fixture.totalBytes() == 48 * 1_024 * 1_024)
            fixture.clock.advance(301)
            let extra = try leaseSource("bytes-extra")
            try await requireLeaseBusy { _ = try await store.imageForPresentation(for: extra) }
            #expect(try fixture.totalBytes() == 48 * 1_024 * 1_024)
            for file in retained { #expect(try Data(contentsOf: file.url).count == size) }

            let released = try #require(fixture.owners.file("0"))
            fixture.owners.release("0")
            try await leaseWaitUntil { !FileManager.default.fileExists(atPath: released.url.path) }
            fixture.owners.hold(try await store.imageForPresentation(for: extra), as: "extra")
            #expect(try fixture.totalBytes() == 48 * 1_024 * 1_024)
            #expect(try fixture.files().count == 12)
            for file in retained where file.url != released.url {
                #expect(try Data(contentsOf: file.url).count == size)
            }
        } catch { await fixture.finish(); throw error }
        await fixture.finish()
    }

    @Test("Pending consumers pin independently while cancellation and another publication compete")
    func concurrentPresentationWaitersKeepIndependentLeasesAndCancellation() async throws {
        let fixture = ImageLeaseFixture()
        let store = fixture.makeStore()
        let source = try leaseSource("shared-presentation")
        var tasks: [Task<Void, any Error>] = []
        do {
            for index in 0..<19 {
                fixture.owners.hold(try await store.imageForPresentation(for: leaseSource("occupied-\(index)")),
                    as: "occupied-\(index)")
            }
            await fixture.transport.pauseDecoding()
            let cancelled = Task { fixture.owners.hold(try await store.imageForPresentation(for: source), as: "cancelled") }
            tasks.append(cancelled)
            try await leaseWaitUntil { await fixture.transport.thumbnailCount == 20 }
            let first = Task { fixture.owners.hold(try await store.imageForPresentation(for: source), as: "first") }
            let second = Task { fixture.owners.hold(try await store.imageForPresentation(for: source), as: "second") }
            tasks += [first, second]
            try await leaseWaitUntil { fixture.pending.count(source) == 3 }
            cancelled.cancel()
            try await leaseWaitUntil { fixture.pending.count(source) == 2 }

            let competitor = Task {
                do {
                    _ = try await store.image(for: leaseSource("competing-public-file"))
                    Issue.record("The competitor evicted a Pending or retained presentation file")
                }
                catch let failure as HanlinRichMediaStore.Failure {
                    guard case .busy = failure else { throw failure }
                }
            }
            tasks.append(competitor)
            try await leaseWaitUntil { await fixture.transport.thumbnailCount == 21 }
            // Both original transactions are admitted before either decode is
            // released. Publish the shared file first, then let the already
            // admitted competitor request eviction under the full cache budget.
            try await fixture.transport.release(20)
            try await leaseWaitUntil { (try? fixture.files().count) == 20 }
            await fixture.transport.releaseAll()
            switch await cancelled.result {
            case .failure(is CancellationError): break
            case .failure(let error): Issue.record("Expected original cancellation, got \(error)")
            case .success: Issue.record("A cancelled waiter acquired a presentation lease")
            }
            try await first.value
            try await second.value
            try await competitor.value
            #expect(fixture.owners.file("cancelled") == nil)
            let a = try #require(fixture.owners.file("first"))
            let b = try #require(fixture.owners.file("second"))
            #expect(a.url == b.url && !fixture.owners.sharesReference("first", "second"))
            #expect(await fixture.transport.fetchCount(source) == 1)
            #expect(try fixture.files().count == 20)
            #expect(try Data(contentsOf: b.url) == ImageLeaseTransport.output(source, generation: 1))

            fixture.clock.advance(301)
            fixture.owners.release("first")
            // The remaining nineteen occupied resources and second waiter keep
            // every file pinned, even after the first waiter's lease is released.
            try await requireLeaseBusy { _ = try await store.image(for: leaseSource("still-full")) }
            #expect(try Data(contentsOf: b.url) == ImageLeaseTransport.output(source, generation: 1))
            fixture.owners.release("second")
            try await leaseWaitUntil { !FileManager.default.fileExists(atPath: b.url.path) }
            #expect(try fixture.files().count == 19)
        } catch { await fixture.finish(tasks); throw error }
        await fixture.finish(tasks)
    }

    @Test("Retiring an expired generation cannot remove its same-URL successor")
    func supersededGenerationReleaseCannotRemoveCurrentFile() async throws {
        let fixture = ImageLeaseFixture()
        let store = fixture.makeStore()
        let source = try leaseSource("same-source-generations")
        do {
            fixture.owners.hold(try await store.imageForPresentation(for: source), as: "old")
            let old = try #require(fixture.owners.file("old"))
            fixture.clock.advance(301)
            fixture.owners.hold(try await store.imageForPresentation(for: source), as: "current")
            let current = try #require(fixture.owners.file("current"))
            #expect(old.url != current.url)
            #expect(try fixture.files().count == 2)
            #expect(try Data(contentsOf: old.url) == ImageLeaseTransport.output(source, generation: 1))
            #expect(try Data(contentsOf: current.url) == ImageLeaseTransport.output(source, generation: 2))
            fixture.owners.release("old")
            try await leaseWaitUntil { !FileManager.default.fileExists(atPath: old.url.path) }
            let cached = try await store.image(for: source)
            #expect(cached.url == current.url)
            #expect(await fixture.transport.fetchCount(source) == 2)
            #expect(try fixture.files() == [current.url])
            #expect(try Data(contentsOf: current.url) == ImageLeaseTransport.output(source, generation: 2))
        } catch { await fixture.finish(); throw error }
        await fixture.finish()
    }

    @Test("A real filesystem deletion failure cannot release an occupied budget slot")
    func failedDeletionRemainsChargedToOriginalBudget() async throws {
        let fixture = ImageLeaseFixture()
        let store = fixture.makeStore()
        do {
            for index in 0..<20 { _ = try await store.image(for: leaseSource("delete-\(index)")) }
            let original = try fixture.files()
            try #require(original.count == 20)
            let witness = try #require(original.first)
            fixture.clock.advance(301)
            try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: fixture.directory.path)
            defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fixture.directory.path) }
            do {
                try FileManager.default.removeItem(at: witness)
                Issue.record("The original test host did not enforce this private directory's no-unlink permissions")
            } catch {
                try #require(FileManager.default.fileExists(atPath: witness.path),
                    "The deletion failure must leave real file bytes, not only an error")
            }
            try #require(FileManager.default.fileExists(atPath: witness.path))
            let extra = try leaseSource("after-failed-delete")
            try await requireLeaseBusy { _ = try await store.image(for: extra) }
            #expect(try fixture.files() == original)
            #expect(try fixture.totalBytes() > 0)

            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fixture.directory.path)
            let recovered = try await store.image(for: extra)
            #expect(try fixture.files() == [recovered.url])
            #expect(try Data(contentsOf: recovered.url) == ImageLeaseTransport.output(extra, generation: 2))
            for file in original { #expect(!FileManager.default.fileExists(atPath: file.path)) }
        } catch { await fixture.finish(); throw error }
        await fixture.finish()
    }

    @MainActor
    @Test("The same mounted original Gallery releases retired source owners and preserves a current preview")
    func mountedGalleryReconcilesImageIdentityAndRetainsOnlyCurrentResources() async throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let png = UIGraphicsImageRenderer(size: CGSize(width: 12, height: 12), format: format).pngData { context in
            UIColor.systemBlue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 12, height: 12))
        }
        let fixture = ImageLeaseFixture(renderedImageData: png)
        let store = fixture.makeStore()
        let fixed = try leaseGalleryItem(id: "fixed", suffix: "fixed")
        let first = try leaseGalleryItem(id: "changing", suffix: "first")
        let control = ImageLeaseGalleryControl(items: [fixed, first])
        let recorder = ImageLeaseGalleryRecorder()
        do {
            try await withImageLeaseGallery(control, store: store, recorder: recorder) { host in
                let load = try await leaseGalleryButton(hanlinRichMediaString("Load images"), in: host.view,
                    recorder: recorder)
                try #require(load.accessibilityActivate(), "The shipping Gallery consent button must actually activate")
                _ = try await leaseGalleryButton(fixed.description, in: host.view)
                let retiredButton = try await leaseGalleryButton(first.description, in: host.view)
                let fixedFile = try await store.image(for: fixed.image)
                var previous = try await store.image(for: first.image)
                let originalEditor = try #require(recorder.editor)
                try #require(recorder.appearances == 1)

                // First replace the URL under the same item ID, then remove and
                // replace more than the original entire cache capacity in place.
                for index in 0..<24 {
                    fixture.clock.advance(301)
                    let item = try leaseGalleryItem(id: index == 0 ? "changing" : "replacement-\(index)",
                        suffix: "replacement-\(index)")
                    control.items = [fixed, item]
                    _ = try await leaseGalleryButton(item.description, in: host.view)
                    let current = try await store.image(for: item.image)
                    #expect(current.url != previous.url)
                    if index == 0 {
                        // UIKit may decline delivery from a retired AX element;
                        // this no-regression witness is not proof of setter delivery.
                        _ = retiredButton.accessibilityActivate()
                        #expect(host.presentedViewController == nil)
                    }
                    let retiredFile = previous.url
                    try await leaseWaitUntil { !FileManager.default.fileExists(atPath: retiredFile.path) }
                    #expect(try fixture.files().count == 2)
                    #expect(try Data(contentsOf: fixedFile.url) == png)
                    #expect(try Data(contentsOf: current.url) == png)
                    #expect(await fixture.transport.fetchCount(fixed.image) == 1)
                    #expect(recorder.appearances == 1 && recorder.disappearances == 0,
                        "Replacing items must not substitute a newly mounted Gallery")
                    #expect(recorder.editor === originalEditor && originalEditor.text == "Original retained draft")
                    previous = current
                }

                var fixedButton: NSObject? = try await leaseGalleryButton(fixed.description, in: host.view)
                try #require(fixedButton?.accessibilityActivate() == true)
                fixedButton = nil
                try await leaseGalleryWait("selected original Quick Look file", evidence: {
                    ["expectedURL": fixedFile.url.absoluteString,
                     "actualURL": leaseQuickLook(in: host)?.currentPreviewItem?.previewItemURL?.absoluteString ?? "nil",
                     "presentedController": String(describing: host.presentedViewController)]
                }) { leaseQuickLook(in: host)?.currentPreviewItem?.previewItemURL == fixedFile.url }
                let next = try leaseGalleryItem(id: "current-after-preview", suffix: "after-preview")
                control.items = [fixed, next]
                try await leaseGalleryWait("applied item identities while current preview remains", evidence: {
                    ["expectedIdentity": leaseGalleryIdentityValue([fixed, next]),
                     "actualIdentity": originalEditor.accessibilityValue ?? "nil",
                     "editorAttached": String(originalEditor.window === host.view.window)]
                }) {
                    originalEditor.accessibilityValue == leaseGalleryIdentityValue([fixed, next])
                }
                #expect(leaseQuickLook(in: host)?.currentPreviewItem?.previewItemURL == fixedFile.url)
                #expect(try Data(contentsOf: fixedFile.url) == png,
                    "A still-current selected image keeps its original lease while other items change")

                // Removing the selected actual source retires the original URL
                // selection and modifier; it does not keep an unrelated old file.
                control.items = [next]
                try await leaseGalleryWait("removed selected source dismisses preview", evidence: {
                    ["presentedController": String(describing: host.presentedViewController)]
                }) { host.presentedViewController == nil }
                _ = try await leaseGalleryButton(next.description, in: host.view)
                try await leaseWaitUntil { !FileManager.default.fileExists(atPath: fixedFile.url.path) }
                #expect(try fixture.files().count == 1)
                #expect(await fixture.transport.fetchCount(fixed.image) == 1)
                fixture.clock.advance(301)
                control.visible = false
                try await leaseGalleryWait("original Gallery parent disappearance", evidence: {
                    ["appearances": String(recorder.appearances),
                     "disappearances": String(recorder.disappearances),
                     "requestedVisible": String(control.visible)]
                }) { recorder.disappearances > 0 }
                try await leaseWaitUntil { fixture.pending.total == 0 && (try? fixture.files().isEmpty) == true }
                withExtendedLifetime(retiredButton) {}
            }
        } catch { await fixture.finish(); throw error }
        await fixture.finish()
    }
}

private enum ImageLeaseFixtureFailure: Error { case timeout, missingDecode }

private func leaseSource(_ path: String) throws -> URL {
    try #require(URL(string: "https://media.example.com/\(path)"))
}

private func leaseWaitUntil(_ condition: @escaping @Sendable () async -> Bool) async throws {
    let clock = ContinuousClock()
    let deadline = clock.now.advanced(by: .seconds(3))
    while !(await condition()) {
        guard clock.now < deadline else { throw ImageLeaseFixtureFailure.timeout }
        try await Task.sleep(for: .milliseconds(5))
    }
}

private func requireLeaseBusy(_ operation: () async throws -> Void) async throws {
    do { try await operation(); Issue.record("The original bounded cache admitted another file") }
    catch let failure as HanlinRichMediaStore.Failure {
        guard case .busy = failure else { throw failure }
    }
}

private struct ImageLeaseFixture: Sendable {
    let directory = FileManager.default.temporaryDirectory
        .appending(path: "HanlinImageLeaseTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    let clock = ImageLeaseClock()
    let owners = ImageLeaseOwners()
    let pending = ImageLeasePendingWitness()
    let transport: ImageLeaseTransport

    init(outputBytes: Int? = nil, renderedImageData: Data? = nil) {
        transport = ImageLeaseTransport(outputBytes: outputBytes, renderedImageData: renderedImageData)
    }

    func makeStore() -> HanlinRichMediaStore {
        HanlinRichMediaStore(cacheDirectory: directory,
            imageData: { await transport.image($0) },
            documentData: { _ in Data("<html><title>Original fixture</title></html>".utf8) },
            thumbnailData: { await transport.thumbnail($0) },
            pendingConsumersDidChange: { pending.record($0, image: $1, count: $2) },
            imageClock: { clock.now })
    }

    func files() throws -> [URL] {
        guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: directory,
            includingPropertiesForKeys: nil).sorted { $0.path < $1.path }
    }

    func totalBytes() throws -> Int {
        try files().reduce(0) { total, file in
            let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
            let size = try #require(attributes[.size] as? NSNumber)
            return total + size.intValue
        }
    }

    func finish(_ tasks: [Task<Void, any Error>] = []) async {
        for task in tasks { task.cancel() }
        await transport.releaseAll()
        for task in tasks { _ = await task.result }
        try? await leaseWaitUntil { pending.total == 0 }
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: directory.path)
        let retainedFiles = owners.files().map(\.url)
        clock.advance(601)
        owners.releaseAll()
        // Real file disappearance, not a lease-count hook, witnesses release.
        // All original async operations have joined before private cleanup.
        try? await leaseWaitUntil {
            retainedFiles.allSatisfy { !FileManager.default.fileExists(atPath: $0.path) }
        }
        try? FileManager.default.removeItem(at: directory)
    }
}

private final class ImageLeaseClock: Sendable {
    private let value = Mutex(Date(timeIntervalSince1970: 1_800_000_000))
    var now: Date { value.withLock { $0 } }
    func advance(_ seconds: TimeInterval) { value.withLock { $0.addTimeInterval(seconds) } }
}

private final class ImageLeaseOwners: Sendable {
    private let values = Mutex<[String: HanlinRichMediaStore.ImagePresentationLease]>([:])
    func hold(_ lease: HanlinRichMediaStore.ImagePresentationLease, as key: String) {
        values.withLock { $0[key] = lease }
    }
    func copy(_ key: String, to other: String) { values.withLock { $0[other] = $0[key] } }
    func file(_ key: String) -> HanlinRichMediaStore.ImageFile? { values.withLock { $0[key]?.file } }
    func files() -> [HanlinRichMediaStore.ImageFile] { values.withLock { $0.values.map(\.file) } }
    func sharesReference(_ first: String, _ second: String) -> Bool {
        values.withLock { $0[first] === $0[second] }
    }
    func release(_ key: String) { values.withLock { $0[key] = nil } }
    func releaseAll() { values.withLock { $0.removeAll() } }
}

private final class ImageLeasePendingWitness: Sendable {
    private let values = Mutex<[URL: Int]>([:])
    func record(_ url: URL, image: Bool, count: Int) {
        if image { values.withLock { $0[url] = count } }
    }
    func count(_ url: URL) -> Int? { values.withLock { $0[url] } }
    var total: Int { values.withLock { $0.values.reduce(0, +) } }
}

private actor ImageLeaseTransport {
    private var counts: [URL: Int] = [:]
    private var suspended: [Int: CheckedContinuation<Void, Never>] = [:]
    private var paused = false
    private let outputBytes: Int?
    private let renderedImageData: Data?
    private(set) var thumbnailCount = 0

    init(outputBytes: Int?, renderedImageData: Data?) {
        self.outputBytes = outputBytes
        self.renderedImageData = renderedImageData
    }

    func image(_ url: URL) -> Data {
        counts[url, default: 0] += 1
        return renderedImageData ?? Self.output(url, generation: counts[url, default: 0], bytes: outputBytes)
    }

    func thumbnail(_ bytes: Data) async -> Data {
        thumbnailCount += 1
        let index = thumbnailCount
        if paused { await withCheckedContinuation { suspended[index] = $0 } }
        // Synthetic transformed bytes exercise the real Store's ownership and
        // filesystem. They are not an ImageIO, network or Quick Look fixture.
        return bytes
    }

    func pauseDecoding() { paused = true }
    func release(_ index: Int) throws {
        guard let continuation = suspended.removeValue(forKey: index)
        else { throw ImageLeaseFixtureFailure.missingDecode }
        continuation.resume()
    }
    func releaseAll() {
        paused = false
        let waiting = suspended
        suspended.removeAll()
        for continuation in waiting.values { continuation.resume() }
    }
    func fetchCount(_ url: URL) -> Int { counts[url, default: 0] }

    nonisolated static func output(_ url: URL, generation: Int, bytes: Int? = nil) -> Data {
        var result = Data("transformed:\(url.absoluteString)#\(generation)".utf8)
        if let bytes { result.append(Data(repeating: 127, count: max(0, bytes - result.count))) }
        return result
    }
}


@MainActor
private func leaseGalleryItem(id: String, suffix: String) throws -> HanlinGalleryImage {
    let url = try leaseSource("mounted-" + suffix)
    return HanlinGalleryImage(id: id, image: url, source: url,
        title: "Actual image " + suffix, description: "Loaded original Gallery " + suffix)
}

@MainActor @Observable
private final class ImageLeaseGalleryControl {
    var items: [HanlinGalleryImage]
    var visible = true
    init(items: [HanlinGalleryImage]) { self.items = items }
}

@MainActor
private final class ImageLeaseGalleryRecorder {
    weak var editor: UITextView?
    var appearances = 0
    var disappearances = 0
}

@MainActor
private struct ImageLeaseGalleryParent: View {
    let control: ImageLeaseGalleryControl
    let store: HanlinRichMediaStore
    let recorder: ImageLeaseGalleryRecorder

    var body: some View {
        VStack {
            if control.visible {
                HanlinImageGallery(items: control.items, store: store)
                    .frame(width: 380)
                    // withImageLeaseGallery requires a real foreground scene;
                    // this supplies that same phase to the UIKit-hosted view.
                    .environment(\.scenePhase, .active)
                    .onAppear { recorder.appearances += 1 }
                    .onDisappear { recorder.disappearances += 1 }
            }
            ImageLeaseNativeEditor(recorder: recorder, itemIdentity: leaseGalleryIdentityValue(control.items))
                .frame(width: 300, height: 60)
        }
    }
}

@MainActor
private struct ImageLeaseNativeEditor: UIViewRepresentable {
    let recorder: ImageLeaseGalleryRecorder
    let itemIdentity: String
    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.text = "Original retained draft"
        view.accessibilityValue = itemIdentity
        recorder.editor = view
        return view
    }
    func updateUIView(_ view: UITextView, context: Context) {
        view.accessibilityValue = itemIdentity
        recorder.editor = view
    }
}

@MainActor
private func leaseGalleryIdentityValue(_ items: [HanlinGalleryImage]) -> String {
    items.map { $0.id + ":" + $0.image.absoluteString }.joined(separator: "|")
}

@MainActor
private func withImageLeaseGallery(_ control: ImageLeaseGalleryControl, store: HanlinRichMediaStore,
    recorder: ImageLeaseGalleryRecorder,
    operation: @MainActor (UIHostingController<ImageLeaseGalleryParent>) async throws -> Void) async throws {
    let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        .first { $0.activationState == .foregroundActive },
        "The original native host must supply an actual foreground scene")
    let previousKeyWindow = scene.windows.first { $0.isKeyWindow }
    let window = UIWindow(windowScene: scene)
    let host = UIHostingController(rootView: ImageLeaseGalleryParent(control: control, store: store, recorder: recorder))
    window.rootViewController = host
    window.makeKeyAndVisible()
    host.loadViewIfNeeded()
    host.view.layoutIfNeeded()
    defer {
        host.view.endEditing(true)
        window.isHidden = true
        window.rootViewController = nil
        previousKeyWindow?.makeKey()
    }
    try #require(window.isKeyWindow && !window.isHidden && window.bounds.width >= 380)
    try await operation(host)
}

@MainActor
private func leaseGalleryWait(_ phase: String,
    evidence: @MainActor () -> [String: String] = { [:] },
    failureEvidence: @MainActor () -> Void = {},
    _ condition: @MainActor () -> Bool) async throws {
    let clock = ContinuousClock(), deadline = clock.now.advanced(by: .seconds(3))
    let started = ProcessInfo.processInfo.systemUptime
    var completed = false
    print("HANLIN_IMAGE_LEASE_WAIT begin phase=\(phase) uptime=\(started)")
    defer {
        let finished = ProcessInfo.processInfo.systemUptime
        let observed = evidence()
        print("HANLIN_IMAGE_LEASE_WAIT end phase=\(phase) completed=\(completed) elapsed=\(finished - started) evidence=\(observed)")
        if !completed {
            // Preserve observations at this original await boundary, before
            // the existing host/store cleanup runs. This does not change its
            // predicate, deadline, action dispatch or production implementation.
            let report: [String: Any] = ["phase": phase, "startedUptime": started,
                "finishedUptime": finished, "originalDeadlineSeconds": 3,
                "completed": completed, "evidence": observed,
                "scope": "Original mounted Gallery wait diagnostic; no causal result inferred"]
            do {
                Attachment.record(try JSONSerialization.data(withJSONObject: report,
                    options: [.prettyPrinted, .sortedKeys]), named: "image-lease-native-wait-failure.json")
            } catch { Issue.record("Could not preserve original Gallery wait evidence: \(error)") }
            failureEvidence()
        }
    }
    while !condition(), clock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
    try #require(condition(), "The actual original Gallery did not reach the expected native state: \(phase)")
    completed = true
}

@MainActor
private func leaseGalleryButton(_ label: String, in view: UIView,
    recorder: ImageLeaseGalleryRecorder? = nil) async throws -> NSObject {
    try await leaseGalleryWait("enabled original button: " + label, evidence: {
        let button = leaseGalleryElement(label: label, in: view)
        let window = view.window
        return ["expectedLabel": label, "buttonFound": String(button != nil),
                "buttonTraits": button.map { String($0.accessibilityTraits.rawValue) } ?? "nil",
                "buttonFrame": button.map { NSCoder.string(for: $0.accessibilityFrame) } ?? "nil",
                "viewAttached": String(window != nil),
                "keyWindow": String(window?.isKeyWindow == true),
                "windowHidden": String(window?.isHidden == true),
                "sceneState": String(describing: window?.windowScene?.activationState),
                "viewFrame": NSCoder.string(for: view.frame),
                "nativeAccessibilityOutline": leaseGalleryAccessibilityOutline(in: view)]
    }, failureEvidence: {
        leaseGalleryRecordFailedNativeState(label: label, in: view, recorder: recorder)
    }) {
        view.layoutIfNeeded()
        guard let button = leaseGalleryElement(label: label, in: view) else { return false }
        return !button.accessibilityTraits.contains(.notEnabled)
    }
    return try #require(leaseGalleryElement(label: label, in: view))
}


/// Observe the original failed wait before its existing host cleanup. This runs
/// only after the original predicate has failed; it does not supply AX elements,
/// activate controls, request screen updates, or extend the original deadline.
@MainActor
private func leaseGalleryRecordFailedNativeState(label: String, in view: UIView,
    recorder: ImageLeaseGalleryRecorder?) {
    let window = view.window
    var rows: [[String: String]] = []
    func visit(_ current: UIView, depth: Int) {
        guard depth < 32, rows.count < 128 else { return }
        rows.append([
            "depth": String(depth), "class": String(describing: type(of: current)),
            "frame": NSCoder.string(for: current.frame),
            "bounds": NSCoder.string(for: current.bounds),
            "alpha": String(describing: current.alpha), "hidden": String(current.isHidden),
            "interactionEnabled": String(current.isUserInteractionEnabled),
            "isAccessibilityElement": String(current.isAccessibilityElement),
            "accessibilityElementsHidden": String(current.accessibilityElementsHidden),
            "accessibilityViewIsModal": String(current.accessibilityViewIsModal),
            "sameWindow": String(current.window === window)
        ])
        for child in current.subviews { visit(child, depth: depth + 1) }
    }
    visit(view, depth: 0)
    var report: [String: Any] = [
        "scope": "Observed native state after the original failed Gallery wait; no causal result inferred",
        "expectedLabel": label, "viewAttached": window != nil,
        "voiceOverRunning": UIAccessibility.isVoiceOverRunning,
        "galleryAppearances": recorder.map { String($0.appearances) } ?? "not supplied",
        "galleryDisappearances": recorder.map { String($0.disappearances) } ?? "not supplied",
        "editorAttached": recorder.map { window != nil && $0.editor?.window === window } ?? false,
        "nativeViews": rows,
        "nativeViewTraversalBound": ["depth": 32, "rows": 128],
        "captureRequestedScreenUpdates": false
    ]
    if let window {
        report["window"] = [
            "frame": NSCoder.string(for: window.frame),
            "bounds": NSCoder.string(for: window.bounds),
            "hidden": String(window.isHidden), "key": String(window.isKeyWindow),
            "alpha": String(describing: window.alpha),
            "level": String(describing: window.windowLevel.rawValue),
            "rootController": window.rootViewController.map { String(describing: type(of: $0)) } ?? "nil",
            "sceneActivationState": window.windowScene.map { String($0.activationState.rawValue) } ?? "nil"
        ]
        report["sceneWindows"] = (window.windowScene?.windows ?? []).map { candidate in
            [
                "sameWindow": String(candidate === window),
                "key": String(candidate.isKeyWindow), "hidden": String(candidate.isHidden),
                "frame": NSCoder.string(for: candidate.frame),
                "alpha": String(describing: candidate.alpha)
            ]
        }
        let size = window.bounds.size
        if size.width.isFinite, size.height.isFinite,
           size.width > 0, size.height > 0, size.width <= 2048, size.height <= 2048 {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = false
            format.preferredRange = .standard
            var complete = false
            let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
                complete = window.drawHierarchy(in: CGRect(origin: .zero, size: size),
                                                afterScreenUpdates: false)
            }
            report["captureComplete"] = complete
            report["captureScale"] = image.scale
            if let data = image.pngData() {
                report["captureBytes"] = data.count
                Attachment.record(data, named: "image-lease-failed-native-window.png")
            } else {
                report["captureUnavailable"] = "The observed native image has no PNG representation"
            }
        } else {
            report["captureUnavailable"] = "Window size is outside the bounded diagnostic capture"
        }
    }
    do {
        Attachment.record(try JSONSerialization.data(withJSONObject: report,
            options: [.prettyPrinted, .sortedKeys]), named: "image-lease-failed-native-state.json")
    } catch { Issue.record("Could not preserve failed Gallery native state: \(error)") }
}

/// Retain bounded failure evidence from the same public native AX graph.
@MainActor
private func leaseGalleryAccessibilityOutline(in view: UIView) -> String {
    var visited: Set<ObjectIdentifier> = []
    var rows: [String] = []
    func visit(_ object: NSObject, depth: Int) {
        guard depth < 32, rows.count < 128,
              visited.insert(ObjectIdentifier(object)).inserted else { return }
        rows.append("\(type(of: object)) label=\(object.accessibilityLabel ?? "nil") traits=\(object.accessibilityTraits.rawValue)")
        if let view = object as? UIView {
            for child in view.subviews { visit(child, depth: depth + 1) }
        }
        for child in (object.accessibilityElements ?? []) + (object.automationElements ?? []) {
            if let child = child as? NSObject { visit(child, depth: depth + 1) }
        }
        let count = object.accessibilityElementCount()
        if count != NSNotFound, count > 0 {
            for index in 0..<min(count, 128) {
                if let child = object.accessibilityElement(at: index) as? NSObject { visit(child, depth: depth + 1) }
            }
        }
    }
    visit(view, depth: 0)
    return rows.joined(separator: "\n")
}

/// Same public AX traversal used by the original OpenUI mounted Gallery cases.
@MainActor
private func leaseGalleryElement(label: String, in view: UIView) -> NSObject? {
    var visited: Set<ObjectIdentifier> = []
    func find(_ object: NSObject) -> NSObject? {
        guard visited.insert(ObjectIdentifier(object)).inserted else { return nil }
        if object.accessibilityLabel == label, object.accessibilityTraits.contains(.button) { return object }
        if let view = object as? UIView {
            for child in view.subviews { if let found = find(child) { return found } }
        }
        for child in (object.accessibilityElements ?? []) + (object.automationElements ?? []) {
            if let child = child as? NSObject, let found = find(child) { return found }
        }
        let count = object.accessibilityElementCount()
        if count != NSNotFound, count > 0 {
            for index in 0..<count {
                if let child = object.accessibilityElement(at: index) as? NSObject,
                   let found = find(child) { return found }
            }
        }
        return nil
    }
    return find(view)
}

@MainActor
private func leaseQuickLook(in controller: UIViewController) -> QLPreviewController? {
    if let preview = controller as? QLPreviewController { return preview }
    if let presented = controller.presentedViewController, let preview = leaseQuickLook(in: presented) { return preview }
    for child in controller.children { if let preview = leaseQuickLook(in: child) { return preview } }
    return nil
}
#endif
