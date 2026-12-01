import Foundation
import HanlinAgentCore
import HanlinHostContracts
import Observation

/// A presentation owner for the original runner. The caller supplies the actual
/// approved original preparation path; this type creates no Host or store.
@MainActor
@Observable
public final class HanlinAgentTestingWorkspace {
    public enum Phase: Equatable, Sendable {
        case idle, running, stopping, finished, failed
    }

    public struct Snapshot: Hashable, Sendable {
        public let suite: HanlinAgentTestSuite
        public let variants: [HanlinAgentTestVariant]
        public let repetitions: Int
        public let localeIdentifier: String
    }

    /// Both cases retain the producer's original observation identity. An
    /// unprepared row never receives a placeholder Session, usage or evidence.
    public enum MatrixRow: Hashable, Sendable, Identifiable {
        case observation(HanlinAgentTestObservation)
        case unprepared(HanlinAgentTestUnpreparedObservation)

        public var id: UUID {
            switch self {
            case .observation(let value): value.id
            case .unprepared(let value): value.id
            }
        }
        public var caseID: UUID {
            switch self {
            case .observation(let value): value.caseID
            case .unprepared(let value): value.caseID
            }
        }
        public var variant: HanlinAgentTestVariant {
            switch self {
            case .observation(let value): value.variant
            case .unprepared(let value): value.variant
            }
        }
        public var iteration: Int {
            switch self {
            case .observation(let value): value.iteration
            case .unprepared(let value): value.iteration
            }
        }
        public var status: HanlinAgentTestStatus {
            switch self {
            case .observation(let value): value.status
            case .unprepared(let value):
                switch value.status {
                case .notRun: .notRun
                case .blocked: .blocked
                case .cancelled: .cancelled
                }
            }
        }
    }

    public struct CompletedRun: Identifiable, Sendable {
        public let snapshot: Snapshot
        public let report: HanlinAgentTestReport
        public var id: UUID { report.id }

        /// Recombine actual identities in the captured variant/case/repetition
        /// order. Report arrays remain untouched, including old JSON's nil field.
        public var rows: [MatrixRow] {
            let variants = Dictionary(uniqueKeysWithValues:
                snapshot.variants.enumerated().map { ($0.element.id, $0.offset) })
            let cases = Dictionary(uniqueKeysWithValues:
                snapshot.suite.cases.enumerated().map { ($0.element.id, $0.offset) })
            let rows = report.observations.map(MatrixRow.observation)
                + (report.unpreparedObservations ?? []).map(MatrixRow.unprepared)
            return rows.sorted { lhs, rhs in
                let lv = variants[lhs.variant.id] ?? Int.max
                let rv = variants[rhs.variant.id] ?? Int.max
                if lv != rv { return lv < rv }
                let lc = cases[lhs.caseID] ?? Int.max
                let rc = cases[rhs.caseID] ?? Int.max
                if lc != rc { return lc < rc }
                if lhs.iteration != rhs.iteration { return lhs.iteration < rhs.iteration }
                return lhs.id.uuidString < rhs.id.uuidString
            }
        }
    }

    /// Editable draft only. Every run captures an independent value snapshot.
    public var suite: HanlinAgentTestSuite
    /// Host-approved immutable versions and configuration identities.
    public let variants: [HanlinAgentTestVariant]
    public var selectedVariantIDs: Set<String>
    public var repetitions = 1
    public private(set) var phase: Phase = .idle
    public private(set) var activeSnapshot: Snapshot?
    public private(set) var activeRequest: HanlinAgentTestRunRequest?
    public private(set) var completedObservations: [HanlinAgentTestObservation] = []
    public private(set) var completedRuns: [CompletedRun] = []
    public private(set) var failureCode: String?

    private enum Preparation {
        case fixed(HanlinConversationNamespace, HanlinAgentTestRunner.SessionFactory)
        case host(HanlinAgentTestHostPreparation)
    }
    private let preparation: Preparation
    private let runner: HanlinAgentTestRunner
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var identity: UUID?

    public convenience init(
        suite: HanlinAgentTestSuite,
        variants: [HanlinAgentTestVariant],
        namespace: HanlinConversationNamespace,
        factory: @escaping HanlinAgentTestRunner.SessionFactory
    ) {
        self.init(suite: suite, variants: variants, namespace: namespace,
                  runner: HanlinAgentTestRunner(), factory: factory)
    }

    /// Applications supply their actual original owner/provider preparation.
    /// The original runner admits each Host-issued conversation identity.
    public convenience init(
        suite: HanlinAgentTestSuite,
        variants: [HanlinAgentTestVariant],
        hostPreparation: HanlinAgentTestHostPreparation
    ) {
        self.init(suite: suite, variants: variants,
                  preparation: .host(hostPreparation), runner: HanlinAgentTestRunner())
    }

    /// Tests may inject the same original runner to observe its real progress
    /// boundary. Production has no alternate run implementation or fake factory.
    convenience init(
        suite: HanlinAgentTestSuite,
        variants: [HanlinAgentTestVariant],
        namespace: HanlinConversationNamespace,
        runner: HanlinAgentTestRunner,
        factory: @escaping HanlinAgentTestRunner.SessionFactory
    ) {
        self.init(suite: suite, variants: variants,
                  preparation: .fixed(namespace, factory), runner: runner)
    }

    private init(
        suite: HanlinAgentTestSuite,
        variants: [HanlinAgentTestVariant],
        preparation: Preparation,
        runner: HanlinAgentTestRunner
    ) {
        self.suite = suite
        self.variants = variants
        self.preparation = preparation
        self.runner = runner
        selectedVariantIDs = Set(variants.map(\.id))
    }

    public var isBusy: Bool { phase == .running || phase == .stopping }
    public var reports: [HanlinAgentTestReport] { completedRuns.map(\.report) }

    /// A cheap presentation gate; canonical validation still runs before start.
    public var canStart: Bool {
        !isBusy && repetitions > 0 && !suite.cases.isEmpty
            && !selectedVariantIDs.isEmpty
    }

    /// Import replaces the draft atomically only after original validation.
    public func importSuite(data: Data) throws {
        guard !isBusy else { throw HanlinAgentTestingError.duplicateRun }
        try replaceSuite(HanlinAgentTestingDocument.decodeSuite(data))
    }

    public func replaceSuite(_ candidate: HanlinAgentTestSuite) throws {
        guard !isBusy else { throw HanlinAgentTestingError.duplicateRun }
        try candidate.validate()
        suite = candidate
    }

    public func saveCase(_ candidate: HanlinAgentTestCase) throws {
        guard !isBusy else { throw HanlinAgentTestingError.duplicateRun }
        try candidate.validate()
        if let index = suite.cases.firstIndex(where: { $0.id == candidate.id }) {
            suite.cases[index] = candidate
        } else {
            suite.cases.append(candidate)
        }
    }

    /// Explicit user action only. Even an immediately cancelled task enters the
    /// original runner's cancelled preflight, so no factory is admitted.
    @discardableResult
    public func start(localeIdentifier: String = "en") throws -> Task<Void, Never> {
        guard task == nil else { throw HanlinAgentTestingError.duplicateRun }
        try suite.validate()
        let chosen = variants.filter { selectedVariantIDs.contains($0.id) }
        guard repetitions > 0, !chosen.isEmpty,
              Set(chosen.map(\.id)) == selectedVariantIDs,
              Set(chosen.map(\.id)).count == chosen.count,
              chosen.allSatisfy({ !$0.id.isEmpty && !$0.configurationID.isEmpty }) else {
            throw HanlinAgentTestingError.invalidDefinition
        }
        for variant in chosen { try variant.profile.validate() }
        let snapshot = Snapshot(suite: suite, variants: chosen, repetitions: repetitions,
                                localeIdentifier: localeIdentifier)
        let token = UUID()
        identity = token
        activeSnapshot = snapshot
        activeRequest = nil
        completedObservations = []
        failureCode = nil
        phase = .running
        runner.onProgress = { [weak self] progress in
            self?.receive(progress, for: token)
        }

        // Retain this owner until the original runner joins preparation, effects
        // and persisted receipts. Losing a View does not abandon that lifetime.
        let started = Task { @MainActor [self] in
            do {
                let report: HanlinAgentTestReport
                switch preparation {
                case .fixed(let namespace, let factory):
                    report = try await runner.run(
                        suite: snapshot.suite, variants: snapshot.variants,
                        namespace: namespace, repetitions: snapshot.repetitions,
                        localeIdentifier: snapshot.localeIdentifier, factory: factory
                    )
                case .host(let hostPreparation):
                    report = try await runner.run(
                        suite: snapshot.suite, variants: snapshot.variants,
                        hostPreparation: hostPreparation, repetitions: snapshot.repetitions,
                        localeIdentifier: snapshot.localeIdentifier
                    )
                }
                guard identity == token else { return }
                completedRuns.append(.init(snapshot: snapshot, report: report))
                completedObservations = report.observations
                finish(.finished, for: token)
            } catch {
                guard identity == token else { return }
                // The producer's typed codes are safe; arbitrary error bodies
                // may contain provider data and are never exposed by this UI.
                failureCode = (error as? HanlinAgentTestingError)?.rawValue
                    ?? HanlinAgentTestingError.executionFailed.rawValue
                finish(.failed, for: token)
            }
        }
        task = started
        return started
    }

    /// Request only: the original Task cancellation handler cancels its own
    /// preparation/Session. isBusy stays true until run() returns after draining.
    public func stop() {
        guard let task else { return }
        phase = .stopping
        task.cancel()
    }

    /// Hosts can await this before disposing their testing presentation/storage.
    /// The captured task cannot accidentally join or cancel a later run.
    public func cancelAndWait() async {
        let current = task
        stop()
        await current?.value
    }

    public func waitForCompletion() async {
        let current = task
        await current?.value
    }

    /// The original comparison retains incomparability and unknown deltas.
    public func comparison(before: UUID, after: UUID) -> HanlinAgentTestComparison? {
        let observations = completedRuns.flatMap(\.report.observations)
        guard let first = observations.first(where: { $0.id == before }),
              let second = observations.first(where: { $0.id == after }) else { return nil }
        return HanlinAgentTestRunner.compare(first, second)
    }

    private func receive(_ progress: HanlinAgentTestProgress, for token: UUID) {
        guard identity == token else { return }
        switch progress {
        case .started(let request):
            activeRequest = request
        case .completed(let observation):
            guard activeRequest?.observationID == observation.id,
                  activeRequest?.session == observation.session else { return }
            if let index = completedObservations.firstIndex(where: { $0.id == observation.id }) {
                completedObservations[index] = observation
            } else {
                completedObservations.append(observation)
            }
            activeRequest = nil
        }
    }

    private func finish(_ result: Phase, for token: UUID) {
        guard identity == token else { return }
        runner.onProgress = nil
        identity = nil
        task = nil
        activeRequest = nil
        activeSnapshot = nil
        phase = result
    }
}
