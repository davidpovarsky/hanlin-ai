import SwiftUI
import HanlinLocalization
import HanlinPlatformContracts

/// The shared selection surface. Its only effect is returning a descriptor;
/// the embedding host owns the draft and decides when to send the request.
public struct HanlinCapabilityPicker: View {
    public let capabilities: [HanlinComposerCapabilityDescriptor]
    public let attachments: [HanlinCapabilityAttachment]
    public let onSelect: (HanlinComposerCapabilityDescriptor, String?) -> Void
    private let pinnedOnly: Bool
    @AppStorage(HanlinHomePins.key) private var homePins = HanlinHomePins()
    @State private var query = ""
    @State private var editingIcon: HanlinComposerCapabilityDescriptor?
    @FocusState private var searchIsFocused: Bool

    public init(capabilities: [HanlinComposerCapabilityDescriptor],
                attachments: [HanlinCapabilityAttachment],
                pinnedOnly: Bool = false,
                onSelect: @escaping (HanlinComposerCapabilityDescriptor, String?) -> Void) {
        self.capabilities = capabilities
        self.attachments = attachments
        self.pinnedOnly = pinnedOnly
        self.onSelect = onSelect
    }

    private var filtered: [HanlinComposerCapabilityDescriptor] {
        if pinnedOnly {
            return homePins.available(capabilities) { "capability." + $0.id }
        }
        return Self.matchingCapabilities(capabilities, query: query)
    }

    /// Search the original parent and its existing actions, returning the same
    /// descriptors so selection, configuration and action identity stay intact.
    /// Hosts use the same search for inline mentions and command suggestions.
    public static func matchingCapabilities(_ capabilities: [HanlinComposerCapabilityDescriptor],
                                            query: String) -> [HanlinComposerCapabilityDescriptor] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return capabilities }
        return capabilities.filter { capability in
            capability.composerDisplayName.localizedStandardContains(term)
                || capability.summary.localizedStandardContains(term)
                || capability.reference.capabilityID.localizedStandardContains(term)
                || capability.actions.contains { action in
                    action.composerDisplayName.localizedStandardContains(term)
                        || action.summary.localizedStandardContains(term)
                        || action.id.localizedStandardContains(term)
                }
        }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !pinnedOnly {
                TextField(String(localized: "hanlin.composer.capabilities.search", bundle: HanlinLocalization.bundle),
                          text: $query)
                    .textFieldStyle(.roundedBorder)
                    .focused($searchIsFocused)
                    .hanlinComposerFieldFocus(searchIsFocused)
                    .hanlinPanelDragControl()
                    .accessibilityIdentifier("hanlin-capability-search")
            }
            if filtered.isEmpty {
                if !pinnedOnly { ContentUnavailableView.search(text: query) }
            } else {
                ForEach(filtered) { capability in
                    if capability.actions.isEmpty {
                        Button { onSelect(capability, nil) } label: { row(capability) }
                            .buttonStyle(.plain)
                            .hanlinHomePin("capability." + capability.id) { editButton(capability) }
                            .accessibilityIdentifier("hanlin-capability-attach-\(capability.id)")
                    } else {
                        Menu {
                            Button {
                                onSelect(capability, nil)
                            } label: {
                                Label(String(localized: "hanlin.composer.capabilities.chooseActionAutomatically",
                                             bundle: HanlinLocalization.bundle), systemImage: "sparkles")
                            }
                            .accessibilityIdentifier("hanlin-capability-action-automatic-\(capability.id)")
                            ForEach(capability.actions) { action in
                                Button { onSelect(capability, action.id) } label: {
                                    if attachments.contains(where: {
                                        $0.reference.id == capability.id && $0.actionID == action.id
                                    }) {
                                        Label(action.composerDisplayName, systemImage: "checkmark")
                                    } else {
                                        Text(action.composerDisplayName)
                                    }
                                }
                                .accessibilityIdentifier("hanlin-capability-action-\(capability.id)-\(action.id)")
                            }
                            Divider()
                            editButton(capability)
                        } label: { row(capability) }
                        .hanlinHomePin("capability." + capability.id) { editButton(capability) }
                        .accessibilityIdentifier("hanlin-capability-attach-\(capability.id)")
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-capability-picker")
        .sheet(item: $editingIcon) { capability in
            NavigationStack {
                Form { HanlinToolIdentityEditor(capability: capability) }
                    .formStyle(.grouped)
                    .navigationTitle(capability.composerDisplayName)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button { editingIcon = nil } label: { Image(systemName: "checkmark") }
                                .accessibilityLabel(Text("hanlin.composer.capabilities.done", bundle: HanlinLocalization.bundle))
                                .accessibilityIdentifier("hanlin-capability-icon-done")
                        }
                    }
            }
        }
    }

    private func editButton(_ capability: HanlinComposerCapabilityDescriptor) -> some View {
        Button { editingIcon = capability } label: {
            Label(String(localized: "Icon", table: "ToolIdentity", bundle: HanlinLocalization.bundle),
                  systemImage: "paintpalette")
        }
    }

    private func row(_ capability: HanlinComposerCapabilityDescriptor) -> some View {
        HStack(spacing: 10) {
            HanlinToolIdentityIcon(capability: capability, size: 24)
            Text(capability.composerDisplayName)
                .font(.subheadline.weight(.medium))
                .lineLimit(2)
            Spacer(minLength: 4)
            Image(systemName: attachments.contains { $0.reference.id == capability.id }
                  ? "checkmark.circle.fill" : "plus.circle")
                .foregroundStyle(.tint)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

extension HanlinCapabilityKind {
    var composerTitle: String {
        switch self {
        case .tool: String(localized: "hanlin.composer.capabilities.tool", bundle: HanlinLocalization.bundle)
        case .miniApp: String(localized: "hanlin.composer.capabilities.miniApp", bundle: HanlinLocalization.bundle)
        case .skill: String(localized: "hanlin.composer.capabilities.skill", bundle: HanlinLocalization.bundle)
        case .mcp: String(localized: "hanlin.composer.capabilities.mcp", bundle: HanlinLocalization.bundle)
        }
    }

    var composerSymbol: String {
        switch self {
        case .tool: "wrench"
        case .miniApp: "square.grid.2x2"
        case .skill: "sparkles"
        case .mcp: "server.rack"
        }
    }
}
