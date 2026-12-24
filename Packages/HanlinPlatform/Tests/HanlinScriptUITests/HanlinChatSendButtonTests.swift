@testable import HanlinScriptUI
import Testing

@Suite("Shared send control")
struct HanlinChatSendButtonTests {
    @Test @MainActor func sendIsAnArrowAndNotATriangle() {
        #expect(HanlinChatSendButton.symbolName == "arrow.up.circle.fill")
    }
}
