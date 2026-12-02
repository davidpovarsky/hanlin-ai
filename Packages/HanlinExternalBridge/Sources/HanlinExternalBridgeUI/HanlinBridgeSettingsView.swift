import Foundation
import HanlinExternalBridge
import SwiftUI

/// A native form for a host-owned connection. It never stores tokens, grants or document contents.
/// Hosts own presentation and provide a new snapshot after their original authority changes state.
public struct HanlinBridgeSettingsView: View {
    @Environment(\.locale) private var locale
    @State private var pending: BridgeSettingsRequest?
    @State private var actionFailed = false

    private let snapshot: HanlinBridgeConnectionSnapshot
    private let scope: HanlinBridgeScopeDisplay
    private let appearance: HanlinBridgeAppearance
    private let actions: HanlinBridgeSettingsActions

    public init(
        snapshot: HanlinBridgeConnectionSnapshot,
        scope: HanlinBridgeScopeDisplay = .init(),
        appearance: HanlinBridgeAppearance = .init(),
        actions: HanlinBridgeSettingsActions
    ) {
        self.snapshot = snapshot
        self.scope = scope
        self.appearance = appearance
        self.actions = actions
    }

    public var body: some View {
        TimelineView(BridgeLeaseSchedule(expiry: snapshot.leaseExpiresAt)) { timeline in
            let presentation = BridgePresentation(snapshot: snapshot, now: max(timeline.date, .now))
            Form {
                connectionSection(presentation)
                scopeSection
                permissionsSection(presentation)
                toolsSection
                activitySection
            }
            .formStyle(.grouped)
        }
        .tint(appearance.tint)
        .navigationTitle(BridgeCopy.settings.text(in: locale))
        .task(id: pending) {
            guard let request = pending else { return }
            do {
                try await actions.perform(request)
                try Task.checkCancellation()
                pending = nil
            } catch is CancellationError {
                if pending == request { pending = nil }
            } catch {
                guard !Task.isCancelled else { return }
                actionFailed = true
                pending = nil
            }
        }
    }

    private func connectionSection(_ presentation: BridgePresentation) -> some View {
        Section {
            LabeledContent {
                Label(presentation.status.copy.text(in: locale), systemImage: presentation.status.symbol)
                    .multilineTextAlignment(.trailing)
            } label: {
                copy(.status)
            }
            valueRow(.app, snapshot.appDisplayName)
            valueRow(.device, snapshot.deviceDisplayName)
            LabeledContent {
                Text(verbatim: snapshot.clientNames.isEmpty
                     ? BridgeCopy.noClients.text(in: locale)
                     : snapshot.clientNames.joined(separator: ", "))
                    .multilineTextAlignment(.trailing)
            } label: {
                copy(.clients)
            }

            if presentation.mayConnect {
                if presentation.prefersRetry && actions.supports(.retry) {
                    actionButton(.retry, title: .retry)
                } else if actions.supports(.connect) {
                    actionButton(.connect, title: .connect)
                } else if actions.supports(.retry) {
                    actionButton(.retry, title: .retry)
                }
            }
            if presentation.mayDisconnect && actions.supports(.disconnect) {
                actionButton(.disconnect, title: .disconnect)
            }
            if actions.supports(.revoke) {
                Button(role: .destructive) { begin(.revoke) } label: { copy(.revoke) }
                    .disabled(!BridgeSettingsRequest.revoke.canBegin(while: pending))
                    .accessibilityIdentifier("hanlin.bridge.revoke")
            }

            if pending != nil {
                LabeledContent {
                    ProgressView().accessibilityHidden(true)
                } label: {
                    copy(.pending)
                }
                .accessibilityElement(children: .combine)
            }
            if actionFailed {
                copy(.actionFailed).foregroundStyle(.secondary)
            } else if let error = BridgePresentation.errorCopy(for: snapshot.lastErrorCode) {
                copy(error).foregroundStyle(.secondary)
            }
        } header: {
            copy(.connection)
        } footer: {
            copy(.availability)
        }
    }

    @ViewBuilder
    private var scopeSection: some View {
        if scope.hasContent {
            Section {
                if let account = scope.account, !account.isEmpty { valueRow(.account, account) }
                if let workspace = scope.workspace, !workspace.isEmpty { valueRow(.workspace, workspace) }
                if let document = scope.document, !document.isEmpty { valueRow(.document, document) }
            } header: {
                copy(.scope)
            }
        }
    }

    private func permissionsSection(_ presentation: BridgePresentation) -> some View {
        Section {
            LabeledContent {
                copy(snapshot.allowsSelection ? .allowed : .notAllowed)
            } label: {
                copy(.selectedText)
            }
            if actions.supports(.selection(!snapshot.allowsSelection)) {
                actionButton(
                    .selection(!snapshot.allowsSelection),
                    title: snapshot.allowsSelection ? .stopSelection : .allowSelection,
                    enabled: snapshot.allowsSelection || presentation.mayRequestPermissions
                )
            }
            LabeledContent {
                copy(snapshot.allowsWrites ? .allowed : .notAllowed)
            } label: {
                copy(.writeAccess)
            }
            if actions.supports(.writes(!snapshot.allowsWrites)) {
                actionButton(
                    .writes(!snapshot.allowsWrites),
                    title: snapshot.allowsWrites ? .stopWrites : .allowWrites,
                    enabled: snapshot.allowsWrites || presentation.mayRequestPermissions
                )
            }
        } header: {
            copy(.permissions)
        } footer: {
            copy(.permissionExplanation)
        }
    }

    private var toolsSection: some View {
        Section {
            if snapshot.allowedTools.isEmpty {
                copy(.noTools).foregroundStyle(.secondary)
            } else {
                ForEach(snapshot.allowedTools) { tool in
                    LabeledContent {
                        copy(tool.readOnly ? .readOnly : .changesContent)
                            .foregroundStyle(.secondary)
                    } label: {
                        Text(verbatim: tool.title)
                    }
                }
            }
        } header: {
            copy(.tools)
        }
    }

    private var activitySection: some View {
        Section {
            if snapshot.audit.isEmpty {
                copy(.noActivity).foregroundStyle(.secondary)
            } else {
                ForEach(snapshot.audit.suffix(20).reversed()) { entry in
                    LabeledContent {
                        Text(entry.date, format: .dateTime.hour().minute())
                            .foregroundStyle(.secondary)
                    } label: {
                        Text(verbatim: auditTitle(entry))
                        copy(BridgePresentation.auditCopy(for: entry.outcome))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        } header: {
            copy(.activity)
        }
    }

    private func auditTitle(_ entry: HanlinBridgeAuditEntry) -> String {
        snapshot.allowedTools.first { $0.id == entry.toolAlias }?.title
            ?? BridgeCopy.tool.text(in: locale)
    }

    private func actionButton(
        _ request: BridgeSettingsRequest,
        title: BridgeCopy,
        enabled: Bool = true
    ) -> some View {
        Button { begin(request) } label: { copy(title) }
            .disabled(!enabled || !request.canBegin(while: pending))
            .accessibilityIdentifier("hanlin.bridge." + title.rawValue)
    }

    private func begin(_ request: BridgeSettingsRequest) {
        guard request.canBegin(while: pending), actions.supports(request) else { return }
        guard !request.requiresLiveConnection || snapshot.hasLiveLease(at: .now) else { return }
        actionFailed = false
        pending = request
    }

    private func valueRow(_ title: BridgeCopy, _ value: String) -> some View {
        LabeledContent {
            Text(verbatim: value).multilineTextAlignment(.trailing)
        } label: {
            copy(title)
        }
    }

    private func copy(_ key: BridgeCopy) -> Text {
        Text(verbatim: key.text(in: locale))
    }
}
