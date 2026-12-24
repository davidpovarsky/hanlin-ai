import Foundation
import Testing
import HanlinLocalization

@Suite("Original SDK resource ownership")
struct HanlinLocalizationTests {
    @Test func resourceBundleIsIndependentOfHost() {
        #expect(HanlinLocalization.bundle.bundleURL != Bundle.main.bundleURL)
        #expect(FileManager.default.fileExists(atPath: HanlinLocalization.bundle.bundleURL.path))
    }

    #if canImport(Darwin)
    @Test func deferredOriginalTitleKeepsItsTableLocaleAndBundle() {
        let locale = Locale(identifier: "he")
        let resource = HanlinLocalization.resource("Response stopped",
            table: "RuntimeLocalizable", locale: locale)
        #expect(resource.key == "Response stopped")
        #expect(resource.table == "RuntimeLocalizable")
        #expect(resource.locale == locale)
        #expect(String(localized: resource) == "התגובה נעצרה")
    }

    @Test(arguments: ["en", "he", "zh-Hans"])
    func originalTranslationTablesRemainAvailable(locale: String) throws {
        let languageURL = try #require(HanlinLocalization.bundle.url(forResource: locale, withExtension: "lproj"))
        let language = try #require(Bundle(url: languageURL))
        let expected: [String: [String]] = [
            "en": ["Thinking & tools", "MCP Servers", "Response stopped"],
            "he": ["חשיבה וכלים", "שרתי MCP", "התגובה נעצרה"],
            "zh-Hans": ["思考与工具", "MCP 服务器", "回复已停止"]
        ]
        let values = try #require(expected[locale])
        for (index, entry) in [("Localizable", "Thinking & tools"),
                               ("MCPLocalizable", "MCP Servers"),
                               ("RuntimeLocalizable", "Response stopped")].enumerated() {
            #expect(language.localizedString(forKey: entry.1, value: nil, table: entry.0) == values[index])
        }
    }

    /// The composer's model capsule before a model is there. The keys are Chinese,
    /// so a missing translation shows Chinese in every other language.
    @Test(arguments: [("en", "Select Model", "Loading models…"), ("he", "בחירת מודל", "טוען מודלים…")])
    func modelCapsulePlaceholdersAreTranslated(locale: String, select: String, loading: String) throws {
        let url = try #require(HanlinLocalization.bundle.url(forResource: locale, withExtension: "lproj"))
        let language = try #require(Bundle(url: url))
        #expect(language.localizedString(forKey: "选择模型", value: nil, table: "Localizable") == select)
        #expect(language.localizedString(forKey: "加载模型...", value: nil, table: "Localizable") == loading)
    }
    #endif
}

#if canImport(Darwin)
/// `.serialized`: the names are one process-wide setting.
@Suite("Names the host gives", .serialized)
struct HanlinHostNamesTests {
    @Test func aHostThatSetsNothingKeepsHanlin() {
        #expect(HanlinHostNames() == HanlinHostNames(assistant: "Hanlin", application: "Hanlin"))
    }

    /// Fails when a sentence that takes the name is given it as a literal again,
    /// or when a translation loses the place of the name.
    @Test(arguments: ["en", "he", "zh-Hans"])
    func sentencesTakeTheNameInEveryLanguage(locale: String) throws {
        let url = try #require(HanlinLocalization.bundle.url(forResource: locale, withExtension: "lproj"))
        let language = try #require(Bundle(url: url))
        let sentences = [
            ("Localizable", "Use %@'s automatic caching policy for this provider."),
            ("Localizable", "Use the provider's defaults without %@'s cache hints."),
            ("MCPLocalizable", "This package contains executable JavaScript and will run inside %@'s application sandbox. Install only packages you trust."),
            ("AlarmNativeTools", "Allow alarms for %@ in Settings to control this alarm."),
            ("AlarmNativeTools", "Manage your %@ alarms"),
            ("AlarmNativeTools", "View and control alarms and timers created by %@."),
            ("AlarmNativeTools", "%@ needs permission to show and control its alarms."),
            ("AlarmNativeTools", "Your %@ alarms and timers appear here.")
        ]
        for (table, key) in sentences {
            let sentence = language.localizedString(forKey: key, value: "missing", table: table)
            #expect(sentence.components(separatedBy: "%@").count == 2, "\(locale): \(key)")
            #expect(!sentence.contains("Hanlin"), "\(locale): \(key)")
        }
    }
}
#endif

#if canImport(SwiftUI)
import SwiftUI

@MainActor
@Suite("Native localized control public boundary")
struct HanlinLocalizedControlTests {
    @Test func labelsKeepTheOriginalNativeTypes() {
        let _: Label<Text, Image> = Label(hanlin: "Done", systemImage: "checkmark")
        let _: Button<Text> = Button(hanlin: "Done") {}
        let _: Button<Label<Text, Image>> = Button(hanlin: "Done", systemImage: "checkmark") {}
        let _: Toggle<Text> = Toggle(hanlin: "Enabled", isOn: .constant(true))
        let _: Picker<Text, Int, Text> = Picker(hanlin: "Action", selection: .constant(0)) { Text(verbatim: "option") }
        let _: Menu<Text, Text> = Menu(hanlin: "Actions") { Text(verbatim: "option") }
        let _: Menu<Label<Text, Image>, Text> = Menu(hanlin: "Actions", systemImage: "ellipsis") { Text(verbatim: "option") }
        let _: Section<Text, Text, EmptyView> = Section(hanlin: "Sources") { Text(verbatim: "source") }
        let _: LabeledContent<Text, Text> = LabeledContent(hanlin: "Name", value: "host-owned value")
        let _: Link<Text> = Link(hanlin: "Open source", destination: URL(string: "https://example.com")!)
        let _: ProgressView<Text, EmptyView> = ProgressView(hanlin: "Loading")
        let _: TextField<Text> = TextField(hanlin: "Message", text: .constant("host-owned text"))
        let _: DatePicker<Text> = DatePicker(hanlin: "Start date", selection: .constant(.distantPast), displayedComponents: [.date])
        let _: DatePicker<Text> = DatePicker(hanlin: "End date", selection: .constant(.distantPast), in: Date.distantPast..., displayedComponents: [.date])
        let _: ContentUnavailableView<Label<Text, Image>, Text?, EmptyView> = ContentUnavailableView(
            hanlin: "Content unavailable", systemImage: "rectangle.slash", description: Text(verbatim: "description"))
        let _: Image = Image(hanlinAsset: "applogo")
        let _: Color = .hanlinHLBlue
        let _: Color = Color.hanlinHLBlue
        let _ = Text(verbatim: "original foreground").foregroundStyle(.hanlinHLOrange)
        let _ = Text(verbatim: "original background").background(.hanlinHLBlue)
        let _ = Circle().fill(.hanlinHLBlue)
        #expect(HanlinLocalization.bundle.bundleURL != Bundle.main.bundleURL)
    }
}
#endif

#if canImport(UIKit)
import UIKit

@MainActor
@Suite("Original iOS visual assets")
struct HanlinOriginalAssetTests {
    @Test func sharedAssetsLoadFromTheirCanonicalBundle() throws {
        // Preserve the original UIColor-taking Color initializer as well.
        let _: Color = Color(.hanlinHLBlue)
        for image in ["applogo", "defaultIcon", "prompt", "translate", "translate_circle"] {
            _ = try #require(UIImage(named: image, in: HanlinLocalization.bundle, compatibleWith: nil))
        }
        for color in ["HLBlue", "HLBluefont", "HLRed", "HLGreen"] {
            _ = try #require(UIColor(named: color, in: HanlinLocalization.bundle, compatibleWith: nil))
        }
    }
}
#endif
