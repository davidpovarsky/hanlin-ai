import SwiftUI
// Nonshipping host only. Original contract tests do not drive UI.
@main
struct HanlinSchemaQuotaHost: App {
    var body: some Scene {
        WindowGroup {
            Color.clear.task { NativeLinkIdentity.record() }
                .accessibilityIdentifier("hanlin.schemaQuota.unit59.testHost")
        }
    }
}
