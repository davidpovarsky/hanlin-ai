import AppIntents
import Foundation

/// Reads one already-recorded action result in the current host's App Group.
/// This action never admits, resumes or replays an invocation.
public struct HanlinGetInvocationResultIntent: AppIntent {
    public static let title = LocalizedStringResource("Get MiniApp Result", table: "HanlinAppIntents")
    public static let description = IntentDescription(LocalizedStringResource("Gets the recorded text, JSON or file result for an exact MiniApp invocation without opening the app or running the action again.", table: "HanlinAppIntents"))
    public static let supportedModes: IntentModes = [.background]

    @Parameter(title: LocalizedStringResource("Invocation", table: "HanlinAppIntents"))
    public var invocationID: String

    public init() { invocationID = "" }
    public init(invocationID: UUID) { self.invocationID = invocationID.uuidString }

    public func perform() async throws -> some IntentResult & ReturnsValue<IntentFile> {
        let id = try HanlinInvocationResultFile.invocationID(from: invocationID)
        let store = try HanlinScriptExtensionStore()
        return .result(value: try HanlinInvocationResultFile.read(id, from: store))
    }
}
