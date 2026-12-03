import Foundation
import HanlinChatUI
import HanlinLocalization
import HanlinPlatformContracts
import Testing
import UIKit
@testable import AI_Hanlin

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
