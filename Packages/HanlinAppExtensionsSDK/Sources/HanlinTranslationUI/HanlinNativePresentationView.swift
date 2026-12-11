import AppIntents
import CryptoKit
import Foundation
import HanlinExpoWidgetNative
import HanlinPlatformContracts
import HanlinScriptExtensions
import SwiftUI

/// The same native renderer is used in a system snippet and the translation
/// extension. It consumes prepared values; SwiftUI never evaluates JavaScript.
public struct HanlinNativePresentationView: View {
    public let prepared: HanlinPreparedWidget
    public let actionBuilder: (HanlinWidgetActionCommand, SwiftUI.ButtonRole?, AnyView) -> AnyView

    public init(prepared: HanlinPreparedWidget,
                actionBuilder: @escaping (HanlinWidgetActionCommand, SwiftUI.ButtonRole?, AnyView) -> AnyView) {
        self.prepared = prepared
        self.actionBuilder = actionBuilder
    }

    @ViewBuilder public var body: some View {
        switch prepared {
        case let .scriptwidget(node, context):
            HanlinScriptWidgetElementView(node: node, context: context) { command, label in
                actionBuilder(command, nil, label)
            }
        case let .expo(node, context):
            if let object = node.toAny() as? [String: Any] {
                let child = HanlinExpoWidgetNative.render(node: object, resources: context.resources, toggleBuilder: { target, isOn, label in
                    guard context.actions.contains(where: { $0.id == target && $0.kind == .expoCallback }) else {
                        return AnyView(label.disabled(true))
                    }
                    return actionBuilder(.init(context: context, actionID: target,
                        nonce: UUID().uuidString, desiredValue: !isOn), nil, label)
                }) { target, role, label in
                    guard context.actions.contains(where: { $0.id == target && ($0.kind == .expoCallback || $0.kind == .reload) }) else {
                        return AnyView(label.disabled(true))
                    }
                    return actionBuilder(.init(context: context, actionID: target, nonce: UUID().uuidString), role, label)
                }
                AnyView(child)
            } else {
                Text("The native presentation returned an invalid view.", tableName: "HanlinAppIntents")
            }
        case let .failure(message):
            ContentUnavailableView {
                Label { Text("MiniApp", tableName: "HanlinAppIntents") } icon: {
                    Image(systemName: "exclamationmark.triangle")
                }
            } description: {
                Text(message)
            }
        case .legacy:
            Text("This presentation requires an active native renderer.", tableName: "HanlinAppIntents")
        }
    }
}

public struct HanlinNativePresentationContentView: View {
    public let request: HanlinNativePresentationRequest
    public let store: HanlinScriptExtensionStore
    public let storage: HanlinNativePresentationStorage
    public let onEffect: (HanlinNativePresentationEffect) -> Void
    /// Called after the original executor acknowledges the persisted revision.
    public let onExecution: (HanlinNativePresentationExecution) -> Void
    /// Clear any prior confirmation candidate when true; only onExecution
    /// supplies a new acknowledged candidate. Failures do not publish one.
    public let onLoadingChanged: (Bool) -> Void
    @State private var prepared: HanlinPreparedWidget?
    @State private var isLoading = false
    @State private var executingRequest: HanlinNativePresentationRequest?
    @State private var executionID: UUID?
    @State private var error: String?

    /// Preserves the original trailing-closure API for all existing surfaces.
    public init(request: HanlinNativePresentationRequest, store: HanlinScriptExtensionStore,
                storage: HanlinNativePresentationStorage = .shared,
                onEffect: @escaping (HanlinNativePresentationEffect) -> Void = { _ in }) {
        self.init(request: request, store: store, storage: storage,
                  onExecution: { _ in }, onLoadingChanged: { _ in }, onEffect: onEffect)
    }

    /// Hosts that commit results must explicitly observe both acknowledgement
    /// and loading transitions; optional closures would change legacy binding.
    public init(request: HanlinNativePresentationRequest, store: HanlinScriptExtensionStore,
                storage: HanlinNativePresentationStorage = .shared,
                onExecution: @escaping (HanlinNativePresentationExecution) -> Void,
                onLoadingChanged: @escaping (Bool) -> Void,
                onEffect: @escaping (HanlinNativePresentationEffect) -> Void = { _ in }) {
        self.request = request
        self.store = store
        self.storage = storage
        self.onEffect = onEffect
        self.onExecution = onExecution
        self.onLoadingChanged = onLoadingChanged
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if isLoading {
                ProgressView().accessibilityIdentifier("hanlin.nativePresentation.loading")
            }
            if let error {
                Text(error).foregroundStyle(.red)
                    .accessibilityIdentifier("hanlin.nativePresentation.error")
                Button { Task { await execute() } } label: {
                    Text("Try again", tableName: "HanlinAppIntents")
                }
                    .disabled(isLoading)
            }
            if let prepared {
                HanlinNativePresentationView(prepared: prepared) { command, role, label in
                    if let desired = command.desiredValue {
                        return AnyView(Toggle(isOn: Binding(get: { !desired }, set: { value in
                            var update = command
                            update.desiredValue = value
                            Task { await execute(update) }
                        })) { label }
                        .disabled(isLoading)
                        .accessibilityIdentifier("hanlin.nativePresentation.action." + command.actionID))
                    }
                    return AnyView(Button(role: role) {
                        Task { await execute(command) }
                    } label: { label }
                    .disabled(isLoading)
                    .accessibilityIdentifier("hanlin.nativePresentation.action." + command.actionID))
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("hanlin.nativePresentation.content")
            }
        }
        .task(id: request) { await execute() }
    }

    @MainActor private func execute(_ command: HanlinWidgetActionCommand? = nil) async {
        let currentRequest = request
        // A new .task(id:) must replace an in-flight older request. Blocking it
        // on a shared loading flag otherwise drops the user's new input.
        guard !isLoading || executingRequest != currentRequest else { return }
        let currentExecution = UUID()
        executionID = currentExecution
        executingRequest = currentRequest
        isLoading = true
        onLoadingChanged(true)
        error = nil
        if command == nil { prepared = nil }
        defer {
            if executionID == currentExecution {
                executionID = nil
                executingRequest = nil
                isLoading = false
                onLoadingChanged(false)
            }
        }
        let currentStore = store
        let currentStorage = storage
        let worker = Task.detached(priority: .userInitiated) {
            try Task.checkCancellation()
            return try HanlinNativePresentationExecutor.prepare(currentRequest, store: currentStore, action: command, storage: currentStorage)
        }
        do {
            let result = try await withTaskCancellationHandler {
                try await worker.value
            } onCancel: {
                worker.cancel()
            }
            try Task.checkCancellation()
            guard executionID == currentExecution else { return }
            prepared = result.prepared
            onExecution(result)
            onEffect(result.effect)
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, executionID == currentExecution else { return }
            self.error = error.localizedDescription
        }
    }
}

public struct HanlinNativeSnippetEntity: AppEntity {
    public static let typeDisplayRepresentation = TypeDisplayRepresentation(name: LocalizedStringResource("MiniApp snippet", table: "HanlinAppIntents"))
    public static let defaultQuery = HanlinNativeSnippetEntityQuery()
    public let id: String
    public let displayName: String
    public let identity: HanlinScriptExtensionIdentity
    public let actionName: String
    public var displayRepresentation: DisplayRepresentation { .init(title: "\(displayName)") }

    public init(record: HanlinScriptIntentEntityRecord) {
        identity = record.identity
        actionName = record.id
        displayName = record.displayName
        let key = [identity.installedPackageID.rawValue, identity.packageID.rawValue,
                   String(identity.generation), identity.entrypointID, identity.variantID, actionName]
        let encoded = (try? JSONEncoder().encode(key)) ?? Data()
        id = SHA256.hash(data: encoded).map { String(format: "%02x", $0) }.joined()
    }
}

public struct HanlinNativeSnippetEntityQuery: EnumerableEntityQuery, EntityStringQuery {
    #if compiler(>=6.4)
    @available(iOS 27.0, macOS 27.0, macCatalyst 27.0, tvOS 27.0, watchOS 27.0, visionOS 27.0, *)
    public static var allowedExecutionTargets: IntentExecutionTargets {
        [.main, .appIntentsExtension]
    }
    #endif

    public init() {}

    public func allEntities() async throws -> [HanlinNativeSnippetEntity] {
        guard let snapshot = try HanlinScriptExtensionStore().load() else { return [] }
        return snapshot.intentEntities.filter {
            $0.nativePresentation != nil &&
                !snapshot.inactiveWidgetInstallations.contains($0.identity.installedPackageID.rawValue)
        }.map(HanlinNativeSnippetEntity.init)
    }

    public func suggestedEntities() async throws -> [HanlinNativeSnippetEntity] { try await allEntities() }
    public func entities(for identifiers: [String]) async throws -> [HanlinNativeSnippetEntity] {
        try await allEntities().filter { identifiers.contains($0.id) }
    }
    public func entities(matching string: String) async throws -> [HanlinNativeSnippetEntity] {
        try await allEntities().filter { string.isEmpty || $0.displayName.localizedCaseInsensitiveContains(string) }
    }
}

/// Direct system entrypoint: executes the installed native presentation without
/// launching the foreground application or turning queue admission into success.
public struct HanlinShowMiniAppSnippetIntent: AppIntent {
    #if compiler(>=6.4)
    @available(iOS 27.0, macOS 27.0, macCatalyst 27.0, tvOS 27.0, watchOS 27.0, visionOS 27.0, *)
    public static var allowedExecutionTargets: IntentExecutionTargets {
        [.main, .appIntentsExtension]
    }
    #endif

    public static let title: LocalizedStringResource = LocalizedStringResource("Show MiniApp Snippet", table: "HanlinAppIntents")
    public static let description = IntentDescription(LocalizedStringResource("Runs a native presentation supplied by an installed MiniApp and shows its interactive result in Shortcuts.", table: "HanlinAppIntents"))
    public static let openAppWhenRun = false

    @Parameter(title: LocalizedStringResource("MiniApp", table: "HanlinAppIntents")) public var miniApp: HanlinNativeSnippetEntity
    @Parameter(title: LocalizedStringResource("Text", table: "HanlinAppIntents"), default: "") public var text: String
    @Parameter(title: LocalizedStringResource("Parameters JSON", table: "HanlinAppIntents"), default: "{}") public var parametersJSON: String

    public init() {}

    public func perform() async throws -> some IntentResult & ReturnsValue<String> & ShowsSnippetIntent {
        let parameters = try HanlinShortcutValueCodec.decode(parametersJSON, as: .json, limits: .canonical)
        let request = HanlinNativePresentationRequest(identity: miniApp.identity, kind: .snippet,
            actionName: miniApp.actionName, inputText: text, parameters: parameters)
        guard let snapshot = try HanlinScriptExtensionStore().load() else { throw HanlinNativePresentationError.unavailable }
        _ = try HanlinNativePresentationExecutor.descriptor(for: request, in: snapshot)
        return .result(value: request.sessionID.uuidString, snippetIntent: try HanlinNativePresentationSnippetIntent(request: request))
    }
}

/// The system owns the confirmation UI. The snippet's displayed revision is
/// returned through Apple's confirmation contract and sealed in its original
/// session store before the next Shortcut receives the value.
public struct HanlinRunMiniAppSnippetIntent: AppIntent {
    #if compiler(>=6.4)
    @available(iOS 27.0, macOS 27.0, macCatalyst 27.0, tvOS 27.0, watchOS 27.0, visionOS 27.0, *)
    public static var allowedExecutionTargets: IntentExecutionTargets {
        [.main, .appIntentsExtension]
    }
    #endif

    public static let title = LocalizedStringResource("Run MiniApp Snippet", table: "HanlinAppIntents")
    public static let description = IntentDescription(LocalizedStringResource(
        "Runs an interactive MiniApp snippet and returns its result after you confirm.", table: "HanlinAppIntents"))
    public static let supportedModes: IntentModes = .background

    @Parameter(title: LocalizedStringResource("MiniApp", table: "HanlinAppIntents")) public var miniApp: HanlinNativeSnippetEntity
    @Parameter(title: LocalizedStringResource("Text", table: "HanlinAppIntents"), default: "") public var text: String
    @Parameter(title: LocalizedStringResource("Parameters JSON", table: "HanlinAppIntents"), default: "{}") public var parametersJSON: String

    public init() {}

    public func perform() async throws -> some IntentResult & ReturnsValue<IntentFile> {
        let parameters = try HanlinShortcutValueCodec.decode(parametersJSON, as: .json, limits: .canonical)
        let request = HanlinNativePresentationRequest(identity: miniApp.identity, kind: .snippet,
            actionName: miniApp.actionName, inputText: text, parameters: parameters, requiresConfirmation: true)
        let store = try HanlinScriptExtensionStore()
        guard let snapshot = try store.load() else { throw HanlinNativePresentationError.unavailable }
        _ = try HanlinNativePresentationExecutor.descriptor(for: request, in: snapshot)
        do {
            let displayedRevision: String = try await withTaskCancellationHandler {
                try Task.checkCancellation()
                return try await requestConfirmation(
                    snippetIntent: HanlinNativePresentationSnippetIntent(request: request))
            } onCancel: {
                // Synchronous cleanup shares the same lock as native actions.
                // The catch path retries and reports a failed persistence ACK.
                try? HanlinNativePresentationExecutor.cancel(request, store: store)
            }
            guard let revision = UInt64(displayedRevision) else { throw HanlinNativePresentationError.invalidState }
            let output = try HanlinNativePresentationExecutor.confirm(request, revision: revision, store: store,
                validateOutput: HanlinNativePresentationOutputSchemaValidation.validateNative)
            return .result(value: try HanlinShortcutResultFile.make(output))
        } catch {
            try HanlinNativePresentationExecutor.cancel(request, store: store)
            throw error
        }
    }
}

public struct HanlinNativePresentationSnippetIntent: SnippetIntent {
    #if compiler(>=6.4)
    @available(iOS 27.0, macOS 27.0, macCatalyst 27.0, tvOS 27.0, watchOS 27.0, visionOS 27.0, *)
    public static var allowedExecutionTargets: IntentExecutionTargets {
        [.main, .appIntentsExtension]
    }
    #endif

    public static let title: LocalizedStringResource = LocalizedStringResource("MiniApp Native Result", table: "HanlinAppIntents")
    public static let isDiscoverable = false
    public static let supportedModes: IntentModes = .background
    @Parameter(title: LocalizedStringResource("Native presentation", table: "HanlinAppIntents")) public var requestJSON: String
    public init() { requestJSON = "{}" }
    public init(request: HanlinNativePresentationRequest) throws {
        requestJSON = String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
    }

    @MainActor public func perform() async throws -> some IntentResult & ReturnsValue<String> & ShowsSnippetView {
        let request = try JSONDecoder().decode(HanlinNativePresentationRequest.self, from: Data(requestJSON.utf8))
        guard request.kind == .snippet else { throw HanlinNativePresentationError.invalidRequest }
        let worker = Task.detached(priority: .userInitiated) {
            try HanlinNativePresentationExecutor.prepare(request, store: .init())
        }
        let result = try await withTaskCancellationHandler {
            let result = try await worker.value
            try Task.checkCancellation()
            return result
        } onCancel: {
            worker.cancel()
        }
        return .result(value: String(result.revision), view: ScrollView {
            HanlinNativePresentationView(prepared: result.prepared) { command, role, label in
                if let desired = command.desiredValue,
                   let intent = try? HanlinNativePresentationToggleIntent(command: command, value: desired) {
                    return AnyView(Toggle(isOn: !desired, intent: intent) { label }
                        .accessibilityIdentifier("hanlin.nativePresentation.action." + command.actionID))
                }
                if command.desiredValue == nil,
                   let intent = try? HanlinNativePresentationActionIntent(command: command) {
                    return AnyView(Button(role: role, intent: intent) { label }
                        .accessibilityIdentifier("hanlin.nativePresentation.action." + command.actionID))
                }
                return AnyView(label.disabled(true))
            }
            .padding()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("hanlin.nativePresentation.snippet")
        })
    }
}

public struct HanlinNativePresentationActionIntent: AppIntent {
    #if compiler(>=6.4)
    @available(iOS 27.0, macOS 27.0, macCatalyst 27.0, tvOS 27.0, watchOS 27.0, visionOS 27.0, *)
    public static var allowedExecutionTargets: IntentExecutionTargets {
        [.main, .appIntentsExtension]
    }
    #endif

    public static let title: LocalizedStringResource = LocalizedStringResource("Update MiniApp Snippet", table: "HanlinAppIntents")
    public static let isDiscoverable = false
    public static let openAppWhenRun = false
    @Parameter(title: LocalizedStringResource("Native action", table: "HanlinAppIntents")) public var commandJSON: String
    public init() { commandJSON = "{}" }
    public init(command: HanlinWidgetActionCommand) throws {
        commandJSON = String(decoding: try JSONEncoder().encode(command), as: UTF8.self)
    }

    public func perform() async throws -> some IntentResult & ShowsSnippetIntent {
        let command = try JSONDecoder().decode(HanlinWidgetActionCommand.self, from: Data(commandJSON.utf8))
        guard let request = command.context.presentation, request.kind == .snippet else {
            throw HanlinNativePresentationError.invalidRequest
        }
        _ = try HanlinNativePresentationExecutor.prepare(request, store: .init(), action: command)
        return .result(snippetIntent: try HanlinNativePresentationSnippetIntent(request: request))
    }
}

/// System toggles provide their intended Boolean through SetValueIntent. The
/// same declared native action executes, then the same snippet renders anew.
public struct HanlinNativePresentationToggleIntent: SetValueIntent {
    #if compiler(>=6.4)
    @available(iOS 27.0, macOS 27.0, macCatalyst 27.0, tvOS 27.0, watchOS 27.0, visionOS 27.0, *)
    public static var allowedExecutionTargets: IntentExecutionTargets {
        [.main, .appIntentsExtension]
    }
    #endif

    public static let title: LocalizedStringResource = LocalizedStringResource("Set MiniApp Snippet Value", table: "HanlinAppIntents")
    public static let isDiscoverable = false
    public static let openAppWhenRun = false
    @Parameter(title: LocalizedStringResource("Native action", table: "HanlinAppIntents")) public var commandJSON: String
    @Parameter(title: LocalizedStringResource("Value", table: "HanlinAppIntents")) public var value: Bool
    public init() { commandJSON = "{}"; value = false }
    public init(command: HanlinWidgetActionCommand, value: Bool) throws {
        commandJSON = String(decoding: try JSONEncoder().encode(command), as: UTF8.self)
        self.value = value
    }

    public func perform() async throws -> some IntentResult & ShowsSnippetIntent {
        var command = try JSONDecoder().decode(HanlinWidgetActionCommand.self, from: Data(commandJSON.utf8))
        guard let request = command.context.presentation, request.kind == .snippet else {
            throw HanlinNativePresentationError.invalidRequest
        }
        command.desiredValue = value
        _ = try HanlinNativePresentationExecutor.prepare(request, store: .init(), action: command)
        return .result(snippetIntent: try HanlinNativePresentationSnippetIntent(request: request))
    }
}

public struct HanlinNativePresentationIntentsPackage: AppIntentsPackage {}
