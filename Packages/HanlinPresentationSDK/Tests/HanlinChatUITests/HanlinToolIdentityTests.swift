import Foundation
import HanlinPlatformContracts
import HanlinLocalization
import HanlinPresentationKit
import SwiftUI
import Testing
@testable import HanlinChatUI

@Suite("Shared tool appearance")
struct HanlinToolIdentityTests {
    @MainActor @Test func sdkAssetsKeepHostFallbackAndOtherBundlesStayScoped() {
        let sdk = HanlinLocalization.bundle
        let host = Bundle.main
        let expected = [sdk.bundleURL, host.bundleURL]
        for identifier in [nil, sdk.bundleIdentifier] {
            let bundles = HanlinToolIdentityIcon.assetBundles(host: host, declaredID: identifier)
            #expect(bundles.map { $0.bundleURL } == expected)
        }
        let unknown = HanlinToolIdentityIcon.assetBundles(host: host, declaredID: "invalid.fixture.missing")
        #expect(unknown.isEmpty)
        if let hostID = host.bundleIdentifier {
            let scoped = HanlinToolIdentityIcon.assetBundles(host: host, declaredID: hostID)
            #expect(scoped.map { $0.bundleURL } == [host.bundleURL])
        }
    }

    @Test func legacyActivityDefaultsRespectSpecificSymbolsAndNamespaces() {
        let knowledge = HanlinToolIdentityKey.tool("search_knowledge_bag")
        #expect(HanlinToolIdentityKey.displaySymbol(for: knowledge, declared: "magnifyingglass") == "backpack")
        #expect(HanlinToolIdentityKey.displaySymbol(for: knowledge, declared: "books.vertical") == "books.vertical")
        #expect(HanlinToolIdentityKey.displaySymbol(for: "tool:create_canvas", declared: "square.and.pencil") == "pencil.and.outline")
        #expect(HanlinToolIdentityKey.displaySymbol(for: "tool:fetch_step_details", declared: "sparkles") == "heart")
        #expect(HanlinToolIdentityKey.displaySymbol(for: "mcp:server/fetch_step_details", declared: "sparkles") == "sparkles")
    }

    @Test func semanticColorsTakePriorityOverRegistryAndServerNames() {
        #expect(HanlinIconStyle.tint(key: "skill:web_research", symbol: "globe") == .cyan)
        #expect(HanlinIconStyle.tint(key: "skill:calendar_and_reminders", symbol: "sparkles") == .red)
        #expect(HanlinIconStyle.tint(key: "miniApp:execute_python_code", symbol: "terminal") == .green)
        #expect(HanlinIconStyle.tint(key: "mcp:calendar/search_memory", symbol: "magnifyingglass") == .purple)
        #expect(HanlinIconStyle.tint(key: "tool:apple_contacts", symbol: "person.crop.circle") == .indigo)
        #expect(HanlinIconStyle.tint(key: "agent:123", symbol: "calendar") == .red)
        #expect(HanlinIconStyle.tint(key: "mcp:123/unknown", symbol: "wrench") == .teal)
    }

    @Test func legacyAttachmentsAndExecutionStayIndependentOfArtwork() throws {
        var descriptor = HanlinComposerCapabilityDescriptor(
            reference: .init(kind: .tool, sourceID: "native", capabilityID: "lookup"), title: "Lookup")
        let encoder = JSONEncoder()
        let legacy = try JSONDecoder().decode(HanlinCapabilityAttachment.self,
                                              from: encoder.encode(descriptor.makeAttachment()))
        #expect(legacy.presentationIconKey == nil)
        descriptor.presentationIconKey = HanlinToolIdentityKey.agent("owner")
        descriptor.presentationIcons = .declared(url: URL(string: "https://example.org/logo.png"))
        let attachment = descriptor.makeAttachment()
        #expect(attachment.presentationIconKey == descriptor.toolIdentityKey)
        #expect(attachment.selectionKey == legacy.selectionKey)
        #expect(attachment.configuration == legacy.configuration)
        #expect(attachment.reference == legacy.reference)
        let json = String(decoding: try encoder.encode(attachment), as: UTF8.self)
        #expect(!json.contains("logo.png"))
    }

    @Test func packageFilesRequireLiveScope() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        let file = root.appendingPathComponent("icon.png")
        try Data().write(to: file)
        let icons = try #require(HanlinToolIconSet.declared(url: nil, packageFile: file, packageRoot: root))
        #expect(icons.packageFile != nil)
        let data = try JSONEncoder().encode(icons)
        #expect(!String(decoding: data, as: UTF8.self).contains(root.path))
        #expect(try JSONDecoder().decode(HanlinToolIconSet.self, from: data).packageFile == nil)
        try fm.removeItem(at: file)
        try fm.createSymbolicLink(at: file, withDestinationURL: fm.temporaryDirectory)
        #expect(icons.packageFile == nil)
        #expect(HanlinToolIconSet.declared(url: nil, asset: "../icon") == nil)
    }

    @Test func themedPreferencesRoundTripAndScopeByServer() throws {
        let first = HanlinToolIdentityKey.mcpTool("A", "read")
        let second = HanlinToolIdentityKey.mcpTool("B", "read")
        #expect(HanlinToolIdentityKey.serverFallback(for: first) == HanlinToolIdentityKey.mcp("a"))
        #expect(HanlinIconPreferences.storageKey(first) != HanlinIconPreferences.storageKey(second))
        let common = HanlinIconStyle(source: .symbol("book"), foreground: 0xff0000, multicolor: false)
        let dark = HanlinIconStyle(source: .asset("Night"), background: 0xffffff)
        let preferences = HanlinIconPreferences(common: common, dark: dark)
        let restored = HanlinIconPreferences.read(try JSONEncoder().encode(preferences))
        #expect(restored.style(.light) == common)
        #expect(restored.style(.dark) == dark)
        #expect(HanlinIconPreferences.read(Data([0xff])).style(.light) == nil)
    }

    @MainActor @Test func fallbackRendersAndRasterImportIsBounded() throws {
        let view = HanlinToolIdentityIcon(key: "test", symbol: "not.a.real.symbol", size: 32)
        let image = try #require(ImageRenderer(content: view).cgImage)
        #expect(image.width == 32 && image.height == 32)
        #expect(HanlinIconThumbnailLoader.thumbnail(Data("bad".utf8)) == nil)
        let png = try #require(Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="))
        #expect(HanlinIconThumbnailLoader.thumbnail(png) != nil)
    }
}
