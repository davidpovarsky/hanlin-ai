import Observation
import SwiftUI

@MainActor
@Observable
final class RuntimeCenterModel {
    var snapshots: [RuntimeKind: RuntimeSnapshot] = [:]
    var isBusy = false
    var lastMessage: String?

    private let core = AppRuntimeCore.shared

    func load() async {
        let values = await core.snapshots()
        snapshots = Dictionary(uniqueKeysWithValues: values.map { ($0.kind, $0) })
    }

    func smokeTest(_ kind: RuntimeKind) async {
        await perform {
            _ = try await self.core.ensureStarted(kind)
            let layout = RuntimeFileLayout.default
            let workspace = try layout.workspace(client: .tools, identifier: "runtime-smoke")
            switch kind {
            case .node:
                let result = try await self.core.node.executeJavaScript(.init(source: "console.log(process.version)", workspace: workspace))
                self.lastMessage = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            case .typeScript:
                let request = RuntimeExecutionRequest(source: "", workspace: workspace)
                let result = try await self.core.typeScript.compileAndExecute(source: "const greeting: string = 'שלום'; console.log(greeting)", request: request)
                guard result.compilation.succeeded else { throw RuntimeCoreError.runtimeFailure(result.compilation.diagnostics.map(\.message).joined(separator: "\n")) }
                self.lastMessage = result.execution?.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            case .localPython:
                let result = try await self.core.python.execute(.init(source: "print('שלום')", workspace: workspace))
                self.lastMessage = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            case .javaScriptCore:
                let result = try await self.core.javaScriptCore.execute(.init(source: "1 + 2", workspace: workspace))
                self.lastMessage = result.value.map(String.init(describing:))
            case .shell:
                let result = try await self.core.shell.execute(command: "ls", workspace: workspace, environment: [:], allowNetwork: false)
                let output = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
                self.lastMessage = output.isEmpty ? "Completed (exit \(result.exitCode))" : output
            }
        }
    }

    func clearCaches() async {
        await perform { try await self.core.clearReproducibleCaches() }
    }

    func testNodeHTTPS() async {
        await perform {
            let result = try await self.core.node.networkDiagnostics()
            self.lastMessage = [result.stdout, result.stderr].filter { !$0.isEmpty }.joined(separator: "\n")
            if self.lastMessage?.isEmpty != false {
                throw RuntimeCoreError.runtimeFailure("Node HTTPS diagnostic returned no report (exit \(String(describing: result.exitCode))).")
            }
        }
    }

    private func perform(_ operation: @escaping @MainActor () async throws -> Void) async {
        isBusy = true
        lastMessage = nil
        defer {
            isBusy = false
        }
        do {
            try await operation()
            if lastMessage == nil { lastMessage = RuntimeL10n.string("Completed") }
        } catch {
            lastMessage = error.localizedDescription
        }
        await load()
    }
}

struct RuntimeCenterView: View {
    @State private var model = RuntimeCenterModel()

    private let localRuntimes: [(RuntimeKind, String, String)] = [
        (.node, "Node.js", "point.3.connected.trianglepath.dotted"),
        (.typeScript, "TypeScript", "chevron.left.forwardslash.chevron.right"),
        (.localPython, "Local Python", "shippingbox"),
        (.javaScriptCore, "JavaScriptCore", "safari"),
        (.shell, "Shell / ios_system", "terminal")
    ]

    var body: some View {
        List {
            if let message = model.lastMessage {
                Section {
                    Text(message)
                        .font(HanlinTypography.callout)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("hanlin-runtime-last-message")
                }
            }

            Section(RuntimeL10n.string("On-device runtimes")) {
                ForEach(localRuntimes, id: \.0) { kind, title, image in
                    RuntimeCard(
                        kind: kind,
                        title: RuntimeL10n.string(title),
                        image: image,
                        snapshot: snapshot(for: kind),
                        isBusy: model.isBusy,
                        smoke: { Task { await model.smokeTest(kind) } },
                        destination: { destination(for: kind) }
                    )
                }
            }

            Section(RuntimeL10n.string("Additional execution environments")) {
                ExternalRuntimeRow(title: RuntimeL10n.string("Piston Remote Python"), detail: RuntimeL10n.string("Remote service · Python 3.10 · network required"), image: "network")
                ExternalRuntimeRow(title: RuntimeL10n.string("Browser JavaScript / WebKit"), detail: RuntimeL10n.string("Available inside the existing browser and canvas flows"), image: "globe")
            }

            Section(RuntimeL10n.string("Management")) {
                NavigationLink {
                    HanlinAppleDeveloperPlaygroundView()
                } label: {
                    Label(ApplePlaygroundText.value("playground.title"), systemImage: "hammer.circle")
                }

                Button(RuntimeL10n.string("Test Node HTTPS")) { Task { await model.testNodeHTTPS() } }
                    .disabled(model.isBusy)
                    .accessibilityIdentifier("hanlin-runtime-node-https-diagnostic")
                NavigationLink(RuntimeL10n.string("Environment")) { RuntimeEnvironmentView() }
                NavigationLink(RuntimeL10n.string("Runtime logs")) { RuntimeLogsView() }
                Button(RuntimeL10n.string("Clear reproducible caches"), role: .destructive) { Task { await model.clearCaches() } }
                    .disabled(model.isBusy)
            }

            Section(RuntimeL10n.string("Runtime tools")) { RuntimeToolsSettingsView() }
        }
        .navigationTitle(RuntimeL10n.string("Runtime diagnostics"))
        .task {
            await model.load()
            for await _ in NotificationCenter.default.notifications(named: RuntimeAvailabilityStore.didChangeNotification) {
                await model.load()
            }
        }
        .refreshable { await model.load() }
    }

    private func snapshot(for kind: RuntimeKind) -> RuntimeSnapshot {
        model.snapshots[kind] ?? .stopped(kind)
    }

    @ViewBuilder
    private func destination(for kind: RuntimeKind) -> some View {
        switch kind {
        case .node, .typeScript: NodePackagesView()
        case .localPython: PythonPackagesView()
        case .shell: ShellCapabilitiesView()
        case .javaScriptCore: RuntimeLogsView()
        }
    }
}

struct RuntimePackagesView: View {
    var body: some View {
        List {
            Section(RuntimeL10n.string("Installed packages")) {
                NavigationLink(RuntimeL10n.string("Node.js packages")) { NodePackagesView() }
                NavigationLink(RuntimeL10n.string("Python packages")) { PythonPackagesView() }
            }
            Section(RuntimeL10n.string("Execution settings")) {
                NavigationLink(RuntimeL10n.string("Environment variables")) { RuntimeEnvironmentView() }
            }
            Section(RuntimeL10n.string("Tool permissions")) {
                RuntimeToolsSettingsView()
            }
        }
        .navigationTitle(RuntimeL10n.string("Packages & Tools"))
    }
}

private struct RuntimeCard<Destination: View>: View {
    let kind: RuntimeKind
    let title: String
    let image: String
    let snapshot: RuntimeSnapshot
    let isBusy: Bool
    let smoke: () -> Void
    let destination: () -> Destination

    private var isReconnecting: Bool {
        snapshot.lastErrorCode == "node_health_unreachable"
            && snapshot.healthCategory == NodeHostHealthFailure.transient.rawValue
    }

    private var recoveryMessage: String? {
        switch snapshot.lastErrorCode {
        case "node_health_unreachable":
            "The connection was interrupted. It reconnects automatically without running your commands again."
        case "node_host_not_ready":
            "The runtime is still starting. It will reconnect when you use it again."
        case "node_process_exited":
            "The runtime stopped. Reopen the app to start it again; previous commands will not be run again."
        default: nil
        }
    }

    @ViewBuilder
    private var runtimeDiagnostic: some View {
        if let error = snapshot.lastErrorCode {
            Text(error).font(HanlinTypography.caption).foregroundStyle(.red).textSelection(.enabled)
        }
        if let diagnostic = snapshot.lastDiagnostic {
            Text(diagnostic).font(HanlinTypography.caption)
                .foregroundStyle(snapshot.state == .failed || snapshot.state == .appRestartRequired ? .red : .secondary)
                .textSelection(.enabled)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(title, systemImage: image)
                    .font(HanlinTypography.headline)
                    .accessibilityIdentifier("hanlin-runtime-card-\(kind.rawValue)")
                Spacer()
                Text(RuntimeL10n.string(isReconnecting ? "Reconnecting" : snapshot.state.localizationKey))
                    .font(HanlinTypography.caption)
                    .foregroundStyle(isReconnecting ? .orange : snapshot.state.tint)
                    .accessibilityIdentifier("hanlin-runtime-state-\(kind.rawValue)")
            }
            if snapshot.state == .stopped {
                Text(RuntimeL10n.string("Starts on demand")).font(HanlinTypography.caption).foregroundStyle(.secondary)
            }
            if let version = snapshot.version { LabeledContent(RuntimeL10n.string("Version"), value: version) }
            if let source = snapshot.source { LabeledContent(RuntimeL10n.string("Source"), value: source) }
            if let date = snapshot.lastHealthCheck { LabeledContent(RuntimeL10n.string("Last health check"), value: date.formatted(date: .abbreviated, time: .standard)) }
            if let recoveryMessage {
                Text(RuntimeL10n.string(recoveryMessage))
                    .font(HanlinTypography.caption)
                    .foregroundStyle(.secondary)
                DisclosureGroup(RuntimeL10n.string("Technical details")) {
                    runtimeDiagnostic
                }
                .font(HanlinTypography.caption)
            } else {
                runtimeDiagnostic
            }
            if let missingCommands = snapshot.missingCommands, !missingCommands.isEmpty {
                Text(missingCommands.joined(separator: ", ")).font(HanlinTypography.caption2.monospaced()).foregroundStyle(.red).textSelection(.enabled)
            }
            HStack {
                Button(RuntimeL10n.string("Smoke Test"), action: smoke)
                    .accessibilityIdentifier("hanlin-runtime-smoke-\(kind.rawValue)")
                NavigationLink(RuntimeL10n.string("Open Details")) { destination() }
                    .accessibilityIdentifier("hanlin-runtime-details-\(kind.rawValue)")
            }
            .buttonStyle(.borderless)
            .disabled(isBusy)
        }
        .padding(.vertical, 4)
    }
}

private struct ExternalRuntimeRow: View {
    let title: String
    let detail: String
    let image: String

    var body: some View {
        Label {
            VStack(alignment: .leading) {
                Text(title)
                Text(detail).font(HanlinTypography.caption).foregroundStyle(.secondary)
            }
        } icon: { Image(systemName: image) }
    }
}

private struct RuntimeToolsSettingsView: View {
    @State private var entries: [NativeToolCatalogEntry] = NativeToolCatalog.shared.allEntries().filter {
        ["execute_local_python_code", "execute_javascript_code", "execute_typescript_code", "execute_shell_command"].contains($0.name)
    }

    var body: some View {
        ForEach(entries) { entry in
            Toggle(isOn: Binding(
                get: { NativeToolCatalog.shared.isEnabled(entry) },
                set: { NativeToolCatalog.shared.setEnabled($0, for: entry) }
            )) {
                Label {
                    VStack(alignment: .leading) {
                        Text(entry.title)
                        Text(entry.summary).font(HanlinTypography.caption).foregroundStyle(.secondary)
                        if entry.isSensitive { Text(RuntimeL10n.string("Sensitive capability — review every command")) .font(HanlinTypography.caption2).foregroundStyle(.orange) }
                    }
                } icon: { Image(systemName: entry.systemImage) }
            }
            .accessibilityIdentifier("hanlin-tool-permission-\(entry.name)")
        }
        .task {
            let names = Set(["execute_local_python_code", "execute_javascript_code", "execute_typescript_code", "execute_shell_command"])
            entries = NativeToolCatalog.shared.allEntries().filter { names.contains($0.name) }
        }
    }
}

extension RuntimeOperationalState {
    var localizationKey: String {
        switch self {
        case .unavailable: "Unavailable"
        case .stopped: "Not prepared"
        case .preparing: "Preparing"
        case .ready: "Ready"
        case .executing: "Executing"
        case .failed: "Failed"
        case .appRestartRequired: "App restart required"
        }
    }

    var tint: Color {
        switch self {
        case .ready: .green
        case .executing, .preparing: .orange
        case .failed, .appRestartRequired: .red
        case .unavailable, .stopped: .secondary
        }
    }
}
