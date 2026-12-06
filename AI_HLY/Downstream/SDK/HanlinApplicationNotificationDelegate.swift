import Foundation
import HanlinHostContracts

/// Preserve the public AI/SDK delegate and its original registered host routing.
/// The shared scripting delegate owns OS delivery and previous-delegate forwarding.
@MainActor
public final class HanlinNotificationApplicationDelegate: HanlinScriptingNotificationApplicationDelegate {
    override func registerAgentTriggerBackgroundTaskFromHost() -> Bool {
        HanlinApplicationContext.registerAgentTriggerBackgroundTaskFromHost()
    }

    override func receiveAgentTriggerEvent(_ event: HanlinAgentTriggerEvent) async throws -> [UUID]? {
        guard let context = HanlinApplicationContextRegistry.soleContext() else { return nil }
        return try await context.receiveAgentTriggerEvent(event)
    }
}
