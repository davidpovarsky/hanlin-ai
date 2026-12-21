import CryptoKit
import Foundation
import HanlinPlatformContracts
import HanlinScriptContracts

public enum HanlinNativePresentationKind: String, Codable, Hashable, Sendable {
    case snippet, share, translationUI, keyboard, notificationUI
}

public struct HanlinNativePresentationDescriptor: Codable, Hashable, Sendable {
    public let engine: HanlinWidgetEngine
    public let programRef: String
    public let programSHA256: String
    public let input: HanlinNativePresentationInput?
    public let outputSchema: HanlinJSONSchemaDocument?

    public init(engine: HanlinWidgetEngine, programRef: String, programSHA256: String,
                input: HanlinNativePresentationInput? = nil,
                outputSchema: HanlinJSONSchemaDocument? = nil) {
        self.engine = engine
        self.programRef = programRef
        self.programSHA256 = programSHA256
        self.input = input
        self.outputSchema = outputSchema
    }

    public func bindingOutputSchema(_ schema: HanlinJSONSchemaDocument?) throws -> Self {
        let bound = Self(engine: engine, programRef: programRef, programSHA256: programSHA256,
            input: input, outputSchema: schema)
        _ = try bound.validatedOutputSchema()
        return bound
    }

    public func bindingActionOutputSchema(actionID: String, exportedSymbol: String?,
                                         requiredHandler: String?,
                                         declaredActions: [HanlinActionDescriptor]) throws -> Self {
        try bindingOutputSchema(HanlinNativePresentationSchemaBinding.outputSchema(
            actionID: actionID, exportedSymbol: exportedSymbol,
            requiredHandler: requiredHandler, declaredActions: declaredActions))
    }

    func validatedOutputSchema() throws -> HanlinJSONSchemaDocument? {
        try HanlinNativePresentationSchemaBinding.validated(outputSchema)
    }
}

/// UIKit supplies this context. Full Access reflects the operating system's
/// keyboard setting; Hanlin does not add a second permission decision.
public struct HanlinKeyboardContext: Codable, Hashable, Sendable {
    public let documentContextBeforeInput: String?
    public let documentContextAfterInput: String?
    public let selectedText: String?
    public let hasFullAccess: Bool

    public init(documentContextBeforeInput: String? = nil, documentContextAfterInput: String? = nil,
                selectedText: String? = nil, hasFullAccess: Bool) {
        self.documentContextBeforeInput = documentContextBeforeInput
        self.documentContextAfterInput = documentContextAfterInput
        self.selectedText = selectedText
        self.hasFullAccess = hasFullAccess
    }
}

/// Commands address the current textDocumentProxy, never a different app's
/// storage. The native controller applies them in the order returned.
public struct HanlinKeyboardEdit: Codable, Hashable, Sendable {
    public enum Operation: String, Codable, Hashable, Sendable {
        case insertText, deleteBackward, adjustTextPosition, nextInputMode
    }
    public let operation: Operation
    public let text: String?
    public let offset: Int?

    public init(operation: Operation, text: String? = nil, offset: Int? = nil) {
        self.operation = operation
        self.text = text
        self.offset = offset
    }

    public func validate() throws {
        switch operation {
        case .insertText:
            guard text != nil, offset == nil else { throw HanlinNativePresentationError.invalidRequest }
        case .adjustTextPosition:
            guard text == nil, offset != nil else { throw HanlinNativePresentationError.invalidRequest }
        case .deleteBackward, .nextInputMode:
            guard text == nil, offset == nil else { throw HanlinNativePresentationError.invalidRequest }
        }
    }
}

public enum HanlinNotificationPresentationAction: String, Codable, Hashable, Sendable {
    case openApp, dismiss
}

/// Each invocation owns its state, including two snippets from the same package.
/// Keyboard document context can change without resetting its local session state.
public struct HanlinNativePresentationRequest: Codable, Hashable, Sendable {
    public let identity: HanlinScriptExtensionIdentity
    public let kind: HanlinNativePresentationKind
    public let sessionID: UUID
    public let actionName: String?
    public let inputText: String
    public let parameters: HanlinValue
    public let allowsReplacement: Bool
    public let keyboard: HanlinKeyboardContext?
    /// Nil preserves the original Show action and its persisted request hash.
    /// Confirmed native presentations fence actions by the revision actually displayed.
    public let requiresConfirmation: Bool?

    public init(identity: HanlinScriptExtensionIdentity, kind: HanlinNativePresentationKind,
                sessionID: UUID = UUID(), actionName: String? = nil, inputText: String = "",
                parameters: HanlinValue = .null, allowsReplacement: Bool = false,
                keyboard: HanlinKeyboardContext? = nil, requiresConfirmation: Bool? = nil) {
        self.identity = identity
        self.kind = kind
        self.sessionID = sessionID
        self.actionName = actionName
        self.inputText = inputText
        self.parameters = parameters
        self.allowsReplacement = allowsReplacement
        self.keyboard = keyboard
        self.requiresConfirmation = requiresConfirmation
    }
}

public struct HanlinNativePresentationEffect: Codable, Hashable, Sendable {
    public var expandsSheet = false
    public var finishRequested = false
    public var replacementText: String?
    public var keyboardEdits: [HanlinKeyboardEdit] = []
    public var notificationAction: HanlinNotificationPresentationAction?
    /// Explicit JSON result; internal widget storage is never returned implicitly.
    public var output: HanlinValue?
    public init() {}

    private enum CodingKeys: String, CodingKey {
        case expandsSheet, finishRequested, replacementText, keyboardEdits, notificationAction, output
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        expandsSheet = try values.decodeIfPresent(Bool.self, forKey: .expandsSheet) ?? false
        finishRequested = try values.decodeIfPresent(Bool.self, forKey: .finishRequested) ?? false
        replacementText = try values.decodeIfPresent(String.self, forKey: .replacementText)
        keyboardEdits = try values.decodeIfPresent([HanlinKeyboardEdit].self, forKey: .keyboardEdits) ?? []
        notificationAction = try values.decodeIfPresent(HanlinNotificationPresentationAction.self, forKey: .notificationAction)
        // The original Expo props bridge uses ordinary JSON. Explicit null is
        // a result, whereas an absent output means no result has been supplied.
        if values.contains(.output) {
            output = try HanlinValue(jsonValue: HanlinJSONValue(fromPlainJSON: values.superDecoder(forKey: .output)))
        } else {
            output = nil
        }
    }

    public func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(expandsSheet, forKey: .expandsSheet)
        try values.encode(finishRequested, forKey: .finishRequested)
        try values.encodeIfPresent(replacementText, forKey: .replacementText)
        try values.encode(keyboardEdits, forKey: .keyboardEdits)
        try values.encodeIfPresent(notificationAction, forKey: .notificationAction)
        if let output {
            try output.jsonValue().encodePlainJSON(to: values.superEncoder(forKey: .output))
        }
    }

    public func validate(for request: HanlinNativePresentationRequest) throws {
        guard keyboardEdits.isEmpty || request.kind == .keyboard,
              notificationAction == nil || request.kind == .notificationUI,
              output == nil || request.kind == .snippet || request.kind == .share else {
            throw HanlinNativePresentationError.invalidRequest
        }
        for edit in keyboardEdits { try edit.validate() }
    }
}

/// Extension-local mode reads the shared publication without taking a writable
/// shared lock. All resources, session state and original native service storage
/// are materialized below the extension's own application-support directory.
public enum HanlinNativePresentationStorage: Hashable, Sendable {
    case shared
    case extensionLocal(root: URL)
}

public struct HanlinNativePresentationExecution: Sendable {
    public let prepared: HanlinPreparedWidget
    public let effect: HanlinNativePresentationEffect
    public let revision: UInt64
    public let hasOutput: Bool
}

public enum HanlinNativePresentationError: Error, LocalizedError, Sendable {
    case unavailable, invalidRequest, invalidAction, staleProgram, invalidState
    case staleAction, outputUnavailable, sessionEnded
    case outputSchemaUnavailable, outputSchemaRejected

    public var errorDescription: String? {
        switch self {
        case .unavailable: String(localized: "This native presentation is unavailable in the current installed package.", table: "HanlinAppIntents")
        case .invalidRequest: String(localized: "The native presentation input could not be read.", table: "HanlinAppIntents")
        case .invalidAction: String(localized: "The native presentation does not declare this action.", table: "HanlinAppIntents")
        case .staleProgram: String(localized: "The native presentation changed. Open it again to use the current version.", table: "HanlinAppIntents")
        case .invalidState: String(localized: "The native presentation returned invalid state.", table: "HanlinAppIntents")
        case .staleAction: String(localized: "The MiniApp changed after this control was displayed. Try the current control again.", table: "HanlinAppIntents")
        case .outputUnavailable: String(localized: "This MiniApp has not supplied a result to confirm.", table: "HanlinAppIntents")
        case .outputSchemaUnavailable: String(localized: "This MiniApp's result requirements could not be checked.", table: "HanlinAppIntents")
        case .outputSchemaRejected: String(localized: "Some values do not meet this MiniApp's requirements. Update them and try again.", table: "HanlinAppIntents")
        case .sessionEnded: String(localized: "This MiniApp presentation has already ended.", table: "HanlinAppIntents")
        }
    }
}

/// Native execution uses immutable installed programs and the original engines.
/// Snippet/translation callers retain the existing shared transaction behavior.
public enum HanlinNativePresentationExecutor {
    private enum Terminal: String, Codable { case completed, cancelled }

    private struct State: Codable {
        let inputSHA256: String
        let artifactSHA256: String
        var revision: UInt64
        var values: [String: HanlinValue]
        var committedNonces: [String]
        // Optional fields keep previously persisted sessions decodable.
        var output: HanlinValue?
        var terminal: Terminal?
        var requiresConfirmation: Bool?
        var contentBindingSHA256: String? = nil
    }

    public static func descriptor(for request: HanlinNativePresentationRequest,
                                  in snapshot: HanlinScriptExtensionSnapshot) throws -> HanlinNativePresentationDescriptor {
        guard !snapshot.inactiveWidgetInstallations.contains(request.identity.installedPackageID.rawValue) else {
            throw HanlinNativePresentationError.unavailable
        }
        let descriptor: HanlinNativePresentationDescriptor?
        switch request.kind {
        case .snippet, .share:
            descriptor = snapshot.intentEntities.first {
                $0.identity == request.identity && $0.id == request.actionName
            }?.nativePresentation
        case .translationUI:
            descriptor = snapshot.translationApps.first { $0.identity == request.identity }?.nativePresentation
        case .keyboard, .notificationUI:
            descriptor = snapshot.nativePresentations.first {
                $0.identity == request.identity && $0.kind == request.kind
            }?.nativePresentation
        }
        guard let descriptor, descriptor.engine != .legacy else { throw HanlinNativePresentationError.unavailable }
        _ = try descriptor.validatedOutputSchema()
        return descriptor
    }

    /// Resolves both presentation forms from the original installed action record.
    /// Widget-only callers retain descriptor(for:in:) and its original return type.
    public static func contentDescriptor(for request: HanlinNativePresentationRequest,
                                         in snapshot: HanlinScriptExtensionSnapshot) throws -> HanlinNativePresentationContentDescriptor {
        guard !snapshot.inactiveWidgetInstallations.contains(request.identity.installedPackageID.rawValue) else {
            throw HanlinNativePresentationError.unavailable
        }
        if request.kind == .share || request.kind == .snippet,
           let record = snapshot.intentEntities.first(where: {
               $0.identity == request.identity && $0.id == request.actionName
           }), let rich = record.richPresentation {
            guard record.nativePresentation == nil, request.kind == .share else {
                throw HanlinNativePresentationError.unavailable
            }
            try rich.validate()
            return .openUI(rich)
        }
        return .widget(try descriptor(for: request, in: snapshot))
    }

    /// The digest also fences profile, result selection and surface changes when
    /// a publisher has not changed the installed generation or program bytes.
    private static func contentBinding(for descriptor: HanlinNativePresentationContentDescriptor) throws -> String? {
        if case .widget(let native) = descriptor {
            // Nil retains the exact legacy binding and persisted-session contract.
            guard let schema = try native.validatedOutputSchema() else { return nil }
            struct NativeBinding: Encodable {
                let contentType = "native"
                let engine: String
                let programRef: String
                let programSHA256: String
                let outputSchemaSHA256: String
            }
            return digest(try encoder().encode(NativeBinding(engine: native.engine.rawValue,
                programRef: native.programRef, programSHA256: native.programSHA256,
                outputSchemaSHA256: digest(try schema.canonicalJSONData()))))
        }
        guard case .openUI(let rich) = descriptor else { return nil }
        struct Binding: Encodable {
            let contentType = "openUI"
            let programRef: String
            let programSHA256: String
            let profileID: String
            let profileVersion: Int
            let resultStateKey: String
            let allowedKinds: [String]
            let outputSchemaSHA256: String?
        }
        return digest(try encoder().encode(Binding(programRef: rich.programRef,
            programSHA256: rich.programSHA256, profileID: rich.profileID,
            profileVersion: rich.profileVersion, resultStateKey: rich.resultStateKey,
            allowedKinds: rich.allowedKinds.map(\.rawValue).sorted(),
            outputSchemaSHA256: try rich.validatedOutputSchema().map {
                digest(try $0.canonicalJSONData())
            })))
    }

    public static func prepareRich(_ request: HanlinNativePresentationRequest,
                                   store: HanlinScriptExtensionStore) throws -> HanlinPreparedRichPresentation {
        try validateConfirmed(request)
        _ = try request.parameters.jsonValue(destination: .javaScriptBinary64).canonicalJSONData(limits: .canonical)
        return try store.withLock {
            try Task.checkCancellation()
            guard let catalog = try store.loadUnlocked().snapshot,
                  case .openUI(let descriptor) = try contentDescriptor(for: request, in: catalog) else {
                throw HanlinNativePresentationError.unavailable
            }
            let program = try HanlinOpenUIPresentationMetadata.validatedProgram(
                store.loadVerifiedArtifact(ref: descriptor.programRef, sha256: descriptor.programSHA256,
                    installedPackageID: request.identity.installedPackageID, generation: request.identity.generation))
            let binding = try contentBinding(for: .openUI(descriptor))
            let (url, inputSHA) = try location(for: request, store: store)
            var state: State
            if FileManager.default.fileExists(atPath: url.path) {
                state = try JSONDecoder().decode(State.self, from: Data(contentsOf: url))
                guard state.terminal == nil else { throw HanlinNativePresentationError.sessionEnded }
                guard state.inputSHA256 == inputSHA,
                      state.artifactSHA256 == descriptor.programSHA256,
                      state.contentBindingSHA256 == binding,
                      state.requiresConfirmation == true else { throw HanlinNativePresentationError.staleProgram }
            } else {
                let values: [String: HanlinValue] = [
                    "$input": request.parameters, "$inputText": .string(request.inputText)
                ]
                try validateRichValues(values)
                state = State(inputSHA256: inputSHA, artifactSHA256: descriptor.programSHA256,
                    revision: 1, values: values, committedNonces: [], requiresConfirmation: true,
                    contentBindingSHA256: binding)
                try Task.checkCancellation()
                try persist(state, at: url, synchronize: true)
            }
            try validateRichValues(state.values)
            return .init(request: request, descriptor: descriptor, program: program,
                revision: state.revision, values: state.values)
        }
    }

    /// Drafts may omit the declared result. Only explicit confirmation returns it.
    public static func stageRich(_ prepared: HanlinPreparedRichPresentation,
                                 values: [String: HanlinValue],
                                 store: HanlinScriptExtensionStore) throws -> HanlinPreparedRichPresentation {
        try validateRichValues(values)
        return try store.withLock {
            let (current, url) = try currentRichState(prepared, store: store)
            var state = current
            // Swift String equality normalizes Unicode. Selection of an authored
            // output key must retain the exact UTF-8 identity of the declaration.
            let output = values.first {
                $0.key.utf8.elementsEqual(prepared.descriptor.resultStateKey.utf8)
            }?.value
            let changed = try encoder().encode(state.values) != encoder().encode(values)
                || encoder().encode(state.output) != encoder().encode(output)
            if changed {
                guard state.revision < UInt64.max else { throw HanlinNativePresentationError.invalidState }
                state.revision += 1
            }
            state.values = values
            state.output = output
            try Task.checkCancellation()
            // An unchanged draft already has the prior durable write. Keep its
            // revision without forcing another filesystem sync on every ACK.
            if changed { try persist(state, at: url, synchronize: true) }
            return .init(request: prepared.request, descriptor: prepared.descriptor,
                program: prepared.program, revision: state.revision, values: state.values)
        }
    }

    /// Used on both sides of the original renderer's asynchronous commit ACK.
    /// It creates no state, effects, terminal receipt or replacement revision.
    public static func validateRich(_ prepared: HanlinPreparedRichPresentation,
                                    store: HanlinScriptExtensionStore) throws {
        try store.withLock { _ = try currentRichState(prepared, store: store) }
    }

    private static func validateRichValues(_ values: [String: HanlinValue]) throws {
        let members = try HanlinObject<HanlinValue>(uniqueMembers: values.map { (key: $0.key, value: $0.value) })
        _ = try HanlinValue.object(members).jsonValue(destination: .javaScriptBinary64).canonicalJSONData(limits: .canonical)
    }

    private static func currentRichState(_ prepared: HanlinPreparedRichPresentation,
                                         store: HanlinScriptExtensionStore) throws -> (State, URL) {
        try validateConfirmed(prepared.request)
        try Task.checkCancellation()
        guard let catalog = try store.loadUnlocked().snapshot,
              case .openUI(let descriptor) = try contentDescriptor(for: prepared.request, in: catalog),
              try contentBinding(for: .openUI(descriptor)) == contentBinding(for: .openUI(prepared.descriptor)) else {
            throw HanlinNativePresentationError.staleProgram
        }
        let data = try store.loadVerifiedArtifact(ref: descriptor.programRef, sha256: descriptor.programSHA256,
            installedPackageID: prepared.request.identity.installedPackageID,
            generation: prepared.request.identity.generation)
        guard Data(prepared.program.utf8) == data else { throw HanlinNativePresentationError.staleProgram }
        _ = try HanlinOpenUIPresentationMetadata.validatedProgram(data)
        let (url, inputSHA) = try location(for: prepared.request, store: store)
        guard FileManager.default.fileExists(atPath: url.path) else { throw HanlinNativePresentationError.staleAction }
        let state = try JSONDecoder().decode(State.self, from: Data(contentsOf: url))
        guard state.terminal == nil else { throw HanlinNativePresentationError.sessionEnded }
        guard state.inputSHA256 == inputSHA, state.artifactSHA256 == descriptor.programSHA256,
              state.contentBindingSHA256 == (try contentBinding(for: .openUI(descriptor))),
              state.requiresConfirmation == true else { throw HanlinNativePresentationError.staleProgram }
        guard state.revision > 0, state.revision == prepared.revision else {
            throw HanlinNativePresentationError.staleAction
        }
        try validateRichValues(state.values)
        return (state, url)
    }

    public static func prepare(_ request: HanlinNativePresentationRequest,
                               store: HanlinScriptExtensionStore,
                               action: HanlinWidgetActionCommand? = nil,
                               storage: HanlinNativePresentationStorage = .shared) throws -> HanlinNativePresentationExecution {
        try validate(request)
        try Task.checkCancellation()
        switch storage {
        case .shared:
            return try store.withLock {
                guard let snapshot = try store.loadUnlocked().snapshot else {
                    throw HanlinNativePresentationError.unavailable
                }
                return try execute(request, catalog: snapshot, catalogStore: store, stateStore: store, action: action)
            }
        case let .extensionLocal(root):
            let local = HanlinScriptExtensionStore(root: root)
            // An accidental shared-root argument must not silently turn a
            // keyboard's read-only catalog mode into writes to the App Group.
            let catalogPath = store.root.resolvingSymlinksInPath().standardizedFileURL.path
            let localPath = local.root.resolvingSymlinksInPath().standardizedFileURL.path
            guard localPath != catalogPath, !localPath.hasPrefix(catalogPath + "/") else {
                throw HanlinNativePresentationError.invalidRequest
            }
            return try local.withLock {
                guard let snapshot = try store.loadReadOnly() else {
                    throw HanlinNativePresentationError.unavailable
                }
                let before = try descriptor(for: request, in: snapshot)
                let result = try execute(request, catalog: snapshot, catalogStore: store, stateStore: local, action: action)
                // A host may disable, remove or replace a package while its
                // original runtime is working. Never deliver that stale effect.
                guard let current = try store.loadReadOnly(),
                      try descriptor(for: request, in: current) == before else {
                    throw HanlinNativePresentationError.staleProgram
                }
                return result
            }
        }
    }

    /// Called only after the system confirms the exact revision returned by
    /// SnippetIntent. The original App Group lock serializes confirmation,
    /// actions and cancellation; a successful return acknowledges the write.
    public static func confirm(_ request: HanlinNativePresentationRequest,
                               revision: UInt64, store: HanlinScriptExtensionStore,
                               validateOutput: HanlinNativePresentationOutputValidation? = nil) throws -> HanlinValue {
        try validateConfirmed(request)
        return try store.withLock {
            try Task.checkCancellation()
            guard let catalog = try store.loadUnlocked().snapshot else {
                throw HanlinNativePresentationError.unavailable
            }
            let descriptor = try contentDescriptor(for: request, in: catalog)
            _ = try store.loadVerifiedArtifact(ref: descriptor.programRef, sha256: descriptor.programSHA256,
                installedPackageID: request.identity.installedPackageID, generation: request.identity.generation)
            let (url, inputSHA) = try location(for: request, store: store)
            guard FileManager.default.fileExists(atPath: url.path) else {
                throw HanlinNativePresentationError.outputUnavailable
            }
            var state = try JSONDecoder().decode(State.self, from: Data(contentsOf: url))
            guard state.inputSHA256 == inputSHA, state.artifactSHA256 == descriptor.programSHA256,
                  state.contentBindingSHA256 == (try contentBinding(for: descriptor)) else {
                throw HanlinNativePresentationError.staleProgram
            }
            guard state.terminal != .cancelled else { throw HanlinNativePresentationError.sessionEnded }
            guard revision > 0, state.revision == revision else { throw HanlinNativePresentationError.staleAction }
            guard let output = state.output else { throw HanlinNativePresentationError.outputUnavailable }
            if case .openUI = descriptor { _ = try output.jsonValue(destination: .javaScriptBinary64).canonicalJSONData(limits: .canonical) }
            if state.terminal != .completed {
                if let schema = try descriptor.validatedOutputSchema() {
                    guard let validateOutput else { throw HanlinNativePresentationError.outputSchemaUnavailable }
                    // Validate the exact selected output before any terminal write. Draft
                    // staging remains permissive, so a rejected result stays correctable.
                    try validateOutput(schema, output)
                }
                try Task.checkCancellation()
                state.terminal = .completed
                try persist(state, at: url, synchronize: true)
            }
            return output
        }
    }

    /// A cancellation before the first render writes a tombstone as well, so a
    /// delayed system render cannot create an active session after cancellation.
    public static func cancel(_ request: HanlinNativePresentationRequest,
                              store: HanlinScriptExtensionStore) throws {
        try validateConfirmed(request)
        try store.withLock {
            let (url, inputSHA) = try location(for: request, store: store)
            var state: State
            if FileManager.default.fileExists(atPath: url.path) {
                state = try JSONDecoder().decode(State.self, from: Data(contentsOf: url))
                guard state.inputSHA256 == inputSHA else { throw HanlinNativePresentationError.invalidRequest }
                guard state.terminal == nil else { return }
            } else {
                guard let catalog = try store.loadUnlocked().snapshot else {
                    throw HanlinNativePresentationError.unavailable
                }
                let descriptor = try contentDescriptor(for: request, in: catalog)
                state = State(inputSHA256: inputSHA, artifactSHA256: descriptor.programSHA256,
                    revision: 0, values: [:], committedNonces: [], requiresConfirmation: request.requiresConfirmation,
                    contentBindingSHA256: try contentBinding(for: descriptor))
            }
            state.terminal = .cancelled
            try persist(state, at: url, synchronize: true)
        }
    }

    private static func validate(_ request: HanlinNativePresentationRequest) throws {
        _ = try HanlinInstalledPackageID(validating: request.identity.installedPackageID.rawValue)
        _ = try HanlinPackageID(validating: request.identity.packageID.rawValue)
        guard request.identity.generation > 0,
              request.kind != .keyboard || request.keyboard != nil,
              request.requiresConfirmation != true || request.kind == .snippet || request.kind == .share else {
            throw HanlinNativePresentationError.invalidRequest
        }
    }

    private static func validateConfirmed(_ request: HanlinNativePresentationRequest) throws {
        try validate(request)
        guard request.kind == .snippet || request.kind == .share, request.requiresConfirmation == true else {
            throw HanlinNativePresentationError.invalidRequest
        }
    }

    private static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return encoder
    }

    private static func location(for request: HanlinNativePresentationRequest,
                                 store: HanlinScriptExtensionStore) throws -> (URL, String) {
        let encoder = encoder()
        // Changing keyboard text context updates the render/action input, not
        // the installation's session. Other original request hashes are unchanged.
        let stateRequest = request.kind == .keyboard
            ? HanlinNativePresentationRequest(identity: request.identity, kind: request.kind,
                sessionID: request.sessionID, actionName: request.actionName, parameters: request.parameters)
            : request
        let inputSHA = digest(try encoder.encode(stateRequest))
        let identitySHA = digest(try encoder.encode(request.identity))
        let url = store.root.appendingPathComponent("Packages", isDirectory: true)
            .appendingPathComponent(request.identity.installedPackageID.rawValue, isDirectory: true)
            .appendingPathComponent("generations", isDirectory: true)
            .appendingPathComponent(String(request.identity.generation), isDirectory: true)
            .appendingPathComponent("presentations", isDirectory: true)
            .appendingPathComponent(identitySHA, isDirectory: true)
            .appendingPathComponent(request.sessionID.uuidString + ".json")
        return (url, inputSHA)
    }

    private static func persist(_ state: State, at url: URL, synchronize: Bool) throws {
        let data = try encoder().encode(state)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
        if synchronize {
            let file = try FileHandle(forWritingTo: url)
            defer { try? file.close() }
            try file.synchronize()
        }
    }

    private static func execute(_ request: HanlinNativePresentationRequest,
                                catalog: HanlinScriptExtensionSnapshot,
                                catalogStore: HanlinScriptExtensionStore,
                                stateStore: HanlinScriptExtensionStore,
                                action: HanlinWidgetActionCommand?) throws -> HanlinNativePresentationExecution {
        try Task.checkCancellation()
        let encoder = encoder()
        let (stateURL, inputSHA) = try location(for: request, store: stateStore)
        let descriptor = try descriptor(for: request, in: catalog)
        let contentBindingSHA256 = try contentBinding(for: .widget(descriptor))
        let bytes = try catalogStore.loadVerifiedArtifact(ref: descriptor.programRef, sha256: descriptor.programSHA256,
            installedPackageID: request.identity.installedPackageID, generation: request.identity.generation)
        let program = try JSONDecoder().decode(HanlinWidgetProgram.self, from: bytes)
        try program.validate(engine: descriptor.engine)
        var state = State(inputSHA256: inputSHA, artifactSHA256: descriptor.programSHA256,
            revision: 0, values: [:], committedNonces: [], requiresConfirmation: request.requiresConfirmation,
            contentBindingSHA256: contentBindingSHA256)
        let existed = FileManager.default.fileExists(atPath: stateURL.path)
        if existed {
            let saved = try JSONDecoder().decode(State.self, from: Data(contentsOf: stateURL))
            guard saved.terminal == nil else { throw HanlinNativePresentationError.sessionEnded }
            if saved.inputSHA256 == inputSHA && saved.artifactSHA256 == descriptor.programSHA256
                && saved.contentBindingSHA256 == contentBindingSHA256 {
                state = saved
            } else if request.requiresConfirmation == true || saved.requiresConfirmation == true {
                throw HanlinNativePresentationError.staleProgram
            }
        }
        let previous = state

        var environment: [String: HanlinValue] = [
            "widgetFamily": .string("systemLarge"), "family": .string("systemLarge"),
            "timestamp": .number(Date.now.timeIntervalSince1970 * 1_000)
        ]
        var presentation: [String: Any] = [
            "kind": request.kind.rawValue, "sessionID": request.sessionID.uuidString,
            "inputText": request.inputText, "parameters": request.parameters.toAny(),
            "allowsReplacement": request.allowsReplacement
        ]
        if let keyboard = request.keyboard {
            presentation["keyboard"] = try JSONSerialization.jsonObject(with: encoder.encode(keyboard))
        }
        environment["presentation"] = try HanlinWidgetJSON.value(presentation)
        let resources = try stateStore.materializeResources(program.resources, identity: request.identity)
        var declaration: HanlinWidgetActionDeclaration?
        var replay = false
        if let action {
            guard action.context.identity == request.identity, action.context.presentation == request,
                  action.context.engine == descriptor.engine,
                  action.context.artifactSHA256 == descriptor.programSHA256 else {
                throw HanlinNativePresentationError.staleProgram
            }
            guard let declared = program.actions.first(where: { $0.id == action.actionID }) else {
                throw HanlinNativePresentationError.invalidAction
            }
            declaration = declared
            replay = !action.nonce.isEmpty && state.committedNonces.contains(action.nonce)
            if request.requiresConfirmation == true, !replay {
                guard !action.nonce.isEmpty, action.context.presentationRevision == state.revision else {
                    throw HanlinNativePresentationError.staleAction
                }
            }
        }

        let prepareView: (HanlinWidgetActionContext) -> HanlinPreparedWidget
        var effect = HanlinNativePresentationEffect()
        switch descriptor.engine {
        case .expo:
            if let action, let declaration, declaration.kind != .reload, !replay {
                guard declaration.kind == .expoCallback, action.target == declaration.id else {
                    throw HanlinNativePresentationError.invalidAction
                }
                environment["target"] = .string(action.target)
                environment["__hanlinToggleValue"] = action.desiredValue.map(HanlinValue.bool)
                let result = try HanlinExpoWidgetsRuntime.shared.handlePress(layout: program.javaScript,
                    props: state.values.mapValues { $0.toAny() },
                    environment: environment.mapValues { $0.toAny() }).get()
                guard let result else { throw HanlinWidgetActionError.noCallback }
                state.values.merge(try HanlinWidgetJSON.dictionary(result)) { _, new in new }
            }
            if let raw = state.values.removeValue(forKey: "__hanlinPresentationEffect") {
                effect = try JSONDecoder().decode(HanlinNativePresentationEffect.self,
                    from: raw.jsonValue().canonicalJSONData(limits: .unbounded))
            }
            let node = try HanlinExpoWidgetsRuntime.shared.render(layout: program.javaScript,
                props: state.values.mapValues { $0.toAny() },
                environment: environment.mapValues { $0.toAny() }).get()
            let value = try HanlinWidgetJSON.value(node)
            prepareView = { .expo(node: value, context: $0) }
        case .scriptwidget:
            if let declaration, declaration.kind == .setValue, !replay {
                guard let key = declaration.stateKey, let desired = action?.desiredValue else {
                    throw HanlinWidgetActionError.missingValue
                }
                state.values[key] = .bool(desired)
            }
            let result = try HanlinScriptWidgetRuntime.shared.run(program: program, values: state.values,
                environment: environment,
                actionID: !replay && declaration?.handler != nil ? declaration?.id : nil,
                actionValue: action?.desiredValue, actionParameters: action?.parameters ?? .null,
                nativeRoot: stateStore.root.appendingPathComponent("ScriptWidgetOriginal/v1", isDirectory: true),
                nativeIdentity: try HanlinScriptWidgetRuntime.nativeIdentity(request.identity,
                    artifactSHA256: descriptor.programSHA256) + ":" + request.sessionID.uuidString)
            state.values = result.values
            effect = result.presentationEffect
            prepareView = { .scriptwidget(node: result.node, context: $0) }
        case .legacy: throw HanlinNativePresentationError.unavailable
        }
        // Re-rendering a replay may reconstruct controls, but must not repeat
        // a committed document mutation or notification handoff.
        if replay {
            effect = .init()
            if request.requiresConfirmation == true { state.values = previous.values }
        }
        try effect.validate(for: request)
        if let output = effect.output { state.output = output }
        // A system re-render must not invalidate its own controls or confirmation
        // value. Confirmed sessions advance only when committed content changes
        // or a new action is acknowledged. Legacy revision behavior is retained.
        let valuesChanged = try encoder.encode(state.values) != encoder.encode(previous.values)
        let outputChanged = try encoder.encode(state.output) != encoder.encode(previous.output)
        let changed = !existed || (action != nil && !replay) || valuesChanged || outputChanged
        if request.requiresConfirmation != true || changed {
            guard state.revision < UInt64.max else { throw HanlinNativePresentationError.invalidState }
            state.revision += 1
        }
        if let action, !action.nonce.isEmpty, !replay {
            state.committedNonces = Array((state.committedNonces + [action.nonce]).suffix(128))
        }
        try Task.checkCancellation()
        try persist(state, at: stateURL, synchronize: request.requiresConfirmation == true)
        let context = HanlinWidgetActionContext(identity: request.identity, engine: descriptor.engine,
            artifactSHA256: descriptor.programSHA256, family: "systemLarge", environment: environment,
            actions: program.actions, resources: resources, presentation: request,
            presentationRevision: request.requiresConfirmation == true ? state.revision : nil)
        return .init(prepared: prepareView(context), effect: effect, revision: state.revision, hasOutput: state.output != nil)
    }

    private static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
