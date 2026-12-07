import SwiftUI
import HanlinChatUI
import HanlinPresentationKit
import HanlinLocalization

/// Explicitly local capability fixtures for a native UI experiment, not a
/// provider catalog, entitlement, or claim about installed model availability.
enum LabModelChoice: String, CaseIterable, Identifiable {
    case reasoning, standard, vision, research, local
    var id: String { rawValue }
    var title: String {
        switch self {
        case .reasoning: "Hanlin Reasoning"
        case .standard: "Hanlin Standard"
        case .vision: "Hanlin Vision"
        case .research: "Hanlin Research"
        case .local: "Hanlin Local"
        }
    }
    var provider: String {
        switch self {
        case .reasoning, .standard: "Hanlin"
        case .vision, .research: "Hanlin Studio"
        case .local: "On-device demo"
        }
    }
    var symbol: String {
        switch self {
        case .reasoning: "brain.head.profile"
        case .standard: "sparkles"
        case .vision: "eye"
        case .research: "magnifyingglass"
        case .local: "cpu"
        }
    }
    var supportsThinking: Bool { self == .reasoning || self == .research }
    var supportsVision: Bool { self == .vision || self == .research }
    var supportsTools: Bool { self != .local }
}

/// Bare original LevelPicker, with its own original glass track. The
/// caption is a lightweight live value, not a panel header. Actual backdrop
/// blurring is composed separately by the chat host.
struct LabThinkingDepthControl: View {
    let store: LabPluginStore
    let hebrew: Bool
    let controller: HanlinThinkingOverlayController

    static func label(_ level: Int, hebrew: Bool) -> String {
        if level < 0 { return hebrew ? "כבויה" : "Off" }
        let labels = hebrew ? ["ברירת מחדל", "קצרה", "בינונית", "עמוקה"] : ["Default", "Brief", "Medium", "Deep"]
        return labels.indices.contains(level) ? labels[level] : labels[0]
    }
    static func fraction(enabled: Bool,length: Int) -> Double {
        enabled ? Double(min(3,max(0,length))+1)/4 : 0
    }
    private var selectedLevel: Int { store.thinkingEnabled ? store.thinkingLength : -1 }

    var body: some View {
        HanlinThinkingDepthContent(
            title: store.selectedModel.title + " · " + Self.label(selectedLevel,hebrew:hebrew),
            closeLabel: hebrew ? "סגור" : "Close", controller: controller,
            accessibilityID:"lab-thinking-overlay",titleID:"lab-thinking-level-title"
        ) { accent in
            LevelPicker(options: Array(-1...3), selection: Binding(
                get: { selectedLevel },
                set: { level in
                    store.thinkingEnabled = level >= 0
                    if level >= 0 { store.thinkingLength = level }
                }),
                showsLabels: false, style: .init(accent:accent)) {
                    Self.label($0,hebrew:hebrew)
                }
                .accessibilityLabel(hebrew ? "עומק החשיבה" : "Thinking depth")
                .accessibilityIdentifier("hanlin-general-thinking-length-picker")
        }
    }
}

/// The actual production picker, original UIKit source-item popover and
/// original capsule label. Only the catalog is offline fixture data.
struct LabOriginalModelControl: View {
    let store: LabPluginStore
    let coordinator: HanlinComposerPopupCoordinator
    let hebrew: Bool
    @State private var feedback = false
    @Environment(\.hanlinChatAppearance) private var appearance
    @Environment(\.hanlinHostSurface) private var hostSurface
    private var accent: Color {
        appearance.resolvedComposerControlAccent(hostAccent:hostSurface.accent,fallback:.hanlinHLBluefont)
    }
    private let rows = LabOriginalModelCatalog.rows
    private var index: Int { rows.firstIndex(where: { $0.choice == store.selectedModel }) ?? 0 }
    private var selection: Binding<Int> {
        Binding(get: { index },set: { if rows.indices.contains($0) { store.selectModel(rows[$0].choice) } })
    }
    var body: some View {
        HanlinModelZoomPopover(
            presentation: coordinator,
            presentationID: coordinator.modelPresentationGeneration,
            contentSize: coordinator.modelPopoverSize,
            onResizeCompleted: { generation,size in
                coordinator.modelFrameResizeDidComplete(presentationID:generation,size:size)
            }
        ) {
            Button {
                feedback.toggle()
                coordinator.toggle(.model)
            } label: {
                HanlinModelCapsuleLabel(model: rows[index], modelsEmpty: rows.isEmpty,
                    temporaryRecord:false,isOpen:coordinator.isModelPresented,accent:accent)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(hebrew ? "בחירת מודל" : "Select model")
            .accessibilityValue(store.selectedModel.title)
            .accessibilityIdentifier("lab-model-picker-button")
            .sensoryFeedback(.selection,trigger:feedback)
        } content: {
            HanlinModelPickerPopover(providers:LabOriginalModelCatalog.providers,
                coordinator:coordinator, models:rows, selectedModelIndex:selection,
                onSelectModel: { value in selection.wrappedValue = value },
                temporaryRecord:false, ifToolUse:!store.selected.isEmpty,
                ifThink:store.thinkingEnabled, ifAudio:false, showsCloseButton:false)
        }
        .fixedSize(horizontal:true,vertical:false)
        .frame(height:HanlinMorphStyle.inputControlHitSize)
    }
}

/// The original ML-012 rail and its own liquid budding preview. Ordinal
/// labels remain a projection of real, stable UUIDs (never text as identity).
struct LabOriginalMessageIndex: View {
    let entries: [HanlinMessageIndexEntry]
    @Binding var selection: UUID?
    let hebrew: Bool
    let onSelect: (UUID) -> Void
    private var labels: [String] { entries.indices.map { String($0+1) } }
    private func id(for label: String?) -> UUID? {
        guard let label,let number = Int(label),entries.indices.contains(number-1) else { return nil }
        return entries[number-1].id
    }
    var body: some View {
        IndexScrubber(labels,selection: Binding(
            get: { entries.firstIndex(where: { $0.id == selection }).map { String($0+1) } },
            set: { selection = id(for:$0) }),
            style: .init(bubble:HanlinMorphStyle.azure,ink:.white)) { label in
                guard let id = id(for:label) else { return }
                onSelect(id)
            }
            .frame(height:min(430,max(120,CGFloat(entries.count)*18+28)))
            .accessibilityLabel(hebrew ? "ניווט בין הודעות" : "Message navigation")
            .accessibilityIdentifier("hanlin-message-index")
    }
}
