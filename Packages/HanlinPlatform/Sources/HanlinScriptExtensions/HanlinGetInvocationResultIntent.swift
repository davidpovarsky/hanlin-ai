import AppIntents
import Foundation

/// Reads one already-recorded action result in the current host's App Group.
/// This action never admits, resumes or replays an invocation.
public struct HanlinGetInvocationResultIntent: AppIntent {
    #if compiler(>=6.4)
    @available(iOS 27.0, macOS 27.0, macCatalyst 27.0, tvOS 27.0, watchOS 27.0, visionOS 27.0, *)
    public static var allowedExecutionTargets: IntentExecutionTargets {
        [.main, .appIntentsExtension]
    }
    #endif

    public static let title = LocalizedStringResource("Get MiniApp Result", table: "HanlinAppIntents")
    public static let description = IntentDescription(LocalizedStringResource("Gets the recorded text, JSON or file result for an exact MiniApp invocation without opening the app or running the action again.", table: "HanlinAppIntents"))
    public static let supportedModes: IntentModes = [.background]

    @Parameter(title: LocalizedStringResource("Invocation", table: "HanlinAppIntents"))
    public var invocationID: String

    public init() { invocationID = "" }
    public init(invocationID: UUID) { self.invocationID = invocationID.uuidString }

    public func perform() async throws -> some IntentResult & ReturnsValue<IntentFile> {
        let id = try HanlinInvocationResultFile.invocationID(from: invocationID)
        try Task.checkCancellation()
        let store = try HanlinScriptExtensionStore()
        return .result(value: try HanlinInvocationResultFile.read(id, from: store))
    }
}
