import Foundation
import HanlinPresentationKit
import HanlinRichUI
import Testing
import UIKit
import WebKit
import SwiftStreamingMarkdown
@testable import AI_Hanlin

/// Uses the shipping local bundle and original React/lang-core interpreters.
/// The injected tool reply is a boundary fixture, not live Host acceptance.
@MainActor
@Suite("Original OpenUI Host wire", .serialized)
struct HanlinOpenUIBridgeTests {
    @Test(arguments: ["react", "swiftui"])
    func originalBundledQueryUsesHostBridge(target: String) async throws {
        let directory = try #require(OpenUICatalogs.resourceDirectory)
        let bridge = OpenUIHostWireFixture()
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.userContentController.addScriptMessageHandler(
            bridge, contentWorld: .page, name: "hanlinOpenUI")
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 300),
                                configuration: configuration)
        let controller = UIViewController()
        controller.view = webView
        let window = UIWindow(frame: webView.frame)
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer {
            configuration.userContentController.removeScriptMessageHandler(forName: "hanlinOpenUI",
                                                                            contentWorld: .page)
            webView.stopLoading()
            window.isHidden = true
        }
        webView.loadFileURL(directory.appending(path: "index.html"), allowingReadAccessTo: directory)
        try await waitFor("original bridge ready") { bridge.ready }

        let program = """
        result = Query("fixture_lookup", {query: "original runtime"}, {})
        root = Stack([TextContent(result.title)])
        """
        let input: [String: Any] = [
            "program": program, "complete": true, "target": target,
            "state": [String: String](), "catalogID": "openui.original@1",
            "generation": 1, "updateSequence": 1, "acknowledgedEditSequence": 0,
        ]
        _ = try await webView.callAsyncJavaScript("window.hanlinOpenUI.update(input)",
            arguments: ["input": input], in: nil, contentWorld: .page)
        try await waitFor("original \(target) query result") {
            if target == "swiftui" { return bridge.nativeTree.contains(OpenUIHostWireFixture.resultText) }
            let text = try await webView.callAsyncJavaScript(
                "return document.getElementById('root').textContent",
                arguments: [:], in: nil, contentWorld: .page) as? String
            return text?.contains(OpenUIHostWireFixture.resultText) == true
        }
        #expect(bridge.requests == [
            .init(name: "fixture_lookup", arguments: ["query": .string("original runtime")]),
        ])
        #expect(bridge.errors.isEmpty)
    }

    private func waitFor(_ description: String,
                         until condition: @MainActor () async throws -> Bool) async throws {
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline {
            if try await condition() { return }
            try await Task.sleep(for: .milliseconds(25))
        }
        throw OpenUIHostWireFixture.Failure.timeout(description)
    }
}

@MainActor
private final class OpenUIHostWireFixture: NSObject, WKScriptMessageHandlerWithReply {
    struct Request: Equatable {
        let name: String
        let arguments: [String: PresentationValue]
    }
    enum Failure: Error { case timeout(String), invalidRequest }

    static let resultText = "ORIGINAL_OPENUI_HOST_RESULT_שלום"
    var ready = false
    var requests: [Request] = []
    var nativeTree = ""
    var errors: [String] = []

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage,
                               replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void) {
        guard message.frameInfo.isMainFrame, let body = message.body as? [String: Any],
              let kind = body["kind"] as? String else {
            replyHandler(nil, "Invalid fixture bridge message")
            return
        }
        do {
            switch kind {
            case "ready":
                ready = true
            case "tool":
                guard let name = body["name"] as? String, let raw = body["args"] else {
                    throw Failure.invalidRequest
                }
                let args = try JSONDecoder().decode([String: PresentationValue].self,
                    from: JSONSerialization.data(withJSONObject: raw))
                requests.append(.init(name: name, arguments: args))
                replyHandler(["title": Self.resultText], nil)
                return
            case "tree":
                nativeTree = String(decoding: try JSONSerialization.data(
                    withJSONObject: body["tree"] ?? NSNull(), options: [.fragmentsAllowed]), as: UTF8.self)
            case "error":
                errors.append(body["message"] as? String ?? "Unspecified original renderer error")
            default:
                break
            }
            replyHandler(NSNull(), nil)
        } catch {
            errors.append(String(describing: error))
            replyHandler(nil, String(describing: error))
        }
    }
}


/// Exercises the same document composition called by the shipping chat bubble.
@MainActor
@Suite("Original OpenUI inline document")
struct HanlinOpenUIInlineDocumentTests {
    @Test(arguments: ["```", "```o", "```openui-", "``` openui-lang renderTarget=swi"])
    func streamingHeaderDoesNotLeakIntoAuthoredText(header: String) throws {
        let context = try makeContext(streaming: true)
        let input = "Before שלום 👋\n" + header
        let document = makeDocument(input).compose(context: context)
        #expect(document.parts.map(\.content) == [.markdown("Before שלום 👋\n")])

        let completed = makeDocument("Before שלום 👋\n``` openui-lang renderTarget=swiftui\nroot = TextContent(\"Hi\");\n```")
            .compose(context: context)
        #expect(document.parts.first?.id == completed.parts.first?.id)
        #expect(document.parts.first?.sourcePrefix == completed.parts.first?.sourcePrefix)
    }

    @Test(arguments: ["react", "swiftui"])
    func spacedHeaderUsesEmbeddedDocumentPart(target: String) throws {
        let input = "Before\n``` openui-lang renderTarget=\(target)\nroot = TextContent(\"Hi\");\n```\nAfter"
        let document = makeDocument(input).compose(context: try makeContext(streaming: false))
        #expect(document.parts.map(\.content) == [
            .markdown("Before\n"), .embedded(selectionText: ""), .markdown("After"),
        ])
        #expect(Set(document.parts.map(\.id)).count == 3)
        let embedded = try #require(document.parts.dropFirst().first)
        #expect(document.renderer(embedded.id) != nil)
        #expect(document.renderer("unowned-part") == nil)
    }

    @Test(arguments: ["Plain שלום 👋", "```swift\nlet value = 1\n```",
                      "``` openui-", "    ``` openui-lang\nroot = TextContent(\"literal\");"])
    func ordinaryAndFinalizedPartialMarkdownKeepOriginalCoordinates(input: String) throws {
        let document = makeDocument(input).compose(context: try makeContext(streaming: false))
        #expect(document.parts == [.init(id: "original-text", sourcePrefix: "original-source:", markdown: input)])
    }

    @Test func richSyntaxWithoutMessageContextRemainsLiteral() {
        let input = "``` openui-lang\nroot = TextContent(\"literal\");\n```"
        let document = makeDocument(input).compose(context: nil)
        #expect(document.parts == [.init(id: "original-text", sourcePrefix: "original-source:", markdown: input)])
        #expect(document.renderer("original-text") == nil)
    }


    @Test(arguments: ["```openui-lang", "``` openui-lang"])
    func leadingProseKeepsCoordinatesAcrossStreamChunks(header: String) throws {
        let context = try makeContext(streaming: true)
        let prose = "Before שלום 👋\n"
        let chunks = [
            prose, prose + "```", prose + String(header.prefix(6)),
            prose + header,
            prose + header + " renderTarget=react\nroot = TextContent(\"Hi\");",
            prose + header + " renderTarget=react\nroot = TextContent(\"Hi\");\n```",
        ]
        for text in chunks {
            let document = makeDocument(text).compose(context: context)
            let leading = try #require(document.parts.first)
            #expect(leading.id == "original-text")
            #expect(leading.sourcePrefix == "original-source:")
            #expect(leading.content == .markdown(prose))
        }
    }

    @Test(arguments: ["swift", "ordinary"])
    func provisionalFenceKeepsCoordinatesWhenItBecomesOrdinaryCode(language: String) throws {
        let context = try makeContext(streaming: true)
        let prose = "Before שלום 👋\n"
        let pending = makeDocument(prose + "```").compose(context: context)
        let input = prose + "```" + language + "\nliteral\n```"
        let ordinary = makeDocument(input).compose(context: context)
        let finalizedPartial = makeDocument(prose + "```").compose(context: try makeContext(streaming: false))
        #expect(pending.parts.first?.id == ordinary.parts.first?.id)
        #expect(pending.parts.first?.sourcePrefix == ordinary.parts.first?.sourcePrefix)
        #expect(pending.parts.first?.sourcePrefix == finalizedPartial.parts.first?.sourcePrefix)
        #expect(ordinary.parts == [.init(id: "original-text", sourcePrefix: "original-source:", markdown: input)])
    }

    @Test func originalLeadingOpenUIQuotePrefixRemainsResolvableWithoutChangingOtherParts() throws {
        let context = try makeContext(streaming: false)
        let input = "Before\n```openui-lang\nroot = TextContent(\"Hi\");\n```\nAfter"
        let segments = OpenUIInlineParts.split(input, identity: context.state.identity,
            catalogs: context.state.profile.profile.catalogIDs, isStreaming: false)
        let first = try #require(segments.first)
        let last = try #require(segments.last)
        let oldPrefix = "original-source:openui-segment:" + first.id + ":"
        let document = makeDocument(input).compose(context: context)
        let markdown = ChatMarkdownView(text: input, documentParts: document.parts,
            sourceBlockPrefixAliases: document.legacySourcePrefixes)
        let oldBlock = oldPrefix + "paragraph:0"
        #expect(markdown.currentSourceBlockID(for: oldBlock) == "original-source:paragraph:0")
        #expect(markdown.currentSourceBlockID(for: "original-source:paragraph:0") == "original-source:paragraph:0")
        let laterBlock = "original-source:openui-segment:" + last.id + ":paragraph:0"
        #expect(markdown.currentSourceBlockID(for: laterBlock) == laterBlock)
        #expect(markdown.currentSourceBlockID(for: "another-part:" + oldBlock) == "another-part:" + oldBlock)

        let unrelated = ChatMarkdownView(text: input,
            documentParts: [.init(id: "other", sourcePrefix: "other:", markdown: "Before")],
            sourceBlockPrefixAliases: document.legacySourcePrefixes)
        #expect(unrelated.currentSourceBlockID(for: oldBlock) == oldBlock)
    }

    @Test func leadingCoordinatesRemainDistinctAcrossOriginalModelParts() throws {
        let context = try makeContext(streaming: false)
        let input = "Same prose\n```openui-lang\nroot = TextContent(\"Hi\");\n```\nAfter"
        let view = HanlinInlineMessageDocument(parts: [
            .init(id: "first", content: .markdown(text: input, sourcePrefix: "first:")),
            .init(id: "second", content: .markdown(text: input, sourcePrefix: "second:")),
        ], messageText: input + input)
        let document = view.compose(context: context)
        #expect(document.parts.count == 6)
        #expect(Set(document.parts.map(\.id)).count == 6)
        #expect(document.parts[0].id == "first")
        #expect(document.parts[3].id == "second")
        #expect(document.parts[0].sourcePrefix == "first:")
        #expect(document.parts[3].sourcePrefix == "second:")
        #expect(document.legacySourcePrefixes.count == 2)
        #expect(Set(document.legacySourcePrefixes.values) == ["first:", "second:"])
    }

    @Test func richFirstDocumentKeepsExistingEmbeddedAndTrailingNamespaces() throws {
        let context = try makeContext(streaming: false)
        let input = "```openui-lang\nroot = TextContent(\"Hi\");\n```\nAfter"
        let segments = OpenUIInlineParts.split(input, identity: context.state.identity,
            catalogs: context.state.profile.profile.catalogIDs, isStreaming: false)
        let document = makeDocument(input).compose(context: context)
        #expect(document.legacySourcePrefixes.isEmpty)
        #expect(document.parts.map(\.id) == segments.map { "original-text/" + $0.id })
        #expect(document.parts.last?.sourcePrefix == "original-source:openui-segment:" + (segments.last?.id ?? "") + ":")
    }

    private func makeDocument(_ text: String) -> HanlinInlineMessageDocument {
        .init(parts: [.init(id: "original-text", content: .markdown(text: text, sourcePrefix: "original-source:"))],
              messageText: text)
    }

    private func makeContext(streaming: Bool) throws -> HanlinRichMessageContext {
        let identity = PresentationMessageIdentity(appID: "hanlin", conversationID: UUID(), messageID: UUID())
        let catalog = ComponentCatalogDescriptor(reference: .init("test.catalog"),
            renderTargets: [.react, .swiftui], componentNames: ["TextContent"], modelInstructions: "")
        let profile = PresentationProfile(id: "standard", version: 1, shellID: "standard",
            catalogIDs: [catalog.reference], capabilities: [])
        let host = HostPresentationDescriptor(appID: identity.appID, defaultProfile: profile.reference,
            availableProfiles: [profile], catalogProviders: [catalog],
            shells: [.init(id: "standard", title: "Standard")], hostCapabilities: [],
            renderTargets: [.react, .swiftui])
        let resolved = try ProfileResolver.resolve(host: host, conversationID: identity.conversationID)
        let state = MessageOpenUIStateStore(snapshot: .init(identity: identity, profile: resolved))
        return .init(state: state, isStreaming: streaming, perform: { _ in .null })
    }
}
