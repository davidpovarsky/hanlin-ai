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
}
