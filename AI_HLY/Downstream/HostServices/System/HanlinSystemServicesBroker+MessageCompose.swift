#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(MessageUI)
import Foundation
import HanlinScriptDeviceServices

extension HanlinSystemServicesBroker {
    /// This returns an unpresented native controller. Only the original visible
    /// UI may present it after the user's action. No JSON value changes context
    /// authority, supplies an absolute path, or triggers a Send operation.
    @MainActor
    public func prepareMessageComposition(
        _ request: HanlinAppleMessageComposeRequest,
        authorizedInputs: [HanlinAppleResourceInput] = [],
        context: HanlinHostCallContext
    ) async throws -> HanlinAppleMessageComposePresentation {
        try request.validate()
        guard request.channel != nil else {
            throw HanlinHostServiceError.invalidRequest("A native composition operation is required.")
        }
        try requireMessageComposeAuthority(request, context: context)
        let prepared = try await HanlinAppleMessageComposeService.prepare(request, authorizedInputs: authorizedInputs)
        do {
            try requireMessageComposeAuthority(request, context: context)
            return prepared
        } catch {
            prepared.invalidate()
            throw error
        }
    }

    nonisolated private func requireMessageComposeAuthority(
        _ request: HanlinAppleMessageComposeRequest, context: HanlinHostCallContext
    ) throws {
        try Task.checkCancellation()
        try requireCapability("message_compose", in: context)
        try requireAppleOperation(request.operation.operationID, context: context)
        guard context.canPresentUI else {
            throw HanlinHostServiceError.invalidCallerContext(
                "Message composition requires the original active visible UI context.")
        }
        if !(request.attachments ?? []).isEmpty {
            try requireCapability("files", in: context)
        }
    }
}
#endif
