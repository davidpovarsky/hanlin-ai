import HanlinExtensionContracts
import AppIntents
import Foundation
import WidgetKit

public struct HanlinGenericWidgetActionIntent: AppIntent {
    public static let title: LocalizedStringResource = "Hanlin Widget Action"
    public static let isDiscoverable = false
    public static let openAppWhenRun = false
    @Parameter(title: "Widget action") public var commandJSON: String
    public init() { commandJSON = "" }
    public init(command: HanlinWidgetActionCommand) throws {
        commandJSON = String(decoding: try JSONEncoder().encode(command), as: UTF8.self)
    }
    public func perform() async throws -> some IntentResult {
        guard commandJSON.utf8.count <= 256 * 1_024 else { throw HanlinWidgetActionError.invalidIdentity }
        let command = try JSONDecoder().decode(HanlinWidgetActionCommand.self, from: Data(commandJSON.utf8))
        let host = try HanlinExtensionHostConfiguration.load()
        let kind = try host.requireWidgetKind()
        let store = try HanlinScriptExtensionStore(hostConfiguration: host)
        let executionControl = HanlinScriptWidgetExecutionControl()
        let invocation = command
        _ = try await executionControl.perform {
            try HanlinWidgetActionExecutor.perform(invocation, store: store, executionControl: executionControl)
        }
#if os(iOS)
        if command.context.engine == .scriptwidget {
            try await HanlinScriptWidgetLiveActivityController.refresh(store: store, identity: command.context.identity)
            ControlCenter.shared.reloadControls(ofKind: HanlinScriptWidgetControlCatalog.buttonKind)
            ControlCenter.shared.reloadControls(ofKind: HanlinScriptWidgetControlCatalog.toggleKind)
        }
#endif
        WidgetCenter.shared.reloadTimelines(ofKind: kind)
        return .result()
    }
}

/// SDK SetValueIntent supplies the intended Boolean; repeated on/off requests
/// set that value rather than interpreting a string or blindly flipping it.
public struct HanlinSetWidgetValueIntent: SetValueIntent {
    public static let title: LocalizedStringResource = "Set Hanlin Widget Value"
    public static let isDiscoverable = false
    public static let openAppWhenRun = false
    @Parameter(title: "Widget action") public var commandJSON: String
    @Parameter(title: "Value") public var value: Bool
    public init() { commandJSON = ""; value = false }
    public init(command: HanlinWidgetActionCommand, value: Bool) throws {
        commandJSON = String(decoding: try JSONEncoder().encode(command), as: UTF8.self)
        self.value = value
    }
    public func perform() async throws -> some IntentResult {
        guard commandJSON.utf8.count <= 256 * 1_024 else { throw HanlinWidgetActionError.invalidIdentity }
        var command = try JSONDecoder().decode(HanlinWidgetActionCommand.self, from: Data(commandJSON.utf8))
        command.desiredValue = value
        let host = try HanlinExtensionHostConfiguration.load()
        let kind = try host.requireWidgetKind()
        let store = try HanlinScriptExtensionStore(hostConfiguration: host)
        let executionControl = HanlinScriptWidgetExecutionControl()
        let invocation = command
        _ = try await executionControl.perform {
            try HanlinWidgetActionExecutor.perform(invocation, store: store, executionControl: executionControl)
        }
#if os(iOS)
        if command.context.engine == .scriptwidget {
            try await HanlinScriptWidgetLiveActivityController.refresh(store: store, identity: command.context.identity)
            ControlCenter.shared.reloadControls(ofKind: HanlinScriptWidgetControlCatalog.buttonKind)
            ControlCenter.shared.reloadControls(ofKind: HanlinScriptWidgetControlCatalog.toggleKind)
        }
#endif
        WidgetCenter.shared.reloadTimelines(ofKind: kind)
        return .result()
    }
}
#if os(iOS)
extension HanlinGenericWidgetActionIntent: LiveActivityIntent {}
extension HanlinSetWidgetValueIntent: LiveActivityIntent {}
#endif

/// Ordinary Widget callbacks use their own intent identity so the system does
/// not inherit the existing LiveActivityIntent execution requirement.
public struct HanlinWidgetExtensionActionIntent: AppIntent {
    public static let title: LocalizedStringResource = "Hanlin Widget Action"
    public static let isDiscoverable = false
    public static var supportedModes: IntentModes { .background }
#if os(iOS)
    public static var allowedExecutionTargets: IntentExecutionTargets { .widgetKitExtension }
#endif

    @Parameter(title: "Widget action") public var commandJSON: String

    public init() { commandJSON = "" }

    public init(wrapping intent: HanlinGenericWidgetActionIntent) throws {
        _ = try widgetExtensionCommand(intent.commandJSON)
        commandJSON = intent.commandJSON
    }

    public func perform() async throws -> some IntentResult {
        try await validatedIntent().perform()
    }

    /// Revalidate parameters restored by App Intents before using the original
    /// executor. Copy the serialized command without changing its nonce or data.
    func validatedIntent() throws -> HanlinGenericWidgetActionIntent {
        _ = try widgetExtensionCommand(commandJSON)
        var intent = HanlinGenericWidgetActionIntent()
        intent.commandJSON = commandJSON
        return intent
    }
}

public struct HanlinSetExtensionWidgetValueIntent: SetValueIntent {
    public static let title: LocalizedStringResource = "Set Hanlin Widget Value"
    public static let isDiscoverable = false
    public static var supportedModes: IntentModes { .background }
#if os(iOS)
    public static var allowedExecutionTargets: IntentExecutionTargets { .widgetKitExtension }
#endif

    @Parameter(title: "Widget action") public var commandJSON: String
    @Parameter(title: "Value") public var value: Bool

    public init() { commandJSON = ""; value = false }

    public init(wrapping intent: HanlinSetWidgetValueIntent) throws {
        _ = try widgetExtensionCommand(intent.commandJSON)
        commandJSON = intent.commandJSON
        value = intent.value
    }

    public func perform() async throws -> some IntentResult {
        try await validatedIntent().perform()
    }

    func validatedIntent() throws -> HanlinSetWidgetValueIntent {
        _ = try widgetExtensionCommand(commandJSON)
        var intent = HanlinSetWidgetValueIntent()
        intent.commandJSON = commandJSON
        intent.value = value
        return intent
    }
}

private func widgetExtensionCommand(_ commandJSON: String) throws -> HanlinWidgetActionCommand {
    guard commandJSON.utf8.count <= 256 * 1_024 else { throw HanlinWidgetActionError.invalidIdentity }
    let command = try JSONDecoder().decode(HanlinWidgetActionCommand.self, from: Data(commandJSON.utf8))
    let context = command.context
    let liveActivity = context.environment["liveActivity"]
    guard context.engine == .expo || context.engine == .scriptwidget,
          context.presentation == nil,
          liveActivity == nil || liveActivity == .bool(false) else {
        throw HanlinWidgetActionError.invalidIdentity
    }
    return command
}
