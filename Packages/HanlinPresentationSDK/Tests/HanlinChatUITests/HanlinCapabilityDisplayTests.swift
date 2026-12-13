import Foundation
import HanlinPlatformContracts
import Testing
@testable import HanlinChatUI

@Suite("Composer presentation uses the saved configuration")
struct HanlinCapabilityDisplayTests {
    private let descriptor = HanlinComposerCapabilityDescriptor(
        reference: .init(kind: .miniApp, sourceID: "private.provider", capabilityID: "internal_tool", revision: "1"),
        title: "Library", summary: "Instructions only the model should see",
        actions: [.init(id: "private_action", title: "Look up")],
        configuration: .init(panels: [.init(id: "options", title: "Options", fields: [
            .init(key: "source", title: "Library", kind: .choice, options: [.init(id: "private_option", title: "Books")]),
            .init(key: "when", title: "When", kind: .dateTime),
            .init(key: "query", title: "Search", kind: .text)
        ])]))

    private func summary(_ attachment: HanlinCapabilityAttachment, locale: String = "en_US") -> String {
        HanlinCapabilityDisplay.summary(attachment, descriptor: descriptor,
                                        locale: Locale(identifier: locale), timeZone: .gmt)
    }

    @Test func localizedDatesAndLabelsNeverRewriteThePayload() throws {
        var value = descriptor.makeAttachment(actionID: "private_action")
        value.setValue(.string("private_option"), forKey: "source")
        value.setValue(.string("2026-12-03T18:50:00.000Z"), forKey: "when")
        let original = value
        for locale in ["en_US", "he_IL"] {
            let text = summary(value, locale: locale)
            #expect(text.contains("Look up · Books"))
            #expect(text.contains("2026"))
            #expect(!text.contains("T18:50"))
            #expect(!text.contains("private"))
            #expect(!text.contains("Instructions"))
        }
        #expect(value == original)
        let restored = try JSONDecoder().decode(HanlinCapabilityAttachment.self, from: JSONEncoder().encode(value))
        #expect(summary(restored) == summary(original))
        #expect(restored == original)
    }

    @Test func editsReplaceOldDetailsAndUnavailableMetadataNeverFallsBackToKeys() {
        var value = descriptor.makeAttachment(actionID: "retired_action")
        value.setValue(.string("retired_option"), forKey: "source")
        #expect(summary(value).isEmpty)
        value.setValue(.string("דוד"), forKey: "query")
        #expect(summary(value) == "דוד")
        value.setValue(.string("שרה"), forKey: "query")
        #expect(summary(value) == "שרה")
        value.reference.revision = "different"
        #expect(summary(value).isEmpty)
    }

    @Test func constrainedWindowReclaimsSpacingWithoutMovingTheControlsOffscreen() {
        let compact = HanlinMorphGeometry.panelSpacingScale(availableHeight: 240, accessoryHeight: 0,
                                                            inputHeight: 102, toolbarHeight: 44)
        #expect(compact >= 0 && compact < 1)
        #expect(abs(240 - 102 - 44 - 13 - 72 * compact - 80) < 0.001)
        #expect(HanlinMorphGeometry.panelSpacingScale(availableHeight: 800, accessoryHeight: 60,
                                                      inputHeight: 102, toolbarHeight: 44) == 1)
    }

    @MainActor
    @Test(arguments: ["Look up", "look UP", "private_action", "  Look up  "])
    func pickerFindsAnExistingChildActionWithoutChangingItsParent(_ query: String) {
        let selected = descriptor.makeAttachment(actionID: "private_action")
        let results = HanlinCapabilityPicker.matchingCapabilities([descriptor], query: query)
        #expect(results == [descriptor])
        #expect(results.first?.actions == descriptor.actions)
        #expect(results.first?.makeAttachment(actionID: selected.actionID).reference == selected.reference)
        #expect(selected.actionID == "private_action")
    }

    @MainActor
    @Test func pickerFindsHebrewActionLabelsAndActionDescriptions() {
        let hebrew = HanlinComposerCapabilityDescriptor(
            reference: .init(kind: .miniApp, sourceID: "saved.library", capabilityID: "assistantTools"),
            title: "Library",
            actions: [.init(id: "lookup_original_source", title: "חיפוש במאגר",
                            summary: "Find sources from the original collection")])
        for query in ["חיפוש", "original collection", "lookup_original_source"] {
            #expect(HanlinCapabilityPicker.matchingCapabilities([hebrew], query: query) == [hebrew])
        }
        #expect(hebrew.composerDisplayName == "Library",
                "Searchable action metadata must not replace the visible parent label")
        #expect(hebrew.actions.first?.composerDisplayName == "חיפוש במאגר")
    }

    @MainActor
    @Test func pickerPreservesOrderingIndependentProvidersAndExistingParentSearch() {
        let other = HanlinComposerCapabilityDescriptor(
            reference: .init(kind: .miniApp, sourceID: "another.provider", capabilityID: "other_tool"),
            title: "Second collection",
            actions: [.init(id: "private_action", title: "Look up"),
                      .init(id: "another_match", title: "Look up another source")])
        let catalog = [other, descriptor]
        #expect(HanlinCapabilityPicker.matchingCapabilities(catalog, query: " \n ") == catalog)
        #expect(HanlinCapabilityPicker.matchingCapabilities(catalog, query: "Look up") == catalog,
                "Multiple matching actions must not duplicate or reorder their original parents")
        #expect(HanlinCapabilityPicker.matchingCapabilities(catalog, query: "Library") == [descriptor])
        #expect(HanlinCapabilityPicker.matchingCapabilities(catalog, query: "internal_tool") == [descriptor])
        #expect(HanlinCapabilityPicker.matchingCapabilities(catalog, query: "no such capability").isEmpty)
        let first = other.makeAttachment(actionID: "private_action")
        let second = descriptor.makeAttachment(actionID: "private_action")
        #expect(first.reference != second.reference && first.selectionKey != second.selectionKey)
        #expect(other.actions.count == 2 && descriptor.actions.count == 1)
    }
}
