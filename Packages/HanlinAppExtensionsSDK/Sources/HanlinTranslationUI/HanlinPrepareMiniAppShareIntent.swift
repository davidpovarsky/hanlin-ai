import AppIntents
import Foundation
import HanlinPlatformContracts
import HanlinScriptExtensions
import UniformTypeIdentifiers

/// Prepares a file for the system Share action. Preparation has no queue or UI
/// side effects. The selected entity is the existing native-presentation catalog.
public struct HanlinPrepareMiniAppShareIntent: AppIntent {
    #if compiler(>=6.4)
    @available(iOS 27.0, macOS 27.0, macCatalyst 27.0, tvOS 27.0, watchOS 27.0, visionOS 27.0, *)
    public static var allowedExecutionTargets: IntentExecutionTargets {
        [.main, .appIntentsExtension]
    }
    #endif

    public static let title = LocalizedStringResource("Prepare MiniApp Share", table: "HanlinAppIntents")
    public static let description = IntentDescription(LocalizedStringResource("Prepares an installed MiniApp request for the Share action. Share the file with MiniApps, then use its command.id with Get MiniApp Result.", table: "HanlinAppIntents"))
    public static let supportedModes: IntentModes = .background

    @Parameter(title: "MiniApp") public var miniApp: HanlinNativeSnippetEntity
    @Parameter(title: "Text", default: "") public var text: String
    @Parameter(title: "Parameters JSON", default: "null") public var parametersJSON: String

    public init() {}

    public func perform() async throws -> some IntentResult & ReturnsValue<IntentFile> {
        try Task.checkCancellation()
        let parameters = try HanlinShortcutValueCodec.decode(
            parametersJSON, as: .json, limits: .canonical)
        let now = Date.now
        let request = try HanlinSharedMiniAppRequest.prepare(
            identity: miniApp.identity, actionID: miniApp.actionName,
            inputText: text, parameters: parameters,
            store: HanlinScriptExtensionStore(), now: now,
            expiresAt: now.addingTimeInterval(1_800))
        return .result(value: IntentFile(
            data: try request.encoded(), filename: HanlinSharedMiniAppRequest.filename, type: .json))
    }
}
