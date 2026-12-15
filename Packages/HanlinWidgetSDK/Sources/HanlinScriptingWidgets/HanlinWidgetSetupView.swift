import HanlinLocalization
import SwiftUI
import WidgetKit

/// Setup is a normal placement state, not a failed render. Both native widget
/// providers use this guide; the system owns the actual Edit Widget menu.
struct HanlinWidgetSetupView: View {
    enum Mode: Sendable {
        case choose, install
    }

    nonisolated static var storageFailure: String {
        String(localized: "Widget storage is unavailable. Open Hanlin and try again.",
               table: "WidgetSetup", bundle: HanlinLocalization.bundle)
    }

    let family: WidgetFamily
    var mode: Mode = .choose

    private var isInstall: Bool { mode == .install }

    private func copy(_ key: LocalizedStringKey) -> Text {
        Text(key, tableName: "WidgetSetup", bundle: HanlinLocalization.bundle)
    }

    private var familyName: (id: String, title: LocalizedStringKey) {
        switch family {
        case .systemSmall: ("systemSmall", "Small")
        case .systemMedium: ("systemMedium", "Medium")
        case .systemLarge: ("systemLarge", "Large")
        case .systemExtraLarge: ("systemExtraLarge", "Extra Large")
        case .systemExtraLargePortrait: ("systemExtraLargePortrait", "Extra Large Portrait")
        case .accessoryCircular: ("accessoryCircular", "Circular")
        case .accessoryRectangular: ("accessoryRectangular", "Rectangular")
        case .accessoryInline: ("accessoryInline", "Inline")
        @unknown default: ("unknown", "Widget")
        }
    }

    private var title: some View {
        copy("Set Up Widget")
            .font(.headline)
            .accessibilityValue(Text(familyName.title, bundle: HanlinLocalization.bundle))
            .accessibilityIdentifier("hanlin-widget-placeholder-family." + familyName.id)
    }

    private var message: LocalizedStringKey {
        isInstall ? "Install a widget in Hanlin, then edit this widget to select it."
                  : "Long press the widget, edit it, then select a widget to display."
    }

    private var steps: [(symbol: String, title: LocalizedStringKey, description: LocalizedStringKey)] {
        if isInstall {
            return [
                ("square.grid.2x2", "Open Hanlin", "Browse the available widgets."),
                ("arrow.down.circle", "Install a Widget", "Add a widget to your library."),
                ("slider.horizontal.3", "Edit Widget", "Choose the installed widget.")
            ]
        }
        return [
            ("hand.tap", "Long Press", "Open the widget menu."),
            ("slider.horizontal.3", "Edit Widget", "Choose widget settings."),
            ("square.grid.2x2", "Select Widget", "Choose a widget to display.")
        ]
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: isInstall ? "square.grid.2x2" : "hand.tap")
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(.blue)
                .padding(9)
                .background(.blue.opacity(0.12), in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                title
                copy(message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var hint: some View {
        // An instruction, not an interactive Button: only SpringBoard can
        // present its long-press context menu.
        Label {
            copy(isInstall ? "Open Hanlin" : "Long Press")
        } icon: {
            Image(systemName: isInstall ? "square.grid.2x2" : "hand.tap")
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(.blue, in: Capsule())
    }

    private func step(_ value: (symbol: String, title: LocalizedStringKey, description: LocalizedStringKey),
                      detailed: Bool) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: value.symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.blue)
                .frame(width: 28, height: 28)
                .background(.blue.opacity(0.10), in: RoundedRectangle(cornerRadius: 7))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                copy(value.title).font(.subheadline.weight(.semibold))
                if detailed {
                    copy(value.description)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var detailedGuide: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            hint
            Spacer(minLength: 4)
            VStack(alignment: .leading, spacing: 9) {
                ForEach(steps.indices, id: \.self) { index in
                    step(steps[index], detailed: true)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var compactGuide: some View {
        VStack(alignment: .leading, spacing: 7) {
            Image(systemName: isInstall ? "square.grid.2x2" : "hand.tap")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.blue)
                .accessibilityHidden(true)
            title
            copy(message)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    var body: some View {
        switch family {
        case .accessoryInline:
            title.accessibilityHint(copy(message))
        case .accessoryCircular:
            VStack(spacing: 3) {
                Image(systemName: isInstall ? "square.grid.2x2" : "hand.tap").accessibilityHidden(true)
                copy("Set Up").font(.caption2)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(copy("Set Up Widget"))
            .accessibilityHint(copy(message))
            .accessibilityIdentifier("hanlin-widget-placeholder-family." + familyName.id)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 3) {
                title
                copy(isInstall ? "Install a Widget" : "Edit Widget")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .systemMedium:
            ViewThatFits(in: .vertical) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        header
                        hint
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(steps.indices, id: \.self) { index in
                            step(steps[index], detailed: false)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                compactGuide
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        case .systemLarge, .systemExtraLarge, .systemExtraLargePortrait:
            ViewThatFits(in: .vertical) {
                detailedGuide
                compactGuide
            }
        default:
            compactGuide
        }
    }
}
