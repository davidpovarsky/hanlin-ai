import Foundation
import HanlinChatCore
import HanlinHostContracts
import HanlinPlatformContracts

/// A reusable test definition, not a permission grant or a second conversation store.
public struct HanlinAgentTestSuite: Codable, Hashable, Sendable, Identifiable {
    public static let currentSchemaVersion = 1
    public var schemaVersion: Int
    public var id: UUID
    public var revision: Int
    public var name: String
    public var cases: [HanlinAgentTestCase]

    public init(id: UUID = UUID(), revision: Int = 1, name: String, cases: [HanlinAgentTestCase]) {
        schemaVersion = Self.currentSchemaVersion
        self.id = id; self.revision = revision; self.name = name; self.cases = cases
    }

    public func validate() throws {
        guard schemaVersion == Self.currentSchemaVersion, revision > 0, !name.isEmpty,
              !cases.isEmpty, Set(cases.map(\.id)).count == cases.count else {
            throw HanlinAgentTestingError.invalidDefinition
        }
        for item in cases { try item.validate() }
    }
}

public struct HanlinAgentTestCase: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var prompt: String
    /// Host-owned fixture identifiers/data. The factory imports attachments through its
    /// original scoped service; these values never become executable paths or grants.
    public var fixtureInputs: HanlinJSONValue
    public var expectations: HanlinAgentTestExpectations
    public var reviewCriteria: [String]

    public init(id: UUID = UUID(), name: String, prompt: String,
                fixtureInputs: HanlinJSONValue = .null,
                expectations: HanlinAgentTestExpectations = .init(),
                reviewCriteria: [String] = []) {
        self.id = id; self.name = name; self.prompt = prompt; self.fixtureInputs = fixtureInputs
        self.expectations = expectations; self.reviewCriteria = reviewCriteria
    }

    public func validate() throws {
        guard !name.isEmpty, !prompt.isEmpty, reviewCriteria.allSatisfy({ !$0.isEmpty }) else {
            throw HanlinAgentTestingError.invalidDefinition
        }
        try expectations.validate()
        _ = try fixtureInputs.canonicalJSONData()
    }
}

public enum HanlinAgentTestEventKind: String, Codable, Hashable, Sendable {
    case runStarted, modelAttempt, stepStarted, text, structuredPart, source, file
    case toolCall, toolResult, toolApproval, stepFinished, finished, cancelled
}

public struct HanlinAgentTestArtifactRequirement: Codable, Hashable, Sendable {
    public var mediaType: String?
    public var minimumByteCount: Int?
    public var sha256: String?
    public var minimumCount: Int

    public init(mediaType: String? = nil, minimumByteCount: Int? = nil,
                sha256: String? = nil, minimumCount: Int = 1) {
        self.mediaType = mediaType; self.minimumByteCount = minimumByteCount
        self.sha256 = sha256; self.minimumCount = minimumCount
    }
}

public struct HanlinAgentTestExpectations: Codable, Hashable, Sendable {
    /// Original JSON bytes retain exact decimal and Unicode semantics.
    public var outputSchemaJSON: Data?
    public var expectedText: String?
    /// Required tools must have a correlated, completed, certain original Host receipt.
    public var requiredTools: [HanlinLogicalToolID]
    /// Any original receipt for a forbidden tool fails, including denied attempts.
    public var forbiddenTools: [HanlinLogicalToolID]
    /// Names additionally cover model requests that never reached a known Host tool.
    public var forbiddenRequestedToolNames: [String]
    public var requiredEvents: [HanlinAgentTestEventKind]
    public var forbiddenEvents: [HanlinAgentTestEventKind]
    public var artifacts: [HanlinAgentTestArtifactRequirement]

    public init(outputSchemaJSON: Data? = nil, expectedText: String? = nil,
                requiredTools: [HanlinLogicalToolID] = [],
                forbiddenTools: [HanlinLogicalToolID] = [],
                forbiddenRequestedToolNames: [String] = [],
                requiredEvents: [HanlinAgentTestEventKind] = [],
                forbiddenEvents: [HanlinAgentTestEventKind] = [],
                artifacts: [HanlinAgentTestArtifactRequirement] = []) {
        self.outputSchemaJSON = outputSchemaJSON; self.expectedText = expectedText
        self.requiredTools = requiredTools; self.forbiddenTools = forbiddenTools
        self.forbiddenRequestedToolNames = forbiddenRequestedToolNames
        self.requiredEvents = requiredEvents; self.forbiddenEvents = forbiddenEvents
        self.artifacts = artifacts
    }

    public func validate() throws {
        guard Set(requiredTools).isDisjoint(with: Set(forbiddenTools)),
              Set(requiredEvents).isDisjoint(with: Set(forbiddenEvents)),
              forbiddenRequestedToolNames.allSatisfy({ !$0.isEmpty }),
              artifacts.allSatisfy({ requirement in
                  requirement.minimumCount > 0 &&
                  (requirement.minimumByteCount.map { $0 >= 0 } ?? true) &&
                  (requirement.mediaType.map { !$0.isEmpty } ?? true) &&
                  (requirement.sha256.map(Self.isSHA256) ?? true)
              }) else { throw HanlinAgentTestingError.invalidDefinition }
        if let outputSchemaJSON { _ = try HanlinHostSchemaValidation(schemaJSON: outputSchemaJSON) }
    }

    static func isSHA256(_ value: String) -> Bool {
        value.utf8.count == 64 && value.utf8.allSatisfy {
            (48...57).contains($0) || (97...102).contains($0)
        }
    }
}

/// Each matrix row carries the complete immutable profile snapshot, including model and
/// runtime settings. configurationID names a caller-owned configuration without secrets.
public struct HanlinAgentTestVariant: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let profile: HanlinAgentProfile
    public let configurationID: String

    public init(id: String, profile: HanlinAgentProfile, configurationID: String) {
        self.id = id; self.profile = profile; self.configurationID = configurationID
    }
}

/// These are explicit Host declarations, never inferred from a successful fixture test.
/// A report's deterministic assertions do not prove provider quality or device acceptance.
public struct HanlinAgentTestExecutionEvidence: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Hashable, Sendable {
        case fixture, realModel, nativeEffect, physicalDevice
    }
    public let kind: Kind
    public let sourceRevision: String
    public let environmentDescription: String
    public let evidenceReferences: [String]

    public init(kind: Kind, sourceRevision: String, environmentDescription: String,
                evidenceReferences: [String] = []) {
        self.kind = kind; self.sourceRevision = sourceRevision
        self.environmentDescription = environmentDescription; self.evidenceReferences = evidenceReferences
    }
}

public struct HanlinAgentTestArtifactObservation: Codable, Hashable, Sendable {
    public enum Source: String, Codable, Hashable, Sendable {
        case providerFile, hostAttachment, hostResource, hostInspection
    }
    public let runID: UUID
    public let source: Source
    /// An opaque reference for review, never authority to reopen or execute the resource.
    public let reference: String
    public let mediaType: String?
    public let byteCount: Int?
    public let sha256: String?

    public init(runID: UUID, source: Source, reference: String, mediaType: String? = nil,
                byteCount: Int? = nil, sha256: String? = nil) {
        self.runID = runID; self.source = source; self.reference = reference
        self.mediaType = mediaType; self.byteCount = byteCount; self.sha256 = sha256
    }
}

public enum HanlinAgentTestStatus: String, Codable, Hashable, Sendable {
    case passed, failed, needsReview, cancelled, blocked, notRun
}

public struct HanlinAgentTestAssertion: Codable, Hashable, Sendable {
    public let name: String
    public let passed: Bool
    public let detail: String
    public init(name: String, passed: Bool, detail: String) {
        self.name = name; self.passed = passed; self.detail = detail
    }
}

public struct HanlinAgentTestObservation: Codable, Hashable, Sendable, Identifiable {
    public let id: UUID
    public let caseID: UUID
    public let caseFingerprint: String
    public let variant: HanlinAgentTestVariant
    public let iteration: Int
    public let session: HanlinHostSession
    public var runID: UUID?
    public var status: HanlinAgentTestStatus
    public var evidence: HanlinAgentTestExecutionEvidence?
    public var startedAt: Date?
    public var elapsedSeconds: Double?
    public var usage: HanlinChatTokenUsage?
    /// Original producer admission evidence, read only from this run's drained record.
    /// Nil preserves historical reports and never means a fallback executed successfully.
    public var modelAttempts: [HanlinModelAttemptEvent]? = nil
    public var finalText: String
    public var eventKinds: [HanlinAgentTestEventKind]
    public var requestedToolNames: [String]
    public var receipts: [HanlinHostExecutionResult]
    public var artifacts: [HanlinAgentTestArtifactObservation]
    public var assertions: [HanlinAgentTestAssertion]
    public var reviewCriteria: [String]
    /// Typed/sanitized failure codes only; provider errors can contain credentials/payloads.
    public var failureCode: String?

    init(id: UUID, testCase: HanlinAgentTestCase, fingerprint: String,
         variant: HanlinAgentTestVariant, iteration: Int, session: HanlinHostSession) {
        self.id = id; caseID = testCase.id; caseFingerprint = fingerprint
        self.variant = variant; self.iteration = iteration; self.session = session
        status = .notRun; finalText = ""; eventKinds = []; requestedToolNames = []
        receipts = []; artifacts = []; assertions = []; reviewCriteria = testCase.reviewCriteria
    }
}

public struct HanlinAgentTestReport: Codable, Hashable, Sendable, Identifiable {
    public let id: UUID
    public let suiteID: UUID
    public let suiteRevision: Int
    public let startedAt: Date
    public var completedAt: Date?
    public var observations: [HanlinAgentTestObservation]
    /// Host-owned preparation rows without an admitted Session. Optional for old report JSON.
    public var unpreparedObservations: [HanlinAgentTestUnpreparedObservation]? = nil
    /// No all-pass summary is synthesized for an empty, cancelled or unexecuted matrix.
    public var allDeterministicAssertionsPassed: Bool {
        (unpreparedObservations?.isEmpty ?? true) && !observations.isEmpty && observations.allSatisfy {
            $0.status == .passed || $0.status == .needsReview
        }
    }
}

public struct HanlinAgentTestComparison: Codable, Hashable, Sendable {
    public let before: UUID
    public let after: UUID
    public let comparable: Bool
    public let reason: String?
    public let statusBefore: HanlinAgentTestStatus
    public let statusAfter: HanlinAgentTestStatus
    public let elapsedDeltaSeconds: Double?
    public let totalTokenDelta: Int?
}

public enum HanlinAgentTestingError: String, Error, Codable, Sendable {
    case invalidDefinition, duplicateRun, sessionMismatch, existingConversation
    case missingTerminalEvidence, mismatchedEvidence, invalidArtifact, preparationFailed
    case executionFailed, receiptUnavailable, artifactInspectionFailed
}
