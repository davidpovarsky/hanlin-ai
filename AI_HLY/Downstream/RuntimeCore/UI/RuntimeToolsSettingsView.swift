import HanlinChatUI
import HanlinPlatformContracts
import HanlinPresentationKit
import SwiftUI

// The full application keeps its original native tool catalogue. Component
// hosts supply their actual action catalogue to the same runtime screen.
extension RuntimeCenterView where ToolSettings == RuntimeToolsSettingsView {
    init() { self.init { RuntimeToolsSettingsView() } }
}

extension RuntimePackagesView where ToolSettings == RuntimeToolsSettingsView {
    init() { self.init { RuntimeToolsSettingsView() } }
}

enum RuntimeBrandIconKind {
    case javaScript
    case python
    case shell
    case nodePackages
    case pythonPackages
    case environment
    case sharedScope

    var shadowColor: Color {
        switch self {
        case .javaScript: Color(red: 0.88, green: 0.62, blue: 0.04)
        case .python, .pythonPackages: Color(red: 0.14, green: 0.34, blue: 0.56)
        case .shell: Color.black
        case .nodePackages: Color(red: 0.16, green: 0.44, blue: 0.14)
        case .environment: Color(red: 0.85, green: 0.46, blue: 0.05)
        case .sharedScope: Color(red: 0.25, green: 0.28, blue: 0.78)
        }
    }
}

/// Crisp Apple Settings / Scripting-style flat squircle icon badge for Runtime & Tool settings.
struct RuntimeBrandIconBadge: View {
    let kind: RuntimeBrandIconKind
    var size: CGFloat = 28

    var body: some View {
        let radius = size * 0.25
        ZStack {
            backgroundLayer(radius: radius)
            foregroundArtwork
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func backgroundLayer(radius: CGFloat) -> some View {
        switch kind {
        case .javaScript:
            Color(.systemYellow)
        case .python, .pythonPackages:
            Color(.systemGreen)
        case .shell:
            Color(.systemGreen)
        case .nodePackages:
            Color(.systemRed)
        case .environment:
            Color(.systemOrange)
        case .sharedScope:
            Color(.systemIndigo)
        }
    }

    @ViewBuilder
    private var foregroundArtwork: some View {
        switch kind {
        case .javaScript:
            Text("JS")
                .font(.system(size: size * 0.44, weight: .black, design: .rounded))
                .foregroundStyle(Color(red: 0.14, green: 0.12, blue: 0.04))
                .offset(x: size * 0.04, y: size * 0.05)

        case .python, .pythonPackages:
            ZStack {
                VStack(spacing: size * 0.08) {
                    HStack(spacing: size * 0.08) {
                        Capsule()
                            .fill(Color.white)
                            .frame(width: size * 0.44, height: size * 0.18)
                        Circle()
                            .fill(Color(red: 1.0, green: 0.84, blue: 0.24))
                            .frame(width: size * 0.14, height: size * 0.14)
                    }
                    HStack(spacing: size * 0.08) {
                        Circle()
                            .fill(Color.white.opacity(0.92))
                            .frame(width: size * 0.14, height: size * 0.14)
                        Capsule()
                            .fill(Color(red: 1.0, green: 0.84, blue: 0.24))
                            .frame(width: size * 0.44, height: size * 0.18)
                    }
                }
            }

        case .shell:
            HStack(spacing: size * 0.05) {
                Image(systemName: "chevron.right")
                    .font(.system(size: size * 0.34, weight: .bold))
                    .foregroundStyle(Color(red: 0.24, green: 0.88, blue: 0.56))
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(.white.opacity(0.92))
                    .frame(width: size * 0.22, height: size * 0.08)
                    .offset(y: size * 0.12)
            }

        case .nodePackages:
            ZStack {
                Image(systemName: "hexagon.fill")
                    .font(.system(size: size * 0.62, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.95))
                Text("JS")
                    .font(.system(size: size * 0.25, weight: .black, design: .rounded))
                    .foregroundStyle(Color(red: 0.18, green: 0.45, blue: 0.15))
            }

        case .environment:
            Image(systemName: "key.fill")
                .font(.system(size: size * 0.48, weight: .semibold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.white)

        case .sharedScope:
            Image(systemName: "globe")
                .font(.system(size: size * 0.50, weight: .semibold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.white)
        }
    }
}

struct RuntimeToolsSettingsView: View {
    private struct ToolRowSpec: Identifiable {
        let id: String
        let primaryName: String
        let companionNames: [String]
        let titleKey: String
        let subtitleKey: String
        let iconKind: RuntimeBrandIconKind
    }

    private static let rowSpecs: [ToolRowSpec] = [
        ToolRowSpec(
            id: "execute_javascript_code",
            primaryName: "execute_javascript_code",
            companionNames: ["execute_typescript_code"],
            titleKey: "JavaScript",
            subtitleKey: "Run JavaScript & TypeScript scripts on this device",
            iconKind: .javaScript
        ),
        ToolRowSpec(
            id: "execute_local_python_code",
            primaryName: "execute_local_python_code",
            companionNames: [],
            titleKey: "Local Python",
            subtitleKey: "Run code, calculations and data analysis offline",
            iconKind: .python
        ),
        ToolRowSpec(
            id: "execute_shell_command",
            primaryName: "execute_shell_command",
            companionNames: [],
            titleKey: "Shell",
            subtitleKey: "Run advanced system commands on this device",
            iconKind: .shell
        )
    ]

    @State private var entriesByName: [String: NativeToolCatalogEntry] = [:]
    @State private var toggleRevision = 0

    var body: some View {
        ForEach(visibleSpecs) { spec in
            Toggle(isOn: binding(for: spec)) {
                HStack(spacing: 12) {
                    HanlinToolIdentityOverride(key: HanlinToolIdentityKey.tool(spec.primaryName), size: 34) {
                        RuntimeBrandIconBadge(kind: spec.iconKind, size: 34)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(RuntimeL10n.string(spec.titleKey))
                            .font(HanlinTypography.body.weight(.medium))
                        Text(RuntimeL10n.string(spec.subtitleKey))
                            .font(HanlinTypography.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
                .padding(.vertical, 2)
            }
            .accessibilityIdentifier("hanlin-tool-permission-\(spec.primaryName)")
        }
        .onAppear { reloadEntries() }
        .task { reloadEntries() }
    }

    private var visibleSpecs: [ToolRowSpec] {
        _ = toggleRevision
        if entriesByName.isEmpty {
            return Self.rowSpecs
        }
        return Self.rowSpecs.filter { entriesByName[$0.primaryName] != nil }
    }

    private func reloadEntries() {
        let tracked = Set(Self.rowSpecs.flatMap { [$0.primaryName] + $0.companionNames })
        let all = NativeToolCatalog.shared.allEntries().filter { tracked.contains($0.name) }
        entriesByName = Dictionary(uniqueKeysWithValues: all.map { ($0.name, $0) })
    }

    private func binding(for spec: ToolRowSpec) -> Binding<Bool> {
        Binding(
            get: {
                _ = toggleRevision
                let allNames = [spec.primaryName] + spec.companionNames
                let entries = allNames.compactMap { entriesByName[$0] ?? NativeToolCatalog.shared.entry(named: $0) }
                return entries.contains { NativeToolCatalog.shared.isEnabled($0) }
            },
            set: { enabled in
                let allNames = [spec.primaryName] + spec.companionNames
                for name in allNames {
                    if let entry = entriesByName[name] ?? NativeToolCatalog.shared.entry(named: name) {
                        NativeToolCatalog.shared.setEnabled(enabled, for: entry)
                    }
                }
                toggleRevision &+= 1
            }
        )
    }
}
