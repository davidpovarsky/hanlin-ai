import Foundation
import HanlinScriptDeviceServices

extension HanlinSystemServicesBroker {
    /// Called only after the original executeApple route validates schema,
    /// operation scope and the existing health capability. It owns no store,
    /// permission registry, artifact registry or alternate dispatcher.
    func executeHealthRequest(_ request: HanlinHealthRequest, context: HanlinHostCallContext,
                              progress: HanlinAppleHealthService.ProgressHandler? = nil) async throws -> HanlinHealthResult {
        if request.operation == .requestAuthorization && !context.canPresentUI {
            throw HanlinHostServiceError.invalidCallerContext("Health authorization requires the original active UI context.")
        }
        return try await HanlinAppleHealthService.shared.execute(request, progress: progress)
    }
}
