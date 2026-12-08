import SwiftUI
// Nonshipping host only. Original contract tests do not drive UI.
@main
struct HanlinRequestFileHost: App {
    var body: some Scene {
        WindowGroup {
            Color.clear.task { NativeLinkIdentity.record() }
                .accessibilityIdentifier("hanlin.requestFile.unit11.testHost")
        }
    }
}
