import CryptoKit
import Foundation
import HanlinAgentCore
import HanlinAgentTestingUI
import HanlinHostContracts
import HanlinLocalization
import Observation
import SwiftData
import HanlinPlatformContracts
import SwiftUI

enum HanlinAgentTestingAppText {
    static func string(_ key: String.LocalizationValue) -> String {
        String(localized: key, table: "AppAgentTesting", bundle: HanlinLocalization.bundle)
    }
}

/// Values captured when this particular sheet is created. No live profile binding
/// or credential/provider snapshot enters an already-open testing workspace.
struct HanlinAgentTestingAppSnapshot: Sendable {
    let profile: HanlinAgentProfile
    let savedProfiles: [HanlinAgentProfile]

    var draftVariantID: String { "draft-r\(profile.revision)" }

    func variants() throws -> [HanlinAgentTestVariant] {
        try profile.validate()
        guard savedProfiles.allSatisfy({ $0.id == profile.id }) else {
            throw HanlinAgentProfileError.identityMismatch
        }
        guard Set(savedProfiles.map(\.revision)).count == savedProfiles.count else {
            throw HanlinAgentProfileError.revisionConflict
        }
        for saved in savedProfiles { try saved.validate() }
        let captured = [(draftVariantID, profile)] + savedProfiles
            .sorted { $0.revision > $1.revision }
            .map { ("saved-r\($0.revision)", $0) }
        return try captured.map { id, value in
            .init(id: id, profile: value, configurationID: try Self.configurationID(for: value))
        }
    }

    /// This identity covers declared model/runtime values only. It deliberately
    /// excludes instructions/revision so unchanged configurations can be compared
    /// across versions. The original factory still resolves current credentials,
    /// provider admission, availability and permissions for every actual row.
    static func configurationID(for profile: HanlinAgentProfile) throws -> String {
        struct DeclaredScope: Encodable {
            let schemaVersion = 1
            let model: HanlinModelReference
            let runtime: HanlinAgentRuntimeConfiguration
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(DeclaredScope(model: profile.model, runtime: profile.runtime))
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        return "app-model-runtime-v1:" + digest
    }
}

enum HanlinAgentTestingAppEnvironmentError: Error { case missingBuildFacts }

/// An explicit Host declaration from observed application/runtime facts. This
/// is an app-build identity, never a guessed Git SHA or native/device pass.
struct HanlinAgentTestingAppEnvironment: Sendable {
    let bundleIdentifier: String
    let version: String
    let build: String
    let platform: String
    let operatingSystem: String
    let isSimulator: Bool
    let usesAcceptanceFixture: Bool

    init(bundleIdentifier: String?, version: String?, build: String?,
         platform: String, operatingSystem: String, isSimulator: Bool,
         usesAcceptanceFixture: Bool) throws {
        guard let bundleIdentifier, let version, let build,
              [bundleIdentifier, version, build, platform, operatingSystem].allSatisfy({
                  !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
              }) else { throw HanlinAgentTestingAppEnvironmentError.missingBuildFacts }
        self.bundleIdentifier = bundleIdentifier
        self.version = version
        self.build = build
        self.platform = platform
        self.operatingSystem = operatingSystem
        self.isSimulator = isSimulator
        self.usesAcceptanceFixture = usesAcceptanceFixture
    }

    var buildIdentity: String {
        "app-build:\(bundleIdentifier);version=\(version);build=\(build)"
    }

    var evidence: HanlinAgentTestExecutionEvidence {
        let runtime = "\(platform); \(operatingSystem); simulator=\(isSimulator)"
        let route = usesAcceptanceFixture ? "original-acceptance-fixture" : "original-model-provider"
        return .init(kind: usesAcceptanceFixture ? .fixture : .realModel,
            sourceRevision: buildIdentity,
            environmentDescription: runtime + "; declared-route=" + route,
            evidenceReferences: [buildIdentity, "runtime:" + runtime])
    }

    @MainActor
    static func current() throws -> Self {
        #if targetEnvironment(macCatalyst)
        let platform = "Mac Catalyst"
        #elseif os(iOS)
        let platform = "iOS"
        #elseif os(macOS)
        let platform = "macOS"
        #else
        let platform = ProcessInfo.processInfo.operatingSystemVersionString
        #endif
        #if targetEnvironment(simulator)
        let simulator = true
        #else
        let simulator = false
        #endif
        return try .init(bundleIdentifier: Bundle.main.bundleIdentifier,
            version: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
            build: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
            platform: platform,
            operatingSystem: ProcessInfo.processInfo.operatingSystemVersionString,
            isSimulator: simulator,
            usesAcceptanceFixture: AgentRuntimeUIAcceptanceProvider.isEnabled)
    }
}

/// Owns one complete modal presentation. Closing retains this owner and its actual
/// workspace until the original runner returns; nested navigation never closes it.
@MainActor
@Observable
final class HanlinAgentTestingPresentation {
    enum Failure: Equatable { case buildFacts, definition }

    let snapshot: HanlinAgentTestingAppSnapshot
    private(set) var workspace: HanlinAgentTestingWorkspace?
    private(set) var environment: HanlinAgentTestingAppEnvironment?
    private(set) var failure: Failure?
    private(set) var isClosing = false
    private(set) var isClosed = false
    @ObservationIgnored private var contextID: ObjectIdentifier?
    @ObservationIgnored private var closeTask: Task<Void, Never>?

    init(profile: HanlinAgentProfile, savedProfiles: [HanlinAgentProfile]) {
        snapshot = .init(profile: profile, savedProfiles: savedProfiles)
    }

    func prepare(in context: ModelContext) {
        guard !isClosing, !isClosed else { return }
        if let contextID, contextID != ObjectIdentifier(context) {
            close()
            return
        }
        guard workspace == nil, failure == nil else { return }
        contextID = ObjectIdentifier(context)
        do {
            let environment = try HanlinAgentTestingAppEnvironment.current()
            let variants = try snapshot.variants()
            let original = try HanlinApplicationAgentTesting.makeHostPreparation(
                modelContext: context, evidence: environment.evidence
            )
            let workspace = HanlinAgentTestingWorkspace(
                suite: .init(name: HanlinAgentTestingAppText.string("Agent test suite"), cases: []),
                variants: variants, hostPreparation: original
            )
            // History remains available; a user explicitly selects extra versions.
            workspace.selectedVariantIDs = [snapshot.draftVariantID]
            self.environment = environment
            self.workspace = workspace
        } catch is HanlinAgentTestingAppEnvironmentError {
            failure = .buildFacts
        } catch {
            failure = .definition
        }
    }

    /// Idempotent for the Close button, context retirement and outer-sheet disposal.
    /// This task is intentionally independent of a disappearing View's .task.
    @discardableResult
    func close() -> Task<Void, Never> {
        if let closeTask { return closeTask }
        isClosing = true
        let ownedWorkspace = workspace
        // Request cancellation before scheduling the join. A Close immediately
        // after Run must cancel even a task that has not entered the runner yet.
        ownedWorkspace?.stop()
        let task = Task { @MainActor [self, ownedWorkspace] in
            await ownedWorkspace?.cancelAndWait()
            isClosed = true
        }
        closeTask = task
        return task
    }
}

/// Present as the original configuration editor's native sheet. This type owns
/// that sheet's NavigationStack; the reusable workspace owns its actual Run/Stop.
@MainActor
struct HanlinAgentTestingLaunchView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var presentation: HanlinAgentTestingPresentation

    init(profile: HanlinAgentProfile, savedProfiles: [HanlinAgentProfile]) {
        _presentation = State(initialValue: .init(profile: profile, savedProfiles: savedProfiles))
    }

    var body: some View {
        NavigationStack {
            Group {
                if let workspace = presentation.workspace {
                    HanlinAgentTestingView(workspace: workspace)
                } else if let failure = presentation.failure {
                    ContentUnavailableView(
                        HanlinAgentTestingAppText.string("Cannot open agent tests"),
                        systemImage: "exclamationmark.circle",
                        description: Text(failure == .buildFacts
                            ? HanlinAgentTestingAppText.string("Application build information is unavailable.")
                            : HanlinAgentTestingAppText.string("The captured agent or saved history is invalid. Return to the editor to correct it."))
                    )
                    .accessibilityIdentifier("hanlin-agent-testing-app-error")
                } else {
                    ProgressView(HanlinAgentTestingAppText.string("Opening agent tests"))
                }
            }
            .disabled(presentation.isClosing)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(HanlinAgentTestingAppText.string("Close tests")) {
                        presentation.close()
                    }
                    .disabled(presentation.isClosing)
                    .accessibilityIdentifier("hanlin-agent-testing-app-close")
                }
                if let environment = presentation.environment {
                    ToolbarItem(placement: .primaryAction) {
                        NavigationLink {
                            HanlinAgentTestingEnvironmentView(
                                environment: environment, snapshot: presentation.snapshot
                            )
                        } label: {
                            Label(HanlinAgentTestingAppText.string("Test environment"), systemImage: "info.circle")
                                .labelStyle(.iconOnly)
                        }
                        .accessibilityIdentifier("hanlin-agent-testing-app-environment")
                    }
                }
            }
        }
        .accessibilityIdentifier("hanlin-agent-testing-app-sheet")
        .interactiveDismissDisabled(presentation.workspace?.isBusy == true || presentation.isClosing)
        .overlay {
            if presentation.isClosing {
                ProgressView(HanlinAgentTestingAppText.string("Waiting for the original run to finish"))
                    .padding()
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityIdentifier("hanlin-agent-testing-app-closing")
            }
        }
        .task(id: ObjectIdentifier(modelContext)) {
            presentation.prepare(in: modelContext)
        }
        .onChange(of: presentation.isClosed) { _, closed in
            if closed { dismiss() }
        }
        .onDisappear {
            // Attached to the outer NavigationStack, not the root Form that
            // disappears when a report, observation or environment is pushed.
            presentation.close()
        }
    }
}

@MainActor
private struct HanlinAgentTestingEnvironmentView: View {
    let environment: HanlinAgentTestingAppEnvironment
    let snapshot: HanlinAgentTestingAppSnapshot

    var body: some View {
        HanlinHostForm {
            Section(header: Text(HanlinAgentTestingAppText.string("Captured versions")).hanlinHostSecondaryText()) {
                LabeledContent(HanlinAgentTestingAppText.string("Current draft"),
                               value: snapshot.profile.name)
                LabeledContent(HanlinAgentTestingAppText.string("Revision"),
                               value: snapshot.profile.revision.formatted())
                LabeledContent(HanlinAgentTestingAppText.string("Saved versions"),
                               value: snapshot.savedProfiles.count.formatted())
            }
            Section {
                LabeledContent(HanlinAgentTestingAppText.string("Declared execution route"),
                    value: environment.usesAcceptanceFixture
                        ? HanlinAgentTestingAppText.string("Original acceptance fixture")
                        : HanlinAgentTestingAppText.string("Original model provider"))
                    .accessibilityIdentifier("hanlin-agent-testing-app-evidence-kind")
                LabeledContent(HanlinAgentTestingAppText.string("App build identity"),
                               value: environment.buildIdentity)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("hanlin-agent-testing-app-build")
                Text(environment.evidence.environmentDescription)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("hanlin-agent-testing-app-runtime")
            } header: { Text(HanlinAgentTestingAppText.string("Environment declaration")).hanlinHostSecondaryText() }
            footer: {
                Text(HanlinAgentTestingAppText.string("These are observed app-build and runtime facts, not a passing result or proof of native effects. Actual observations retain their own evidence.")).hanlinHostSecondaryText()
            }
            Section {
                Text(HanlinAgentTestingAppText.string("Configuration identity covers the captured model and runtime settings. The original application resolves current credentials, availability and permissions for each run."))
                Text(HanlinAgentTestingAppText.string("The current app accepts null fixture inputs. Unimported fixture data or paths remain blocked by the original preparation."))
                Text(HanlinAgentTestingAppText.string("This workspace captures the current draft and saved versions without saving changes to the agent."))
            }
        }
        .navigationTitle(HanlinAgentTestingAppText.string("Test environment"))
        .accessibilityIdentifier("hanlin-agent-testing-app-environment-detail")
    }
}
