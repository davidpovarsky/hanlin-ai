#if canImport(SwiftUI) && canImport(UIKit) && canImport(WebKit)
import Darwin
import Foundation
import CryptoKit
import Network
import Security
import SwiftUI
import Synchronization
import Testing
import UIKit
import WebKit
import HanlinPresentationKit
@testable import HanlinChatUI
import SwiftStreamingMarkdown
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
                host.rootView.content = OpenUIBlock(part: fixture.part, state: fixture.state,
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
            host.rootView.content = block(fixture,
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
        let images = try await OpenUIPreviewImageServer.start()
        defer {
            #expect(images.stop(), "The fixture listener and request worker must actually close")
            #expect(images.failures.isEmpty, "The real loopback response must be delivered completely")
        }
        let liveURL = try images.observe("live.png")
        let previewURL = try images.observe("preview.png")
        try await withHost(NativeOpenUINode(value: imageTree(type, url: liveURL),
            runtime: OpenUIBridgeModel(), configuration: .bundled)) { _ in
            try await eventually { images.count(liveURL) > 0 }
        }
        let recorder = Recorder()
        try await withHost(NativeOpenUINode(value: imageTree(type, url: previewURL),
            runtime: OpenUIBridgeModel(), configuration: .init(policy: .localPreview))
            .onAppear { recorder.appeared = true }) { _ in
            try await eventually { recorder.appeared }
            try await Task.sleep(for: .milliseconds(300))
            #expect(images.count(previewURL) == 0)
        }
        // A real loopback request is mandatory. The shipping AsyncImage uses
        // its original URL-loading pipeline; no URLProtocol interception or
        // alternate loader can turn a missing live request into a passing result.
    }

    @Test func nativeGalleryPreviewReusesTheSelectedLoadedImageAndClosesLocally() async throws {
        let images = try await OpenUIPreviewImageServer.start()
        defer {
            #expect(images.stop(), "The fixture listener and request worker must actually close")
            #expect(images.failures.isEmpty, "The real loopback response must be delivered completely")
        }
        let firstImage = galleryPNG(.red), secondImage = galleryPNG(.blue)
        try #require(firstImage != secondImage, "The actual selected-image oracle requires distinct payloads")
        let firstURL = try images.observe("first.png", image: firstImage)
        let secondURL = try images.observe("second.png", image: secondImage)
        let firstAlt = "First actual image", secondAlt = "תמונה שנייה 🖼️"
        let fixture = try fixture(galleryProgram([(firstURL, firstAlt), (secondURL, secondAlt)]))
        let recorder = Recorder()
        try await withHost(block(fixture, configuration: .bundled, recorder: recorder)) { host in
            _ = try await readyWebView(in: host.view)
            _ = try await galleryButton(label: firstAlt, in: host.view)
            let second = try await galleryButton(label: secondAlt, in: host.view)
            let firstRequests = images.count(firstURL)
            let secondRequests = images.count(secondURL)
            try #require(firstRequests > 0 && secondRequests > 0,
                "Both original AsyncImage acquisitions must actually succeed before testing reuse")

            #expect(second.accessibilityActivate())
            try await expectGalleryPreview(secondAlt, in: host)
            try await expectGalleryPixels(.blue, in: host)
            #expect(images.count(firstURL) == firstRequests)
            #expect(images.count(secondURL) == secondRequests)
            try await closeGalleryPreview(in: host)
            let first = try await galleryButton(label: firstAlt, in: host.view)
            #expect(first.accessibilityActivate())
            try await expectGalleryPreview(firstAlt, in: host)
            try await expectGalleryPixels(.red, in: host)
            try await closeGalleryPreview(in: host)
            #expect(images.count(firstURL) == firstRequests)
            #expect(images.count(secondURL) == secondRequests,
                "Selecting and closing the sheet must reuse the already loaded image")
            #expect(recorder.production.isEmpty && recorder.preview.isEmpty,
                "Native expansion and close must never dispatch a Host action")
        }
    }

    @Test(arguments: ["source", "policy", "navigation"])
    func nativeGalleryPreviewRetiresOnOriginalSourcePolicyOrNavigationChange(_ change: String) async throws {
        let images = try await OpenUIPreviewImageServer.start()
        defer {
            #expect(images.stop(), "The fixture listener and request worker must actually close")
            #expect(images.failures.isEmpty, "The real loopback response must be delivered completely")
        }
        let oldURL = try images.observe("old.png")
        let nextURL = try images.observe("current.png")
        let oldAlt = "Original image", nextAlt = "Current source image"
        let fixture = try fixture(galleryProgram([(oldURL, oldAlt)])), recorder = Recorder()
        try await withHost(block(fixture, configuration: .bundled, recorder: recorder)) { host in
            let web = try await readyWebView(in: host.view)
            let originalButton = try await galleryButton(label: oldAlt, in: host.view)
            #expect(originalButton.accessibilityActivate())
            try await expectGalleryPreview(oldAlt, in: host)
            let acquired = images.count(oldURL)
            try #require(acquired > 0)

            if change == "navigation" {
                // Use the actual existing WK document/navigation path. No
                // delegate replacement or synthetic renderer lifecycle event.
                try #require(web.reload() != nil)
            } else if change == "policy" {
                host.rootView.content = block(fixture, configuration: .init(policy: .localPreview,
                    onPreviewAction: { recorder.preview.append($0) }), recorder: recorder)
            } else {
                let replacement = replacingProgram(in: fixture,
                    with: try galleryProgram([(nextURL, nextAlt)]))
                host.rootView.content = block(replacement, configuration: .bundled, recorder: recorder)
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
                #expect(images.count(oldURL) == acquired)
            } else {
                let currentAlt = change == "source" ? nextAlt : oldAlt
                let currentButton = try await galleryButton(label: currentAlt, in: host.view)
                #expect(currentButton.accessibilityActivate())
                try await expectGalleryPreview(currentAlt, in: host)
                try await closeGalleryPreview(in: host)
                if change == "source" {
                    #expect(images.count(nextURL) > 0)
                    #expect(images.count(oldURL) == acquired)
                }
            }
            #expect(recorder.production.isEmpty && recorder.preview.isEmpty)
        }
    }

    @Test func nativeGalleryPreviewRetiresWhenItsRealParentIsRemoved() async throws {
        let images = try await OpenUIPreviewImageServer.start()
        defer {
            #expect(images.stop(), "The fixture listener and request worker must actually close")
            #expect(images.failures.isEmpty, "The real loopback response must be delivered completely")
        }
        let url = try images.observe("parent.png")
        let alt = "Retained native image control"
        let fixture = try fixture(galleryProgram([(url, alt)])), recorder = Recorder()
        let content = block(fixture, configuration: .bundled, recorder: recorder)
        try await withHost(GalleryParent(block: content)) { host in
            _ = try await readyWebView(in: host.view)
            let originalButton = try await galleryButton(label: alt, in: host.view)
            #expect(originalButton.accessibilityActivate())
            try await expectGalleryPreview(alt, in: host)
            let acquired = images.count(url)
            try #require(acquired > 0)
            host.rootView.content = GalleryParent(block: nil)
            host.view.layoutIfNeeded()
            try await eventually {
                host.presentedViewController == nil && findWebView(in: host.view) == nil
            }
            // Public native-control retirement witness. UIKit may decline to
            // deliver this retired AX action; it is not a private callback probe.
            _ = originalButton.accessibilityActivate()
            try await Task.sleep(for: .milliseconds(300))
            #expect(host.presentedViewController == nil)
            #expect(images.count(url) == acquired)
            host.rootView.content = GalleryParent(block: block(fixture, configuration: .bundled, recorder: recorder))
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
        in host: UIHostingController<Content>, inlineImageIdentifier: String? = nil) async throws {
        let imageRoot: UIView
        if inlineImageIdentifier != nil {
            imageRoot = host.view
        } else {
            let sheet = try #require(host.presentedViewController)
            try await eventually { !sheet.isBeingPresented && !sheet.isBeingDismissed && sheet.transitionCoordinator == nil }
            imageRoot = sheet.view
        }
        let window = try #require(imageRoot.window)
        try #require(window === host.view.window && window.isKeyWindow && !window.isHidden && window.alpha > 0)
        let scene = try #require(window.windowScene)
        try #require(scene.activationState == .foregroundActive,
            "Pixel evidence requires the actual original foreground native window")
        let image = try #require(findGalleryElement(identifier: inlineImageIdentifier ?? "openui-native-gallery-preview-image", in: imageRoot))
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

    private func accessibilityIdentifier(of object: NSObject) -> String? {
        if let identifier = (object as? any UIAccessibilityIdentification)?.accessibilityIdentifier {
            return identifier
        }
        let getter = #selector(getter: UIAccessibilityIdentification.accessibilityIdentifier)
        if object.responds(to: getter),
           let identifier = object.perform(getter)?.takeUnretainedValue() as? String {
            return identifier
        }
        guard object.responds(to: NSSelectorFromString("accessibilityIdentifierBlock")) else { return nil }
        return object.accessibilityIdentifierBlock?()
    }

    /// Original App native-fixture public AX traversal, with cycle protection.
    /// This activates the shipping SwiftUI control rather than a test callback.
    private func findGalleryElement(identifier: String? = nil, label: String? = nil,
                                    button: Bool = false, in view: UIView) -> NSObject? {
        // Retain each AX object while its ObjectIdentifier remains in the visited map.
        var visited: [ObjectIdentifier: NSObject] = [:]
        func find(_ object: NSObject) -> NSObject? {
            let identity = ObjectIdentifier(object)
            guard visited[identity] == nil else { return nil }
            visited[identity] = object
            let matchesID = identifier != nil &&
                accessibilityIdentifier(of: object) == identifier
            let matchesLabel = label != nil && object.accessibilityLabel == label
            if (matchesID || matchesLabel), !button || object.accessibilityTraits.contains(.button) { return object }
            let accessibilityChildren = object.accessibilityElements
                ?? (object.responds(to: NSSelectorFromString("accessibilityElementsBlock"))
                    ? object.accessibilityElementsBlock?() : nil) ?? []
            let automationChildren = object.automationElements
                ?? (object.responds(to: NSSelectorFromString("automationElementsBlock"))
                    ? object.automationElementsBlock?() : nil) ?? []
            for child in accessibilityChildren + automationChildren {
                if let child = child as? NSObject, let found = find(child) { return found }
            }
            let count = object.accessibilityElementCount()
            if count != NSNotFound, count > 0 {
                for index in 0..<count {
                    if let child = object.accessibilityElement(at: index) as? NSObject,
                       let found = find(child) { return found }
                }
            }
            if let view = object as? UIView {
                for child in view.subviews { if let found = find(child) { return found } }
            }
            return nil
        }
        return find(view)
    }

    // Original live media-boundary regression cases. The renderer, interpreter,
    // controller, input ACK and network acquisition paths are the shipping ones.
    @Test(arguments: ["Image", "ImageBlock", "ImageGallery", "ListBlock"])
    func bundledLiveNativeImagesDoNotAcquireUnlistedURLs(_ type: String) async throws {
        let images = try await OpenUIPreviewImageServer.start()
        defer {
            #expect(images.stop())
            #expect(images.failures.isEmpty)
        }
        let liveURL = try images.observe("positive.png"), deniedURL = try images.observe("denied.png")
        try await withHost(NativeOpenUINode(value: imageTree(type, url: liveURL),
            runtime: OpenUIBridgeModel(), configuration: .bundled)) { _ in
            try await eventually { images.count(liveURL) > 0 }
        }
        let baseline = images.connections, recorder = Recorder()
        // Reviewed Main has no legacy image-resolver callback. Its restricted
        // default has only an empty exact-value image map, never a URL resolver.
        let configuration = OpenUIRendererConfiguration(mediaPolicy: .bundledOnly)
        #expect(configuration.bundledImages.isEmpty)
        #expect(configuration.policy == .live)
        try await withHost(NativeOpenUINode(value: imageTree(type, url: deniedURL),
            runtime: OpenUIBridgeModel(), configuration: configuration)
            .onAppear { recorder.appeared = true }) { _ in
            try await eventually { recorder.appeared }
            try await Task.sleep(for: .milliseconds(300))
            #expect(images.count(deniedURL) == 0 && images.connections == baseline)
        }
    }

    @MainActor private final class MediaDocumentOutput {
        var document: HanlinRichDocument
        var changes = 0
        var actions = 0
        init(_ document: HanlinRichDocument) { self.document = document }
    }

    @Test(arguments: [false, true])
    func bundledOriginalDocumentAndEditorKeepNativeInputACK(_ useEditor: Bool) async throws {
        let images = try await OpenUIPreviewImageServer.start()
        defer { #expect(images.stop()); #expect(images.failures.isEmpty) }
        let deniedURL = try images.observe("document.png")
        let fence = String(repeating: "\u{60}", count: 3)
        let input = """
        $draft = "Initial"
        root = Input("documentDraft", "Draft", "text", null, $draft)
        """
        let source = fence + "openui-lang renderTarget=swiftui\n" + input + "\n" + fence + "\n\n" +
            fence + "openui-lang renderTarget=swiftui\n" +
            (try galleryProgram([(deniedURL, "Denied automatic media")])) + "\n" + fence
        let document = try OpenUICatalogs.richDocument(appID: "original-media-policy-tests",
            containerID: UUID(), documentID: UUID(), source: source, plainText: "Original input and media")
        let controller = HanlinRichDocumentController(), output = MediaDocumentOutput(document)
        let configuration = OpenUIRendererConfiguration(mediaPolicy: .bundledOnly)
        let perform: @MainActor (PresentationAction) async throws -> PresentationValue = { _ in
            output.actions += 1
            Issue.record("Input commit must not perform a host action")
            return .null
        }
        let content: AnyView
        if useEditor {
            content = AnyView(HanlinRichDocumentEditor(
                document: Binding(get: { output.document }, set: { output.document = $0; output.changes += 1 }),
                controller: controller, configuration: configuration, perform: perform))
        } else {
            content = AnyView(HanlinRichDocumentView(document: document, controller: controller,
                configuration: configuration, onChange: { output.document = $0; output.changes += 1 },
                perform: perform))
        }
        try await withHost(content) { host in
            try await eventually { mediaWebViews(in: host.view).count == 2 && mediaTextField(in: host.view) != nil }
            for web in mediaWebViews(in: host.view) {
                try await waitForGeneration(1, in: web)
                #expect(web.url?.lastPathComponent == "index-bundled-media.html")
            }
            let field = try #require(mediaTextField(in: host.view))
            try #require(field.becomeFirstResponder())
            field.selectAll(nil)
            let text = "Original live input שלום"
            field.setMarkedText(text, selectedRange: NSRange(location: (text as NSString).length, length: 0))
            try #require(field.isFirstResponder && field.markedTextRange != nil && field.text == text)
            try await controller.commitPendingChanges()
            #expect(output.document.snapshot.values["$draft"] == .string(text))
            #expect(!field.isFirstResponder && field.markedTextRange == nil)
            #expect(output.changes > 0 && output.actions == 0 && !controller.hasPendingChanges)
            try recordMediaSurface(useEditor ? "original-editor-input" : "original-view-input", in: host.view)
            try await Task.sleep(for: .milliseconds(300))
            #expect(images.count(deniedURL) == 0 && images.connections == 0)
        }
    }

    @Test func bundledReactPageLoadsRealBundledMediaAndRejectsRemoteAndForeignFilesAcrossRefresh() async throws {
        let images = try await OpenUIPreviewImageServer.start()
        defer { #expect(images.stop()); #expect(images.failures.isEmpty) }
        let positiveURL = try images.observe("positive.png")
        try await withHost(NativeOpenUINode(value: imageTree("Image", url: positiveURL),
            runtime: OpenUIBridgeModel(), configuration: .bundled)) { _ in
            try await eventually { images.count(positiveURL) > 0 }
        }
        let baseline = images.connections
        let httpProbe = try images.observe("denied-tls.png")
        var remote = try #require(URLComponents(url: httpProbe, resolvingAgainstBaseURL: false))
        remote.scheme = "https"
        let deniedURL = try #require(remote.url)
        let directory = try #require(OpenUICatalogs.resourceDirectory)
        let bundled = directory.appending(path: "image-placeholder.svg")
        try #require(try Data(contentsOf: bundled).count > 0, "The positive asset must exist in the original shipped bundle")
        let temporary = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temporary) }
        let foreignFile = temporary.appending(path: "foreign.svg")
        try Data("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"72\" height=\"72\"><rect width=\"72\" height=\"72\" fill=\"red\"/></svg>".utf8).write(to: foreignFile)
        let fixture = try fixture("""
        $photo = "image-placeholder.svg"
        root = ImageGallery([{src: $photo, alt: "Original bundled image"}])
        """, target: .react)
        let recorder = Recorder()
        try await withHost(block(fixture, configuration: .init(mediaPolicy: .bundledOnly), recorder: recorder)) { host in
            let web = try await readyWebView(in: host.view)
            #expect(web.url?.lastPathComponent == "index-bundled-media.html")
            try await eventuallyJavaScript(in: web, """
                const image = document.querySelector('img[src="image-placeholder.svg"]');
                return image && image.complete && image.naturalWidth === 32;
                """)
            try recordMediaSurface("original-react-bundled-image", in: host.view)
            _ = try await web.callAsyncJavaScript("""
                window.__mediaViolations = [];
                document.addEventListener('securitypolicyviolation', e => {
                    window.__mediaViolations.push({directive:e.effectiveDirective, uri:e.blockedURI});
                });
                """, arguments: [:], in: nil, contentWorld: .page)
            fixture.state.set(.string(deniedURL.absoluteString), for: "$photo")
            try await eventuallyJavaScript(in: web, """
                return window.__mediaViolations.some(v =>
                    v.directive === 'img-src' && v.uri.startsWith('https://localhost:'));
                """)
            #expect(images.connections == baseline,
                "Even a failed TLS acquisition is forbidden; count actual accepted sockets, not only valid HTTP requests")
            fixture.state.set(.string(foreignFile.absoluteString), for: "$photo")
            try await eventuallyJavaScript(in: web, """
                const image = Array.from(document.images).find(i => i.getAttribute('src') === \(String(reflecting: foreignFile.absoluteString)));
                return image && image.complete && image.naturalWidth === 0;
                """)
            fixture.state.set(.string("image-placeholder.svg"), for: "$photo")
            try await eventuallyJavaScript(in: web, """
                const image = document.querySelector('img[src="image-placeholder.svg"]');
                return image && image.complete && image.naturalWidth === 32;
                """)
            // The original Refresh button must retain the restricted entry point.
            let delegate = try #require(web.navigationDelegate)
            delegate.webViewWebContentProcessDidTerminate?(web)
            try await eventually {
                findGalleryElement(identifier: "hanlin-openui-document-refresh", button: true, in: host.view) != nil
            }
            let refresh = try #require(findGalleryElement(identifier: "hanlin-openui-document-refresh", button: true, in: host.view))
            try #require(refresh.accessibilityActivate())
            try await eventuallyJavaScript(in: web, """
                const image = document.querySelector('img[src="image-placeholder.svg"]');
                return location.pathname.endsWith('/index-bundled-media.html') &&
                    image && image.complete && image.naturalWidth === 32;
                """)
            _ = web.loadFileURL(directory.appending(path: "index.html"), allowingReadAccessTo: directory)
            try await Task.sleep(for: .milliseconds(300))
            #expect(web.url?.lastPathComponent == "index-bundled-media.html",
                "A file navigation may not downgrade the original media policy")
            #expect(images.connections == baseline && recorder.production.isEmpty)
        }
    }

    @Test func bundledNativeImageUsesOnlyExplicitTrustedValue() async throws {
        let trusted = try #require(UIImage(data: galleryPNG(.blue)))
        let key = try #require(URL(string: "asset://trusted"))
        let recorder = Recorder()
        let configuration = OpenUIRendererConfiguration(mediaPolicy: .bundledOnly,
            bundledImages: [key.absoluteString: Image(uiImage: trusted)])
        try await withHost(NativeOpenUINode(value: imageTree("Image", url: key),
            runtime: OpenUIBridgeModel(), configuration: configuration)
            .onAppear { recorder.appeared = true }) { host in
            try await eventually { recorder.appeared }
            let rendered = try #require(findGalleryElement(identifier: "hanlin-editorial-photo", in: host.view))
            #expect(rendered.accessibilityTraits.contains(.image))
        }
        // A URL-shaped key confers no file permission when absent from the exact map.
        let denied = URL(fileURLWithPath: "/private/unlisted-native-image.png")
        try await withHost(NativeOpenUINode(value: imageTree("Image", url: denied),
            runtime: OpenUIBridgeModel(), configuration: configuration)) { host in
            try await Task.sleep(for: .milliseconds(150))
            #expect(findGalleryElement(identifier: "hanlin-editorial-photo", in: host.view) == nil)
        }
    }


    // Main's image, depth and fullscreen paths all use the same bounded media
    // policy. These native cases reuse the existing host, pixels and listener.
    // Zero connections alone do not prove successful TLS/image loading. The
    // original positive acquisition and pixel assertions remain unchanged.
    @Test(arguments: ["plain-image", "editorial-image", "parallax", "layered", "inspector"])
    func bundledNativeAcquisitionSitesUseExactValuesWithoutLegacyResolution(_ site: String) async throws {
        let images = try await OpenUIPreviewImageServer.start()
        defer {
            #expect(images.stop(), "The original listener and request worker must close")
            #expect(images.failures.isEmpty)
        }
        let trusted = try #require(URL(string: "asset://trusted/" + site))
        let httpProbe = try images.observe("unlisted-" + site + ".png")
        var remote = try #require(URLComponents(url: httpProbe, resolvingAgainstBaseURL: false))
        remote.scheme = "https"
        let denied = try #require(remote.url)
        let red = Image(uiImage: try #require(UIImage(data: galleryPNG(.red))))
        let blue = Image(uiImage: try #require(UIImage(data: galleryPNG(.blue))))
        let runtime = OpenUIBridgeModel()
        var legacyRequests: [String] = []
        let resolver: (String) -> Image? = { value in
            legacyRequests.append(value)
            return value == trusted.absoluteString ? red : nil
        }
        func content(_ url: URL, listed: Bool, retained: Image?) -> AnyView {
            let exact: [String: Image] = listed ? [trusted.absoluteString: blue] : [:]
            let configuration = OpenUIRendererConfiguration(
                editorialStyle: site == "editorial-image", bundledPreviewImage: resolver,
                mediaPolicy: .bundledOnly, bundledImages: exact)
            if site == "inspector" {
                let request = HanlinPhotoInspectionRequest(entries: [
                    .init(id: "first", url: url.absoluteString, alt: "Original alt", loaded: retained),
                ], initialID: "first")
                return AnyView(HanlinPhotoInspection(request: request, configuration: configuration, close: {}))
            }
            return AnyView(NativeOpenUINode(value: mediaPolicyTree(site, url: url),
                runtime: runtime, configuration: configuration))
        }

        try await withHost(content(trusted, listed: true, retained: red)) { host in
            if site == "parallax" || site == "layered" {
                let button = try await mediaPolicyPhotoButton(site, in: host.view)
                #expect(button.accessibilityActivate())
                try await expectGalleryPreview("Original alt", in: host)
                try await expectGalleryPixels(.blue, in: host)
                try await closeGalleryPreview(in: host)
            } else if site == "inspector" {
                try await eventually {
                    findGalleryElement(identifier: "hanlin-photo-zoom-surface", in: host.view) != nil
                }
                try await expectGalleryPixels(.blue, in: host,
                    inlineImageIdentifier: "openui-native-gallery-preview-image")
            } else {
                try await eventually {
                    findGalleryElement(identifier: "hanlin-editorial-photo", in: host.view) != nil
                }
                let photo = try #require(findGalleryElement(identifier: "hanlin-editorial-photo", in: host.view))
                #expect(photo.accessibilityTraits.contains(.image))
                #expect(!photo.accessibilityTraits.contains(.button),
                    "The original restricted Image branch is noninteractive")
                try await expectGalleryPixels(.blue, in: host, inlineImageIdentifier: "hanlin-editorial-photo")
                #expect(host.presentedViewController == nil)
            }
            #expect(legacyRequests.isEmpty,
                "Exact bounded images must win without calling the legacy resolver")

            // Removing the exact dictionary entry must also reject any retained
            // image in the original inspection request and any legacy resolver.
            host.rootView.content = content(trusted, listed: false, retained: red)
            host.view.layoutIfNeeded()
            try await eventually { mediaPolicyFallbackIsVisible(site, in: host.view) }
            #expect(legacyRequests.isEmpty)

            // This HTTPS URL reaches the normal admitted native URL branches
            // when media is inherited. The existing listener counts accepts
            // before parsing, so forbidden TLS connection attempts are visible.
            let baseline = images.connections
            host.rootView.content = content(denied, listed: false, retained: nil)
            host.view.layoutIfNeeded()
            try await eventually { mediaPolicyFallbackIsVisible(site, in: host.view) }
            try await Task.sleep(for: .milliseconds(300))
            #expect(images.connections == baseline && images.count(denied) == 0,
                "No accepted HTTPS connection is allowed for unlisted bounded media")
            #expect(legacyRequests.isEmpty)
            #expect(host.presentedViewController == nil)
        }
    }

    @Test func existingInspectorRechecksMediaPolicyBeforeItsRetainedLoadedPixels() async throws {
        let key = try #require(URL(string: "asset://retained-inspector"))
        let red = Image(uiImage: try #require(UIImage(data: galleryPNG(.red))))
        let blue = Image(uiImage: try #require(UIImage(data: galleryPNG(.blue))))
        let request = HanlinPhotoInspectionRequest(entries: [
            .init(id: "first", url: key.absoluteString, alt: "Original alt", loaded: red),
        ], initialID: "first")
        var legacyRequests: [String] = []
        let resolver: (String) -> Image? = { value in legacyRequests.append(value); return red }
        func configuration(_ policy: OpenUIMediaPolicy, listed: Bool) -> OpenUIRendererConfiguration {
            .init(bundledPreviewImage: resolver, mediaPolicy: policy,
                  bundledImages: listed ? [key.absoluteString: blue] : [:])
        }
        try await withHost(HanlinPhotoInspection(request: request,
            configuration: configuration(.inherited, listed: true), close: {})) { host in
            try await eventually {
                findGalleryElement(identifier: "hanlin-photo-zoom-surface", in: host.view) != nil
            }
            try await expectGalleryPixels(.red, in: host,
                inlineImageIdentifier: "openui-native-gallery-preview-image")

            // Preserve the same actual request and viewer. Only media policy
            // changes; the pre-existing loaded red pixels are no longer authority.
            host.rootView.content = HanlinPhotoInspection(request: request,
                configuration: configuration(.bundledOnly, listed: true), close: {})
            host.view.layoutIfNeeded()
            try await expectGalleryPixels(.blue, in: host,
                inlineImageIdentifier: "openui-native-gallery-preview-image")
            #expect(legacyRequests.isEmpty)

            host.rootView.content = HanlinPhotoInspection(request: request,
                configuration: configuration(.bundledOnly, listed: false), close: {})
            host.view.layoutIfNeeded()
            try await eventually { mediaPolicyFallbackIsVisible("inspector", in: host.view) }
            #expect(legacyRequests.isEmpty)
        }
    }

    @Test(arguments: ["Image", "ImageGallery", "parallax", "layered"])
    func changingOnlyMediaPolicyRetiresTheActualOriginalPhotoSheet(_ kind: String) async throws {
        let key = try #require(URL(string: "https://example.invalid/original-trusted-photo.png"))
        let red = Image(uiImage: try #require(UIImage(data: galleryPNG(.red))))
        let blue = Image(uiImage: try #require(UIImage(data: galleryPNG(.blue))))
        let recorder = Recorder(), runtime = OpenUIBridgeModel()
        var legacyRequests: [String] = []
        let resolver: (String) -> Image? = { value in
            legacyRequests.append(value)
            return value == key.absoluteString ? red : nil
        }
        let original: Fixture?
        if kind == "Image" {
            // Existing direct-native fixture route for the original Image node.
            original = nil
        } else if kind == "ImageGallery" {
            original = try fixture(galleryProgram([(key, "Original alt")]))
        } else {
            let supplied = [["id": "first", "src": key.absoluteString, "alt": "Original alt"]]
            let photos = String(decoding: try JSONSerialization.data(withJSONObject: supplied,
                options: [.sortedKeys]), as: UTF8.self)
            let style = String(decoding: try JSONSerialization.data(withJSONObject: kind,
                options: [.fragmentsAllowed]), as: UTF8.self)
            original = try fixture("root = MotionParallaxPhotos(" + photos + ",220," + style + ")", motionV2: true)
        }
        func content(_ restricted: Bool) -> AnyView {
            let configuration = OpenUIRendererConfiguration(policy: .localPreview,
                onPreviewAction: { recorder.preview.append($0) },
                bundledPreviewImage: resolver,
                mediaPolicy: restricted ? .bundledOnly : .inherited,
                bundledImages: restricted ? [key.absoluteString: blue] : [:])
            if let original {
                return AnyView(block(original, configuration: configuration, recorder: recorder))
            }
            return AnyView(NativeOpenUINode(value: imageTree("Image", url: key),
                runtime: runtime, configuration: configuration))
        }

        try await withHost(content(false)) { host in
            let initial = try await mediaPolicyPhotoButton(kind, in: host.view)
            #expect(initial.accessibilityActivate())
            try await expectGalleryPreview("Original alt", in: host)
            try await expectGalleryPixels(.red, in: host)
            try #require(!legacyRequests.isEmpty,
                "The initial inherited pixels must come from the real trusted host resolver")
            let oldRequests = legacyRequests
            let oldValues = original?.state.values

            // Renderer policy, source, state owner and native host are unchanged.
            // The media-policy transition must retire the existing sheet itself.
            host.rootView.content = content(true)
            host.view.layoutIfNeeded()
            try await eventually { host.presentedViewController == nil }
            if kind == "parallax" || kind == "layered" {
                // This is the newly acquired CURRENT control. A retained AX
                // object could be recycled and is not a stale-source oracle.
                let current = try await mediaPolicyPhotoButton(kind, in: host.view)
                #expect(current.accessibilityActivate())
                try await expectGalleryPreview("Original alt", in: host)
                try await expectGalleryPixels(.blue, in: host)
                try await closeGalleryPreview(in: host)
            } else {
                try await eventually {
                    findGalleryElement(identifier: "hanlin-editorial-photo", in: host.view)?
                        .accessibilityTraits.contains(.image) == true
                }
                #expect(findGalleryElement(label: "Original alt", button: true, in: host.view) == nil)
                try await expectGalleryPixels(.blue, in: host, inlineImageIdentifier: "hanlin-editorial-photo")
            }
            #expect(legacyRequests == oldRequests,
                "The restricted replacement and its current inspection must not resolve legacy images")
            if let original { #expect(original.state.values == oldValues) }
            #expect(host.presentedViewController == nil)
            #expect(recorder.production.isEmpty && recorder.preview.isEmpty,
                "Local image inspection must not dispatch a Host action")
        }
    }

    private func mediaPolicyTree(_ site: String, url: URL) -> PresentationValue {
        if site != "parallax" && site != "layered" { return imageTree("Image", url: url) }
        return .object([
            "id": .string("media-policy-depth"), "typeName": .string("MotionParallaxPhotos"),
            "enabled": .bool(true),
            "props": .object([
                "items": .array([.object(["id": .string("first"), "src": .string(url.absoluteString),
                                          "alt": .string("Original alt")])]),
                "height": .number(220), "style": .string(site),
            ]),
        ])
    }

    private func mediaPolicyFallbackIsVisible(_ site: String, in view: UIView) -> Bool {
        guard findGalleryElement(label: "Original alt", in: view) != nil else { return false }
        if site == "inspector" {
            return findGalleryElement(identifier: "hanlin-photo-zoom-surface", in: view) == nil
        }
        if site == "parallax" || site == "layered" {
            return findGalleryElement(identifier: "hanlin-depth-photo-first", button: true, in: view) == nil
        }
        return findGalleryElement(identifier: "hanlin-editorial-photo", in: view) == nil
    }

    private func mediaPolicyPhotoButton(_ kind: String, in view: UIView) async throws -> NSObject {
        if kind != "parallax" && kind != "layered" { return try await galleryButton(label: "Original alt", in: view) }
        try await eventually {
            guard let button = findGalleryElement(identifier: "hanlin-depth-photo-first", button: true, in: view)
                else { return false }
            return !button.accessibilityTraits.contains(.notEnabled)
        }
        return try #require(findGalleryElement(identifier: "hanlin-depth-photo-first", button: true, in: view))
    }

    @Test func bundledMediaCannotUseCustomRuntimeAssetsOrNativeMappings() {
        let foreign = OpenUIRendererConfiguration(resourceDirectory: URL(fileURLWithPath: "/tmp/unapproved-openui"),
            mediaPolicy: .bundledOnly)
        #expect(!foreign.supports(.swiftui) && !foreign.supports(.react))
        let custom = OpenUIRendererConfiguration(nativeComponent: { _, _ in AnyView(Text("Unapproved mapping")) },
            mediaPolicy: .bundledOnly)
        #expect(!custom.supports(.swiftui) && !custom.supports(.react))
        let original = OpenUIRendererConfiguration(mediaPolicy: .bundledOnly)
        #expect(original.supports(.swiftui) && original.supports(.react) && original.policy == .live)
    }

    @Test func restrictedMarkdownRetainsOriginalBundledResolversButRemovesRemoteGrants() {
        let requested = ImageConfig(enabled: true,
            allowedImageTypes: [.remote(allowedDomains: []), .assetCatalog, .bundledResource],
            fullscreenViewerEnabled: false)
        #expect(HanlinMarkdownView.permittedImageConfiguration(requested, policy: .inherited) == requested)
        let bounded = HanlinMarkdownView.permittedImageConfiguration(requested, policy: .bundledOnly)
        #expect(bounded.enabled && !bounded.fullscreenViewerEnabled)
        #expect(bounded.allowedImageTypes == [.assetCatalog, .bundledResource])
        #expect(HanlinMarkdownView.permittedImageConfiguration(.disabled, policy: .bundledOnly) == .disabled)
    }

    private func recordMediaSurface(_ name: String, in view: UIView) throws {
        let window = try #require(view.window)
        try #require(window.isKeyWindow && !window.isHidden && window.alpha > 0)
        try #require(window.windowScene?.activationState == .foregroundActive)
        try #require(window.bounds.width > 0 && window.bounds.height > 0)
        var complete = false
        let data = UIGraphicsImageRenderer(bounds: window.bounds).pngData { _ in
            complete = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        try #require(complete, "Native evidence requires the actual mounted original surface")
        let directory = FileManager.default.temporaryDirectory.appending(path: "HanlinMediaPolicyEvidence", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appending(path: name + ".png")
        try data.write(to: file, options: .atomic)
        print("HANLIN_MEDIA_POLICY_SCREENSHOT " + file.lastPathComponent)
    }

    private func mediaWebViews(in view: UIView) -> [WKWebView] {
        if let web = view as? WKWebView { return [web] }
        return view.subviews.flatMap { mediaWebViews(in: $0) }
    }

    private func mediaTextField(in view: UIView) -> UITextField? {
        if let field = view as? UITextField { return field }
        for child in view.subviews { if let field = mediaTextField(in: child) { return field } }
        return nil
    }

    private func fixture(_ program: String, target: OpenUIRenderTarget = .swiftui,
                         motionV2: Bool = false) throws -> Fixture {
        let host = try OpenUICatalogs.host(appID: "openui-preview-tests",
            capabilities: ["original-host-actions"], motionV2: motionV2)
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

    private func waitForGeneration(_ generation: Int, in web: WKWebView,
        fileID: String = #fileID, line: Int = #line, function: String = #function) async throws {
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
        if !ready {
            await recordOriginalJavaScriptFailure(in: web,
                predicate: "Expected original generation \(generation) acknowledgement",
                caller: "\(fileID):\(line) \(function)")
        }
        try #require(ready, "The actual original WK runtime did not acknowledge generation \(generation); caller \(fileID):\(line) \(function)")
    }

    private func eventuallyJavaScript(in web: WKWebView, _ body: String,
        fileID: String = #fileID, line: Int = #line, function: String = #function) async throws {
        let clock = ContinuousClock(), deadline = ContinuousClock.now.advanced(by: .seconds(10))
        var observed = false
        while !observed, clock.now < deadline {
            observed = try await web.callAsyncJavaScript(body, arguments: [:], in: nil, contentWorld: .page) as? Bool == true
            if !observed { try await Task.sleep(for: .milliseconds(20)) }
        }
        if !observed {
            await recordOriginalJavaScriptFailure(in: web, predicate: body,
                caller: "\(fileID):\(line) \(function)")
        }
        try #require(observed, "The actual WK page did not observe the expected source update; caller \(fileID):\(line) \(function)")
    }

    /// Read-only failure evidence from the exact WK page under test. It does
    /// not replay an update, change a predicate or extend a passing deadline.
    private func recordOriginalJavaScriptFailure(in web: WKWebView,
        predicate: String, caller: String) async {
        do {
            let value = try await web.callAsyncJavaScript("""
                return JSON.stringify({
                    caller, predicate,
                    location: {protocol: location.protocol, pathname: location.pathname},
                    readyState: document.readyState,
                    runtimePresent: !!window.hanlinOpenUI,
                    mediaViolations: Array.isArray(window.__mediaViolations)
                        ? window.__mediaViolations.slice(0, 64) : null,
                    images: Array.from(document.images).slice(0, 32).map(image => ({
                        source: image.getAttribute('src'),
                        currentSource: image.currentSrc,
                        complete: image.complete,
                        naturalWidth: image.naturalWidth,
                        naturalHeight: image.naturalHeight,
                        bounds: {x: image.getBoundingClientRect().x,
                            y: image.getBoundingClientRect().y,
                            width: image.getBoundingClientRect().width,
                            height: image.getBoundingClientRect().height}
                    })),
                    rootChildCount: document.getElementById('root')?.childElementCount ?? null
                });
                """, arguments: ["caller": caller, "predicate": predicate],
                in: nil, contentWorld: .page)
            if let json = value as? String {
                Attachment.record(Array(json.utf8), named: "openui-original-failed-javascript.json")
            }
        } catch {
            let message = "Failure evidence unavailable at \(caller): \(String(reflecting: error))"
            Attachment.record(Array(message.utf8), named: "openui-original-failed-javascript.txt")
        }
    }

    private func eventually(fileID: String = #fileID, line: Int = #line,
        function: String = #function, _ condition: @MainActor () -> Bool) async throws {
        let clock = ContinuousClock(), deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !condition(), clock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(condition(), "The actual mounted original renderer did not reach its expected state; caller \(fileID):\(line) \(function)")
    }

    private func findWebView(in view: UIView) -> WKWebView? {
        if let web = view as? WKWebView { return web }
        for child in view.subviews {
            if let web = findWebView(in: child) { return web }
        }
        return nil
    }

    /// Keep the public accessibility environment active for the original
    /// mounted content and each of the original root-view replacements.
    private struct OriginalAccessibilityHost<Content: View>: View {
        var content: Content
        var body: some View {
            content.environment(\.accessibilityEnabled, true)
        }
    }

    private func withHost<Content: View>(_ content: Content,
        operation: @MainActor (UIHostingController<OriginalAccessibilityHost<Content>>) async throws -> Void) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "The original native test host must supply a real scene")
        let previousKeyWindow = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: OriginalAccessibilityHost(content: content))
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
        do {
            try await operation(host)
        } catch {
            recordOriginalFailure(in: window, host: host, error: error)
            throw error
        }
    }

    /// Failure-only evidence from the same actual native window. It never
    /// supplies a result, control, pixel or replacement condition to a test.
    private func recordOriginalFailure<Content: View>(in window: UIWindow,
        host: UIHostingController<Content>, error: any Error) {
        var nodes: [[String: Any]] = []
        // Retain each AX object while its ObjectIdentifier remains in the visited map.
        var visited: [ObjectIdentifier: NSObject] = [:]
        var limited = false
        func visit(_ object: NSObject, depth: Int, relation: String) {
            guard depth <= 16, nodes.count < 512 else { limited = true; return }
            let identity = ObjectIdentifier(object)
            guard visited[identity] == nil else { return }
            visited[identity] = object
            var node: [String: Any] = [
                "class": String(reflecting: type(of: object)),
                "depth": depth, "relation": relation,
                "isAccessibilityElement": object.isAccessibilityElement,
                "traits": object.accessibilityTraits.rawValue,
                "accessibilityFrame": NSCoder.string(for: object.accessibilityFrame),
                "label": String((object.accessibilityLabel ?? "").prefix(1024))
            ]
            let identifierGetter = #selector(getter: UIAccessibilityIdentification.accessibilityIdentifier)
            node["identifier"] = accessibilityIdentifier(of: object) ?? ""
            node["identifierProtocolConformance"] = object is any UIAccessibilityIdentification
            node["identifierGetterAvailable"] = object.responds(to: identifierGetter)
            node["identifierBlockAvailable"] = object.responds(to: NSSelectorFromString("accessibilityIdentifierBlock"))
                && object.accessibilityIdentifierBlock != nil
            node["accessibilityElementsBlockAvailable"] = object.responds(to: NSSelectorFromString("accessibilityElementsBlock"))
                && object.accessibilityElementsBlock != nil
            node["automationElementsBlockAvailable"] = object.responds(to: NSSelectorFromString("automationElementsBlock"))
                && object.automationElementsBlock != nil
            if let view = object as? UIView {
                node["frame"] = NSCoder.string(for: view.frame)
                node["bounds"] = NSCoder.string(for: view.bounds)
                node["hidden"] = view.isHidden
                node["alpha"] = view.alpha
                node["inOriginalWindow"] = view.window === window
            }
            if let web = object as? WKWebView {
                node["webPath"] = web.url?.lastPathComponent ?? ""
                node["webIsLoading"] = web.isLoading
                node["webEstimatedProgress"] = web.estimatedProgress
            }
            let nodeIndex = nodes.count
            nodes.append(node)
            let accessibilityGetterChildren = object.accessibilityElements
            let automationGetterChildren = object.automationElements
            let accessibilityElements = accessibilityGetterChildren
                ?? (object.responds(to: NSSelectorFromString("accessibilityElementsBlock"))
                    ? object.accessibilityElementsBlock?() : nil) ?? []
            let automationElements = automationGetterChildren
                ?? (object.responds(to: NSSelectorFromString("automationElementsBlock"))
                    ? object.automationElementsBlock?() : nil) ?? []
            nodes[nodeIndex]["publicAccessibilityGetterReturnedNil"] = accessibilityGetterChildren == nil
            nodes[nodeIndex]["publicAutomationGetterReturnedNil"] = automationGetterChildren == nil
            nodes[nodeIndex]["publicAccessibilityArrayCount"] = accessibilityElements.count
            nodes[nodeIndex]["publicAutomationArrayCount"] = automationElements.count
            let accessibilityChildren = accessibilityElements + automationElements
            if accessibilityChildren.count > 256 { limited = true }
            for child in accessibilityChildren.prefix(256) {
                if let child = child as? NSObject {
                    visit(child, depth: depth + 1, relation: "public-accessibility-array")
                }
            }
            let count = object.accessibilityElementCount()
            nodes[nodeIndex]["publicContainerCount"] = count == NSNotFound ? "NSNotFound" : String(count)
            if count != NSNotFound, count > 0 {
                if count > 256 { limited = true }
                for index in 0..<min(count, 256) {
                    if let child = object.accessibilityElement(at: index) as? NSObject {
                        visit(child, depth: depth + 1, relation: "public-accessibility-container")
                    }
                }
            }
            if let view = object as? UIView {
                let children = view.subviews
                if children.count > 256 { limited = true }
                for child in children.prefix(256) {
                    visit(child, depth: depth + 1, relation: "subview")
                }
            }
        }
        visit(window, depth: 0, relation: "original-native-window")
        var complete = false
        let bounds = window.bounds
        if bounds.width.isFinite, bounds.height.isFinite,
           bounds.width > 0, bounds.height > 0, bounds.width <= 4096, bounds.height <= 4096 {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            format.preferredRange = .standard
            let image = UIGraphicsImageRenderer(bounds: bounds, format: format).image { _ in
                complete = window.drawHierarchy(in: bounds, afterScreenUpdates: true)
            }
            if let png = image.pngData() {
                Attachment.record(Array(png), named: "openui-original-failed-window.png")
            }
        }
        let report: [String: Any] = [
            "error": String(reflecting: error),
            "actualKeyWindow": window.isKeyWindow,
            "actualWindowHidden": window.isHidden,
            "actualWindowAlpha": window.alpha,
            "actualWindowBounds": NSCoder.string(for: window.bounds),
            "actualHostInWindow": host.view.window === window,
            "actualForegroundScene": window.windowScene?.activationState == .foregroundActive,
            "actualOSVoiceOver": UIAccessibility.isVoiceOverRunning,
            "actualOSReduceMotion": UIAccessibility.isReduceMotionEnabled,
            "actualDrawHierarchyComplete": complete,
            "presentedController": host.presentedViewController.map {
                String(reflecting: type(of: $0))
            } ?? "",
            "publicAccessibilityTraversalLimited": limited,
            "nodes": nodes,
            "scope": "Failure-only original window evidence; original predicates and deadlines unchanged"
        ]
        if let json = try? JSONSerialization.data(withJSONObject: report,
                                                options: [.prettyPrinted, .sortedKeys]) {
            Attachment.record(Array(json), named: "openui-original-failed-window.json")
        }
    }
}

/// Actual loopback HTTPS fixture for the shipping AsyncImage, inspection and
/// WK loaders. The original test methods, PNGs, per-path counts and three-second
/// cleanup contract remain unchanged. A controller-created localhost identity
/// and root trusted only by this exact fresh owned simulator are mandatory.
/// No URLProtocol, custom client trust callback or shipping media-policy change
/// is used. Network.framework supplies the supported TLS transport in this same
/// existing fixture; all connection state stays on its private serial queue.
private final class OpenUIPreviewImageServer: @unchecked Sendable {
    private struct Observation: Sendable {
        var count = 0
        let image: Data
    }
    private struct Values: Sendable {
        var requests: [String: Observation] = [:]
        var connections = 0
        var failures: [String] = []
        var stopped = false
        var readyPort: UInt16?
        var listenerState = "setup"
    }

    /// clients and listenerEnded are confined to queue. Only values crosses
    /// that queue boundary, through its original Mutex.
    private final class Shared: @unchecked Sendable {
        let values = Mutex(Values())
        let queue = DispatchQueue(label: "Hanlin.OpenUIPreviewImageServer.TLS")
        let ready = DispatchSemaphore(value: 0)
        let finished = DispatchGroup()
        var clients: [UUID: Client] = [:]
        var listenerEnded = false

        func accept(_ connection: NWConnection) {
            values.withLock { $0.connections += 1 }
            guard !values.withLock({ $0.stopped }) else {
                connection.cancel()
                return
            }
            guard clients.count < 8 else {
                values.withLock { $0.failures.append("fixture connection bound exceeded") }
                connection.cancel()
                return
            }
            let client = Client(connection: connection, storage: self)
            clients[client.id] = client
            finished.enter()
            client.start()
        }

        func endClient(_ id: UUID) {
            if clients.removeValue(forKey: id) != nil { finished.leave() }
        }

        func endListener() {
            guard !listenerEnded else { return }
            listenerEnded = true
            finished.leave()
        }
    }

    /// The listener gives every callback this same serial queue. No request,
    /// timeout or completion flag is accessed from the main actor.
    private final class Client: @unchecked Sendable {
        let id = UUID()
        let connection: NWConnection
        let storage: Shared
        let deadline = ContinuousClock.now.advanced(by: .seconds(2))
        var request = Data()
        var receiving = false
        var delivered = false
        var ended = false
        var closing = false
        var timeout: DispatchWorkItem?

        init(connection: NWConnection, storage: Shared) {
            self.connection = connection
            self.storage = storage
        }

        func start() {
            let timeout = DispatchWorkItem { [weak self] in
                guard let self, !self.ended, !self.closing else { return }
                self.fail("TLS/request/response deadline exceeded")
            }
            self.timeout = timeout
            storage.queue.asyncAfter(deadline: .now() + 2, execute: timeout)
            connection.stateUpdateHandler = { [weak self] state in
                guard let self, !self.ended else { return }
                switch state {
                case .ready:
                    guard !self.receiving, !self.closing else { return }
                    self.receiving = true
                    self.receiveNext()
                case .failed(let error):
                    if !self.delivered && !self.closing {
                        self.storage.values.withLock {
                            $0.failures.append("TLS connection failed: \(error)")
                        }
                    }
                    self.close()
                case .cancelled:
                    self.ended = true
                    self.timeout?.cancel()
                    self.timeout = nil
                    self.connection.stateUpdateHandler = nil
                    self.storage.endClient(self.id)
                default:
                    break
                }
            }
            connection.start(queue: storage.queue)
        }

        func receiveNext() {
            guard !ended, !closing else { return }
            guard ContinuousClock.now < deadline, request.count < 16_384 else {
                fail("incomplete or oversized HTTPS request")
                return
            }
            connection.receive(minimumIncompleteLength: 1,
                               maximumLength: min(2_048, 16_384 - request.count)) { [weak self] data, _, complete, error in
                guard let self, !self.ended, !self.closing else { return }
                if let error {
                    self.fail("HTTPS request failed: \(error)")
                    return
                }
                if let data { self.request.append(data) }
                guard ContinuousClock.now < self.deadline else {
                    self.fail("HTTPS request deadline exceeded")
                    return
                }
                if self.request.range(of: Data("\r\n\r\n".utf8)) != nil {
                    self.respond()
                } else if complete || data?.isEmpty != false {
                    self.fail("incomplete HTTPS request")
                } else {
                    self.receiveNext()
                }
            }
        }

        func respond() {
            guard request.range(of: Data("\r\n\r\n".utf8)) != nil,
                  let line = String(data: request, encoding: .utf8)?.components(separatedBy: "\r\n").first else {
                fail("invalid request header")
                return
            }
            let fields = line.split(separator: " ")
            guard fields.count == 3, fields[0] == "GET" else {
                fail("unexpected request line")
                return
            }
            let path = String(fields[1])
            let image = storage.values.withLock { $0.requests[path]?.image }
            guard let image else {
                fail("unregistered fixture path: \(path)")
                return
            }
            let header = "HTTP/1.1 200 OK\r\nContent-Type: image/png\r\nContent-Length: \(image.count)\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n"
            let response = Data(header.utf8) + image
            connection.send(content: response, contentContext: .finalMessage,
                            isComplete: true, completion: .contentProcessed { [weak self] error in
                guard let self, !self.ended, !self.closing else { return }
                if let error {
                    self.fail("incomplete HTTPS response: \(error)")
                    return
                }
                guard ContinuousClock.now < self.deadline else {
                    self.fail("HTTPS response deadline exceeded")
                    return
                }
                // Count only after the complete original header and PNG have
                // entered the real TLS transport. Original pixel/loader
                // assertions separately prove successful client decoding.
                self.delivered = true
                self.storage.values.withLock { $0.requests[path]?.count += 1 }
                self.close()
            })
        }

        func fail(_ message: String) {
            guard !ended, !closing else { return }
            storage.values.withLock { $0.failures.append(message) }
            close()
        }

        func close() {
            guard !ended, !closing else { return }
            closing = true
            timeout?.cancel()
            timeout = nil
            // The group is left only by the real .cancelled callback.
            connection.cancel()
        }
    }

    private let shared: Shared
    private let listener: NWListener
    private let port: UInt16
    private let namespace = UUID().uuidString.lowercased()

    // Importing the Security identity and waiting for the asynchronous listener
    // must not block the original tests' main actor. Keep the same bounded
    // initializer on a dedicated GCD queue, outside Swift's cooperative pool.
    private static let startupQueue = DispatchQueue(
        label: "Hanlin.OpenUIPreviewImageServer.Startup", qos: .userInitiated)

    static func start() async throws -> OpenUIPreviewImageServer {
        try await withCheckedThrowingContinuation { continuation in
            startupQueue.async {
                do {
                    continuation.resume(returning: try OpenUIPreviewImageServer())
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private init() throws {
        let identity = try Self.ownedSimulatorIdentity()
        let tls = NWProtocolTLS.Options()
        sec_protocol_options_set_min_tls_protocol_version(tls.securityProtocolOptions, .TLSv12)
        sec_protocol_options_set_local_identity(tls.securityProtocolOptions, identity)
        let parameters = NWParameters(tls: tls, tcp: .init())
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        let listener = try NWListener(using: parameters, on: .any)
        let storage = Shared()
        self.shared = storage
        self.listener = listener
        storage.finished.enter()
        listener.newConnectionHandler = { connection in storage.accept(connection) }
        listener.stateUpdateHandler = { state in
            storage.values.withLock { $0.listenerState = String(describing: state) }
            switch state {
            case .ready:
                guard let port = listener.port?.rawValue, port > 0 else {
                    storage.values.withLock { $0.failures.append("listener ready without a port") }
                    storage.ready.signal()
                    listener.cancel()
                    return
                }
                storage.values.withLock { $0.readyPort = port }
                storage.ready.signal()
            case .failed(let error):
                storage.values.withLock { $0.failures.append("listener failed: \(error)") }
                storage.ready.signal()
                listener.cancel()
            case .cancelled:
                listener.newConnectionHandler = nil
                listener.stateUpdateHandler = nil
                storage.endListener()
                storage.ready.signal()
            default:
                break
            }
        }
        listener.start(queue: storage.queue)
        let readiness = storage.ready.wait(timeout: .now() + 2)
        guard readiness == .success,
              let port = storage.values.withLock({ $0.readyPort }),
              storage.values.withLock({ $0.failures.isEmpty }) else {
            // Capture the startup state before cancellation replaces it. A
            // waiting or failed listener is not necessarily a timeout.
            let details: [String: Any] = storage.values.withLock {
                ["listenerState": $0.listenerState,
                 "listenerReadinessTimedOut": readiness == .timedOut,
                 "listenerHadPort": $0.readyPort != nil,
                 "listenerFailures": $0.failures]
            }
            storage.values.withLock { $0.stopped = true }
            listener.cancel()
            let closed = storage.finished.wait(timeout: .now() + 3) == .success
            throw Self.error(closed ? "bounded TLS listener did not become ready" :
                             "TLS listener cleanup did not finish", ETIMEDOUT,
                             details: details)
        }
        self.port = port
    }

    func observe(_ filename: String, image: Data? = nil) throws -> URL {
        let path = "/" + namespace + "/" + filename
        guard let url = URL(string: "https://localhost:\(port)" + path),
              let payload = image ?? Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=") else {
            throw Self.error("fixture URL or PNG", EINVAL)
        }
        shared.values.withLock { $0.requests[path] = .init(image: payload) }
        return url
    }

    func count(_ url: URL) -> Int {
        guard url.scheme == "https", url.host == "localhost", url.port == Int(port) else { return 0 }
        return shared.values.withLock { $0.requests[url.path]?.count ?? 0 }
    }

    var failures: [String] { shared.values.withLock { $0.failures } }
    var connections: Int { shared.values.withLock { $0.connections } }

    /// Stop new accepts, then join the real cancellation of the listener and
    /// every accepted TLS connection. Existing requests retain their original
    /// two-second deadline; stop does not mask a failed or partial response.
    @discardableResult
    func stop() -> Bool {
        shared.values.withLock { $0.stopped = true }
        listener.cancel()
        return shared.finished.wait(timeout: .now() + 3) == .success
    }

    deinit { stop() }

    private static func ownedSimulatorIdentity() throws -> sec_identity_t {
        #if targetEnvironment(simulator)
        let environment = ProcessInfo.processInfo.environment
        guard let simulator = environment["SIMULATOR_UDID"],
              let expectedSimulator = environment["HANLIN_OPENUI_TLS_OWNED_SIMULATOR"],
              let actual = UUID(uuidString: simulator),
              let expected = UUID(uuidString: expectedSimulator), actual == expected,
              let encoded = environment["HANLIN_OPENUI_TLS_IDENTITY_BASE64"],
              !encoded.isEmpty, encoded.utf8.count <= 65_536,
              let data = Data(base64Encoded: encoded), !data.isEmpty, data.count <= 32_768,
              let password = environment["HANLIN_OPENUI_TLS_IDENTITY_PASSWORD"],
              !password.isEmpty, password.utf8.count <= 256,
              let leafHash = environment["HANLIN_OPENUI_TLS_LEAF_SHA256"],
              let rootHash = environment["HANLIN_OPENUI_TLS_ROOT_SHA256"],
              validHash(leafHash), validHash(rootHash), leafHash != rootHash else {
            throw error("Exact controller-bound owned-simulator TLS fixture is required", EINVAL)
        }
        var imported: CFArray?
        let options = [kSecImportExportPassphrase as String: password] as CFDictionary
        let status = SecPKCS12Import(data as CFData, options, &imported)
        guard status == errSecSuccess,
              let items = imported as? [[String: Any]], items.count == 1,
              let rawIdentity = items[0][kSecImportItemIdentity as String] as AnyObject?,
              CFGetTypeID(rawIdentity) == SecIdentityGetTypeID(),
              let rawChain = items[0][kSecImportItemCertChain as String] as? [AnyObject],
              rawChain.count == 2,
              rawChain.allSatisfy({ CFGetTypeID($0) == SecCertificateGetTypeID() }) else {
            throw error("Test identity import or certificate chain differs", EINVAL)
        }
        let identity = rawIdentity as! SecIdentity
        let chain = rawChain.map { $0 as! SecCertificate }
        var certificate: SecCertificate?
        guard SecIdentityCopyCertificate(identity, &certificate) == errSecSuccess,
              let certificate,
              digest(SecCertificateCopyData(certificate) as Data) == leafHash,
              digest(SecCertificateCopyData(chain[0]) as Data) == leafHash,
              digest(SecCertificateCopyData(chain[1]) as Data) == rootHash,
              let wrapped = sec_identity_create(identity) else {
            throw error("Controller-bound localhost identity fingerprint differs", EINVAL)
        }
        // The original controller installs only this root on this fresh owned
        // simulator. Shipping clients still perform their normal certificate,
        // hostname and TLS validation. Missing trust fails the unchanged real
        // positive acquisition/pixel assertions; it is never accepted as a skip.
        return wrapped
        #else
        throw error("This TLS fixture requires its exact fresh owned simulator", EINVAL)
        #endif
    }

    private static func validHash(_ value: String) -> Bool {
        value.utf8.count == 64 && value.utf8.allSatisfy {
            (48...57).contains($0) || (97...102).contains($0)
        }
    }

    private static func digest(_ value: Data) -> String {
        SHA256.hash(data: value).map { String(format: "%02x", $0) }.joined()
    }

    private static func error(_ operation: String, _ code: Int32,
                              details: [String: Any] = [:]) -> NSError {
        var userInfo = details
        userInfo[NSLocalizedDescriptionKey] = operation
        return NSError(domain: "OpenUIPreviewImageServer", code: Int(code),
                       userInfo: userInfo)
    }
}
#endif
