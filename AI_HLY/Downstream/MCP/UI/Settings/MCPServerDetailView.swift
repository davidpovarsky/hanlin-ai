import HanlinChatUI
import HanlinLocalization
import HanlinPlatformContracts
import HanlinPresentationKit
import SwiftUI

enum MCPServerActivationMode: String, CaseIterable, Identifiable {
    case off
    case manual
    case automatic

    var id: String { rawValue }

    init(isGloballyEnabled: Bool, isEnabledForNewChats: Bool) {
        if !isGloballyEnabled {
            self = .off
        } else if isEnabledForNewChats {
            self = .automatic
        } else {
            self = .manual
        }
    }

    var title: String {
        switch self {
        case .off: MCPL10n.string("Off")
        case .manual: MCPL10n.string("Manual in chat")
        case .automatic: MCPL10n.string("Automatic in new chats")
        }
    }

    var shortBadgeTitle: String {
        switch self {
        case .off: MCPL10n.string("Off")
        case .manual: MCPL10n.string("Manual")
        case .automatic: MCPL10n.string("Automatic")
        }
    }

    var tint: Color {
        switch self {
        case .off: .secondary
        case .manual: .blue
        case .automatic: .green
        }
    }
}

/// Lively Apple-style squircle icon badge for settings rows and actions.
struct MCPLivelySettingsIcon: View {
    let symbol: String
    let topColor: Color
    let bottomColor: Color
    var size: CGFloat = 30

    var body: some View {
        let radius = size * 0.25
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [topColor, bottomColor],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Image(systemName: symbol)
                .font(.system(size: size * 0.5, weight: .semibold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(.white.opacity(0.28), lineWidth: 0.75)
        )
        .shadow(color: bottomColor.opacity(0.26), radius: 3, y: 1.5)
        .accessibilityHidden(true)
    }
}

/// Rich brand-aware app icon for an MCP server, honoring user overrides and
/// server-declared artwork before falling back to vibrant semantic artwork.
struct MCPServerAppIcon: View {
    let server: MCPServerDescriptor
    let presentationIcons: HanlinToolIconSet?
    var size: CGFloat = 44

    @Environment(\.colorScheme) private var colorScheme

    private var identityKey: String {
        HanlinToolIdentityKey.mcp(server.id.uuidString.lowercased())
    }

    private var hasServerArtwork: Bool {
        guard let presentationIcons else { return false }
        return presentationIcons.asset != nil
            || presentationIcons.packageFile != nil
            || !presentationIcons.candidateURLs(for: colorScheme == .dark ? .dark : .light).isEmpty
    }

    var body: some View {
        let radius = size * 0.24
        Group {
            if hasServerArtwork {
                HanlinToolIdentityIcon(
                    key: identityKey,
                    symbol: semanticAppearance.symbol,
                    icons: presentationIcons,
                    size: size
                )
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            } else {
                HanlinToolIdentityOverride(key: identityKey, size: size) {
                    defaultArtwork(radius: radius)
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func defaultArtwork(radius: CGFloat) -> some View {
        if let assetName = matchedAssetName {
            ZStack {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(colorScheme == .dark ? Color.white.opacity(0.12) : Color.white)
                Image(hanlinAsset: assetName)
                    .renderingMode(.original)
                    .resizable()
                    .scaledToFit()
                    .padding(size * 0.16)
            }
            .frame(width: size, height: size)
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.75)
            )
            .shadow(color: .black.opacity(0.12), radius: 4, y: 2)
        } else {
            let style = semanticAppearance
            ZStack {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [style.topColor, style.bottomColor],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Circle()
                    .fill(.white.opacity(0.18))
                    .frame(width: size * 0.85, height: size * 0.85)
                    .offset(x: -size * 0.22, y: -size * 0.28)
                Image(systemName: style.symbol)
                    .font(.system(size: size * 0.46, weight: .semibold))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.white)
            }
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(.white.opacity(0.28), lineWidth: 0.75)
            )
            .shadow(color: style.bottomColor.opacity(0.32), radius: size * 0.11, y: size * 0.05)
        }
    }

    private var searchText: String {
        let endpoint = server.remoteConfiguration?.endpoint.host ?? ""
        return "\(server.displayName) \(server.packageName) \(endpoint)".lowercased()
    }

    private var matchedAssetName: String? {
        let text = searchText
        if text.contains("github") { return colorScheme == .dark ? "github_dark" : "github" }
        if text.contains("brave") { return "brave" }
        if text.contains("tavily") { return "tavily" }
        if text.contains("perplexity") { return "perplexity" }
        if text.contains("openai") { return colorScheme == .dark ? "openai_dark" : "openai" }
        if text.contains("claude") || text.contains("anthropic") { return "claude" }
        if text.contains("google") && text.contains("map") { return "googlemap" }
        if text.contains("google") { return "google" }
        if text.contains("weather") { return "openweather" }
        if text.contains("huggingface") { return "huggingface" }
        if text.contains("arxiv") { return "arxiv" }
        if text.contains("exa") && (text.contains("search") || text.contains("mcp")) { return "exa" }
        return nil
    }

    private var semanticAppearance: (symbol: String, topColor: Color, bottomColor: Color) {
        let text = searchText
        if text.contains("memory") || text.contains("brain") || text.contains("knowledge") {
            return ("brain.head.profile.fill", Color(red: 0.69, green: 0.32, blue: 0.87), Color(red: 0.44, green: 0.16, blue: 0.72))
        }
        if text.contains("filesystem") || text.contains("files") || text.contains("drive") || text.contains("folder") {
            return ("folder.fill", Color(red: 0.24, green: 0.68, blue: 0.98), Color(red: 0.09, green: 0.44, blue: 0.84))
        }
        if text.contains("postgres") || text.contains("sqlite") || text.contains("mysql") || text.contains("database") || text.contains("sql") {
            return ("cylinder.split.1x2.fill", Color(red: 0.39, green: 0.40, blue: 0.95), Color(red: 0.23, green: 0.22, blue: 0.71))
        }
        if text.contains("fetch") || text.contains("browser") || text.contains("playwright") || text.contains("puppeteer") || text.contains("web") {
            return ("globe", Color(red: 0.12, green: 0.76, blue: 0.88), Color(red: 0.05, green: 0.49, blue: 0.74))
        }
        if text.contains("git") || text.contains("code") || text.contains("dev") {
            return ("chevron.left.forwardslash.chevron.right", Color(red: 0.18, green: 0.78, blue: 0.48), Color(red: 0.07, green: 0.54, blue: 0.34))
        }
        if text.contains("calendar") || text.contains("time") || text.contains("clock") {
            return ("calendar", Color(red: 0.98, green: 0.35, blue: 0.35), Color(red: 0.78, green: 0.15, blue: 0.22))
        }
        if text.contains("slack") || text.contains("mail") || text.contains("message") || text.contains("chat") {
            return ("bubble.left.and.bubble.right.fill", Color(red: 0.96, green: 0.48, blue: 0.22), Color(red: 0.82, green: 0.26, blue: 0.14))
        }
        if server.remoteConfiguration != nil {
            return ("cloud.fill", Color(red: 0.18, green: 0.66, blue: 0.95), Color(red: 0.10, green: 0.41, blue: 0.80))
        }
        return ("puzzlepiece.extension.fill", Color(red: 0.13, green: 0.72, blue: 0.74), Color(red: 0.09, green: 0.44, blue: 0.66))
    }
}

struct MCPServerDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var provider = MCPRuntimeProvider.shared
    @State private var draft: MCPServerDescriptor
    @State private var environment: [MCPEnvironmentDraft]
    @State private var replacingPackage = false
    @State private var isEditingIcon = false
    @State private var isRenaming = false
    @State private var renameDraft = ""
    @State private var isConfirmingUninstall = false
    @State private var actionError: String?

    init(server: MCPServerDescriptor) {
        _draft = State(initialValue: server)
        _environment = State(initialValue: server.environment.map {
            MCPEnvironmentDraft(
                name: $0.name,
                value: $0.value ?? "",
                isSecret: $0.isSecret,
                isEnabled: $0.isEnabled,
                note: $0.note ?? "",
                tags: $0.tags
            )
        })
    }

    private var activationMode: MCPServerActivationMode {
        MCPServerActivationMode(
            isGloballyEnabled: draft.isGloballyEnabled,
            isEnabledForNewChats: draft.isEnabledForNewChats
        )
    }

    private var displayTitle: String {
        let trimmed = draft.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return friendlyPackageName }
        if trimmed == draft.packageName {
            return friendlyPackageName
        }
        return trimmed
    }

    private var friendlyPackageName: String {
        let base = draft.packageName.split(separator: "/").last.map(String.init) ?? draft.packageName
        let stripped = base
            .replacingOccurrences(of: "server-", with: "")
            .replacingOccurrences(of: "mcp-", with: "")
        let words = stripped.split(whereSeparator: { $0 == "-" || $0 == "_" }).map {
            $0.prefix(1).uppercased() + $0.dropFirst()
        }
        return words.isEmpty ? draft.packageName : words.joined(separator: " ")
    }

    private var statusBadge: (label: String, tint: Color, symbol: String) {
        if requiresRepair {
            return (MCPL10n.string("Repair needed"), .red, "exclamationmark.triangle.fill")
        }
        if draft.compatibility.verdict == .unsupported {
            return (MCPL10n.string("Unsupported"), .red, "xmark.circle.fill")
        }
        if let status = provider.statuses[draft.id] {
            switch status.state {
            case .running:
                let title = status.toolCount > 0
                    ? MCPL10n.format("Active · %d tools", status.toolCount)
                    : MCPL10n.string("Running")
                return (title, .green, "checkmark.circle.fill")
            case .starting:
                return (MCPL10n.string("Connecting"), .orange, "bolt.horizontal.circle.fill")
            case .failed:
                return (MCPL10n.string("Failed"), .red, "exclamationmark.circle.fill")
            case .stopping, .stopped:
                break
            }
        }
        return (MCPL10n.string("Ready"), .green, "checkmark.circle.fill")
    }

    var body: some View {
        Form {
            heroHeaderSection

            if requiresRepair {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Label(MCPL10n.string("Installation repair"), systemImage: "exclamationmark.triangle.fill")
                            .font(HanlinTypography.headline)
                            .foregroundStyle(.orange)
                        Text(MCPL10n.string(
                            "This server installation is incomplete or uses an outdated path. Repair it by reinstalling the same version."
                        ))
                        .font(HanlinTypography.footnote)
                        .foregroundStyle(.secondary)
                        Button(MCPL10n.string("Repair / Reinstall")) {
                            replacePackage(latestCompatible: false)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(replacingPackage)
                    }
                    .padding(.vertical, 4)
                }
            }

            if replacingPackage {
                Section {
                    MCPInstallProgressView(state: provider.installState)
                }
            }

            if let errorMessage = activeErrorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.circle.fill")
                        .font(HanlinTypography.footnote)
                        .foregroundStyle(.red)
                }
            }

            Section {
                Picker(selection: Binding(
                    get: { activationMode },
                    set: { applyActivationMode($0) }
                )) {
                    ForEach(MCPServerActivationMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                } label: {
                    Label {
                        Text(MCPL10n.string("Availability"))
                    } icon: {
                        MCPLivelySettingsIcon(
                            symbol: "power",
                            topColor: activationMode == .off ? Color.gray.opacity(0.72) : Color(red: 0.20, green: 0.78, blue: 0.45),
                            bottomColor: activationMode == .off ? Color.gray : Color(red: 0.08, green: 0.56, blue: 0.32)
                        )
                    }
                }
                .pickerStyle(.menu)
                .disabled(replacingPackage)
            } footer: {
                Text(MCPL10n.string("Choose whether this server is off, turned on manually per chat, or included automatically in new chats."))
            }

            Section {
                NavigationLink {
                    MCPServerEnvironmentView(variables: $environment) { updated in
                        await persistEnvironment(updated)
                    }
                } label: {
                    LabeledContent {
                        Text(environmentCountText)
                            .foregroundStyle(.secondary)
                    } label: {
                        Label {
                            Text(MCPL10n.string("Environment"))
                        } icon: {
                            MCPLivelySettingsIcon(
                                symbol: "key.fill",
                                topColor: Color(red: 0.99, green: 0.69, blue: 0.16),
                                bottomColor: Color(red: 0.86, green: 0.46, blue: 0.05)
                            )
                        }
                    }
                }

                NavigationLink {
                    MCPServerDiagnosticsView(server: draft)
                } label: {
                    Label {
                        Text(MCPL10n.string("Advanced & Diagnostics"))
                    } icon: {
                        MCPLivelySettingsIcon(
                            symbol: "wrench.and.screwdriver.fill",
                            topColor: Color(red: 0.45, green: 0.52, blue: 0.63),
                            bottomColor: Color(red: 0.25, green: 0.31, blue: 0.42)
                        )
                    }
                }
            }
        }
        .formStyle(.grouped)
        .contentMargins(.horizontal, horizontalSizeClass == .regular ? 72 : 0, for: .scrollContent)
        .navigationTitle(displayTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        renameDraft = draft.displayName
                        isRenaming = true
                    } label: {
                        Label(MCPL10n.string("Rename"), systemImage: "pencil")
                    }

                    Button {
                        isEditingIcon = true
                    } label: {
                        Label(MCPL10n.string("Change icon"), systemImage: "app.badge")
                    }

                    Divider()

                    Button {
                        replacePackage(latestCompatible: true)
                    } label: {
                        Label(MCPL10n.string("Update"), systemImage: "arrow.triangle.2.circlepath")
                    }
                    .disabled(replacingPackage)

                    Button {
                        replacePackage(latestCompatible: false)
                    } label: {
                        Label(MCPL10n.string("Repair / Reinstall"), systemImage: "bandage")
                    }
                    .disabled(replacingPackage)

                    Divider()

                    Button(role: .destructive) {
                        isConfirmingUninstall = true
                    } label: {
                        Label(MCPL10n.string("Uninstall"), systemImage: "trash")
                    }
                    .disabled(replacingPackage)
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .accessibilityLabel(MCPL10n.string("Server actions"))
                }
            }
        }
        .sheet(isPresented: $isEditingIcon) {
            NavigationStack {
                ScrollView {
                    HanlinToolIdentityEditor(
                        key: HanlinToolIdentityKey.mcp(draft.id.uuidString.lowercased()),
                        symbol: "puzzlepiece.extension.fill",
                        icons: provider.presentationIcons(for: draft.id),
                        inlineMode: true
                    )
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                }
                .background(Color(.systemGroupedBackground))
                .navigationTitle(MCPL10n.string("Change icon"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button {
                            isEditingIcon = false
                        } label: {
                            Image(systemName: "checkmark")
                                .fontWeight(.semibold)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(HanlinBadgePalette.oceanBlue.accentColor)
                        .accessibilityLabel(MCPL10n.string("Done"))
                    }
                }
            }
            .presentationDetents([.large])
        }
        .alert(MCPL10n.string("Rename"), isPresented: $isRenaming) {
            TextField(MCPL10n.string("Display name"), text: $renameDraft)
            Button(MCPL10n.string("Cancel"), role: .cancel) {}
            Button(MCPL10n.string("Save")) {
                let cleaned = renameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !cleaned.isEmpty else { return }
                draft.displayName = cleaned
                persistSettings()
            }
        }
        .confirmationDialog(
            MCPL10n.string("Uninstall"),
            isPresented: $isConfirmingUninstall,
            titleVisibility: .visible
        ) {
            Button(MCPL10n.string("Uninstall"), role: .destructive) {
                Task {
                    do {
                        try await provider.uninstallReporting(draft)
                        dismiss()
                    } catch {
                        actionError = error.localizedDescription
                    }
                }
            }
            Button(MCPL10n.string("Cancel"), role: .cancel) {}
        } message: {
            Text(displayTitle)
        }
        .onChange(of: provider.servers) { _, updatedServers in
            guard let refreshed = updatedServers.first(where: { $0.id == draft.id }) else { return }
            draft = refreshed
        }
    }

    private var heroHeaderSection: some View {
        Section {
            VStack(spacing: 12) {
                Button {
                    isEditingIcon = true
                } label: {
                    ZStack(alignment: .bottomTrailing) {
                        MCPServerAppIcon(
                            server: draft,
                            presentationIcons: provider.presentationIcons(for: draft.id),
                            size: 68
                        )
                        Image(systemName: "pencil.circle.fill")
                            .font(.system(size: 20))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, Color.accentColor)
                            .background(.background, in: Circle().inset(by: 2))
                            .offset(x: 4, y: 4)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(MCPL10n.string("Change icon"))

                VStack(spacing: 4) {
                    Text(displayTitle)
                        .font(.title2.weight(.bold))
                        .multilineTextAlignment(.center)

                    Text("\(draft.packageName) · v\(draft.resolvedVersion)")
                        .font(HanlinTypography.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                let badge = statusBadge
                Label(badge.label, systemImage: badge.symbol)
                    .font(HanlinTypography.caption.weight(.semibold))
                    .foregroundStyle(badge.tint)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(badge.tint.opacity(0.14), in: Capsule())
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
        }
    }

    private var environmentCountText: String {
        let count = environment.filter { !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
        return count == 0 ? MCPL10n.string("None") : "\(count)"
    }

    private var activeErrorMessage: String? {
        if let actionError { return actionError }
        if case .failed = provider.installState { return nil }
        return provider.lastError
    }

    private func applyActivationMode(_ mode: MCPServerActivationMode) {
        switch mode {
        case .off:
            draft.isGloballyEnabled = false
            draft.isEnabledForNewChats = false
        case .manual:
            draft.isGloballyEnabled = true
            draft.isEnabledForNewChats = false
        case .automatic:
            draft.isGloballyEnabled = true
            draft.isEnabledForNewChats = true
        }
        persistSettings()
    }

    private func persistSettings() {
        actionError = nil
        let snapshot = draft
        Task {
            do {
                let latest = provider.servers.first(where: { $0.id == snapshot.id }) ?? snapshot
                var settings = MCPServerSettings(server: latest)
                settings.displayName = snapshot.displayName
                settings.isGloballyEnabled = snapshot.isGloballyEnabled
                settings.isEnabledForNewChats = snapshot.isEnabledForNewChats
                let committed = try await provider.updateSettingsReporting(settings, for: snapshot.id)
                draft = committed
            } catch {
                actionError = error.localizedDescription
            }
        }
    }

    private func persistEnvironment(_ updated: [MCPEnvironmentDraft]) async {
        actionError = nil
        do {
            let latest = provider.servers.first(where: { $0.id == draft.id }) ?? draft
            let committed = try await provider.updateEnvironmentReporting(updated, for: latest)
            draft = committed
            environment = committed.environment.map {
                MCPEnvironmentDraft(
                    name: $0.name,
                    value: $0.value ?? "",
                    isSecret: $0.isSecret,
                    isEnabled: $0.isEnabled,
                    note: $0.note ?? "",
                    tags: $0.tags
                )
            }
        } catch {
            actionError = error.localizedDescription
        }
    }

    private func replacePackage(latestCompatible: Bool) {
        replacingPackage = true
        actionError = nil
        Task {
            do {
                let committed = try await provider.replacePackageReporting(draft, latestCompatible: latestCompatible)
                draft = committed
            } catch {
                actionError = error.localizedDescription
            }
            replacingPackage = false
        }
    }

    private var requiresRepair: Bool {
        switch provider.statuses[draft.id]?.failure?.kind {
        case .packageInstallationMissing, .packagePathInvalid, .entryPointInvalid,
             .entryPointMissing, .registryMigrationFailed:
            true
        default:
            false
        }
    }
}
