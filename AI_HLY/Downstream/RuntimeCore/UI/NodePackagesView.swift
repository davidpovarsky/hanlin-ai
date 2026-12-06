import Observation
import SwiftUI

@MainActor
@Observable
private final class NodePackagesModel {
    private typealias Presentation = NodePackageOperationPresentation

    var packageName = ""
    var version = ""
    var installed: [NodePackageDetails] = []
    var preview: NodePackageDetails?
    var probeOutput: String?
    var message: String?
    var refreshMessage: String?
    private var presentation = Presentation()
    private var operation: Task<Void, Never>?

    var isBusy: Bool { presentation.isBusy }
    var cancellationRequested: Bool { presentation.cancellationRequested }
    var isRefreshing: Bool { presentation.isRefreshing }
    var hasCurrentInventory: Bool { presentation.hasCurrentInventory }

    func reload() async { await reload(ownedBy: nil) }

    private func reload(ownedBy owner: Presentation.Ticket?) async {
        guard let refresh = presentation.beginRefresh(for: owner) else { return }
        refreshMessage = nil
        do {
            let packages = try await AppRuntimeCore.shared.nodePackages.installed()
            guard presentation.finishRefresh(refresh, succeeded: true) else { return }
            installed = packages
        } catch {
            guard presentation.finishRefresh(refresh, succeeded: false) else { return }
            refreshMessage = error.localizedDescription
        }
    }

    func inspect() {
        let request = Presentation.Request(action: .preview, packageName: packageName, version: version)
        run(request) { ticket in
            let result = try await AppRuntimeCore.shared.nodePackages.preview(
                name: ticket.request.packageName, version: ticket.request.version)
            guard self.presentation.isCurrent(ticket) else { return }
            self.preview = result
        }
    }

    func install() {
        let request = Presentation.Request(action: .install, packageName: packageName, version: version)
        run(request) { ticket in
            let result = try await AppRuntimeCore.shared.nodePackages.install(
                name: ticket.request.packageName, version: ticket.request.version)
            guard self.presentation.isCurrent(ticket) else { return }
            self.preview = result
            // A failed list read is separate from the manager's returned mutation result.
            await self.reload(ownedBy: ticket)
        }
    }

    func update(_ item: NodePackageDetails) {
        guard !isBusy else { return }
        packageName = item.name
        version = ""
        install()
    }

    func uninstall(_ item: NodePackageDetails) {
        let request = Presentation.Request(action: .uninstall, packageName: item.name)
        run(request) { ticket in
            try await AppRuntimeCore.shared.nodePackages.uninstall(name: ticket.request.packageName)
            guard self.presentation.isCurrent(ticket) else { return }
            await self.reload(ownedBy: ticket)
        }
    }

    func probe(_ item: NodePackageDetails) {
        let request = Presentation.Request(action: .probe, packageName: item.name, version: item.version)
        run(request) { ticket in
            let result = try await AppRuntimeCore.shared.nodePackages.probe(item)
            guard self.presentation.isCurrent(ticket) else { return }
            self.probeOutput = result.stdout + result.stderr
        }
    }

    func cancel() {
        guard presentation.requestCancellation() != nil else { return }
        operation?.cancel()
        message = RuntimeL10n.string("Cancellation requested; waiting for the active operation to stop.")
    }

    private func run(_ request: Presentation.Request,
                     _ body: @escaping @MainActor (Presentation.Ticket) async throws -> Void) {
        guard let ticket = presentation.begin(request) else { return }
        message = nil
        operation = Task {
            defer {
                if self.presentation.finish(ticket) { self.operation = nil }
            }
            do {
                try Task.checkCancellation()
                try await body(ticket)
                guard self.presentation.isCurrent(ticket) else { return }
                // The original manager may complete before a cancellation request takes effect.
                self.message = RuntimeL10n.string("Completed")
            } catch is CancellationError {
                guard self.presentation.isCurrent(ticket) else { return }
                // This is the request outcome, not a claim that a committed package was rolled back.
                self.message = RuntimeL10n.string("Cancelled")
            } catch {
                guard self.presentation.isCurrent(ticket) else { return }
                self.message = error.localizedDescription
            }
        }
    }
}

struct NodePackagesView: View {
    @State private var model = NodePackagesModel()

    var body: some View {
        List {
            Section(RuntimeL10n.string("npm package")) {
                TextField(RuntimeL10n.string("Package name"), text: $model.packageName)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .accessibilityIdentifier("hanlin-npm-package-name-field")
                    .disabled(model.isBusy)
                TextField(RuntimeL10n.string("Version or tag (optional)"), text: $model.version)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .accessibilityIdentifier("hanlin-npm-version-field")
                    .disabled(model.isBusy)
                HStack(spacing: 16) {
                    Button(RuntimeL10n.string("Preview")) { model.inspect() }
                        .buttonStyle(.borderless)
                        .accessibilityIdentifier("hanlin-npm-preview-button")
                        .disabled(model.isBusy || model.packageName.isEmpty)
                    Button(RuntimeL10n.string("Install")) { model.install() }
                        .buttonStyle(.borderless)
                        .accessibilityIdentifier("hanlin-npm-install-button")
                        .disabled(model.isBusy || model.packageName.isEmpty)
                    if model.isBusy {
                        Button(RuntimeL10n.string("Cancel"), role: .cancel) { model.cancel() }
                            .buttonStyle(.borderless)
                            .disabled(model.cancellationRequested)
                            .accessibilityIdentifier("hanlin-npm-cancel-button")
                    }
                }
                .buttonStyle(.borderless)
                if model.isBusy {
                    ProgressView(RuntimeL10n.string("Resolving and verifying package"))
                        .accessibilityIdentifier("hanlin-npm-progress")
                }
                if let message = model.message {
                    Text(message)
                        .font(HanlinTypography.caption)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("hanlin-npm-message")
                }
            }

            if let item = model.preview { NodePackageDetailsView(item: item) }

            Section(RuntimeL10n.string("Installed global packages")) {
                if model.isRefreshing {
                    ProgressView()
                        .accessibilityLabel(RuntimeL10n.string("Installed global packages"))
                        .accessibilityIdentifier("hanlin-npm-refresh-progress")
                }
                if let refreshMessage = model.refreshMessage {
                    Text(refreshMessage)
                        .font(HanlinTypography.caption)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("hanlin-npm-refresh-message")
                } else if !model.hasCurrentInventory && !model.isRefreshing {
                    Text(RuntimeL10n.string("unknown"))
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("hanlin-npm-inventory-unknown")
                }
                if model.installed.isEmpty && model.hasCurrentInventory {
                    ContentUnavailableView(RuntimeL10n.string("No global Node packages"), systemImage: "shippingbox")
                        .accessibilityIdentifier("hanlin-npm-empty-state")
                }
                ForEach(model.installed) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        NavigationLink { List { NodePackageDetailsView(item: item) }.navigationTitle(item.name) } label: {
                            VStack(alignment: .leading) {
                                Text(item.name)
                                Text(item.version).font(HanlinTypography.caption).foregroundStyle(.secondary)
                            }
                        }
                        Button(RuntimeL10n.string("Import Probe")) { model.probe(item) }
                            .buttonStyle(.borderless)
                            .disabled(model.isBusy)
                    }
                    .accessibilityIdentifier("hanlin-npm-installed-item-\(item.name)")
                    .swipeActions {
                        Button(RuntimeL10n.string("Uninstall"), role: .destructive) { model.uninstall(item) }
                            .disabled(model.isBusy)
                        Button(RuntimeL10n.string("Update")) { model.update(item) }
                            .tint(.blue)
                            .disabled(model.isBusy)
                    }
                }
                if let probeOutput = model.probeOutput { Text(probeOutput).font(HanlinTypography.caption.monospaced()).textSelection(.enabled) }
            }

            Section { Text(RuntimeL10n.string("Packages are installed transactionally. Supported setup scripts run automatically.")) .font(HanlinTypography.caption).foregroundStyle(.secondary) }
        }
        .navigationTitle(RuntimeL10n.string("Node Packages"))
        .task { await model.reload() }
        .refreshable { await model.reload() }

    }
}

private struct NodePackageDetailsView: View {
    let item: NodePackageDetails

    var body: some View {
        Section(RuntimeL10n.string("Package details")) {
            LabeledContent(RuntimeL10n.string("Package"), value: item.name)
            LabeledContent(RuntimeL10n.string("Version"), value: item.version)
            if let summary = item.summary { Text(summary) }
            LabeledContent(RuntimeL10n.string("Node requirement"), value: item.nodeRequirement ?? RuntimeL10n.string("Not specified"))
            LabeledContent(RuntimeL10n.string("Storage"), value: item.size.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) } ?? RuntimeL10n.string("Calculated after installation"))
            if let integrity = item.integrity { LabeledContent(RuntimeL10n.string("Integrity"), value: integrity).lineLimit(2).textSelection(.enabled) }
            if !item.dependencies.isEmpty { LabeledContent(RuntimeL10n.string("Dependencies"), value: item.dependencies.joined(separator: ", ")) }
            if let lifecycle = item.lifecycle {
                LabeledContent(RuntimeL10n.string("Lifecycle scripts"), value: lifecycle.actions.isEmpty ? RuntimeL10n.string("None") : RuntimeL10n.format("%d planned actions", lifecycle.actions.count))
                if !lifecycle.actions.isEmpty { Text(RuntimeL10n.string("Supported setup scripts run automatically.")) .font(HanlinTypography.caption).foregroundStyle(.secondary) }
            }
            ForEach(item.findings ?? []) { finding in
                Label(finding.message, systemImage: finding.severity == "unsupported" ? "xmark.octagon" : "exclamationmark.triangle")
                    .font(HanlinTypography.caption)
            }
        }
        .accessibilityIdentifier("hanlin-npm-preview-section")
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
