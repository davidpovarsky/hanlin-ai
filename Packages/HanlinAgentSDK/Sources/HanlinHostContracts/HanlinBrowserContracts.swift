import Foundation

/// Names for a proposed Browser projection of the existing Host catalog.
/// These names are not available capabilities or permission grants by themselves.
public enum HanlinBrowserCapability: String, Codable, Sendable {
    case read, navigate, select, scroll, fill
}

/// Reuses the original Host identity. Decoding it creates no live session.
public struct HanlinBrowserScope: Codable, Hashable, Sendable {
    public let session: HanlinHostSession
    public let runID: UUID

    public init(session: HanlinHostSession, runID: UUID) {
        self.session = session; self.runID = runID
    }
}

/// A proposed adapter-issued element reference for the original context generation.
/// The adapter must reject unknown or stale IDs; a label is untrusted page data.
public struct HanlinBrowserElement: Codable, Sendable, Identifiable {
    public let id: UUID
    public let label: String

    public init(id: UUID, label: String) {
        self.id = id; self.label = label
    }
}

public enum HanlinBrowserScrollDirection: String, Codable, Sendable {
    case up, down, left, right
}

/// Ordinary UI requests only. No arbitrary script, shell, file, profile, secret,
/// authentication or permission-management operation is represented here.
public enum HanlinBrowserAction: Codable, Sendable {
    case read
    case navigate(url: String)
    case select(elementID: UUID)
    /// One bounded scroll step as defined by the admitted original adapter.
    case scroll(direction: HanlinBrowserScrollDirection)
    case fill(elementID: UUID, text: String)

    public var capability: HanlinBrowserCapability {
        switch self {
        case .read: .read
        case .navigate: .navigate
        case .select: .select
        case .scroll: .scroll
        case .fill: .fill
        }
    }
}

/// A value-only request for integration through the original Host tool path.
/// The Host must revalidate its current session/context, site, action, target,
/// deadline and one-action consent before dispatch. Neither this value nor its
/// optional consentRequestID authorizes any operation.
public struct HanlinBrowserActionRequest: Codable, Sendable, Identifiable {
    public let schemaVersion: Int
    public let id: UUID
    public let scope: HanlinBrowserScope
    /// Exact observed URL. It is a freshness expectation, not an allowed-site rule.
    public let expectedURL: String
    public let action: HanlinBrowserAction
    /// Correlation with the original Host consent request only; not a token/grant.
    public let consentRequestID: UUID?
    /// UTC Unix milliseconds. The original Host owns expiry and timeout handling.
    public let deadlineEpochMilliseconds: Int64

    public init(schemaVersion: Int = 1, id: UUID = UUID(),
                scope: HanlinBrowserScope, expectedURL: String,
                action: HanlinBrowserAction, consentRequestID: UUID? = nil,
                deadlineEpochMilliseconds: Int64) {
        self.schemaVersion = schemaVersion; self.id = id; self.scope = scope
        self.expectedURL = expectedURL; self.action = action
        self.consentRequestID = consentRequestID
        self.deadlineEpochMilliseconds = deadlineEpochMilliseconds
    }

    /// Structural admission only. The caller supplies an authoritative Host
    /// byte limit; untrusted input must also be bounded before decoding.
    /// Repeated IDs must retain the exact returned Data, not Swift String equality.
    public func canonicalPayloadData(maximumBytes: Int) throws -> Data {
        guard schemaVersion == 1 else { throw HanlinHostError.unsupportedVersion }
        guard deadlineEpochMilliseconds > 0 else { throw HanlinHostError.invalidArguments }
        try hanlinValidateBrowserURL(expectedURL)
        if case .navigate(let url) = action {
            try hanlinValidateBrowserURL(url)
        }
        return try hanlinBrowserCanonicalData(self, maximumBytes: maximumBytes)
    }
}

/// Results are untrusted display data or a bounded original Host error code.
/// Completion/failure here is not a Workflow effect receipt, proof of remote
/// commit, permission to retry, or evidence of physical cancellation/drain.
public enum HanlinBrowserActionOutcome: Codable, Sendable {
    case observation(url: String, text: String, elements: [HanlinBrowserElement])
    case completed
    case failed(code: HanlinHostError)
}

public struct HanlinBrowserActionResult: Codable, Sendable, Identifiable {
    public let schemaVersion: Int
    /// The original action request ID, not a fresh result identity.
    public let id: UUID
    public let scope: HanlinBrowserScope
    public let outcome: HanlinBrowserActionOutcome

    public init(schemaVersion: Int = 1, id: UUID, scope: HanlinBrowserScope,
                outcome: HanlinBrowserActionOutcome) {
        self.schemaVersion = schemaVersion; self.id = id
        self.scope = scope; self.outcome = outcome
    }

    /// The original adapter must separately produce its truthful Workflow effect
    /// receipt. This correlation/size check cannot establish that receipt.
    /// Output must be bounded while collecting it, before this encoded-size check.
    public func canonicalPayloadData(for request: HanlinBrowserActionRequest,
                                     maximumBytes: Int) throws -> Data {
        guard schemaVersion == 1, request.schemaVersion == 1 else {
            throw HanlinHostError.unsupportedVersion
        }
        guard id == request.id, scope == request.scope else {
            throw HanlinHostError.resultMismatch
        }
        if case .observation(let url, _, let elements) = outcome {
            try hanlinValidateBrowserURL(url)
            guard Set(elements.map(\.id)).count == elements.count else {
                throw HanlinHostError.invalidRecord
            }
        }
        return try hanlinBrowserCanonicalData(self, maximumBytes: maximumBytes)
    }
}

/// Cancellation intent for one original action. It creates no authority and is
/// not an acknowledgement that a native task, provider or external effect stopped.
public struct HanlinBrowserCancellationRequest: Codable, Sendable, Identifiable {
    public let schemaVersion: Int
    public let id: UUID
    public let scope: HanlinBrowserScope
    public let actionRequestID: UUID

    public init(schemaVersion: Int = 1, id: UUID = UUID(),
                scope: HanlinBrowserScope, actionRequestID: UUID) {
        self.schemaVersion = schemaVersion; self.id = id
        self.scope = scope; self.actionRequestID = actionRequestID
    }

    public func canonicalPayloadData(for request: HanlinBrowserActionRequest,
                                     maximumBytes: Int) throws -> Data {
        guard schemaVersion == 1, request.schemaVersion == 1 else {
            throw HanlinHostError.unsupportedVersion
        }
        guard actionRequestID == request.id, scope == request.scope else {
            throw HanlinHostError.resultMismatch
        }
        return try hanlinBrowserCanonicalData(self, maximumBytes: maximumBytes)
    }
}

/// Restricts this proposed wire shape to absolute HTTP(S) navigation without
/// embedded credentials. This is syntax validation, never network/site permission.
/// Preserve the original string bytes; do not normalize an identity into another.
private func hanlinValidateBrowserURL(_ value: String) throws {
    // Match the page adapter before Foundation can silently escape raw URL bytes.
    guard !value.utf8.contains(where: { $0 <= 0x20 || $0 == 0x5C || $0 == 0x7F }),
          let components = URLComponents(string: value),
          let scheme = components.scheme?.lowercased(),
          ["http", "https"].contains(scheme),
          components.host?.isEmpty == false,
          components.user == nil, components.password == nil,
          components.url != nil else {
        throw HanlinHostError.invalidArguments
    }
}

private func hanlinBrowserCanonicalData<Value: Encodable>(
    _ value: Value, maximumBytes: Int
) throws -> Data {
    guard maximumBytes > 0 else { throw HanlinHostError.invalidArguments }
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    let data = try encoder.encode(value)
    guard data.count <= maximumBytes else { throw HanlinHostError.outputLimitExceeded }
    return data
}
