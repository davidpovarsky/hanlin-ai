import HanlinPresentationKit
import SwiftUI

struct ShellCapabilitiesView: View {
    @State private var discovered: Set<String> = []
    @State private var error: String?

    var body: some View {
        List {
            Section {
                HanlinSettingsHeroHeader(
                    title: RuntimeL10n.string("Shell Capabilities"),
                    subtitle: RuntimeL10n.string("Commands run in-process inside an app-scoped miniRoot. This is not Linux and there is no interactive terminal."),
                    symbol: "terminal.fill",
                    palette: .midnight
                )
                LabeledContent(RuntimeL10n.string("Version"), value: "3.0.5")
                LabeledContent(RuntimeL10n.string("Source"), value: "holzschu/ios_system")
                if let error {
                    Label(error, systemImage: "exclamationmark.circle.fill")
                        .font(HanlinTypography.caption)
                        .foregroundStyle(.red)
                }
            } header: {
                Text(RuntimeL10n.string("ios_system runtime"))
            }

            Section(RuntimeL10n.string("Verified commands")) {
                ForEach(ShellRuntimeService.capabilities) { capability in
                    let isLinked = discovered.contains(capability.name)
                    HStack(spacing: 12) {
                        HanlinLivelyIconBadge(
                            symbol: capability.requiresNetwork ? "network" : "terminal.fill",
                            palette: capability.requiresNetwork ? .azureSky : .midnight,
                            size: 30,
                            isDimmed: !isLinked
                        )
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(capability.name)
                                    .font(HanlinTypography.body.monospaced().weight(.medium))
                                Spacer()
                                HanlinTagChip(
                                    RuntimeL10n.string(isLinked ? "Linked" : "Unavailable"),
                                    tint: isLinked ? HanlinBadgePalette.emerald.accentColor : HanlinBadgePalette.coral.accentColor
                                )
                            }
                            Text(RuntimeL10n.string(capability.summary))
                                .font(HanlinTypography.caption)
                                .foregroundStyle(.secondary)
                            if capability.requiresNetwork {
                                Text(RuntimeL10n.string("Uses HTTPS network access"))
                                    .font(HanlinTypography.caption2)
                                    .foregroundStyle(.orange)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .listStyle(.insetGrouped)
        .hanlinReadableSettingsLayout()
        .navigationTitle(RuntimeL10n.string("Shell Capabilities"))
        .task {
            do {
                _ = try await AppRuntimeCore.shared.shell.healthCheck()
                discovered = Set(ShellRuntimeService.capabilities.map(\.name))
            } catch { self.error = error.localizedDescription }
        }
    }
}
