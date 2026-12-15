import Foundation
import HanlinPlatformContracts

/// An immutable, explicit Share request carried by the existing Share Inbox.
/// Preparing or decoding it never places work in the foreground resume queue.
public struct HanlinSharedMiniAppRequest: Encodable, Hashable, Sendable {
    public static let formatMarker = "hanlin-miniapp-share"
    public static let filename = "MiniApp Request.hanlin-share.json"

    public let format: String
    public let schemaVersion: UInt32
    public let command: HanlinScriptResumeCommand

    /// The JSON file exposes this identifier at command.id.
    public var invocationID: UUID { command.id }

    private init(command: HanlinScriptResumeCommand) {
        format = Self.formatMarker
        schemaVersion = 1
        self.command = command
    }

    /// Reads the original installed action publication and verifies its immutable
    /// native program. It does not render the program or create a receipt.
    public static func prepare(
        identity: HanlinScriptExtensionIdentity,
        actionID: String,
        inputText: String = "",
        parameters: HanlinValue = .null,
        store: HanlinScriptExtensionStore,
        invocationID: UUID = UUID(),
        now: Date = .now,
        expiresAt: Date,
        limits: HanlinValueLimits = .canonical
    ) throws -> Self {
        try Task.checkCancellation()
        guard let snapshot = try store.loadReadOnly(),
              let record = snapshot.intentEntities.first(where: {
                  $0.identity == identity && $0.id == actionID
              }), let appID = record.appID else {
            throw HanlinSharedMiniAppRequestError.unavailable
        }
        let input = HanlinValue.object([
            "inputText": .string(inputText),
            "parameters": parameters,
        ])
        let command = HanlinScriptResumeCommand(id: invocationID, createdAt: now,
            invocation: .init(identity: identity, entityID: actionID, parameters: input,
                continueInForeground: false,
                delivery: .init(appID: appID, source: .share, expiresAt: expiresAt,
                    expectedResult: .value, userGesturePresent: true, canPresentUI: true,
                    idempotent: false, maximumAttempts: 1)))
        let request = Self(command: command)
        _ = try request.encoded(limits: limits)
        _ = try request.resolve(in: store, now: now)
        return request
    }

    /// Uses the same millisecond dates, sorted keys and tagged HanlinValue wire
    /// representation as the canonical invocation store.
    public func encoded(limits: HanlinValueLimits = .canonical) throws -> Data {
        // Validate the original typed payload before allocating its encoded wire data.
        _ = try command.invocation.parameters.canonicalJSONData(limits: limits)
        let data = try HanlinScriptExtensionStore.encoded(self)
        _ = try HanlinJSONValue.decodeCanonicalJSON(data, limits: limits)
        return data
    }

    /// Explicit marked-request ingress. A well-formed ordinary JSON document
    /// throws notARequest so the original ordinary sharing route can retain it.
    /// A marked request must pass the original strict parser and all admission
    /// checks; a malformed marked request cannot become ordinary executable work.
    public static func decode(
        _ data: Data,
        store: HanlinScriptExtensionStore,
        now: Date = .now,
        limits: HanlinValueLimits = .canonical
    ) throws -> Self {
        try Task.checkCancellation()
        try validateHeader(data, limits: limits)
        let wire = try HanlinScriptExtensionStore.decoded(Wire.self, from: data)
        guard wire.schemaVersion == 1 else {
            throw HanlinSharedMiniAppRequestError.unsupportedSchema(wire.schemaVersion)
        }
        let request = Self(command: wire.command)
        _ = try request.resolve(in: store, now: now)
        return request
    }

    /// Revalidate immediately before the original executor admits and claims the
    /// command. Actual rendering revalidates the original publication again.
    public func validatedPresentation(
        in store: HanlinScriptExtensionStore,
        now: Date = .now,
        limits: HanlinValueLimits = .canonical
    ) throws -> HanlinNativePresentationRequest {
        _ = try encoded(limits: limits)
        return try resolve(in: store, now: now)
    }

    private struct Wire: Decodable {
        let format: String
        let schemaVersion: UInt32
        let command: HanlinScriptResumeCommand
    }

    private static func validateHeader(_ data: Data, limits: HanlinValueLimits) throws {
        // The original parser rejects duplicate keys, malformed UTF-8, excess
        // depth/nodes and the caller's existing payload budget before decoding.
        let json = try HanlinJSONValue.decodeCanonicalJSON(data, limits: limits)
        guard case .object(let object) = json,
              object["format"] == .string(formatMarker) else {
            throw HanlinSharedMiniAppRequestError.notARequest
        }
        guard let rawSchema = object["schemaVersion"],
              case .integer(let integerSchema) = rawSchema,
              let schema = UInt32(exactly: integerSchema) else {
            throw HanlinSharedMiniAppRequestError.invalidRequest
        }
        guard schema == 1 else {
            throw HanlinSharedMiniAppRequestError.unsupportedSchema(schema)
        }
        guard Set(object.map(\.key)) == ["format", "schemaVersion", "command"] else {
            throw HanlinSharedMiniAppRequestError.invalidRequest
        }
    }

    private func resolve(
        in store: HanlinScriptExtensionStore,
        now: Date
    ) throws -> HanlinNativePresentationRequest {
        try Task.checkCancellation()
        let invocation = command.invocation
        guard now.timeIntervalSince1970.isFinite,
              command.createdAt.timeIntervalSince1970.isFinite,
              command.createdAt <= now,
              let delivery = invocation.delivery,
              delivery.schemaVersion == 1,
              delivery.source == .share,
              delivery.expectedResult == .value,
              delivery.userGesturePresent,
              delivery.canPresentUI,
              !delivery.idempotent, delivery.maximumAttempts == 1,
              delivery.widgetOrigin == nil,
              !invocation.continueInForeground,
              delivery.expiresAt.timeIntervalSince1970.isFinite,
              delivery.expiresAt > command.createdAt,
              delivery.expiresAt.timeIntervalSince(command.createdAt) <= HanlinInvocationDelivery.maximumLifetime,
              invocation.identity.generation > 0,
              !invocation.identity.entrypointID.isEmpty,
              !invocation.identity.variantID.isEmpty,
              let actionID = invocation.entityID,
              case .object(let input) = invocation.parameters,
              Set(input.map(\.key)) == ["inputText", "parameters"],
              let rawText = input["inputText"],
              case .string(let text) = rawText,
              let parameters = input["parameters"] else {
            throw HanlinSharedMiniAppRequestError.invalidRequest
        }
        guard delivery.expiresAt > now else {
            throw HanlinSharedMiniAppRequestError.expired
        }
        _ = try HanlinInstalledPackageID(validating: invocation.identity.installedPackageID.rawValue)
        _ = try HanlinPackageID(validating: invocation.identity.packageID.rawValue)
        _ = try HanlinAppID(validating: delivery.appID.rawValue)
        _ = try HanlinActionID(validating: actionID)

        guard let snapshot = try store.loadReadOnly(),
              let record = snapshot.intentEntities.first(where: {
                  $0.identity == invocation.identity && $0.id == actionID
              }), record.appID == delivery.appID else {
            throw HanlinSharedMiniAppRequestError.unavailable
        }
        let presentation = HanlinNativePresentationRequest(
            identity: invocation.identity, kind: .share, sessionID: command.id,
            actionName: actionID, inputText: text, parameters: parameters,
            requiresConfirmation: true)
        let descriptor = try HanlinNativePresentationExecutor.contentDescriptor(for: presentation, in: snapshot)
        _ = try store.loadVerifiedArtifact(ref: descriptor.programRef, sha256: descriptor.programSHA256,
            installedPackageID: invocation.identity.installedPackageID,
            generation: invocation.identity.generation)
        try Task.checkCancellation()
        return presentation
    }
}

public enum HanlinSharedMiniAppRequestError: Error, Equatable, Sendable {
    case notARequest
    case multipleRequests
    case unsupportedSchema(UInt32)
    case invalidRequest
    case expired
    case unavailable
}
