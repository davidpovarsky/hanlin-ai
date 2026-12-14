import Foundation
import HanlinPlatformContracts

/// Placement requested from an installed host factory, never a route or executable UI.
/// The actual scene owner chooses a supported placement before mounting its original view.
public enum HanlinHostNativeUIPlacement: String, Codable, CaseIterable, Hashable, Sendable {
    case inline, sheet, inspector, fullScreen
}

public enum HanlinHostNativeUIKind: String, Codable, Hashable, Sendable {
    case screen, form, picker, credential
}

/// Metadata on the ORIGINAL HanlinHostTool. There is no second component registry:
/// the tool's logical ID identifies the installed host factory, and its descriptor
/// supplies localized semantics, input/output schemas, risk and capability policy.
/// A catalog snapshot is not consent; the host must recheck eligibility before UI entry.
public struct HanlinHostNativeUIComponent: Codable, Hashable, Sendable {
    public let schemaVersion: Int
    public let kind: HanlinHostNativeUIKind
    public let placements: [HanlinHostNativeUIPlacement]

    public init(schemaVersion: Int = 1, kind: HanlinHostNativeUIKind,
                placements: [HanlinHostNativeUIPlacement]) {
        self.schemaVersion = schemaVersion
        self.kind = kind
        self.placements = placements
    }

    /// Provider/account/scope are chosen by the installed credential factory.
    /// The model cannot pass a secret, prompt, provider URL or field definition.
    public static var credentialInputSchema: HanlinJSONSchemaDocument {
        get throws {
            try HanlinJSONSchemaDocument.decodeCanonicalJSON(
                Data(#"{"type":"object","properties":{},"additionalProperties":false}"#.utf8),
                defaultDialect: .draft2020_12)
        }
    }

    /// Credential completion has no token, key, reference, free-form error or payload.
    public static var credentialOutputSchema: HanlinJSONSchemaDocument {
        get throws {
            try HanlinJSONSchemaDocument.decodeCanonicalJSON(
                Data(#"{"type":"object","properties":{"status":{"type":"string","enum":["completed","cancelled","denied","unavailable","failed","timedOut"]}},"required":["status"],"additionalProperties":false}"#.utf8),
                defaultDialect: .draft2020_12)
        }
    }

    public func validate(tool: HanlinHostTool) throws {
        guard schemaVersion == 1 else { throw HanlinHostError.unsupportedVersion }
        guard !placements.isEmpty, Set(placements).count == placements.count else {
            throw HanlinHostError.invalidArguments
        }
        guard tool.descriptor.outputSchema != nil else { throw HanlinHostError.invalidArguments }
        if kind == .credential {
            guard tool.descriptor.inputSchema == (try Self.credentialInputSchema),
                  tool.descriptor.outputSchema == (try Self.credentialOutputSchema),
                  tool.originalInputSchemaJSON == nil,
                  tool.writeGuarantee != .readOnly,
                  [.write, .destructive, .privileged].contains(tool.descriptor.risk) else {
                throw HanlinHostError.invalidArguments
            }
        }
    }
}

/// Ephemeral host-side binding of a native factory to an already reserved tool call.
/// Deliberately not Codable: restoring presentation metadata cannot replay an effect.
/// Construct inside the original HostIntegration.execute path after live permission
/// and JSON Schema checks, then await the original host UI and return to that SAME call.
public struct HanlinHostNativeUIRequest: Sendable {
    public let invocation: HanlinHostInvocation
    public let component: HanlinHostNativeUIComponent
    public let placement: HanlinHostNativeUIPlacement
    public let outputSchema: HanlinJSONSchemaDocument

    public init(invocation: HanlinHostInvocation, tool: HanlinHostTool,
                placement: HanlinHostNativeUIPlacement,
                currentContext: HanlinHostContext, now: Date = .now) throws {
        guard let component = tool.nativeUI else { throw HanlinHostError.unknownTool }
        try component.validate(tool: tool)
        guard let outputSchema = tool.descriptor.outputSchema else { throw HanlinHostError.invalidArguments }
        guard invocation.request.logicalToolID == tool.route.logicalToolID,
              invocation.request.logicalToolID == tool.descriptor.logicalID,
              invocation.request.descriptorRevision == tool.route.descriptorRevision,
              invocation.request.descriptorRevision == tool.descriptor.descriptorRevision,
              invocation.request.aliasUsed.utf8.elementsEqual(tool.route.alias.utf8),
              invocation.writeGuarantee == tool.writeGuarantee,
              component.placements.contains(placement) else {
            throw HanlinHostError.invalidArguments
        }
        if component.kind == .credential {
            guard case .object(let fields) = invocation.request.arguments, fields.isEmpty else {
                throw HanlinHostError.invalidArguments
            }
            if let original = invocation.originalArgumentsJSON {
                guard case .object(let fields) = try HanlinJSONValue.decodeCanonicalJSON(original), fields.isEmpty else {
                    throw HanlinHostError.invalidArguments
                }
            }
        }
        self.invocation = invocation
        self.component = component
        self.placement = placement
        self.outputSchema = outputSchema
        try validate(currentContext: currentContext, now: now)
    }

    /// Call again at the actual mount and completion boundaries. This is scope and
    /// deadline validation only; live consent/revocation and cancellation stay with
    /// the existing host authority and original dispatcher, never this value object.
    public func validate(currentContext: HanlinHostContext, now: Date = .now) throws {
        guard invocation.session.context == currentContext else { throw HanlinHostError.staleContext }
        guard let deadline = invocation.request.deadline,
              deadline.timeIntervalSince1970.isFinite, now.timeIntervalSince1970.isFinite,
              deadline > now else { throw HanlinHostError.deadlineExceeded }
        guard invocation.step >= 0, !invocation.providerCallID.isEmpty,
              invocation.providerCallID.utf8.count <= 512 else { throw HanlinHostError.invalidArguments }
    }

    /// Exact ephemeral presentation identity. Observers must not reuse a receipt
    /// after a placement/schema/binding change, even within the same tool call.
    public func matches(_ other: Self) -> Bool {
        invocation.session == other.invocation.session &&
        invocation.runID == other.invocation.runID && invocation.resultID == other.invocation.resultID &&
        invocation.step == other.invocation.step &&
        invocation.providerCallID.utf8.elementsEqual(other.invocation.providerCallID.utf8) &&
        invocation.request == other.invocation.request &&
        invocation.writeGuarantee == other.invocation.writeGuarantee &&
        invocation.expectedRevision.map { Data($0.utf8) } == other.invocation.expectedRevision.map { Data($0.utf8) } &&
        invocation.originalArgumentsJSON == other.invocation.originalArgumentsJSON &&
        component == other.component && placement == other.placement && outputSchema == other.outputSchema
    }
}

/// Only the actual scene owner issues this after the original view is mounted.
/// Queue admission, a navigation request or a reconstructed historical value is
/// not a mount receipt. This receipt grants no permission and is not persisted.
public struct HanlinHostNativeUIMount: Sendable {
    fileprivate let request: HanlinHostNativeUIRequest

    public init(presented request: HanlinHostNativeUIRequest,
                currentContext: HanlinHostContext, now: Date = .now) throws {
        try request.validate(currentContext: currentContext, now: now)
        self.request = request
    }
}

public enum HanlinHostNativeUIStatus: String, Codable, CaseIterable, Hashable, Sendable {
    case completed, cancelled, denied, unavailable, failed, timedOut
}

/// The permitted result projection for a host component. Secrets never enter this
/// type: credential factories write directly through their ORIGINAL credential owner
/// and return a status. Non-sensitive form/picker outputs retain their original shape,
/// and the host's original validator must accept them before model delivery. Other UI
/// statuses map to the existing canonical tool outcomes, not a second failure envelope.
/// Native factories must also keep secrets out of progress, errors and diagnostics.
public struct HanlinHostNativeUIResult: Sendable {
    private let request: HanlinHostNativeUIRequest
    public let status: HanlinHostNativeUIStatus
    private let payload: HanlinJSONValue?

    public init(request: HanlinHostNativeUIRequest, status: HanlinHostNativeUIStatus,
                payload: HanlinJSONValue? = nil, mount: HanlinHostNativeUIMount? = nil) throws {
        if status == .completed {
            guard let mount, request.matches(mount.request) else { throw HanlinHostError.resultMismatch }
        } else if payload != nil {
            throw HanlinHostError.invalidArguments
        }
        if let mount, !request.matches(mount.request) { throw HanlinHostError.resultMismatch }
        if request.component.kind == .credential && payload != nil { throw HanlinHostError.invalidArguments }
        if request.component.kind != .credential && status == .completed && payload == nil {
            throw HanlinHostError.invalidArguments
        }
        self.request = request
        self.status = status
        self.payload = payload
    }

    /// Deliver through the original tool result, not continueInteraction (a new turn).
    /// The caller still owns the actual effectState and canonical failure/cancel/deny
    /// receipt. This projection does not assert rollback, consent or completed effects.
    public func modelValue(for original: HanlinHostNativeUIRequest,
                           currentContext: HanlinHostContext, now: Date = .now,
                           validateOutput: (HanlinJSONValue, HanlinJSONSchemaDocument) throws -> Void) throws -> HanlinJSONValue {
        guard request.matches(original) else { throw HanlinHostError.resultMismatch }
        guard original.invocation.session.context == currentContext else { throw HanlinHostError.staleContext }
        guard now.timeIntervalSince1970.isFinite else { throw HanlinHostError.deadlineExceeded }
        // A timeout can be reported after its own deadline; other results cannot revive it.
        if status != .timedOut { try original.validate(currentContext: currentContext, now: now) }
        let value: HanlinJSONValue
        if original.component.kind == .credential {
            value = .object(["status": .string(status.rawValue)])
        } else {
            guard status == .completed, let payload else { throw HanlinHostError.invalidArguments }
            value = payload
        }
        guard try JSONEncoder().encode(value).count <= original.invocation.request.limits.maximumOutputBytes else {
            throw HanlinHostError.outputLimitExceeded
        }
        try validateOutput(value, original.outputSchema)
        return value
    }
}
