import AppIntents
import Foundation

/// Requests cancellation for one exact invocation in the current host's store.
/// The recorded status is a snapshot, not a promise that running work has stopped.
public struct HanlinCancelInvocationIntent: AppIntent {
    #if compiler(>=6.4)
    @available(iOS 27.0, macOS 27.0, macCatalyst 27.0, tvOS 27.0, watchOS 27.0, visionOS 27.0, *)
    public static var allowedExecutionTargets: IntentExecutionTargets {
        [.main, .appIntentsExtension]
    }
    #endif

    public static let title = LocalizedStringResource("Request MiniApp Cancellation", table: "HanlinAppIntents")
    public static let description = IntentDescription(LocalizedStringResource("Requests cancellation for an exact MiniApp invocation without opening the app. Returns its recorded status; running work may still finish.", table: "HanlinAppIntents"))
    public static let supportedModes: IntentModes = [.background]

    @Parameter(title: LocalizedStringResource("Invocation", table: "HanlinAppIntents"))
    public var invocationID: String

    public init() { invocationID = "" }
    public init(invocationID: UUID) { self.invocationID = invocationID.uuidString }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let id = try HanlinInvocationResultFile.invocationID(from: invocationID)
        try Task.checkCancellation()
        let store = try HanlinScriptExtensionStore()
        return .result(value: try Self.requestCancellation(id, from: store))
    }

    static func requestCancellation(_ id: UUID, from store: HanlinScriptExtensionStore) throws -> String {
        try Task.checkCancellation()
        do {
            // The original store cancels queued work, requests cancellation of
            // running work, and leaves every terminal receipt unchanged.
            return try store.requestCancellation(id).status.rawValue
        } catch HanlinInvocationQueueError.missingCommand {
            throw HanlinGetInvocationResultError.missing
        }
    }
}
