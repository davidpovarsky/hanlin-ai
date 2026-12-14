import A2UICore
import A2UISwiftUI
import Foundation
import HanlinPresentationKit
import Observation
import SwiftUI
import Synchronization
import TaskVisualizationKit
import Testing
@testable import HanlinA2UI
@testable import HanlinTaskVisualizationUI

/// Executes the original processor, schema, Node and data model. The host action
/// closure is an explicit test boundary; these tests do not claim app persistence.
@Suite("Original A2UI TaskWorkspace adapter", .serialized)
@MainActor
struct HanlinTaskWorkspaceCatalogTests {
    @Test func originalSchemaAndNativeBuilderRequireExplicitInstallation() throws {
        let fixture = try Fixture()
        defer { fixture.session.close() }
        let capabilities = try fixture.configuration.rendererCapabilitiesJSON(includeInlineCatalogs: true)
        let root = try #require(try JSONSerialization.jsonObject(with: capabilities) as? [String: Any])
        let version = try #require(root["1.0"] as? [String: Any])
        let catalogs = try #require(version["inlineCatalogs"] as? [[String: Any]])
        let workspace = try #require(catalogs.first {
            $0["catalogId"] as? String == HanlinTaskWorkspaceCatalog.catalogID
        })
        #expect((workspace["components"] as? [String: Any])?.keys.sorted() == ["TaskWorkspace"])
        // Original v1 capability serialization omits reserved system functions.
        // The empty function union must reject arbitrary host/domain calls.
        #expect(workspace["functions"] == nil)
        let definitions = try #require(workspace["$defs"] as? [String: Any])
        let functions = try #require(definitions["anyFunction"] as? [String: Any])
        #expect(functions.keys.sorted() == ["not"])
        let rejectedValues = try #require(functions["not"] as? [String: Any])
        #expect(rejectedValues.isEmpty)
        let standard = HanlinA2UISession(onEvent: { _ in })
        defer { standard.close() }
        guard case let .failure(rejection) = standard.receive(Fixture.createSurface) else {
            Issue.record("An uninstalled workspace catalog bypassed original admission."); return
        }
        #expect(rejection.failure == .unsupportedCatalog && standard.surfaceIDs.isEmpty)

        let node = try fixture.node()
        let native = Dictionary(uniqueKeysWithValues:
            fixture.configuration.nativeCatalogs(locale: Locale(identifier: "en")).map { ($0.id, $0) })
        let originalCatalog = try #require(native[HanlinTaskWorkspaceCatalog.catalogID])
        #expect(originalCatalog.functions.keys.sorted() == ["@index"])
        #expect(Surface.implementation(for: node, using: native)?.name == "TaskWorkspace")
        #expect(Surface.render(node: node, using: native) != nil)
        #expect(fixture.host.actionCount == 0 && fixture.eventCount == 0)
    }

    @Test func advertisedCatalogsMatchNativeBuildersWhileLegacyAdmissionIsPreserved() throws {
        let fixture = try Fixture()
        defer { fixture.session.close() }
        let expected = fixture.configuration.nativeCatalogs(locale: Locale(identifier: "en")).map(\.id).sorted()
        for includeInlineCatalogs in [false, true] {
            let bytes = try fixture.configuration.rendererCapabilitiesJSON(includeInlineCatalogs: includeInlineCatalogs)
            let root = try #require(try JSONSerialization.jsonObject(with: bytes) as? [String: Any])
            let version = try #require(root["1.0"] as? [String: Any])
            #expect(version["supportedCatalogIds"] as? [String] == expected)

            let originalBytes = try fixture.session.rendererCapabilitiesJSON(includeInlineCatalogs: includeInlineCatalogs)
            let originalRoot = try #require(try JSONSerialization.jsonObject(with: originalBytes) as? [String: Any])
            let originalVersion = try #require(originalRoot["1.0"] as? [String: Any])
            #expect(originalVersion["supportedCatalogIds"] as? [String] == fixture.configuration.catalogIDs.sorted())
            if includeInlineCatalogs {
                let inline = try #require(version["inlineCatalogs"] as? [[String: Any]])
                let originalInline = try #require(originalVersion["inlineCatalogs"] as? [[String: Any]])
                #expect(inline.compactMap { $0["catalogId"] as? String }.sorted() == expected)
                for catalog in inline {
                    let id = try #require(catalog["catalogId"] as? String)
                    let original = try #require(originalInline.first { $0["catalogId"] as? String == id })
                    #expect(NSDictionary(dictionary: catalog).isEqual(to: original))
                }
            } else {
                #expect(version["inlineCatalogs"] == nil)
            }
        }
        #if os(iOS)
        #expect(expected.contains(HanlinA2UIIngress.mediaCatalogID))
        #else
        #expect(!expected.contains(HanlinA2UIIngress.mediaCatalogID))
        #endif
        let legacyMedia = #"{"version":"1.0","createSurface":{"surfaceId":"legacy-media","catalogId":"https://hanlin.ai/a2ui/catalogs/media/v1"}}"#
        let inspected = try HanlinA2UIIngress.inspect(Data(legacyMedia.utf8))
        #expect(inspected.surfaceID == "legacy-media")
        try fixture.session.receive(legacyMedia).get()
        #expect(fixture.session.surface("legacy-media") != nil)
        #expect(fixture.host.actionCount == 0 && fixture.eventCount == 0)
    }

    enum InvalidShape: CaseIterable { case missingMode, literalMode, taskRecords, callback, numericID, longID }

    @Test(arguments: InvalidShape.allCases)
    func originalValidatorRejectsUndeclaredShapes(_ invalid: InvalidShape) throws {
        let fixture = try Fixture(load: false)
        defer { fixture.session.close() }
        try fixture.session.receive(Fixture.createSurface).get()
        var component = Fixture.component()
        switch invalid {
        case .missingMode: component.removeValue(forKey: "presentation")
        case .literalMode: component["presentation"] = "board"
        case .taskRecords: component["tasks"] = [["id": "invented", "title": "Not host data"]]
        case .callback: component["onAction"] = ["event": ["name": "invented_commit"]]
        case .numericID: component["workspaceID"] = 7
        case .longID: component["workspaceID"] = String(repeating: "a", count: 129)
        }
        guard case let .failure(rejection) = try fixture.replaceResult(component) else {
            Issue.record("The original schema admitted an undeclared workspace shape."); return
        }
        #expect(rejection.failure == .sdkValidation)
        #expect(fixture.host.actionCount == 0 && fixture.eventCount == 0)
    }

    @Test func originalModeBindingUpdatesBothWaysWithoutDomainOrRendererEvents() throws {
        let fixture = try Fixture()
        defer { fixture.session.close() }
        let node = try fixture.node(), identity = node.identity
        let content = try #require(HanlinA2UITaskWorkspaceContent(node: node))
        let source = try #require(fixture.host.resolve("tasks"))
        let binding = content.presentationBinding(
            node: node, source: source, resolveWorkspace: fixture.host.resolve, canInteract: { true })
        #expect(binding.wrappedValue == .board)
        for mode in TaskWorkspacePresentation.allCases {
            binding.wrappedValue = mode
            #expect(fixture.session.surface("workspace")?.dataModel.get("/mode")?.stringValue == mode.rawValue)
            #expect(binding.wrappedValue == mode)
            #expect(node.identity == identity)
        }
        try fixture.update(path: "/mode", value: "timeline")
        #expect(binding.wrappedValue == .timeline && node.identity == identity)
        fixture.host.snapshot.title = "A newer canonical snapshot"
        #expect(fixture.host.resolve("tasks")?.snapshot.title == "A newer canonical snapshot")
        binding.wrappedValue = .network
        #expect(binding.wrappedValue == .network && node.identity == identity)
        #expect(fixture.host.actionCount == 0 && fixture.eventCount == 0)
    }

    @Test func invalidResolvedValuesAndUnknownWorkspacesCannotDispatch() async throws {
        let fixture = try Fixture()
        defer { fixture.session.close() }
        let node = try fixture.node()
        let invalidValues: [Any] = [false, 3, NSNull(), ["private": "must-not-coerce"], ["board"], "unknown"]
        for value in invalidValues {
            try fixture.update(path: "/mode", value: value)
            #expect(HanlinA2UITaskWorkspaceContent(node: node) == nil)
        }
        try fixture.update(path: "/mode", value: "board")
        var unknown = Fixture.component()
        unknown["workspaceID"] = "not-issued-by-host"
        try fixture.replace(unknown)
        let content = try #require(HanlinA2UITaskWorkspaceContent(node: node))
        #expect(fixture.host.resolve(content.workspaceID) == nil)
        let originalSource = try #require(fixture.host.resolve("tasks"))
        await expectUnavailable {
            try await content.perform(.createTask, node: node, source: originalSource,
                                      resolveWorkspace: fixture.host.resolve, canInteract: { true })
        }
        #expect(fixture.host.actionCount == 0 && fixture.eventCount == 0)
    }

    enum StaleChange: CaseIterable { case workspace, bindingPath, owner, snapshot, unmounted, disabled }

    @Test(arguments: StaleChange.allCases)
    func retainedActionCannotAdoptAnotherSourceOrLeaf(_ change: StaleChange) async throws {
        let fixture = try Fixture()
        defer { fixture.session.close() }
        let node = try fixture.node()
        let content = try #require(HanlinA2UITaskWorkspaceContent(node: node))
        let source = try #require(fixture.host.resolve("tasks"))
        let context = HanlinTaskWorkspaceMount()
        context.appear(enabled: true)
        let lease = context.lease
        let resolvedDisplay = content.presentationStateBinding(
            node: node, source: source, resolveWorkspace: fixture.host.resolve,
            canInteract: { context.canInteract(lease) })
        let display = try #require(resolvedDisplay)
        let originalDisplay = fixture.host.displayState
        var component = Fixture.component()
        switch change {
        case .workspace:
            component["workspaceID"] = "other"; try fixture.replace(component)
        case .bindingPath:
            component["presentation"] = ["@path": "/otherMode"]; try fixture.replace(component)
        case .owner:
            fixture.host.identity = .init(appID: "test.host", conversationID: UUID(), messageID: UUID())
        case .snapshot:
            fixture.host.snapshot.tasks[0].title = "Changed canonical task"
        case .unmounted: context.disappear()
        case .disabled: context.setEnabled(false)
        }
        var attemptedDisplay = originalDisplay
        attemptedDisplay.collapsedLaneIDs = ["todo"]
        display.wrappedValue = attemptedDisplay
        if change == .snapshot {
            #expect(fixture.host.displayState == attemptedDisplay)
        } else {
            #expect(fixture.host.displayState == originalDisplay)
        }
        await expectUnavailable {
            try await content.perform(.setCompleted(taskID: "one", completed: true), node: node,
                source: source, resolveWorkspace: fixture.host.resolve, canInteract: { context.canInteract(lease) })
        }
        #expect(fixture.host.actionCount == 0 && fixture.eventCount == 0)
    }

    @Test func retainedBindingCannotWriteAfterPathOrWorkspaceReplacement() throws {
        let fixture = try Fixture()
        defer { fixture.session.close() }
        let node = try fixture.node()
        let initial = try #require(HanlinA2UITaskWorkspaceContent(node: node))
        let source = try #require(fixture.host.resolve("tasks"))
        let stale = initial.presentationBinding(
            node: node, source: source, resolveWorkspace: fixture.host.resolve, canInteract: { true })
        var component = Fixture.component()
        component["presentation"] = ["@path": "/otherMode"]
        try fixture.replace(component)
        #expect(stale.wrappedValue == .board)
        stale.wrappedValue = .network
        #expect(fixture.session.surface("workspace")?.dataModel.get("/otherMode")?.stringValue == "graph")
        let rebound = try #require(HanlinA2UITaskWorkspaceContent(node: node))
        let beforeWorkspaceChange = rebound.presentationBinding(
            node: node, source: source, resolveWorkspace: fixture.host.resolve, canInteract: { true })
        component["workspaceID"] = "other"
        try fixture.replace(component)
        beforeWorkspaceChange.wrappedValue = .table
        #expect(fixture.session.surface("workspace")?.dataModel.get("/otherMode")?.stringValue == "graph")
        #expect(fixture.host.actionCount == 0)
    }

    enum Retirement: CaseIterable { case sealed, closed, hostRevoked }

    @Test(arguments: Retirement.allCases)
    func originalRetirementPreventsFutureWorkAndKeepsIdenticalIDsIsolated(_ retirement: Retirement) async throws {
        let first = try Fixture(), second = try Fixture()
        defer { first.session.close(); second.session.close() }
        let node = try first.node(), replacement = try second.node()
        let content = try #require(HanlinA2UITaskWorkspaceContent(node: node))
        let source = try #require(first.host.resolve("tasks"))
        let model = try #require(first.session.surface("workspace")).dataModel
        let binding = content.presentationBinding(
            node: node, source: source, resolveWorkspace: first.host.resolve, canInteract: { true })
        let resolvedDisplay = content.presentationStateBinding(
            node: node, source: source, resolveWorkspace: first.host.resolve, canInteract: { true })
        let display = try #require(resolvedDisplay)
        let originalDisplay = first.host.displayState
        switch retirement {
        case .sealed: first.session.seal()
        case .closed: first.session.close()
        case .hostRevoked: first.host.authorized = false
        }
        binding.wrappedValue = .network
        var attemptedDisplay = originalDisplay
        attemptedDisplay.collapsedLaneIDs = ["stale-callback"]
        display.wrappedValue = attemptedDisplay
        #expect(first.host.displayState == originalDisplay)
        #expect(second.host.displayState.collapsedLaneIDs.isEmpty)
        #expect(model.get("/mode")?.stringValue == "board")
        await expectUnavailable {
            try await content.perform(.createTask, node: node, source: source,
                                      resolveWorkspace: first.host.resolve, canInteract: { true })
        }
        await expectUnavailable {
            try await content.perform(.createTask, node: replacement,
                source: try #require(second.host.resolve("tasks")),
                resolveWorkspace: second.host.resolve, canInteract: { true })
        }
        #expect(replacement.id == node.id && replacement.identity != node.identity)
        #expect(second.session.surface("workspace")?.dataModel.get("/mode")?.stringValue == "board")
        #expect(first.host.actionCount == 0 && second.host.actionCount == 0)
    }

    @Test func originalDisplayStateBindingTracksHostChangesAndSnapshotRefresh() throws {
        let fixture = try Fixture()
        defer { fixture.session.close() }
        let node = try fixture.node(), content = try #require(HanlinA2UITaskWorkspaceContent(node: node))
        let source = try #require(fixture.host.resolve("tasks"))
        let mount = HanlinTaskWorkspaceMount()
        mount.appear(enabled: true)
        let lease = mount.lease
        let resolvedBinding = content.presentationStateBinding(
            node: node, source: source, resolveWorkspace: fixture.host.resolve,
            canInteract: { mount.canInteract(lease) })
        let binding = try #require(resolvedBinding)
        fixture.host.displayState.collapsedLaneIDs = ["absent-lane"]
        #expect(binding.wrappedValue.collapsedLaneIDs == ["absent-lane"])
        fixture.host.snapshot.title = "Fresh canonical snapshot"
        var changed = binding.wrappedValue
        changed.collapsedLaneIDs.insert("todo")
        binding.wrappedValue = changed
        #expect(fixture.host.displayState == changed)
        #expect(fixture.host.actionCount == 0 && fixture.eventCount == 0)
    }

    enum MountCycle: CaseIterable { case remount, reenable }

    @Test(arguments: MountCycle.allCases)
    func retiredMountLeaseCannotReviveModeDisplayOrActionCallbacks(_ cycle: MountCycle) async throws {
        let fixture = try Fixture()
        defer { fixture.session.close() }
        let node = try fixture.node(), content = try #require(HanlinA2UITaskWorkspaceContent(node: node))
        let source = try #require(fixture.host.resolve("tasks"))
        let mount = HanlinTaskWorkspaceMount()
        mount.appear(enabled: true)
        let retired = mount.lease
        let oldMode = content.presentationBinding(
            node: node, source: source, resolveWorkspace: fixture.host.resolve,
            canInteract: { mount.canInteract(retired) })
        let resolvedOldDisplay = content.presentationStateBinding(
            node: node, source: source, resolveWorkspace: fixture.host.resolve,
            canInteract: { mount.canInteract(retired) })
        let oldDisplay = try #require(resolvedOldDisplay)
        let originalState = fixture.host.displayState
        switch cycle {
        case .remount:
            mount.disappear()
            mount.appear(enabled: true)
        case .reenable:
            mount.setEnabled(false)
            mount.setEnabled(true)
        }
        oldMode.wrappedValue = .network
        var staleState = oldDisplay.wrappedValue
        staleState.collapsedLaneIDs = ["stale-callback"]
        oldDisplay.wrappedValue = staleState
        await expectUnavailable {
            try await content.perform(.createTask, node: node, source: source,
                resolveWorkspace: fixture.host.resolve, canInteract: { mount.canInteract(retired) })
        }
        #expect(fixture.session.surface("workspace")?.dataModel.get("/mode")?.stringValue == "board")
        #expect(fixture.host.displayState == originalState && fixture.host.actionCount == 0)

        let current = mount.lease
        let freshMode = content.presentationBinding(
            node: node, source: source, resolveWorkspace: fixture.host.resolve,
            canInteract: { mount.canInteract(current) })
        let resolvedFreshDisplay = content.presentationStateBinding(
            node: node, source: source, resolveWorkspace: fixture.host.resolve,
            canInteract: { mount.canInteract(current) })
        let freshDisplay = try #require(resolvedFreshDisplay)
        freshMode.wrappedValue = .table
        var currentState = freshDisplay.wrappedValue
        currentState.collapsedLaneIDs = ["todo"]
        freshDisplay.wrappedValue = currentState
        try await content.perform(.createTask, node: node, source: source,
            resolveWorkspace: fixture.host.resolve, canInteract: { mount.canInteract(current) })
        #expect(fixture.session.surface("workspace")?.dataModel.get("/mode")?.stringValue == "table")
        #expect(fixture.host.displayState == currentState && fixture.host.actionCount == 1)
        #expect(fixture.host.returned && fixture.eventCount == 0)
        #expect(oldDisplay.wrappedValue == originalState)
    }

    @Test func nativeActionWaitsForTheOriginalHostCommitAcknowledgment() async throws {
        let fixture = try Fixture(), gate = CommitGate()
        defer { fixture.session.close(); gate.finish(.failure(CancellationError())) }
        fixture.host.handler = { _ in try await gate.run() }
        let call = try fixture.actionTask()
        try await eventually { gate.entered }
        #expect(fixture.host.actionCount == 1 && !gate.committed && !fixture.host.returned)
        gate.finish(.success(()))
        try await call.value
        #expect(gate.committed && fixture.host.returned && fixture.eventCount == 0)
    }

    @Test func actualHostFailureIsPropagatedWithoutReportingACommit() async throws {
        let fixture = try Fixture(), gate = CommitGate()
        defer { fixture.session.close(); gate.finish(.failure(CancellationError())) }
        fixture.host.handler = { _ in try await gate.run() }
        let call = try fixture.actionTask()
        try await eventually { gate.entered }
        gate.finish(.failure(HostFailure.denied))
        do { try await call.value; Issue.record("A failed host action returned success.") }
        catch let error as HostFailure { #expect(error == .denied) }
        #expect(!gate.committed && !fixture.host.returned)
        #expect(fixture.host.actionCount == 1 && fixture.eventCount == 0)
    }

    @Test func cancellationPropagatesToTheWaitingHostAndPreventsFutureWork() async throws {
        let fixture = try Fixture(), gate = CommitGate()
        defer { fixture.session.close(); gate.finish(.failure(CancellationError())) }
        fixture.host.handler = { _ in try await gate.run() }
        let call = try fixture.actionTask()
        try await eventually { gate.entered }
        call.cancel()
        do { try await call.value; Issue.record("Cancelled host work returned success before committing.") }
        catch is CancellationError { }
        #expect(!gate.committed && !fixture.host.returned)
        fixture.session.seal()
        let future = try fixture.actionTask()
        do { try await future.value; Issue.record("A sealed original session began new work.") }
        catch is HanlinTaskWorkspaceError { }
        #expect(fixture.host.actionCount == 1)
    }

    @Test func acknowledgedCommitSurvivesLaterRetirementAndCallerCancellation() async throws {
        let fixture = try Fixture(), gate = CommitGate()
        defer { fixture.session.close(); gate.finish(.failure(CancellationError())) }
        gate.commitBeforeWait = true
        fixture.host.handler = { _ in try await gate.run() }
        let call = try fixture.actionTask()
        try await eventually { gate.entered && gate.committed }
        fixture.session.close()
        call.cancel()
        gate.finish(.success(()))
        try await call.value
        #expect(fixture.host.returned && gate.committed && fixture.host.actionCount == 1)
        #expect(fixture.eventCount == 0)
    }

    @Test func alreadyCancelledCallerNeverEntersTheOriginalHandler() async throws {
        let fixture = try Fixture()
        defer { fixture.session.close() }
        let node = try fixture.node(), content = try #require(HanlinA2UITaskWorkspaceContent(node: node))
        let source = try #require(fixture.host.resolve("tasks"))
        let call = Task { @MainActor in
            try await content.perform(.createTask, node: node, source: source,
                                      resolveWorkspace: fixture.host.resolve, canInteract: { true })
        }
        call.cancel()
        do { try await call.value; Issue.record("An already-cancelled caller started work.") }
        catch is CancellationError { }
        #expect(fixture.host.actionCount == 0)
    }

    private enum HostFailure: Error, Equatable { case denied, deadline }

    private func expectUnavailable(_ operation: @MainActor () async throws -> Void) async {
        do { try await operation(); Issue.record("An unavailable workspace action executed.") }
        catch is HanlinTaskWorkspaceError { }
        catch { Issue.record("Unexpected error: \(error)") }
    }

    private func eventually(_ predicate: @MainActor () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(2))
        while !predicate(), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        guard predicate() else { throw HostFailure.deadline }
    }

    @MainActor
    private final class CommitGate {
        var entered = false
        var committed = false
        var commitBeforeWait = false
        private var continuation: CheckedContinuation<Void, any Error>?

        func run() async throws {
            if commitBeforeWait {
                committed = true
                try await suspend()
            } else {
                try await withTaskCancellationHandler {
                    try Task.checkCancellation()
                    try await suspend()
                } onCancel: {
                    Task { @MainActor in self.finish(.failure(CancellationError())) }
                }
                try Task.checkCancellation()
                committed = true
            }
        }

        private func suspend() async throws {
            try await withCheckedThrowingContinuation { continuation in
                self.continuation = continuation
                entered = true
            }
        }

        func finish(_ result: Result<Void, any Error>) {
            guard let continuation else { return }
            self.continuation = nil
            continuation.resume(with: result)
        }
    }

    @MainActor @Observable
    fileprivate final class Host {
        var identity = PresentationMessageIdentity(appID: "test.host", conversationID: UUID(), messageID: UUID())
        var snapshot = TaskWorkspaceSnapshot(title: "Original host tasks", tasks: [
            VisualTask(id: "one", title: "Existing task", laneID: "todo")
        ], lanes: [VisualTaskLane(id: "todo", title: "To do")])
        var displayState = TaskWorkspacePresentationState()
        var authorized = true
        var actionCount = 0
        var returned = false
        @ObservationIgnored weak var session: HanlinA2UISession?
        @ObservationIgnored var handler: @MainActor (TaskWorkspaceAction) async throws -> Void = { _ in }

        func resolve(_ workspaceID: String) -> HanlinTaskWorkspaceSource? {
            guard workspaceID == "tasks" || workspaceID == "other", let session else { return nil }
            let issuedIdentity = identity
            return HanlinTaskWorkspaceSource(
                identity: identity, snapshot: snapshot,
                presentationState: Binding(get: { self.displayState }, set: { self.displayState = $0 }),
                isActive: { [weak self, weak session] in
                    guard let self, let session else { return false }
                    return authorized && identity == issuedIdentity && !session.isInputSealed && !session.isClosed
                }
            ) { [weak self] action in
                guard let self else { throw HanlinTaskWorkspaceError.unavailable }
                actionCount += 1
                try await handler(action)
                returned = true
            }
        }
    }

    private final class EventLog: Sendable {
        private let values = Mutex<[RendererToAgentMessage]>([])
        var count: Int { values.withLock { $0.count } }
        func append(_ event: RendererToAgentMessage) { values.withLock { $0.append(event) } }
    }

    @MainActor
    private struct Fixture {
        let host: Host
        let configuration: HanlinA2UICatalogConfiguration
        let session: HanlinA2UISession
        private let events: EventLog

        var eventCount: Int { events.count }

        init(load: Bool = true) throws {
            let host = Host(), events = EventLog()
            self.host = host
            self.events = events
            configuration = try HanlinA2UICatalogConfiguration(extensions: [
                HanlinTaskWorkspaceCatalog.makeExtension { [weak host] id in host?.resolve(id) }
            ])
            session = HanlinA2UISession(catalogs: configuration) { event in
                events.append(event)
            }
            host.session = session
            if load {
                try session.receive(Self.createSurface).get()
                try update(path: "/", value: ["mode": "board", "otherMode": "graph"])
                try replace(Self.component())
                try session.validateCompleteGraphs()
            }
        }

        func node() throws -> Node { try #require(session.surface("workspace")?.rootNode) }

        func update(path: String, value: Any) throws {
            try session.receive(Self.encode(["version": "1.0", "updateDataModel": [
                "surfaceId": "workspace", "path": path, "value": value]])).get()
        }

        func replaceResult(_ component: [String: Any]) throws -> Result<Void, HanlinA2UIIngress.Rejection> {
            session.receive(try Self.encode(["version": "1.0", "updateComponents": [
                "surfaceId": "workspace", "components": [component]]]))
        }

        func replace(_ component: [String: Any]) throws { try replaceResult(component).get() }

        func actionTask() throws -> Task<Void, any Error> {
            let node = try node(), content = try #require(HanlinA2UITaskWorkspaceContent(node: node))
            let source = try #require(host.resolve("tasks"))
            return Task { @MainActor in
                try await content.perform(.setCompleted(taskID: "one", completed: true), node: node,
                    source: source, resolveWorkspace: host.resolve, canInteract: { true })
            }
        }

        static let createSurface = #"{"version":"1.0","createSurface":{"surfaceId":"workspace","catalogId":"https://hanlin.ai/a2ui/catalogs/task-workspace/v1"}}"#

        static func component() -> [String: Any] {
            ["id": "root", "component": "TaskWorkspace", "workspaceID": "tasks",
             "presentation": ["@path": "/mode"]]
        }

        static func encode(_ frame: [String: Any]) throws -> String {
            String(decoding: try JSONSerialization.data(withJSONObject: frame, options: [.sortedKeys]), as: UTF8.self)
        }
    }
}
