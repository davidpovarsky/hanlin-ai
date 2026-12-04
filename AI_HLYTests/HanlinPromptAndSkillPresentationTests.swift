import Foundation
import Observation
import SwiftUI
import HanlinChatUI
import HanlinLocalization
import HanlinPlatformContracts
import Testing
import UIKit
@testable import AI_Hanlin

@Suite(.serialized)
@MainActor
struct HanlinPromptAndSkillPresentationTests {
    @Test func preferredToolsSharePickerIdentityAndRespectEmbeddedHostArtwork() throws {
        let weather = HanlinComposerCapabilityDescriptor(
            reference: .init(kind: .tool, sourceID: "native", capabilityID: "query_weather"),
            title: "\u{5de}\u{5d6}\u{5d2}", systemImage: "cloud.sun.fill")
        let skill = HanlinComposerCapabilityDescriptor(
            reference: .init(kind: .skill, sourceID: "skills", capabilityID: "query_weather"),
            title: "Different capability", systemImage: "sparkles")
        let icons = try #require(HanlinToolIconSet.declared(url: nil, asset: "HostLogo"))
        let key = HanlinToolIdentityKey.mcpTool("sample", "lookup")
        let host = HanlinSkillToolReference(name: "lookup", title: "Look up", symbol: "book",
                                            icons: icons, presentationIconKey: key)
        let plain = HanlinSkillToolReference(name: "query_weather", title: "query_weather")
        let rows = SkillPreferredToolRows.index(host: [host, plain], catalog: [weather, skill])
        let native = try #require(rows["query_weather"])
        #expect(native.composerDisplayName == weather.title)
        #expect(native.toolIdentityKey == weather.toolIdentityKey)
        #expect(native.systemImage == weather.systemImage)
        #expect(rows["lookup"]?.presentationIcons == icons)
        #expect(rows["lookup"]?.toolIdentityKey == key)
        #expect(host.id == "lookup")
        let legacy = HanlinSkillToolReference(name: "old_tool", title: "old_tool")
        #expect(!legacy.presentation.composerDisplayName.isEmpty)
        #expect(legacy.presentation.composerDisplayName != legacy.name)
        #expect(legacy.presentation.toolIdentityKey == HanlinToolIdentityKey.tool("old_tool"))
    }

    @Test func composerSkillToggleReportsWriteFailureAndReloadDoesNotReplayIt() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("composer-skill-write-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        var rejectWrite = true
        var writeAttempts = 0
        let store = SkillStore(rootDirectoryURL: root, onCatalogChange: {}, writeState: { bytes, url in
            writeAttempts += 1
            if rejectWrite { throw CocoaError(.fileWriteNoPermission) }
            try bytes.write(to: url, options: .atomic)
        })
        let id = try HanlinSkillID(validating: "composer-persistence")
        var displayedFailure: SkillStore.PersistenceFailure?
        let binding = HanlinComposerToolsRootView.skillEnabledBinding(id: id, store: store) {
            displayedFailure = $0
        }
        #expect(binding.wrappedValue && store.isStateAvailable)

        binding.wrappedValue = false
        #expect(writeAttempts == 1)
        #expect(binding.wrappedValue, "Failed persistence must not turn the displayed toggle off")
        #expect(displayedFailure?.kind == .write)
        #expect(displayedFailure == store.persistenceFailure)
        #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("state.json").path))

        HanlinComposerToolsRootView.reloadSkillState(store: store) { displayedFailure = $0 }
        #expect(writeAttempts == 1, "Reload must not retry the failed user mutation")
        #expect(displayedFailure == nil && store.isStateAvailable && binding.wrappedValue)

        rejectWrite = false
        binding.wrappedValue = false
        #expect(writeAttempts == 2 && !binding.wrappedValue && displayedFailure == nil)
        let reopened = SkillStore(rootDirectoryURL: root, onCatalogChange: {})
        #expect(!reopened.isSkillEnabled(id: id), "The next explicit toggle must survive reopening")
    }

    @Test func composerSkillRecoveryReadsOtherWindowWithoutReplayingStaleToggle() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("composer-skill-stale-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let writer = SkillStore(rootDirectoryURL: root, onCatalogChange: {})
        let observer = SkillStore(rootDirectoryURL: root, onCatalogChange: {})
        let first = try HanlinSkillID(validating: "composer-first")
        let second = try HanlinSkillID(validating: "composer-second")
        var displayedFailure: SkillStore.PersistenceFailure?
        let binding = HanlinComposerToolsRootView.skillEnabledBinding(id: second, store: observer) {
            displayedFailure = $0
        }
        #expect(binding.wrappedValue)
        try writer.setSkillEnabledPersisting(id: first, enabled: false)
        let saved = try Data(contentsOf: root.appendingPathComponent("state.json"))

        binding.wrappedValue = false
        #expect(displayedFailure?.kind == .staleState)
        #expect(displayedFailure == observer.persistenceFailure && !observer.isStateAvailable)
        #expect(try Data(contentsOf: root.appendingPathComponent("state.json")) == saved)

        HanlinComposerToolsRootView.reloadSkillState(store: observer) { displayedFailure = $0 }
        #expect(displayedFailure == nil && observer.isStateAvailable)
        #expect(!observer.isSkillEnabled(id: first), "Recovery must show the other window's actual commit")
        #expect(binding.wrappedValue, "Recovery must not repeat the rejected second toggle")
        #expect(try Data(contentsOf: root.appendingPathComponent("state.json")) == saved)
    }

    @Test func mountedPreferredToolsRefreshTitleArtworkAndAddedName() async throws {
        let key = HanlinToolIdentityKey.mcpTool("hf01-host", "lookup")
        let initial = HanlinSkillToolReference(name: "hf01_lookup", title: "Original host title",
            symbol: "circle.fill", presentationIconKey: key)
        let state = PreferredToolsHostState(names: [initial.name], tools: [initial])
        let mounted = UIHostingController(rootView: PreferredToolsHostFixture(state: state))
        let container = UIViewController()
        let previousKeyWindow = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.flatMap(\.windows).first(where: \.isKeyWindow)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 360, height: 600))
        window.rootViewController = container
        container.addChild(mounted)
        mounted.view.frame = CGRect(x: 20, y: 80, width: 320, height: 160)
        container.view.addSubview(mounted.view)
        mounted.didMove(toParent: container)
        // Keep other native fixtures' keyboard/focus owner while yielding.
        // A visible non-key window is sufficient for the rendered comparison.
        window.isHidden = false
        defer {
            let ownedKeyWindow = window.isKeyWindow
            window.isHidden = true
            window.rootViewController = nil
            if ownedKeyWindow, let previousKeyWindow, !previousKeyWindow.isHidden {
                previousKeyWindow.makeKey()
            }
        }

        let original = try await matchingPreferredToolsSnapshot(
            mounted, in: container, expected: .init(names: state.names, tools: state.tools))

        // The same hosting controller, row identity and preferred-name list
        // remain mounted. Only the live host's observable descriptors change.
        let renamed = HanlinSkillToolReference(name: initial.name, title: "Updated host title",
            symbol: "circle.fill", presentationIconKey: key)
        state.tools = [renamed]
        let retitled = try await matchingPreferredToolsSnapshot(
            mounted, in: container, expected: .init(names: state.names, tools: state.tools))
        #expect(retitled != original, "The mounted original label must show the changed title")

        let redrawn = HanlinSkillToolReference(name: initial.name, title: renamed.title,
            symbol: "triangle.fill", presentationIconKey: key)
        state.tools = [redrawn]
        let newArtwork = try await matchingPreferredToolsSnapshot(
            mounted, in: container, expected: .init(names: state.names, tools: state.tools))
        #expect(newArtwork != retitled, "The original identity icon must show the changed artwork")

        let added = HanlinSkillToolReference(name: "hf01_added", title: "New preferred host tool",
            symbol: "book.fill", presentationIconKey: HanlinToolIdentityKey.mcpTool("hf01-host", "added"))
        state.tools = [redrawn, added]
        state.names.append(added.name)
        let addedRow = try await matchingPreferredToolsSnapshot(
            mounted, in: container, expected: .init(names: state.names, tools: state.tools))
        #expect(addedRow != newArtwork, "A newly preferred name must resolve to the current host descriptor")
    }

    /// Compare the mounted original rows with a newly mounted original view of
    /// the expected host snapshot. This checks actual native rendering without
    /// exposing test callbacks in the product or inspecting a derived index.
    private func matchingPreferredToolsSnapshot(
        _ mounted: UIHostingController<PreferredToolsHostFixture>,
        in container: UIViewController,
        expected: PreferredToolsHostState
    ) async throws -> Data {
        let reference = UIHostingController(rootView: PreferredToolsHostFixture(state: expected))
        container.addChild(reference)
        reference.view.frame = CGRect(x: 20, y: 280, width: 320, height: 160)
        container.view.addSubview(reference.view)
        reference.didMove(toParent: container)
        defer {
            reference.willMove(toParent: nil)
            reference.view.removeFromSuperview()
            reference.removeFromParent()
        }

        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        var actual = Data()
        var consecutiveMatches = 0
        repeat {
            container.view.layoutIfNeeded()
            actual = try preferredToolsSnapshot(mounted.view)
            let target = try preferredToolsSnapshot(reference.view)
            if expected.readCount > 0 && actual == target {
                consecutiveMatches += 1
            } else {
                consecutiveMatches = 0
            }
            if consecutiveMatches == 2 { break }
            try await Task.sleep(for: .milliseconds(20))
        } while ContinuousClock.now < deadline
        try #require(consecutiveMatches == 2,
            "The existing mounted rows must match fresh native rows for the current host descriptors")
        return actual
    }

    private func preferredToolsSnapshot(_ view: UIView) throws -> Data {
        view.setNeedsLayout()
        view.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        var drawn = false
        let image = UIGraphicsImageRenderer(bounds: view.bounds, format: format).image { context in
            UIColor.white.setFill()
            context.fill(view.bounds)
            drawn = view.drawHierarchy(in: view.bounds, afterScreenUpdates: true)
        }
        try #require(drawn, "Capture the mounted native view, not an unrendered fixture")
        return try #require(image.pngData())
    }

    @Test func skillArtworkTracksStableIdentityAcrossTranslationsAndRevisions() {
        for skill in SystemSkillsProvider.systemSkills() {
            let id = skill.id.rawValue
            let symbol = HanlinComposerCapabilities.skillSymbol(id)
            #expect(UIImage(systemName: symbol) != nil)
            for language in ["he", "en"] {
                let descriptor = HanlinComposerCapabilityDescriptor(
                    reference: .init(kind: .skill, sourceID: "hanlin.skills", capabilityID: id, revision: UUID().uuidString),
                    title: ComposerTemplateCopy.text("skill." + id, language: language), systemImage: symbol)
                #expect(descriptor.toolIdentityKey == HanlinToolIdentityKey.skill(id))
                #expect(descriptor.toolIdentityKey != HanlinToolIdentityKey.tool(id))
            }
        }
        #expect(HanlinComposerCapabilities.skillSymbol("weather") == "cloud.sun")
        #expect(HanlinComposerCapabilities.skillSymbol("custom-skill") == "sparkles.rectangle.stack")
    }

    @Test func originalTemplatesResolveInBothLanguagesWithoutRewritingStorage() {
        for template in PromptRepo.builtInTemplates {
            let prompt = PromptRepo(name: template.name, content: template.content)
            let he = prompt.presentation(language: "he-IL")
            let en = prompt.presentation(language: "en-US")
            #expect(he.name.range(of: "[א-ת]", options: .regularExpression) != nil)
            #expect(he.content.range(of: "[א-ת]", options: .regularExpression) != nil)
            #expect(en.name != he.name)
            #expect(!en.content.isEmpty)
            #expect(en.content.range(of: "[一-龥]", options: .regularExpression) == nil)
            #expect(prompt.presentation(language: "zh-Hans").content == template.content)
            #expect(prompt.content == template.content)
            #expect(prompt.name == template.name)
            prompt.content = "我的自定义内容"
            #expect(prompt.presentation(language: "he").content == "我的自定义内容")
            #expect(prompt.presentation(language: "en").name == template.name)
        }
    }

    @Test func editingOneSeedFieldPreservesTheOtherVisibleField() {
        let template = PromptRepo.builtInTemplates[0]
        let prompt = PromptRepo(name: template.name, content: template.content)
        let displayed = prompt.presentation()
        prompt.editName("My template")
        #expect(prompt.name == "My template")
        #expect(prompt.content == displayed.content)
        prompt.editContent("My own text")
        #expect(prompt.presentation(language: "he").content == "My own text")
    }

    @Test func nativeCaretAndSelectedTextSurviveInsertion() throws {
        let editor = UITextView()
        let anchor = HanlinPromptEditorAnchor()
        anchor.observe(editor, event: .attached)
        let draft = "שלום 👩🏽‍💻 world"
        editor.text = draft
        editor.selectedRange = (draft as NSString).range(of: "world")
        let edit = try #require(anchor.inserting("תרגם", into: draft))
        #expect(edit.text == "שלום 👩🏽‍💻 תרגם\nworld")
        #expect(edit.selection == NSRange(location: "שלום 👩🏽‍💻 תרגם\n".utf16.count, length: 0))
        editor.selectedRange = NSRange(location: 0, length: 0)
        #expect(anchor.inserting("Read", into: draft)?.text == "Read\n" + draft)
        #expect(anchor.inserting("Read", into: "different draft")?.text == "different draft\nRead")
        #expect(anchor.inserting(" \n", into: draft) == nil)
        anchor.observe(editor, event: .detached)
        #expect(anchor.inserting("Read", into: "")?.text == "Read")
    }

    @Test func builtInSkillLabelsAreTranslatedButAnOverrideKeepsItsOwnTitle() throws {
        for skill in SystemSkillsProvider.systemSkills() {
            let key = "skill." + skill.id.rawValue
            #expect(ComposerTemplateCopy.text(key, language: "he").range(of: "[א-ת]", options: .regularExpression) != nil)
            #expect(ComposerTemplateCopy.text(key, language: "en") != key)
        }
        let custom = try HanlinSkillDescriptor(id: HanlinSkillID(validating: "weather"),
            title: "我的天气", summary: "Personal", instructions: .inline("User content"))
        #expect(custom.composerDisplayTitle == "我的天气")
        #expect(HanlinModelDisplayName.messageLabel("未知") == ComposerTemplateCopy.text("model.unknown"))
        #expect(HanlinModelDisplayName.messageLabel("My model") == "My model")
    }
}

@MainActor
@Observable
private final class PreferredToolsHostState {
    var names: [String]
    var tools: [HanlinSkillToolReference]
    @ObservationIgnored private(set) var readCount = 0

    init(names: [String], tools: [HanlinSkillToolReference]) {
        self.names = names
        self.tools = tools
    }

    func availableTools() -> [HanlinSkillToolReference] {
        readCount += 1
        return tools
    }
}

@MainActor
private struct PreferredToolsHostFixture: View {
    let state: PreferredToolsHostState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SkillPreferredToolRows(names: state.names)
        }
        .environment(\.hanlinSkillTools, { state.availableTools() })
        .padding(12)
        .frame(width: 320, height: 160, alignment: .topLeading)
        .background(Color.white)
        .environment(\.colorScheme, .light)
        .environment(\.layoutDirection, .leftToRight)
        .environment(\.locale, Locale(identifier: "en"))
        .environment(\.dynamicTypeSize, .medium)
        .transaction { $0.animation = nil }
        .ignoresSafeArea()
    }
}
