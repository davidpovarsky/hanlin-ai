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

/// Geometry only: the original slider floats above its source control.
/// The host does not create a presentation, card, or second glass track.
enum LabThinkingOverlayGeometry {
    static let preferredWidth: CGFloat = 320
    static let contentHeight: CGFloat = 68
    static let clearance: CGFloat = 10

    static func frame(anchor: CGRect, viewport: CGRect) -> CGRect {
        let margin: CGFloat = 12
        let width = min(preferredWidth,max(1,viewport.width-2*margin))
        let height = min(contentHeight,max(1,viewport.height-2*margin))
        let minX = viewport.minX+margin
        let maxX = max(minX,viewport.maxX-margin-width)
        let x = min(maxX,max(minX,anchor.midX-width/2))
        let above = anchor.minY-clearance-height
        let below = anchor.maxY+clearance
        let proposed = above >= viewport.minY+margin ? above : below
        let minY = viewport.minY+margin
        let maxY = max(minY,viewport.maxY-margin-height)
        return CGRect(x:x,y:min(maxY,max(minY,proposed)),width:width,height:height)
    }
}

/// Bare original LevelPicker, with its own original glass track. The
/// caption is a lightweight live value, not a panel header. The localized
/// material halo has no visible boundary and never intercepts touches.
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
        VStack(spacing: 8) {
            Text(store.selectedModel.title + " · " + Self.label(selectedLevel,hebrew:hebrew))
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .accessibilityIdentifier("lab-thinking-level-title")
            LevelPicker(options: Array(-1...3), selection: Binding(
                get: { selectedLevel },
                set: { level in
                    store.thinkingEnabled = level >= 0
                    if level >= 0 { store.thinkingLength = level }
                }),
                showsLabels: false) {
                    Self.label($0,hebrew:hebrew)
                }
                // The catalog component owns its color, size, native glass,
                // direction, motion, gesture and haptic implementation.
                .accessibilityLabel(hebrew ? "עומק החשיבה" : "Thinking depth")
                .accessibilityIdentifier("hanlin-general-thinking-length-picker")
        }
        .padding(.horizontal,8)
        .frame(maxWidth:.infinity,maxHeight:.infinity)
        .background {
            // A feathered sampling region, not a material card.
            // Only the area around the control is blurred; no fill with
            // a visible contour, stroke, shadow or full-composer blur.
            if !reduceTransparency {
                Rectangle().fill(.regularMaterial)
                    .padding(-28)
                    .mask {
                        RoundedRectangle(cornerRadius:24)
                            .fill(.black)
                            .padding(12)
                            .blur(radius:22)
                            .padding(-28)
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children:.contain)
        .accessibilityIdentifier("lab-thinking-overlay")
        .accessibilityAction(.escape,onClose)
        .accessibilityAction(named:hebrew ? "סגור" : "Close",onClose)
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
