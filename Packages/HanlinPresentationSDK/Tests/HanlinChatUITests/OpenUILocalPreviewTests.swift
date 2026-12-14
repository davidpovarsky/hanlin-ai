#if canImport(SwiftUI) && canImport(UIKit) && canImport(WebKit)
import Darwin
import Foundation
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

    @Test(arguments: [false, true])
    func publicFlipCardShowsOnlyTheCurrentFaceToAccessibility(_ reduceMotion: Bool) async throws {
        let front = "Original front face", back = "Original back face"
        func component(_ flipped: Bool) -> some View {
            FlipCard(isFlipped: flipped) {
                Text(verbatim: front)
            } back: {
                Text(verbatim: back)
            }
            .frame(width: 220, height: 180)
            .environment(\.accessibilityReduceMotion, reduceMotion)
        }
        try await withHost(component(false)) { host in
            for flipped in [false, true, false] {
                host.rootView = component(flipped)
                host.view.layoutIfNeeded()
                let visible = flipped ? back : front, hidden = flipped ? front : back
                try await eventually {
                    findGalleryElement(label: visible, in: host.view) != nil &&
                    findGalleryElement(label: hidden, in: host.view) == nil
                }
            }
        }
    }

    @Test(arguments: [false, true])
    func publicNeedleGaugePreservesAccessibleProgressWithCustomCaption(_ customCaption: Bool) async throws {
        let caption: String? = customCaption ? "Upload progress" : nil
        let expectedLabel = customCaption ? "Upload progress" : "Gauge"
        func component(_ progress: Double) -> some View {
            NeedleGauge(value: progress, label: caption)
                .frame(width: 220, height: 180)
                .environment(\.accessibilityReduceMotion, true)
        }
        try await withHost(component(0.25)) { host in
            for (progress, expectedValue) in [(0.25, "25 percent"), (0.75, "75 percent")] {
                host.rootView = component(progress)
                host.view.layoutIfNeeded()
                try await eventually {
                    guard let gauge = findGalleryElement(label: expectedLabel, in: host.view) else { return false }
                    return gauge.accessibilityValue == expectedValue
                }
            }
        }
    }

    @Test func publicStarRatingHonorsInheritedDisabledStateForAdjustments() async throws {
        var rating = 2
        var writes: [Int] = []
        func content(parentDisabled: Bool) -> some View {
            VStack {
                StarRating(rating: Binding(get: { rating }, set: {
                    rating = $0
                    writes.append($0)
                }), maximum: 5)
                .environment(\.accessibilityReduceMotion, true)
                .accessibilityIdentifier(parentDisabled ? "original-rating-disabled" : "original-rating-enabled")
            }
            .disabled(parentDisabled)
        }
        try await withHost(content(parentDisabled: false)) { host in
            for parentDisabled in [false, true, false] {
                host.rootView = content(parentDisabled: parentDisabled)
                host.view.layoutIfNeeded()
                let identifier = parentDisabled ? "original-rating-disabled" : "original-rating-enabled"
                try await eventually {
                    guard let control = findGalleryElement(identifier: identifier, in: host.view) else { return false }
                    return control.accessibilityLabel == "Rating" &&
                        control.accessibilityValue == "2 of 5" &&
                        control.accessibilityTraits.contains(.adjustable)
                }
                let control = try #require(findGalleryElement(identifier: identifier, in: host.view))
                let previousWrites = writes
                // Exercise the original public AX actions on the same rendered control.
                control.accessibilityIncrement()
                #expect(rating == (parentDisabled ? 2 : 3))
                #expect(writes == (parentDisabled ? previousWrites : previousWrites + [3]))
                control.accessibilityDecrement()
                #expect(rating == 2)
                #expect(writes == (parentDisabled ? previousWrites : previousWrites + [3, 2]))
            }
        }
        #expect(writes == [3, 2, 3, 2])
    }

    @Test func publicMorphingTextRetainsSelectionAcrossWordListShrink() async throws {
        let firstWords = ["First word", "Second word", "Chosen third word"]
        let remainingWords = ["Remaining word"]
        func component(_ words: [String], selectedIndex: Int) -> some View {
            MorphingText(words, selectedIndex: selectedIndex)
                .environment(\.accessibilityReduceMotion, true)
        }
        try await withHost(component(firstWords, selectedIndex: 2)) { host in
            // The public component's own label reflects its retained selection.
            // Wait for the third word before changing the same mounted view.
            try await eventually {
                findGalleryElement(label: firstWords[2], in: host.view) != nil
            }

            host.rootView = component(remainingWords, selectedIndex: 0)
            host.view.layoutIfNeeded()
            try await eventually {
                findGalleryElement(label: remainingWords[0], in: host.view) != nil
            }
            #expect(findGalleryElement(label: firstWords[2], in: host.view) == nil)
        }
    }

    @Test(arguments: [false, true])
    func nativeStudyCardUsesPendingValueForConsecutiveActivations(_ initial: Bool) async throws {
        let fieldID = "study-card-consecutive-activations"
        var input = OpenUINativeInputState()
        input.beginGeneration()
        var writes: [PresentationValue] = []
        let element = OpenUINativeElement(id: fieldID, typeName: "MotionStudyCard",
            properties: ["front": .string("Study question"), "back": .string("Study answer"),
                         "name": .string("study"), "currentValue": .bool(initial)],
            isEnabled: true)
        let actions = OpenUINativeActions(read: { fallback in
            input.value(for: fieldID, fallback: fallback)
        }, write: { value in
            _ = input.write(value, for: fieldID)
            writes.append(value)
        }, trigger: {
            Issue.record("Flipping the original study card must use its value binding.")
        })
        let content = HanlinMotionOriginalNode(element: element, actions: actions)
            .environment(\.accessibilityReduceMotion, true)
        try await withHost(content) { host in
            try await eventually {
                guard let button = findGalleryElement(identifier: "hanlin-study-card", button: true,
                                                       in: host.view) else { return false }
                return button.accessibilityLabel == (initial ? "Study answer" : "Study question") &&
                    !button.accessibilityTraits.contains(.notEnabled)
            }
            let button = try #require(findGalleryElement(identifier: "hanlin-study-card", button: true,
                                                          in: host.view))
            // Keep the same rendered button: no yield or root replacement between activations.
            try #require(button.accessibilityActivate())
            try #require(button.accessibilityActivate())
            try await eventually { writes.count >= 2 }
            #expect(writes == [.bool(!initial), .bool(initial)])
            #expect(input.value(for: fieldID, fallback: nil) == .bool(initial))
            #expect(input.latestEditSequence == 2)
        }
    }

    @Test(arguments: ["Select", "RadioGroup"], [0, 1])
    func nativeMenuPickersKeepDistinctJavaScriptStringValues(_ type: String, choiceIndex: Int) async throws {
        let values = ["\u{00e9}", "e\u{0301}"]
        let labels = ["First raw value", "Second raw value"]
        let itemType = type == "Select" ? "SelectItem" : "RadioItem"
        let items: [PresentationValue] = values.enumerated().map { index, value in
            .object(["id": .string("choice-\(index)"), "typeName": .string(itemType),
                     "props": .object(["value": .string(value), "label": .string(labels[index])])])
        }
        let tree: PresentationValue = .object([
            "id": .string("choice"), "typeName": .string(type), "enabled": .bool(true),
            "props": .object(["name": .string("choice"), "items": .array(items),
                              "currentValue": .string(values[choiceIndex])])
        ])
        let content = NativeOpenUINode(value: tree, runtime: OpenUIBridgeModel(), configuration: .bundled)
        try await withHost(content) { host in
            // Observe the original menu Picker's own selected value.
            try await eventually {
                guard let picker = findGalleryElement(identifier: "openui-native-\(type)-choice",
                                                       in: host.view) else { return false }
                return picker.accessibilityValue == labels[choiceIndex] &&
                    !picker.accessibilityTraits.contains(.notEnabled)
            }
        }
    }

    @Test func previewMarkdownRetainsContentFormattingAndWhitespaceWithoutURLAttributes() {
        let text = NativeOpenUINode.previewMarkdown("**Bold**  text\n[Preview source](https://example.invalid)\n![Supplied alt](file:///private/must-not-read.png)")
        #expect(String(text.characters).contains("Bold  text\nPreview source"))
        #expect(text.runs.contains { $0.inlinePresentationIntent != nil })
        #expect(text.runs.allSatisfy { $0.link == nil && $0.imageURL == nil })
    }

    @Test func publicDownloadButtonOnlyEnablesIdleActions() async throws {
        let identifier = "original-download-control"
        var activationCount = 0
        func content(progress: Double?, parentDisabled: Bool) -> some View {
            DownloadButton("Start original download", progress: progress) { activationCount += 1 }
                .environment(\.accessibilityReduceMotion, true)
                .environment(\.locale, Locale(identifier: "en"))
                .disabled(parentDisabled)
                .accessibilityIdentifier(identifier)
        }
        let states: [(progress: Double?, parentDisabled: Bool, label: String, enabled: Bool)] = [
            (nil, false, "Start original download", true),
            (0.5, false, "Downloading", false),
            (1, false, "Downloaded", false),
            (nil, true, "Start original download", false),
            (nil, false, "Start original download", true)
        ]
        var expectedActivationCount = 0
        try await withHost(content(progress: nil, parentDisabled: false)) { host in
            for state in states {
                host.rootView = content(progress: state.progress, parentDisabled: state.parentDisabled)
                host.view.layoutIfNeeded()
                try await eventually {
                    guard let button = findGalleryElement(identifier: identifier, button: true,
                                                          in: host.view) else { return false }
                    return button.accessibilityLabel == state.label &&
                        button.accessibilityTraits.contains(.notEnabled) == !state.enabled
                }
                if state.enabled {
                    let button = try #require(findGalleryElement(identifier: identifier, button: true,
                                                                 in: host.view))
                    #expect(button.accessibilityActivate())
                    expectedActivationCount += 1
                    try await eventually { activationCount == expectedActivationCount }
                } else {
                    #expect(activationCount == expectedActivationCount)
                }
            }
        }
        #expect(activationCount == 2)
    }

    @Test(arguments: ["Image", "ImageBlock", "ImageGallery", "ListBlock"])
    func originalNativeImageMappingsAcquireOnlyInLiveMode(_ type: String) async throws {
        let images = try OpenUIPreviewImageServer()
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

    @Test(arguments: ["Image", "ImageBlock"])
    func nativePhotoPreviewRetiresOnAltChangeAtSameURL(_ type: String) async throws {
        let url = "bundle://photo-caption"
        let oldAlt = "Original photo caption", currentAlt = "Updated photo caption"
        let runtime = OpenUIBridgeModel()
        let configuration = OpenUIRendererConfiguration(policy: .localPreview,
            bundledPreviewImage: { source in source == url ? Image(systemName: "photo") : nil })
        func photo(_ alt: String) -> NativeOpenUINode {
            NativeOpenUINode(value: .object([
                "id": .string("photo-caption-probe"), "typeName": .string(type),
                "props": .object(["src": .string(url), "alt": .string(alt)]),
                "enabled": .bool(true)
            ]), runtime: runtime, configuration: configuration)
        }
        try await withHost(photo(oldAlt)) { host in
            let original = try await galleryButton(label: oldAlt, in: host.view)
            #expect(original.accessibilityActivate())
            try await eventually {
                guard let sheet = host.presentedViewController else { return false }
                return findGalleryElement(label: oldAlt, in: sheet.view) != nil
            }

            // The URL, node identity, host, runtime and policy remain the same.
            // Retire the request that captured the previous caption.
            host.rootView = photo(currentAlt)
            host.view.layoutIfNeeded()
            try await eventually { host.presentedViewController == nil }

            let current = try await galleryButton(label: currentAlt, in: host.view)
            #expect(current.accessibilityActivate())
            try await eventually {
                guard let sheet = host.presentedViewController else { return false }
                return findGalleryElement(label: currentAlt, in: sheet.view) != nil
            }
            let sheet = try #require(host.presentedViewController)
            #expect(findGalleryElement(label: oldAlt, in: sheet.view) == nil)
            try await closeGalleryPreview(in: host)
        }
    }

    @Test func nativeGalleryPreviewReusesTheSelectedLoadedImageAndClosesLocally() async throws {
        let images = try OpenUIPreviewImageServer()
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
        let images = try OpenUIPreviewImageServer()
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
        let images = try OpenUIPreviewImageServer()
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
            #expect(images.count(url) == acquired)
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
        let images = try OpenUIPreviewImageServer()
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
        let images = try OpenUIPreviewImageServer()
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
        let images = try OpenUIPreviewImageServer()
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

/// Actual loopback HTTP fixture, using the original Darwin listener mechanism
/// in MasterScenarioSemanticAcceptanceTests and HanlinCompactResponsesTests.
/// AsyncImage keeps its shipping URL-loading pipeline. The unqualified localhost
/// name avoids public DNS and raw-IP ATS exceptions; the socket binds only to
/// 127.0.0.1. Each invocation owns its port, paths, payloads and request counts.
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
        var closed = false
    }
    private final class Shared: Sendable {
        let values = Mutex(Values())
    }
    private let shared = Shared()
    private let finished = DispatchGroup()
    private let listenFD: Int32
    private let port: UInt16
    private let namespace = UUID().uuidString.lowercased()

    init() throws {
        let fd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { throw Self.error("socket", errno) }
        var started = false
        defer { if !started { Darwin.close(fd) } }
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = 0
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bound == 0 else { throw Self.error("bind", errno) }
        guard Darwin.listen(fd, 8) == 0 else { throw Self.error("listen", errno) }
        let flags = Darwin.fcntl(fd, F_GETFL)
        guard flags >= 0, Darwin.fcntl(fd, F_SETFL, flags | O_NONBLOCK) == 0 else {
            throw Self.error("nonblocking listener", errno)
        }
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let named = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.getsockname(fd, $0, &length)
            }
        }
        guard named == 0 else { throw Self.error("getsockname", errno) }
        listenFD = fd
        port = UInt16(bigEndian: address.sin_port)
        let storage = shared, completion = finished
        completion.enter()
        Thread.detachNewThread {
            defer { completion.leave() }
            while !storage.values.withLock({ $0.stopped }) {
                // Darwin shutdown on a listening socket returns ENOTCONN and
                // does not wake a blocked accept. Polling keeps cancellation
                // bounded without closing a descriptor the worker still owns.
                var readiness = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
                let ready = Darwin.poll(&readiness, 1, 100)
                if ready < 0 {
                    let code = errno
                    if code == EINTR { continue }
                    if !storage.values.withLock({ $0.stopped }) {
                        storage.values.withLock { $0.failures.append("listener poll: \(code)") }
                    }
                    break
                }
                if storage.values.withLock({ $0.stopped }) { break }
                if ready == 0 { continue }
                guard readiness.revents & Int16(POLLIN) != 0 else {
                    let events = readiness.revents
                    storage.values.withLock {
                        $0.failures.append("listener poll events: \(events)")
                    }
                    break
                }
                let client = Darwin.accept(fd, nil, nil)
                if client < 0 {
                    let code = errno
                    if code == EINTR || code == EAGAIN || code == EWOULDBLOCK { continue }
                    if !storage.values.withLock({ $0.stopped }) {
                        storage.values.withLock { $0.failures.append("accept: \(code)") }
                    }
                    break
                }
                storage.values.withLock { $0.connections += 1 }
                Self.respond(to: client, storage: storage)
                Darwin.shutdown(client, SHUT_RDWR)
                Darwin.close(client)
            }
        }
        started = true
    }

    func observe(_ filename: String, image: Data? = nil) throws -> URL {
        let path = "/" + namespace + "/" + filename
        guard let url = URL(string: "http://localhost:\(port)" + path),
              let payload = image ?? Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=") else {
            throw Self.error("fixture URL or PNG", EINVAL)
        }
        shared.values.withLock { $0.requests[path] = .init(image: payload) }
        return url
    }

    func count(_ url: URL) -> Int {
        guard url.host == "localhost", url.port == Int(port) else { return 0 }
        return shared.values.withLock { $0.requests[url.path]?.count ?? 0 }
    }

    var failures: [String] { shared.values.withLock { $0.failures } }
    var connections: Int { shared.values.withLock { $0.connections } }

    /// Join the bounded listener/client worker before releasing its descriptor
    /// for reuse. The original three-second cleanup requirement is unchanged.
    @discardableResult
    func stop() -> Bool {
        shared.values.withLock { $0.stopped = true }
        guard finished.wait(timeout: .now() + 3) == .success else { return false }
        let shouldClose = shared.values.withLock {
            if $0.closed { return false }
            $0.closed = true
            return true
        }
        if shouldClose, Darwin.close(listenFD) != 0 {
            let code = errno
            shared.values.withLock { $0.failures.append("close listener: \(code)") }
            return false
        }
        return true
    }

    deinit { stop() }

    private static func respond(to client: Int32, storage: Shared) {
        let deadline = ContinuousClock.now.advanced(by: .seconds(2))
        var timeout = timeval(tv_sec: 0, tv_usec: 250_000)
        var noSignal: Int32 = 1
        // Accepted-socket flag inheritance differs across platforms. Preserve
        // the original bounded blocking HTTP I/O after nonblocking accept.
        let flags = Darwin.fcntl(client, F_GETFL)
        guard flags >= 0, Darwin.fcntl(client, F_SETFL, flags & ~O_NONBLOCK) == 0,
              Darwin.setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, &timeout,
                                socklen_t(MemoryLayout<timeval>.size)) == 0,
              Darwin.setsockopt(client, SOL_SOCKET, SO_SNDTIMEO, &timeout,
                                socklen_t(MemoryLayout<timeval>.size)) == 0,
              Darwin.setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &noSignal,
                                socklen_t(MemoryLayout<Int32>.size)) == 0 else {
            storage.values.withLock { $0.failures.append("socket options: \(errno)") }
            return
        }
        var request = Data()
        let delimiter = Data("\r\n\r\n".utf8)
        while request.range(of: delimiter) == nil && request.count < 16_384 && ContinuousClock.now < deadline {
            var bytes = [UInt8](repeating: 0, count: 2048)
            let count = Darwin.recv(client, &bytes, bytes.count, 0)
            if count < 0, errno == EINTR { continue }
            guard count > 0 else {
                storage.values.withLock { $0.failures.append("incomplete request: \(errno)") }
                return
            }
            request.append(contentsOf: bytes.prefix(count))
        }
        guard request.range(of: delimiter) != nil,
              let line = String(data: request, encoding: .utf8)?.components(separatedBy: "\r\n").first else {
            storage.values.withLock { $0.failures.append("invalid request header") }
            return
        }
        let fields = line.split(separator: " ")
        guard fields.count == 3, fields[0] == "GET" else {
            storage.values.withLock { $0.failures.append("unexpected request line") }
            return
        }
        let path = String(fields[1])
        let image = storage.values.withLock { $0.requests[path]?.image }
        guard let image else {
            storage.values.withLock { $0.failures.append("unregistered fixture path: \(path)") }
            return
        }
        let header = "HTTP/1.1 200 OK\r\nContent-Type: image/png\r\nContent-Length: \(image.count)\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n"
        let response = Data(header.utf8) + image
        let delivered = response.withUnsafeBytes { bytes -> Bool in
            guard let start = bytes.baseAddress else { return false }
            var sent = 0
            while sent < bytes.count && ContinuousClock.now < deadline {
                let count = Darwin.send(client, start.advanced(by: sent), bytes.count - sent, 0)
                if count < 0, errno == EINTR { continue }
                guard count > 0 else { return false }
                sent += count
            }
            return sent == bytes.count
        }
        if delivered {
            // The live positive control cannot retire its host before the real
            // socket has received the complete payload.
            storage.values.withLock { $0.requests[path]?.count += 1 }
        } else {
            storage.values.withLock { $0.failures.append("incomplete response: \(errno)") }
        }
    }

    private static func error(_ operation: String, _ code: Int32) -> NSError {
        NSError(domain: "OpenUIPreviewImageServer", code: Int(code),
                userInfo: [NSLocalizedDescriptionKey: operation])
    }
}
#endif
