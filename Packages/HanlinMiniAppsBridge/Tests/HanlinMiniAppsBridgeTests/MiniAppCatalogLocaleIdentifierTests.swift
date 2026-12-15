import Foundation
import Testing
import HanlinMiniAppsBridge

@Suite("MiniApp catalog locale identifier aliases")
struct MiniAppCatalogLocaleIdentifierTests {
    @Test(arguments: ["en_GB", "zh_Hans", "sr_Latn_RS"])
    func canonicalLocaleKeysResolveBeforeLanguageFallback(_ identifier: String) throws {
        let fixtures: [String: (canonical: String, language: String)] = [
            "en_GB": ("en-GB", "en"),
            "zh_Hans": ("zh-Hans", "zh"),
            "sr_Latn_RS": ("sr-Latn-RS", "sr")
        ]
        let fixture = try #require(fixtures[identifier])
        let item = MiniAppCatalogItem(
            id: "localized.catalog",
            title: "Fallback title",
            subtitle: "Fallback subtitle",
            localizedTitles: [
                fixture.canonical: "Specific title",
                fixture.language: "Language title"
            ],
            localizedSubtitles: [
                fixture.canonical: "Specific subtitle",
                fixture.language: "Language subtitle"
            ]
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(item)
        let decoded = try JSONDecoder().decode(MiniAppCatalogItem.self, from: data)
        let locale = Locale(identifier: identifier)

        #expect(locale.identifier.replacingOccurrences(of: "_", with: "-") == fixture.canonical)
        #expect(decoded == item)
        #expect(try encoder.encode(decoded) == data)
        #expect(decoded.title(locale: Locale(identifier: fixture.language)) == "Language title")
        #expect(decoded.subtitle(locale: Locale(identifier: fixture.language)) == "Language subtitle")
        #expect(decoded.title(locale: locale) == "Specific title")
        #expect(decoded.subtitle(locale: locale) == "Specific subtitle")
    }

    @Test
    func originalExactIdentifierKeepsPrecedenceOverItsCanonicalAlias() {
        let locale = Locale(identifier: "en_GB")
        let item = MiniAppCatalogItem(
            id: "localized.exact-precedence",
            title: "Fallback title",
            subtitle: "Fallback subtitle",
            localizedTitles: [
                "en_GB": "Original exact title",
                "en-GB": "Canonical title",
                "en": "Language title"
            ],
            localizedSubtitles: [
                "en_GB": "Original exact subtitle",
                "en-GB": "Canonical subtitle",
                "en": "Language subtitle"
            ]
        )

        #expect(locale.identifier == "en_GB")
        #expect(item.title(locale: locale) == "Original exact title")
        #expect(item.subtitle(locale: locale) == "Original exact subtitle")
    }
}

extension MiniAppCatalogLocaleIdentifierTests {
    @Test func calendarPreferencesDoNotHideRegionalLabels() {
        let item = MiniAppCatalogItem(
            id: "localized.calendar",
            title: "Fallback",
            localizedTitles: ["he-IL": "Regional", "he": "Language"],
            localizedSubtitles: ["he-IL": "Regional subtitle", "he": "Language subtitle"]
        )
        let locale = Locale(identifier: "he_IL@calendar=hebrew")
        #expect(item.title(locale: locale) == "Regional")
        #expect(item.subtitle(locale: locale) == "Regional subtitle")
    }

    @Test func explicitScriptWinsOverLanguageWhenRegionIsUnavailable() {
        let item = MiniAppCatalogItem(
            id: "localized.script",
            title: "Fallback",
            localizedTitles: ["zh-Hant": "Traditional", "zh": "Language"],
            localizedSubtitles: ["zh": "Language subtitle"]
        )
        let locale = Locale(identifier: "zh_Hant_TW")
        #expect(item.title(locale: locale) == "Traditional")
        #expect(item.subtitle(locale: locale) == "Language subtitle")
        #expect(item.title(locale: Locale(identifier: "zh_Hans_CN")) == "Language")
        #expect(item.subtitle(locale: Locale(identifier: "en_GB")) == nil)
    }
}
