#if canImport(SwiftUI) && canImport(UIKit) && canImport(WebKit)
import Foundation
import SwiftUI
import Synchronization
import Testing
import UIKit
import WebKit
import HanlinPresentationKit
@testable import HanlinRichUI

/// Mounts the shipping public block and its actual WK bridge in the original
/// native test host. These cases require Apple execution; a Linux parse is not
/// evidence for callback, view lifetime, or resource acquisition behavior.
@Suite(.serialized)
@MainActor
struct OpenUILocalPreviewTests {
    private struct Fixture {
        let part: MessageRichPart
        let state: MessageOpenUIStateStore
    }

    @MainActor
    private final class Recorder {
        var production: [PresentationAction] = []
        var preview: [PresentationAction] = []
        var appeared = false
        var customMappings = 0
        var validations = 0
    }

    @MainActor
    private final class Gate {
        var entered = false
        private var continuation: CheckedContinuation<Void, Never>?
        func pause() async {
            await withCheckedContinuation {
                continuation = $0
                entered = true
            }
        }
        func release() {
            continuation?.resume()
            continuation = nil
        }
    }

    private let promptProgram = """
    $value = "Supplied snapshot"
    result = Query("lookup", {value: $value}, {})
    root = Button("Continue", @ToAssistant("Local draft", {source:"home"}))
    """

    @Test func previewUsesOnlyDedicatedCanonicalCallbackAndDoesNotAcquireQueries() async throws {
        let fixture = try fixture(promptProgram), recorder = Recorder()
        let configuration = OpenUIRendererConfiguration(policy: .localPreview, onPreviewAction: {
            recorder.preview.append($0)
        })
        try await withHost(block(fixture, configuration: configuration, recorder: recorder)) { host in
            let web = try await readyWebView(in: host.view)
            // Observe the actual shipping update path before changing the shared
            // local state; a fixed delay or same-generation ACK cannot prove
            // the asynchronous SwiftUI hydration has reached the interpreter.
            _ = try await web.callAsyncJavaScript("""
                const update = window.hanlinOpenUI.update;
                window.hanlinOpenUI.update = input => {
                  window.__hanlinPreviewInputValue = input.state?.['$value'];
                  return update(input);
                };
                """, arguments: [:], in: nil, contentWorld: .page)
            fixture.state.set(.string("Latest local snapshot"), for: "$value")
            host.view.layoutIfNeeded()
            try await eventuallyJavaScript(in: web,
                "return window.__hanlinPreviewInputValue === 'Latest local snapshot'")
            try await waitForGeneration(1, in: web)
            try await actRoot(in: web, generation: 1)
            try await eventually { recorder.preview.count == 1 }
            #expect(recorder.production.isEmpty)
            let action = try #require(recorder.preview.first)
            #expect(action.identity == fixture.state.identity)
            #expect(action.partID == fixture.part.id)
            #expect(action.name == "action")
            let event = try #require(action.parameters["event"]?.object)
            #expect(event["type"] == .string("continue_conversation"))
            #expect(event["humanFriendlyMessage"] == .string("Local draft"))
            #expect(event["params"]?.object?["context"]?.object?["source"] == .string("home"))
            #expect(event["formState"]?.object?["$value"] == .string("Latest local snapshot"))
        }
    }

    @Test func missingPreviewCallbackRejectsDirectToolURLCustomAndCanonicalMessages() async throws {
        let fixture = try fixture("root = Button(\"Continue\", @ToAssistant(\"Local draft\"))"), recorder = Recorder()
        try await withHost(block(fixture, configuration: .init(policy: .localPreview), recorder: recorder)) { host in
            let web = try await readyWebView(in: host.view)
            for type in ["continue_conversation", "open_url", "draft_message", "unregistered"] {
                let body: [String: Any] = ["kind": "action", "generation": 1,
                    "event": ["type": type, "humanFriendlyMessage": "Must not escape",
                              "params": ["url": "https://example.invalid/preview"]]]
                #expect(await rejects(body, in: web))
            }
            #expect(await rejects(["kind": "tool", "generation": 1, "name": "lookup",
                                   "arguments": ["query": "Must not execute"]], in: web))
            #expect(recorder.production.isEmpty)
            #expect(recorder.preview.isEmpty)
        }
    }

    @Test func liveDefaultKeepsOriginalProductionCallbackEvenWhenPreviewCallbackIsSupplied() async throws {
        let fixture = try fixture("root = Button(\"Continue\", @ToAssistant(\"Live prompt\"))"), recorder = Recorder()
        let configuration = OpenUIRendererConfiguration(onPreviewAction: { recorder.preview.append($0) })
        #expect(configuration.policy == .live)
        try await withHost(block(fixture, configuration: configuration, recorder: recorder)) { host in
            let web = try await readyWebView(in: host.view)
            try await actRoot(in: web, generation: 1)
            try await eventually { recorder.production.count == 1 }
            #expect(recorder.preview.isEmpty)
            #expect(recorder.production[0].parameters["event"]?.object?["humanFriendlyMessage"] == .string("Live prompt"))
        }
    }

    @Test func policyReplacementCancelsPendingLiveReplyAndRejectsOldGeneration() async throws {
        let fixture = try fixture("root = Button(\"Continue\", @ToAssistant(\"Prompt\"))")
        let recorder = Recorder(), gate = Gate()
        let perform: @MainActor (PresentationAction) async throws -> PresentationValue = { action in
            recorder.production.append(action)
            await gate.pause()
            return .null
        }
        let original = OpenUIBlock(part: fixture.part, state: fixture.state, perform: perform)
        try await withHost(original) { host in
            let web = try await readyWebView(in: host.view)
            let body: [String: Any] = ["kind": "action", "generation": 1,
                "event": ["type": "continue_conversation", "humanFriendlyMessage": "Started live", "params": [:]]]
            let pending = Task { @MainActor in await rejects(body, in: web) }
            do {
                try await eventually { gate.entered && recorder.production.count == 1 }
                host.rootView = OpenUIBlock(part: fixture.part, state: fixture.state,
                    configuration: .init(policy: .localPreview, onPreviewAction: { recorder.preview.append($0) }),
                    perform: perform)
                host.view.layoutIfNeeded()
                try await waitForGeneration(2, in: web)
                #expect(findWebView(in: host.view) === web, "Same assets retain the original WK owner")
                #expect(await rejects(body, in: web))
                gate.release()
                #expect(await pending.value, "A cancelled old callback cannot report success in preview")
                try await actRoot(in: web, generation: 2)
                try await eventually { recorder.preview.count == 1 }
                #expect(recorder.production.count == 1, "Only the already-started live action is permitted")
            } catch {
                gate.release()
                _ = await pending.value
                throw error
            }
        }
    }

    @Test func customLiveAssetsAreActuallyReplacedBeforeBundledPreview() async throws {
        let bundled = try #require(OpenUICatalogs.resourceDirectory)
        let custom = FileManager.default.temporaryDirectory.appending(path: "OpenUIPreviewAssets-" + UUID().uuidString)
        try FileManager.default.copyItem(at: bundled, to: custom)
        defer { try? FileManager.default.removeItem(at: custom) }
        let marker = """
        window.__hanlinCustomAssetMarker = true;
        window.__hanlinCustomSawPreview = false;
        const originalUpdate = window.hanlinOpenUI.update;
        window.hanlinOpenUI.update = input => {
          if (input.policy === 'localPreview') window.__hanlinCustomSawPreview = true;
          return originalUpdate(input);
        };
        """
        try marker.write(to: custom.appending(path: "preview-marker.js"), atomically: true, encoding: .utf8)
        let htmlURL = custom.appending(path: "index.html")
        let html = try String(contentsOf: htmlURL, encoding: .utf8)
        try html.replacingOccurrences(of: "</body>", with: "<script src=\"preview-marker.js\"></script></body>")
            .write(to: htmlURL, atomically: true, encoding: .utf8)
        let fixture = try fixture("root = Button(\"Continue\", @ToAssistant(\"Local draft\"))"), recorder = Recorder()
        try await withHost(block(fixture, configuration: .init(resourceDirectory: custom), recorder: recorder)) { host in
            let oldWeb = try await readyWebView(in: host.view)
            #expect(normalized(oldWeb.url) == normalized(htmlURL))
            let marker = try await oldWeb.callAsyncJavaScript("return window.__hanlinCustomAssetMarker === true",
                arguments: [:], in: nil, contentWorld: .page) as? Bool
            #expect(marker == true, "The positive control must load the actual custom page")
            host.rootView = block(fixture,
                configuration: .init(policy: .localPreview, onPreviewAction: { recorder.preview.append($0) }),
                recorder: recorder)
            host.view.layoutIfNeeded()
            try await eventually { findWebView(in: host.view).map { $0 !== oldWeb } == true }
            let previewWeb = try #require(findWebView(in: host.view))
            try await waitForGeneration(2, in: previewWeb)
            #expect(normalized(previewWeb.url) == normalized(bundled.appending(path: "index.html")))
            let customMarker = try await previewWeb.callAsyncJavaScript("return window.__hanlinCustomAssetMarker === true",
                arguments: [:], in: nil, contentWorld: .page) as? Bool
            #expect(customMarker == false)
            let oldSawPreview = try await oldWeb.callAsyncJavaScript("return window.__hanlinCustomSawPreview === true",
                arguments: [:], in: nil, contentWorld: .page) as? Bool
            #expect(oldSawPreview == false, "The retired custom page must never receive preview input")
            #expect(await rejects(["kind": "action", "generation": 1,
                "event": ["type": "continue_conversation", "humanFriendlyMessage": "Old custom page"]], in: oldWeb))
            try await actRoot(in: previewWeb, generation: 2)
            try await eventually { recorder.preview.count == 1 }
            #expect(recorder.production.isEmpty)
        }
    }

    @Test(arguments: ["react", "custom-mapping", "custom-assets", "missing-assets"])
    func unsupportedPreviewDoesNotMountEvaluatorOrInvokeCustomMappings(_ reason: String) async throws {
        let target: OpenUIRenderTarget = reason == "react" ? .react : .swiftui
        let fixture = try fixture("root = TextContent(\"Preview\")", target: target), recorder = Recorder()
        let configuration: OpenUIRendererConfiguration
        switch reason {
        case "custom-mapping":
            configuration = .init(policy: .localPreview, nativeComponent: { _, _ in
                recorder.customMappings += 1
                return AnyView(Text("Must not appear"))
            })
        case "custom-assets":
            configuration = .init(resourceDirectory: FileManager.default.temporaryDirectory,
                                  policy: .localPreview)
        case "missing-assets":
            configuration = .init(resourceDirectory: nil, policy: .localPreview)
        default:
            configuration = .init(policy: .localPreview)
        }
        try await withHost(block(fixture, configuration: configuration, recorder: recorder)
            .onAppear { recorder.appeared = true }) { host in
            try await eventually { recorder.appeared }
            #expect(findWebView(in: host.view) == nil)
            #expect(recorder.customMappings == 0)
            #expect(recorder.production.isEmpty)
            #expect(recorder.preview.isEmpty)
        }
    }

    @Test func persistentPackageHooksAreNotMountedOrInvokedInPreview() async throws {
        let fixture = try fixture(promptProgram), recorder = Recorder()
        let scope = OpenUICommitScope()
        let content = OpenUIBlock(part: fixture.part, state: fixture.state,
            configuration: .init(policy: .localPreview, onPreviewAction: { recorder.preview.append($0) }),
            commitScope: scope, validateState: { _ in recorder.validations += 1 }) {
                recorder.production.append($0)
                return .null
            }
            .onAppear { recorder.appeared = true }
        try await withHost(content) { host in
            try await eventually { recorder.appeared }
            #expect(findWebView(in: host.view) == nil)
            #expect(scope.registeredParts.isEmpty)
            #expect(recorder.validations == 0)
            #expect(recorder.production.isEmpty)
            #expect(recorder.preview.isEmpty)
        }
    }

    @Test func previewMarkdownRetainsContentFormattingAndWhitespaceWithoutURLAttributes() {
        let text = NativeOpenUINode.previewMarkdown("**Bold**  text\n[Preview source](https://example.invalid)\n![Supplied alt](file:///private/must-not-read.png)")
        #expect(String(text.characters).contains("Bold  text\nPreview source"))
        #expect(text.runs.contains { $0.inlinePresentationIntent != nil })
        #expect(text.runs.allSatisfy { $0.link == nil && $0.imageURL == nil })
    }

    @Test(arguments: ["Image", "ImageBlock", "ImageGallery", "ListBlock"])
    func originalNativeImageMappingsAcquireOnlyInLiveMode(_ type: String) async throws {
        try #require(URLProtocol.registerClass(OpenUIPreviewImageProtocol.self))
        defer { URLProtocol.unregisterClass(OpenUIPreviewImageProtocol.self) }
        let token = UUID().uuidString.lowercased()
        let liveURL = try #require(URL(string: "https://hanlin-preview-" + token + ".invalid/live.png"))
        let previewURL = try #require(URL(string: "https://hanlin-preview-" + token + ".invalid/preview.png"))
        OpenUIPreviewImageProtocol.observe(liveURL)
        OpenUIPreviewImageProtocol.observe(previewURL)
        defer {
            OpenUIPreviewImageProtocol.remove(liveURL)
            OpenUIPreviewImageProtocol.remove(previewURL)
        }
        try await withHost(NativeOpenUINode(value: imageTree(type, url: liveURL),
            runtime: OpenUIBridgeModel(), configuration: .bundled)) { _ in
            try await eventually { OpenUIPreviewImageProtocol.count(liveURL) > 0 }
        }
        let recorder = Recorder()
        try await withHost(NativeOpenUINode(value: imageTree(type, url: previewURL),
            runtime: OpenUIBridgeModel(), configuration: .init(policy: .localPreview))
            .onAppear { recorder.appeared = true }) { _ in
            try await eventually { recorder.appeared }
            try await Task.sleep(for: .milliseconds(300))
            #expect(OpenUIPreviewImageProtocol.count(previewURL) == 0)
        }
        // A passing live request is mandatory. If this platform's AsyncImage
        // pipeline cannot be observed by URLProtocol, this test fails; it never
        // treats lack of observability as a successful no-acquisition result.
    }

    @Test func nativeGalleryPreviewReusesTheSelectedLoadedImageAndClosesLocally() async throws {
        try #require(URLProtocol.registerClass(OpenUIPreviewImageProtocol.self))
        defer { URLProtocol.unregisterClass(OpenUIPreviewImageProtocol.self) }
        let token = UUID().uuidString.lowercased()
        let firstURL = try #require(URL(string: "https://hanlin-gallery-" + token + ".invalid/first.png"))
        let secondURL = try #require(URL(string: "https://hanlin-gallery-" + token + ".invalid/second.png"))
        let firstImage = galleryPNG(.red), secondImage = galleryPNG(.blue)
        try #require(firstImage != secondImage, "The actual selected-image oracle requires distinct payloads")
        OpenUIPreviewImageProtocol.observe(firstURL, image: firstImage)
        OpenUIPreviewImageProtocol.observe(secondURL, image: secondImage)
        defer { for url in [firstURL, secondURL] { OpenUIPreviewImageProtocol.remove(url) } }
        let firstAlt = "First actual image", secondAlt = "תמונה שנייה 🖼️"
        let fixture = try fixture(galleryProgram([(firstURL, firstAlt), (secondURL, secondAlt)]))
        let recorder = Recorder()
        try await withHost(block(fixture, configuration: .bundled, recorder: recorder)) { host in
            _ = try await readyWebView(in: host.view)
            _ = try await galleryButton(label: firstAlt, in: host.view)
            let second = try await galleryButton(label: secondAlt, in: host.view)
            let firstRequests = OpenUIPreviewImageProtocol.count(firstURL)
            let secondRequests = OpenUIPreviewImageProtocol.count(secondURL)
            try #require(firstRequests > 0 && secondRequests > 0,
                "Both original AsyncImage acquisitions must actually succeed before testing reuse")

            #expect(second.accessibilityActivate())
            try await expectGalleryPreview(secondAlt, in: host)
            try await expectGalleryPixels(.blue, in: host)
            #expect(OpenUIPreviewImageProtocol.count(firstURL) == firstRequests)
            #expect(OpenUIPreviewImageProtocol.count(secondURL) == secondRequests)
            try await closeGalleryPreview(in: host)
            let first = try await galleryButton(label: firstAlt, in: host.view)
            #expect(first.accessibilityActivate())
            try await expectGalleryPreview(firstAlt, in: host)
            try await expectGalleryPixels(.red, in: host)
            try await closeGalleryPreview(in: host)
            #expect(OpenUIPreviewImageProtocol.count(firstURL) == firstRequests)
            #expect(OpenUIPreviewImageProtocol.count(secondURL) == secondRequests,
                "Selecting and closing the sheet must reuse the already loaded image")
            #expect(recorder.production.isEmpty && recorder.preview.isEmpty,
                "Native expansion and close must never dispatch a Host action")
        }
    }

    @Test(arguments: ["source", "policy", "navigation"])
    func nativeGalleryPreviewRetiresOnOriginalSourcePolicyOrNavigationChange(_ change: String) async throws {
        try #require(URLProtocol.registerClass(OpenUIPreviewImageProtocol.self))
        defer { URLProtocol.unregisterClass(OpenUIPreviewImageProtocol.self) }
        let token = UUID().uuidString.lowercased()
        let oldURL = try #require(URL(string: "https://hanlin-gallery-" + token + ".invalid/old.png"))
        let nextURL = try #require(URL(string: "https://hanlin-gallery-" + token + ".invalid/current.png"))
        for url in [oldURL, nextURL] { OpenUIPreviewImageProtocol.observe(url) }
        defer { for url in [oldURL, nextURL] { OpenUIPreviewImageProtocol.remove(url) } }
        let oldAlt = "Original image", nextAlt = "Current source image"
        let fixture = try fixture(galleryProgram([(oldURL, oldAlt)])), recorder = Recorder()
        try await withHost(block(fixture, configuration: .bundled, recorder: recorder)) { host in
            let web = try await readyWebView(in: host.view)
            let originalButton = try await galleryButton(label: oldAlt, in: host.view)
            #expect(originalButton.accessibilityActivate())
            try await expectGalleryPreview(oldAlt, in: host)
            let acquired = OpenUIPreviewImageProtocol.count(oldURL)
            try #require(acquired > 0)

            if change == "navigation" {
                // Use the actual existing WK document/navigation path. No
                // delegate replacement or synthetic renderer lifecycle event.
                try #require(web.reload() != nil)
            } else if change == "policy" {
                host.rootView = block(fixture, configuration: .init(policy: .localPreview,
                    onPreviewAction: { recorder.preview.append($0) }), recorder: recorder)
            } else {
                let replacement = replacingProgram(in: fixture,
                    with: try galleryProgram([(nextURL, nextAlt)]))
                host.rootView = block(replacement, configuration: .bundled, recorder: recorder)
            }
            host.view.layoutIfNeeded()
            try await eventually { host.presentedViewController == nil }
            try await waitForGeneration(2, in: web)
            #expect(findWebView(in: host.view) === web,
                "These replacements must retain the original native host and WK owner")

            if change == "policy" {
                try await eventually { findGalleryElement(label: oldAlt, in: host.view) != nil }
                #expect(findGalleryElement(label: oldAlt, button: true, in: host.view) == nil)
                _ = originalButton.accessibilityActivate()
                try await Task.sleep(for: .milliseconds(300))
                #expect(host.presentedViewController == nil)
                #expect(OpenUIPreviewImageProtocol.count(oldURL) == acquired)
            } else {
                let currentAlt = change == "source" ? nextAlt : oldAlt
                let currentButton = try await galleryButton(label: currentAlt, in: host.view)
                #expect(currentButton.accessibilityActivate())
                try await expectGalleryPreview(currentAlt, in: host)
                try await closeGalleryPreview(in: host)
                if change == "source" {
                    #expect(OpenUIPreviewImageProtocol.count(nextURL) > 0)
                    #expect(OpenUIPreviewImageProtocol.count(oldURL) == acquired)
                }
            }
            #expect(recorder.production.isEmpty && recorder.preview.isEmpty)
        }
    }

    @Test func nativeGalleryPreviewRetiresWhenItsRealParentIsRemoved() async throws {
        try #require(URLProtocol.registerClass(OpenUIPreviewImageProtocol.self))
        defer { URLProtocol.unregisterClass(OpenUIPreviewImageProtocol.self) }
        let url = try #require(URL(string: "https://hanlin-gallery-" + UUID().uuidString.lowercased() + ".invalid/parent.png"))
        OpenUIPreviewImageProtocol.observe(url)
        defer { OpenUIPreviewImageProtocol.remove(url) }
        let alt = "Retained native image control"
        let fixture = try fixture(galleryProgram([(url, alt)])), recorder = Recorder()
        let content = block(fixture, configuration: .bundled, recorder: recorder)
        try await withHost(GalleryParent(block: content)) { host in
            _ = try await readyWebView(in: host.view)
            let originalButton = try await galleryButton(label: alt, in: host.view)
            #expect(originalButton.accessibilityActivate())
            try await expectGalleryPreview(alt, in: host)
            let acquired = OpenUIPreviewImageProtocol.count(url)
            try #require(acquired > 0)
            host.rootView = GalleryParent(block: nil)
            host.view.layoutIfNeeded()
            try await eventually {
                host.presentedViewController == nil && findWebView(in: host.view) == nil
            }
            // Public native-control retirement witness. UIKit may decline to
            // deliver this retired AX action; it is not a private callback probe.
            _ = originalButton.accessibilityActivate()
            try await Task.sleep(for: .milliseconds(300))
            #expect(host.presentedViewController == nil)
            #expect(OpenUIPreviewImageProtocol.count(url) == acquired)
            host.rootView = GalleryParent(block: block(fixture, configuration: .bundled, recorder: recorder))
            host.view.layoutIfNeeded()
            _ = try await readyWebView(in: host.view)
            let currentButton = try await galleryButton(label: alt, in: host.view)
            #expect(currentButton.accessibilityActivate())
            try await expectGalleryPreview(alt, in: host)
            try await closeGalleryPreview(in: host)
            #expect(recorder.production.isEmpty && recorder.preview.isEmpty)
        }
    }

    private struct GalleryParent: View {
        let block: OpenUIBlock?
        var body: some View { if let block { block } }
    }

    private enum GalleryPixel: Equatable { case red, blue }

    private func galleryPNG(_ color: GalleryPixel) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        let size = CGSize(width: 8, height: 8)
        return UIGraphicsImageRenderer(size: size, format: format).pngData { context in
            context.cgContext.setFillColor((color == .red ? UIColor.red : UIColor.blue).cgColor)
            context.cgContext.fill(CGRect(origin: .zero, size: size))
        }
    }

    private func expectGalleryPixels<Content: View>(_ expected: GalleryPixel,
        in host: UIHostingController<Content>) async throws {
        let sheet = try #require(host.presentedViewController)
        try await eventually { !sheet.isBeingPresented && !sheet.isBeingDismissed && sheet.transitionCoordinator == nil }
        let window = try #require(sheet.view.window)
        try #require(window === host.view.window && window.isKeyWindow && !window.isHidden && window.alpha > 0)
        let scene = try #require(window.windowScene)
        try #require(scene.activationState == .foregroundActive,
            "Pixel evidence requires the actual original foreground native window")
        let image = try #require(findGalleryElement(identifier: "openui-native-gallery-preview-image", in: sheet.view))
        let imageRect = window.convert(image.accessibilityFrame, from: scene.screen.coordinateSpace)
        try #require(imageRect.minX.isFinite && imageRect.minY.isFinite &&
            imageRect.width.isFinite && imageRect.height.isFinite &&
            imageRect.width > 4 && imageRect.height > 4 && window.bounds.contains(imageRect))

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        var complete = false
        let capture = UIGraphicsImageRenderer(size: window.bounds.size, format: format).image { _ in
            complete = window.drawHierarchy(in: CGRect(origin: .zero, size: window.bounds.size), afterScreenUpdates: true)
        }
        try #require(complete, "The actual window capture must include all native image data")
        let bitmap = try #require(capture.cgImage)
        try #require(capture.scale == 1)
        let pixelBounds = CGRect(x: 0, y: 0, width: CGFloat(bitmap.width), height: CGFloat(bitmap.height))
        let interior = min(imageRect.width, imageRect.height) / 4
        let points = [CGPoint(x: imageRect.midX, y: imageRect.midY),
                      CGPoint(x: imageRect.midX - interior, y: imageRect.midY),
                      CGPoint(x: imageRect.midX + interior, y: imageRect.midY),
                      CGPoint(x: imageRect.midX, y: imageRect.midY - interior),
                      CGPoint(x: imageRect.midX, y: imageRect.midY + interior)]
        let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        for point in points {
            // Accessibility is in screen points; the measured window conversion
            // and explicit scale1 yield the actual capture's pixel coordinates.
            let rect = CGRect(x: (point.x - window.bounds.minX).rounded(.down),
                              y: (point.y - window.bounds.minY).rounded(.down), width: 1, height: 1)
            try #require(pixelBounds.contains(rect), "Cropping must not silently clip an invalid sample")
            let pixel = try #require(bitmap.cropping(to: rect))
            try #require(pixel.width == 1 && pixel.height == 1)
            var rgba = [UInt8](repeating: 0, count: 4)
            try rgba.withUnsafeMutableBytes { bytes in
                let candidate = CGContext(data: bytes.baseAddress, width: 1, height: 1,
                    bitsPerComponent: 8, bytesPerRow: 4, space: colorSpace,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
                let context = try #require(candidate)
                context.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            }
            let red = Int(rgba[0]), green = Int(rgba[1]), blue = Int(rgba[2])
            #expect(rgba[3] > 240)
            if expected == .red {
                #expect(red > green + 80 && red > blue + 80,
                    "The actual preview must show the first red payload, not only its matching alt text")
            } else {
                #expect(blue > red + 80 && blue > green + 80,
                    "The actual preview must show the second blue payload, not the first image")
            }
        }
    }

    private func galleryProgram(_ images: [(URL, String)]) throws -> String {
        let supplied = images.map { ["src": $0.0.absoluteString, "alt": $0.1] }
        return "root = ImageGallery(" + String(decoding: try JSONEncoder().encode(supplied), as: UTF8.self) + ")"
    }

    private func replacingProgram(in fixture: Fixture, with program: String) -> Fixture {
        let part = fixture.part
        return .init(part: .init(id: part.id, identity: part.identity, streamOrder: part.streamOrder,
            catalogVersions: part.catalogVersions, payload: .openUI(program: program, target: .swiftui),
            isComplete: part.isComplete), state: fixture.state)
    }

    private func galleryButton(label: String, in view: UIView) async throws -> NSObject {
        try await eventually {
            guard let button = findGalleryElement(label: label, button: true, in: view) else { return false }
            return !button.accessibilityTraits.contains(.notEnabled)
        }
        return try #require(findGalleryElement(label: label, button: true, in: view))
    }

    private func expectGalleryPreview<Content: View>(_ alt: String,
        in host: UIHostingController<Content>) async throws {
        try await eventually {
            guard let sheet = host.presentedViewController else { return false }
            return findGalleryElement(identifier: "openui-native-gallery-preview-image", in: sheet.view)?
                .accessibilityLabel == alt
        }
        let sheet = try #require(host.presentedViewController)
        #expect(findGalleryElement(identifier: "openui-native-gallery-preview-image", in: sheet.view)?
            .accessibilityLabel == alt)
    }

    private func closeGalleryPreview<Content: View>(in host: UIHostingController<Content>) async throws {
        let sheet = try #require(host.presentedViewController)
        let close = try #require(findGalleryElement(identifier: "openui-native-gallery-preview-close",
                                                    button: true, in: sheet.view))
        #expect(close.accessibilityActivate())
        try await eventually { host.presentedViewController == nil }
    }

    /// Original App native-fixture public AX traversal, with cycle protection.
    /// This activates the shipping SwiftUI control rather than a test callback.
    private func findGalleryElement(identifier: String? = nil, label: String? = nil,
                                    button: Bool = false, in view: UIView) -> NSObject? {
        var visited: Set<ObjectIdentifier> = []
        func find(_ object: NSObject) -> NSObject? {
            guard visited.insert(ObjectIdentifier(object)).inserted else { return nil }
            let matchesID = identifier != nil &&
                (object as? any UIAccessibilityIdentification)?.accessibilityIdentifier == identifier
            let matchesLabel = label != nil && object.accessibilityLabel == label
            if (matchesID || matchesLabel), !button || object.accessibilityTraits.contains(.button) { return object }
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

    private func fixture(_ program: String, target: OpenUIRenderTarget = .swiftui) throws -> Fixture {
        let host = try OpenUICatalogs.host(appID: "openui-preview-tests", capabilities: ["original-host-actions"])
        let identity = PresentationMessageIdentity(appID: host.appID, conversationID: UUID(), messageID: UUID())
        let profile = try ProfileResolver.resolve(host: host, conversationID: identity.conversationID,
            assignment: .init(conversationID: identity.conversationID, profile: host.defaultProfile))
        let state = MessageOpenUIStateStore(snapshot: .init(identity: identity, profile: profile))
        let part = MessageRichPart(id: "preview-part", identity: identity, streamOrder: 0,
            catalogVersions: profile.catalogs.map(\.reference),
            payload: .openUI(program: program, target: target), isComplete: true)
        return .init(part: part, state: state)
    }

    private func block(_ fixture: Fixture, configuration: OpenUIRendererConfiguration, recorder: Recorder) -> OpenUIBlock {
        OpenUIBlock(part: fixture.part, state: fixture.state, configuration: configuration) {
            recorder.production.append($0)
            return .null
        }
    }

    private func normalized(_ url: URL?) -> URL? { url?.resolvingSymlinksInPath().standardizedFileURL }

    private func imageTree(_ type: String, url: URL) -> PresentationValue {
        let image: [String: PresentationValue] = ["src": .string(url.absoluteString), "alt": .string("Original alt")]
        let props: [String: PresentationValue]
        switch type {
        case "ImageGallery": props = ["images": .array([.object(image)])]
        case "ListBlock":
            props = ["variant": .string("image"), "items": .array([
                .object(["id": .string("row"), "typeName": .string("ListItem"), "enabled": .bool(true),
                         "props": .object(["title": .string("Original row"), "image": .object(image)])])])]
        default: props = image
        }
        return .object(["id": .string("image-probe"), "typeName": .string(type),
                        "props": .object(props), "enabled": .bool(true)])
    }

    private func actRoot(in web: WKWebView, generation: Int) async throws {
        _ = try await web.callAsyncJavaScript("window.hanlinOpenUI.action('root/root', generation)",
            arguments: ["generation": generation], in: nil, contentWorld: .page)
    }

    private func rejects(_ message: [String: Any], in web: WKWebView) async -> Bool {
        do {
            _ = try await web.callAsyncJavaScript(
                "return await window.webkit.messageHandlers.hanlinOpenUI.postMessage(message)",
                arguments: ["message": message], in: nil, contentWorld: .page)
            return false
        } catch { return true }
    }

    private func readyWebView(in view: UIView) async throws -> WKWebView {
        try await eventually { findWebView(in: view) != nil }
        let web = try #require(findWebView(in: view))
        try await waitForGeneration(1, in: web)
        return web
    }

    private func waitForGeneration(_ generation: Int, in web: WKWebView) async throws {
        let clock = ContinuousClock(), deadline = ContinuousClock.now.advanced(by: .seconds(10))
        var ready = false
        while !ready, clock.now < deadline {
            do {
                ready = try await web.callAsyncJavaScript(
                    "if (!window.hanlinOpenUI) return false; await window.hanlinOpenUI.commit(generation, 0); return true",
                    arguments: ["generation": generation], in: nil, contentWorld: .page) as? Bool == true
            } catch { ready = false }
            if !ready { try await Task.sleep(for: .milliseconds(20)) }
        }
        try #require(ready, "The actual original WK runtime did not acknowledge the expected generation")
    }

    private func eventuallyJavaScript(in web: WKWebView, _ body: String) async throws {
        let clock = ContinuousClock(), deadline = ContinuousClock.now.advanced(by: .seconds(10))
        var observed = false
        while !observed, clock.now < deadline {
            observed = try await web.callAsyncJavaScript(body, arguments: [:], in: nil, contentWorld: .page) as? Bool == true
            if !observed { try await Task.sleep(for: .milliseconds(20)) }
        }
        try #require(observed, "The actual WK page did not observe the expected source update")
    }

    private func eventually(_ condition: @MainActor () -> Bool) async throws {
        let clock = ContinuousClock(), deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !condition(), clock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(condition(), "The actual mounted original renderer did not reach its expected state")
    }

    private func findWebView(in view: UIView) -> WKWebView? {
        if let web = view as? WKWebView { return web }
        for child in view.subviews {
            if let web = findWebView(in: child) { return web }
        }
        return nil
    }

    private func withHost<Content: View>(_ content: Content,
        operation: @MainActor (UIHostingController<Content>) async throws -> Void) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "The original native test host must supply a real scene")
        let previousKeyWindow = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: content)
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
        try await operation(host)
    }
}

/// Same Foundation URLProtocol observation seam as the original app tests.
/// This final subclass adds no mutable instance state. All shared request counts
/// are protected by Mutex; Foundation owns the inherited protocol/client state.
private final class OpenUIPreviewImageProtocol: URLProtocol, @unchecked Sendable {
    private struct Observation: Sendable {
        var count = 0
        let image: Data?
    }
    private static let requests = Mutex<[String: Observation]>([:])
    static func observe(_ url: URL) { requests.withLock { $0[url.absoluteString] = .init(image: nil) } }
    static func observe(_ url: URL, image: Data) { requests.withLock { $0[url.absoluteString] = .init(image: image) } }
    static func count(_ url: URL) -> Int { requests.withLock { $0[url.absoluteString]?.count ?? 0 } }
    static func remove(_ url: URL) { _ = requests.withLock { $0.removeValue(forKey: url.absoluteString) } }
    override class func canInit(with request: URLRequest) -> Bool {
        guard let url = request.url else { return false }
        return requests.withLock { $0[url.absoluteString] != nil }
    }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL)); return
        }
        let suppliedImage = Self.requests.withLock {
            $0[url.absoluteString, default: .init(image: nil)].count += 1
            return $0[url.absoluteString]?.image
        }
        guard let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                            headerFields: ["Content-Type": "image/png"]),
              let pixel = suppliedImage ?? Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jQmcAAAAASUVORK5CYII=") else {
            client?.urlProtocol(self, didFailWithError: URLError(.cannotDecodeContentData)); return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: pixel)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
#endif
