import A2UICore
import Foundation
import HanlinA2UI
import HanlinPresentationKit
import HanlinTaskVisualizationUI
import Observation
import SwiftUI
import TaskVisualizationKit

/// Disposable component UI host: exact production owner/renderer/catalog/media sources,
/// no app database, provider, Session or business Host. Full app acceptance is separate.
@MainActor @Observable
final class MediaReplayFixture: HanlinA2UIResultEventSink {
    let store = HanlinA2UIResultStore()
    let kind: String
    let historical: Bool
    private(set) var projection: HanlinA2UIResultProjection!
    private(set) var outbound = 0
    private(set) var sourceReceipt = "none"
    private(set) var probeReceipt = "not-run"
    private var retainedAction: (() -> Void)?
    var disabled = false
    var visible = true
    private var changedSource = false

    init() {
        let args = ProcessInfo.processInfo.arguments
        kind = args.contains("--gallery") || args.contains("--invalid-gallery") ? "ImageGallery"
            : args.contains("--link") || args.contains("--invalid-link") ? "LinkPreview"
            : args.contains("--audio") ? "AudioPlayer" : args.contains("--video") ? "Video" : "YouTube"
        historical = !args.contains("--live")
        do {
            projection = store.registerModelPart(runID: UUID(), messageID: UUID(), partID: UUID(),
                presentation: historical ? .history : .live, sink: self)
            guard let projection, let file = Bundle.main.url(forResource: "A2UIReplayMedia", withExtension: "jsonl") else {
                throw FixtureError.missing
            }
            let lines = try String(contentsOf: file, encoding: .utf8).split(separator: "\n")
            for (index, line) in lines.enumerated() {
                var value = try JSONSerialization.jsonObject(with: Data(line.utf8)) as! [String: Any]
                if kind != "YouTube", var update = value["updateComponents"] as? [String: Any],
                   var components = update["components"] as? [[String: Any]],
                   let offset = components.firstIndex(where: { $0["id"] as? String == "media" }) {
                    if kind == "ImageGallery" {
                        components[offset] = ["id": "media", "component": kind, "items": [
                            ["id": "swiftui", "url": args.contains("--invalid-gallery")
                                ? ("https://127.0.0.1/private.png" as Any) : (["@path": "/source"] as Any),
                             "sourceUrl": ["@path": "/sourcePage"], "title": ["@path": "/sourceTitle"],
                             "description": ["@path": "/sourceDescription"]] as [String: Any],
                            ["id": "swift", "url": "https://developer.apple.com/assets/elements/icons/swift/swift-96x96_2x.png",
                             "sourceUrl": "https://developer.apple.com/swift/", "title": "Swift", "description": "Swift language icon"],
                            ["id": "xcode", "url": "https://developer.apple.com/assets/elements/icons/xcode/xcode-96x96_2x.png",
                             "sourceUrl": "https://developer.apple.com/xcode/", "title": "Xcode", "description": "Xcode development icon"]
                        ]]
                    } else if kind == "LinkPreview" {
                        components[offset] = ["id": "media", "component": kind,
                            "url": args.contains("--invalid-link") ? ("https://user:secret@developer.apple.com/" as Any) : (["@path": "/source"] as Any),
                            "title": "Apple source"]
                    } else {
                        components[offset]["component"] = kind
                    }
                    update["components"] = components
                    value["updateComponents"] = update
                }
                if kind != "YouTube", var update = value["updateDataModel"] as? [String: Any],
                   var model = update["value"] as? [String: Any] {
                    if kind == "ImageGallery" {
                        model["source"] = "https://developer.apple.com/assets/elements/icons/swiftui/swiftui-96x96_2x.png"
                        model["sourcePage"] = "https://developer.apple.com/swiftui/"
                        model["sourceTitle"] = "SwiftUI"
                        model["sourceDescription"] = "SwiftUI framework icon"
                    } else if kind == "LinkPreview" {
                        model["source"] = "https://developer.apple.com/swiftui/"
                    } else {
                        model["source"] = "https://media.example.com/fixture." + (kind == "Video" ? "mp4" : "mp3")
                    }
                    update["value"] = model
                    value["updateDataModel"] = update
                }
                try store.receive(String(decoding: JSONSerialization.data(withJSONObject: value), as: UTF8.self),
                    sequence: UInt64(index), for: projection.key).get()
            }
            if let action = try node("submit").action(for: "action", userActivation: true) {
                retainedAction = { action() }
            } else { throw FixtureError.missing }
            if historical { _ = store.seal(projection.key) }
        } catch { fatalError("Media fixture setup failed: \(error)") }
    }

    enum FixtureError: Error { case missing }
    func receive(_ event: RendererToAgentMessage, for key: HanlinA2UIResultKey) { outbound += 1 }
    func opened(_ url: URL) -> OpenURLAction.Result {
        sourceReceipt = url.absoluteString
        return .handled // Assert the real Link/openURL port without opening another app.
    }
    func probe() async {
        retainedAction?()
        do {
            guard let surface = projection.surface("replay-media") else { throw FixtureError.missing }
            _ = try await surface.callAgentFunction(AgentFunctionCall(
                name: "unavailable", catalogID: HanlinA2UIIngress.mediaCatalogID))
            probeReceipt = "UNEXPECTED_RPC_SUCCESS"
        } catch let error as FunctionError {
            probeReceipt = error.rpcCode
        } catch { probeReceipt = "unexpected-error" }
    }
    func changeSource() {
        guard !historical else { return }
        changedSource.toggle()
        if kind == "ImageGallery" || kind == "LinkPreview" {
            let section = changedSource ? "swift" : "swiftui"
            let value: [String: Any] = ["version": "1.0", "updateDataModel": [
                "surfaceId": "replay-media", "path": "/", "value": [
                    "name": "Ada",
                    "source": kind == "ImageGallery"
                        ? "https://developer.apple.com/assets/elements/icons/\(section)/\(section)-96x96_2x.png"
                        : "https://developer.apple.com/\(section)/",
                    "sourcePage": "https://developer.apple.com/\(section)/",
                    "sourceTitle": changedSource ? "Swift" : "SwiftUI",
                    "sourceDescription": changedSource ? "Updated Swift icon" : "SwiftUI framework icon"
                ]]]
            do {
                try store.receive(String(decoding: JSONSerialization.data(withJSONObject: value), as: UTF8.self),
                    sequence: changedSource ? 3 : 4, for: projection.key).get()
            } catch { probeReceipt = "source-update-failed" }
            return
        }
        let source = kind == "YouTube"
            ? "https://youtu.be/\(changedSource ? "dQw4w9WgXcQ" : "M7lc1UVf-VE")"
            : "https://media.example.com/\(changedSource ? "second" : "fixture").\(kind == "Video" ? "mp4" : "mp3")"
        let value: [String: Any] = ["version": "1.0", "updateDataModel": [
            "surfaceId": "replay-media", "path": "/source", "value": source]]
        do {
            try store.receive(String(decoding: JSONSerialization.data(withJSONObject: value), as: UTF8.self),
                sequence: changedSource ? 3 : 4, for: projection.key).get()
        } catch { probeReceipt = "source-update-failed" }
    }
    func close() { _ = store.discard(projection.key) }
    func seal() { _ = store.seal(projection.key) }
    private func node(_ id: String) throws -> Node {
        guard let root = projection.surface("replay-media")?.rootNode else { throw FixtureError.missing }
        var pending = [root]
        while let node = pending.popLast() {
            if node.id == id { return node }
            pending += node.allChildNodes
        }
        throw FixtureError.missing
    }
}


/// Mounted UI fixture over the original catalog, result owner and typed Kit source.
/// The explicit acknowledgment below is a fixture boundary, not app persistence.
@MainActor @Observable
private final class TaskWorkspaceReplayFixture: HanlinA2UIResultEventSink {
    let store = HanlinA2UIResultStore()
    let historical = ProcessInfo.processInfo.arguments.contains("--workspace-history")
    private(set) var projection: HanlinA2UIResultProjection!
    private(set) var capabilityComponents = ""
    private(set) var actionCount = 0
    private(set) var commitCount = 0
    private(set) var returnedCount = 0
    private(set) var outbound = 0
    private(set) var receipt = "idle"
    private(set) var waiting = false
    var disabled = false
    var visible = true
    var snapshot = TaskWorkspaceSnapshot(title: "Mounted fixture tasks", tasks: [
        VisualTask(id: "one", title: "Existing fixture task", laneID: "todo")
    ], lanes: [VisualTaskLane(id: "todo", title: "To do")])
    var displayState = TaskWorkspacePresentationState()
    private var identity = PresentationMessageIdentity(
        appID: "ai.hanlin.media-replay-proof", conversationID: UUID(), messageID: UUID())
    private var sequence: UInt64 = 0
    private var unknownWorkspace = false
    private var invalidMode = false
    private var configuration: HanlinA2UICatalogConfiguration!
    @ObservationIgnored private var pending: (id: UUID, identity: PresentationMessageIdentity,
        key: HanlinA2UIResultKey, continuation: CheckedContinuation<Void, any Error>)?

    init() {
        do {
            configuration = try HanlinA2UICatalogConfiguration(extensions: [
                HanlinTaskWorkspaceCatalog.makeExtension { [weak self] id in self?.resolve(id) }
            ])
            let data = try configuration.rendererCapabilitiesJSON(includeInlineCatalogs: true)
            let root = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            let version = root?["1.0"] as? [String: Any]
            let catalogs = version?["inlineCatalogs"] as? [[String: Any]]
            let installed = catalogs?.first { $0["catalogId"] as? String == HanlinTaskWorkspaceCatalog.catalogID }
            guard let components = installed?["components"] as? [String: Any] else {
                throw FixtureError.unavailable
            }
            capabilityComponents = components.keys.sorted().joined(separator: ",")
            try registerOwner()
        } catch { fatalError("TaskWorkspace fixture setup failed: \(error)") }
    }

    private enum FixtureError: LocalizedError {
        case unavailable, unsupportedAction, busy, denied
        var errorDescription: String? {
            switch self {
            case .unavailable: "Fixture workspace unavailable"
            case .unsupportedAction: "Fixture supports only the original create task action"
            case .busy: "Fixture acknowledgment already pending"
            case .denied: "Fixture action rejected"
            }
        }
    }

    var mode: String {
        projection?.surface("workspace")?.dataModel.get("/mode")?.stringValue ?? "unavailable"
    }

    func receive(_ event: RendererToAgentMessage, for key: HanlinA2UIResultKey) { outbound += 1 }

    private func resolve(_ workspaceID: String) -> HanlinTaskWorkspaceSource? {
        guard workspaceID == "tasks", let projection else { return nil }
        let issuedIdentity = identity, issuedKey = projection.key
        return HanlinTaskWorkspaceSource(
            identity: issuedIdentity, snapshot: snapshot,
            presentationState: Binding(get: { self.displayState }, set: { self.displayState = $0 }),
            isActive: { [weak self] in
                guard let self, let current = self.projection else { return false }
                return self.identity == issuedIdentity && current.key == issuedKey && !current.isReadOnly
            }
        ) { [weak self] action in
            guard let self, let current = self.projection,
                  self.identity == issuedIdentity, current.key == issuedKey, !current.isReadOnly else {
                throw FixtureError.unavailable
            }
            try await self.perform(action)
        }
    }

    private func perform(_ action: TaskWorkspaceAction) async throws {
        try Task.checkCancellation()
        guard case .createTask = action else { throw FixtureError.unsupportedAction }
        guard pending == nil else { throw FixtureError.busy }
        guard let projection, !projection.isReadOnly else { throw FixtureError.unavailable }
        let issuedIdentity = identity, issuedKey = projection.key
        let operationID = UUID()
        actionCount += 1
        do {
            try await withTaskCancellationHandler {
                try Task.checkCancellation()
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                    pending = (operationID, issuedIdentity, issuedKey, continuation)
                    waiting = true
                    receipt = "pending"
                }
            } onCancel: {
                Task { @MainActor [weak self] in
                    self?.reject(operationID: operationID, error: CancellationError())
                }
            }
            // An acknowledged fixture commit stays successful after late retirement.
            returnedCount += 1
            receipt = "acknowledged"
        } catch {
            receipt = error is CancellationError ? "cancelled" : "rejected"
            throw error
        }
    }

    func acknowledge(sealAfterCommit: Bool = false) {
        guard let pending else { return }
        guard let current = projection, identity == pending.identity,
              current.key == pending.key, !current.isReadOnly else {
            reject(operationID: pending.id, error: FixtureError.unavailable)
            return
        }
        snapshot.tasks.append(VisualTask(id: "created-\(commitCount + 1)",
            title: "Acknowledged fixture task \(commitCount + 1)", laneID: "todo"))
        commitCount += 1
        self.pending = nil
        waiting = false
        pending.continuation.resume()
        if sealAfterCommit { seal() }
    }

    func reject() {
        guard let pending else { return }
        reject(operationID: pending.id, error: FixtureError.denied)
    }

    private func reject(operationID: UUID, error: any Error) {
        guard let pending, pending.id == operationID else { return }
        self.pending = nil
        waiting = false
        pending.continuation.resume(throwing: error)
    }

    /// This fixture retires only its uncommitted operation, not the result owner.
    /// An already acknowledged commit has no pending continuation to cancel.
    func cancelPendingAction() {
        guard let pending else { return }
        reject(operationID: pending.id, error: CancellationError())
    }

    func selectBoardFromModel() { updateMode("board") }
    func refreshSnapshot() { snapshot.title = "Mounted fixture tasks refreshed" }
    func toggleUnknownWorkspace() {
        unknownWorkspace.toggle()
        apply { try replaceComponent() }
    }
    func toggleInvalidMode() {
        invalidMode.toggle()
        updateMode(invalidMode ? "unsupported" : "board")
    }
    func seal() { if let projection { _ = store.seal(projection.key) } }
    func close() { if let projection { _ = store.discard(projection.key) } }

    func replaceOwner() {
        guard !waiting else { return }
        close()
        identity = PresentationMessageIdentity(
            appID: "ai.hanlin.media-replay-proof", conversationID: UUID(), messageID: UUID())
        unknownWorkspace = false
        invalidMode = false
        disabled = false
        visible = true
        apply { try registerOwner() }
    }

    private func registerOwner() throws {
        guard let registered = store.registerModelPart(
            runID: identity.conversationID, messageID: identity.messageID, partID: UUID(),
            presentation: historical ? .history : .live, catalogs: configuration, sink: self)
        else { throw FixtureError.unavailable }
        projection = registered
        sequence = 0
        try send(["version": "1.0", "createSurface": [
            "surfaceId": "workspace", "catalogId": HanlinTaskWorkspaceCatalog.catalogID]])
        try send(["version": "1.0", "updateDataModel": [
            "surfaceId": "workspace", "path": "/", "value": ["mode": "board"]]])
        try replaceComponent()
        if historical { seal() }
    }

    private func replaceComponent() throws {
        try send(["version": "1.0", "updateComponents": [
            "surfaceId": "workspace", "components": [
                ["id": "root", "component": "TaskWorkspace",
                 "workspaceID": unknownWorkspace ? "unknown" : "tasks",
                 "presentation": ["@path": "/mode"]]
            ]]])
    }

    private func updateMode(_ value: String) {
        apply { try send(["version": "1.0", "updateDataModel": [
            "surfaceId": "workspace", "path": "/mode", "value": value]]) }
    }

    private func send(_ frame: [String: Any]) throws {
        guard let projection else { throw FixtureError.unavailable }
        let text = String(decoding: try JSONSerialization.data(withJSONObject: frame), as: UTF8.self)
        defer { sequence += 1 }
        try store.receive(text, sequence: sequence, for: projection.key).get()
    }

    private func apply(_ operation: () throws -> Void) {
        do { try operation() }
        catch { receipt = "fixture-update-failed: \(error)" }
    }
}

@MainActor
private struct TaskWorkspaceReplayView: View {
    @State private var fixture = TaskWorkspaceReplayFixture()

    var body: some View {
        VStack(spacing: 8) {
            Text(fixture.capabilityComponents).accessibilityIdentifier("proof-workspace-catalog")
            Text("mode:\(fixture.mode)").accessibilityIdentifier("proof-workspace-mode")
            Text("actions:\(fixture.actionCount) commits:\(fixture.commitCount) returned:\(fixture.returnedCount) outbound:\(fixture.outbound)")
                .accessibilityIdentifier("proof-workspace-counts")
            Text(fixture.receipt).accessibilityIdentifier("proof-workspace-receipt")
            HStack {
                Button("Disable") {
                    if !fixture.disabled { fixture.cancelPendingAction() }
                    fixture.disabled.toggle()
                }.accessibilityIdentifier("proof-workspace-disable")
                Button("Hide") {
                    if fixture.visible { fixture.cancelPendingAction() }
                    fixture.visible.toggle()
                }.accessibilityIdentifier("proof-workspace-hide")
                Button("Seal") { fixture.seal() }.accessibilityIdentifier("proof-workspace-seal")
                Button("Close") { fixture.close() }.accessibilityIdentifier("proof-workspace-close")
            }
            HStack {
                Button("Model: board") { fixture.selectBoardFromModel() }.accessibilityIdentifier("proof-workspace-model")
                Button("Snapshot") { fixture.refreshSnapshot() }.accessibilityIdentifier("proof-workspace-snapshot")
                Button("Unknown") { fixture.toggleUnknownWorkspace() }.accessibilityIdentifier("proof-workspace-unknown")
                Button("Invalid mode") { fixture.toggleInvalidMode() }.accessibilityIdentifier("proof-workspace-invalid")
            }
            .disabled(fixture.projection?.isReadOnly != false)
            HStack {
                Button("Acknowledge") { fixture.acknowledge() }.accessibilityIdentifier("proof-workspace-ack")
                    .disabled(!fixture.waiting)
                Button("Reject") { fixture.reject() }.accessibilityIdentifier("proof-workspace-reject")
                    .disabled(!fixture.waiting)
                Button("Ack + seal") { fixture.acknowledge(sealAfterCommit: true) }
                    .accessibilityIdentifier("proof-workspace-ack-seal").disabled(!fixture.waiting)
                Button("New owner") { fixture.replaceOwner() }.accessibilityIdentifier("proof-workspace-replace")
                    .disabled(fixture.waiting)
            }
            if fixture.visible, let projection = fixture.projection {
                // The original workspace owns scrolling; do not nest it in the media ScrollView.
                HanlinA2UIProjectedResultView(projection: projection)
                    .id(projection.key.generation)
                    .disabled(fixture.disabled)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding()
        .onDisappear { fixture.cancelPendingAction() }
    }
}

@main @MainActor
struct MediaReplayUIApp: App {
    @State private var fixture: MediaReplayFixture? = ProcessInfo.processInfo.arguments.contains("--task-workspace")
        ? nil : MediaReplayFixture()
    var body: some Scene {
        WindowGroup {
            if ProcessInfo.processInfo.arguments.contains("--task-workspace") {
                TaskWorkspaceReplayView()
            } else if let fixture {
            VStack(spacing: 8) {
                Text("outbound:\(fixture.outbound)").accessibilityIdentifier("proof-outbound")
                Text(fixture.probeReceipt).accessibilityIdentifier("proof-probe-result")
                Text(fixture.sourceReceipt).accessibilityIdentifier("proof-source-result")
                HStack {
                    Button("Disable parent") { fixture.disabled.toggle() }.accessibilityIdentifier("proof-disable")
                    Button("Hide media") { fixture.visible.toggle() }.accessibilityIdentifier("proof-hide")
                    Button("Seal owner") { fixture.seal() }.accessibilityIdentifier("proof-seal")
                }
                HStack {
                    Button("Change URL") { fixture.changeSource() }.accessibilityIdentifier("proof-change-source")
                    Button("Close owner") { fixture.close() }.accessibilityIdentifier("proof-close")
                    Button("Probe stale action and RPC") { Task { await fixture.probe() } }.accessibilityIdentifier("proof-probe")
                }
                ScrollView {
                    if fixture.visible, let projection = fixture.projection {
                        HanlinA2UIProjectedResultView(projection: projection)
                            .disabled(fixture.disabled)
                            .environment(\.openURL, OpenURLAction { fixture.opened($0) })
                    }
                }
            }.padding()
            }
        }
    }
}
