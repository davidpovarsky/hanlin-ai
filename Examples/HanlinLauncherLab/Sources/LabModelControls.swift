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

/// An independent bottom overlay, not an action-center route or attachment.
/// Five stops include Off; the existing four inference settings are retained.
struct LabThinkingDepthControl: View {
    let store: LabPluginStore
    let hebrew: Bool
    let onClose: () -> Void
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    static func label(_ level: Int, hebrew: Bool) -> String {
        if level < 0 { return hebrew ? "כבויה" : "Off" }
        let labels = hebrew ? ["ברירת מחדל", "קצרה", "בינונית", "עמוקה"] : ["Default", "Brief", "Medium", "Deep"]
        return labels.indices.contains(level) ? labels[level] : labels[0]
    }
    private var selectedLevel: Int { store.thinkingEnabled ? store.thinkingLength : -1 }

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                Spacer()
                Button(action: onClose) {
                    Image(systemName:"xmark")
                        .font(.system(size:13,weight:.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width:36,height:36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(hebrew ? "סגור" : "Close")
                .accessibilityIdentifier("lab-thinking-panel-close")
            }
            .frame(height: 28)
            VStack(spacing: 4) {
                Text(store.selectedModel.title + " · " + Self.label(selectedLevel,hebrew:hebrew))
                    .font(.title3.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("lab-thinking-level-title")
                Text(hebrew ? "עומק החשיבה" : "Thinking depth")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            LevelPicker(options: Array(-1...3), selection: Binding(
                get: { selectedLevel },
                set: { level in
                    store.thinkingEnabled = level >= 0
                    if level >= 0 { store.thinkingLength = level }
                }),
                showsLabels: false,
                style: .init(accent: .primary, detent: .secondary.opacity(0.45),
                             trackHeight: 60,thumbWidth: 56)) {
                    Self.label($0,hebrew:hebrew)
                }
                .frame(maxWidth: 370)
                .accessibilityLabel(hebrew ? "עומק החשיבה" : "Thinking depth")
                .accessibilityIdentifier("hanlin-general-thinking-length-picker")
        }
        .padding(.horizontal,20)
        .padding(.bottom,24)
        .padding(.top,10)
        .frame(maxWidth:.infinity)
        .background {
            if reduceTransparency {
                RoundedRectangle(cornerRadius:32,style:.continuous).fill(Color(uiColor:.systemBackground))
            } else {
                RoundedRectangle(cornerRadius:32,style:.continuous).fill(.regularMaterial)
            }
        }
        .overlay { RoundedRectangle(cornerRadius:32,style:.continuous)
            .strokeBorder(Color.primary.opacity(0.08),lineWidth:0.7).allowsHitTesting(false) }
        .accessibilityElement(children:.contain)
        .accessibilityIdentifier("lab-thinking-panel")
    }
}

/// The actual production picker, original UIKit source-item popover and
/// original capsule label. Only the catalog is offline fixture data.
struct LabOriginalModelControl: View {
    let store: LabPluginStore
    let coordinator: HanlinComposerPopupCoordinator
    let hebrew: Bool
    @State private var feedback = false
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
                    temporaryRecord:false,isOpen:coordinator.isModelPresented,accent:.hanlinHLBluefont)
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
                ifThink:store.thinkingEnabled, ifAudio:false)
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
