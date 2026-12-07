import SwiftUI
import HanlinChatUI
import HanlinPresentationKit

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

struct LabThinkingDepthControl: View {
    let store: LabPluginStore
    let hebrew: Bool
    static func label(_ level: Int, hebrew: Bool) -> String {
        let labels = hebrew ? ["ברירת מחדל", "קצרה", "בינונית", "עמוקה"] : ["Default", "Brief", "Medium", "Deep"]
        return labels.indices.contains(level) ? labels[level] : labels[0]
    }
    var body: some View {
        if store.selectedModel.supportsThinking {
            VStack(alignment: .leading, spacing: 10) {
                Text(hebrew ? "עומק החשיבה" : "Thinking depth")
                    .font(HanlinTypography.subheadline.weight(.semibold))
                // The pinned, original horizontal ML-005, not the vertical
                // production adaptation and not the index rail.
                LevelPicker(options: Array(0...3), selection: Binding(
                    get: { store.thinkingLength },
                    set: { store.thinkingLength = $0; store.thinkingEnabled = true }),
                    style: .init(accent: HanlinMorphStyle.azure)) {
                        Self.label($0,hebrew: hebrew)
                    }
                    .accessibilityLabel(hebrew ? "עומק החשיבה" : "Thinking depth")
                    .accessibilityIdentifier("hanlin-general-thinking-length-picker")
            }
            .padding(12)
            .background(Color(uiColor: .secondarySystemBackground),in: RoundedRectangle(cornerRadius: 15))
        } else {
            Text(hebrew ? "המודל הנבחר אינו תומך בבחירת עומק חשיבה." : "This sample model does not offer thinking depth.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// App-only presentation adapter for the original Hanlin model picker's
/// featured/searchable provider-grouped flow. Uses canonical SDK typography,
/// search field, spacing and selected-row treatment; no SwiftData/API keys.
struct LabModelPickerPopover: View {
    let store: LabPluginStore
    let hebrew: Bool
    let onClose: () -> Void
    @State private var all = false
    @State private var search = ""
    private var visible: [LabModelChoice] {
        let choices = LabModelChoice.allCases.filter {
            search.isEmpty || $0.title.localizedCaseInsensitiveContains(search)
                || $0.provider.localizedCaseInsensitiveContains(search)
        }
        guard !all else { return choices }
        let ordered = [store.selectedModel] + choices.filter { $0 != store.selectedModel }
        return Array(ordered.prefix(4))
    }
    private var providers: [String] {
        var seen = Set<String>()
        return visible.map(\.provider).filter { seen.insert($0).inserted }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                if all {
                    Button {
                        all = false; search = ""
                    } label: {
                        Image(systemName:"chevron.backward").frame(width:44,height:44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("hanlin-model-picker-back-button")
                }
                Label(hebrew ? "בחירת מודל" : "Select model", systemImage:"cpu")
                    .font(HanlinTypography.subheadline.weight(.semibold))
                    .foregroundStyle(HanlinMorphStyle.azure)
                Spacer(minLength: 6)
                Button(action: onClose) {
                    Image(systemName:"xmark").frame(width:44,height:44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(hebrew ? "סגור" : "Close")
                .accessibilityIdentifier("hanlin-model-picker-close")
            }
            Text(hebrew ? "קטלוג הדגמה מקומי · לא מחובר ספק מודלים" : "Local demo catalog · no provider connected")
                .font(.caption2).foregroundStyle(.secondary)
            if all {
                HanlinSearchField(text: $search,prompt: hebrew ? "חיפוש מודלים" : "Search models",
                    accessibilityIdentifier: "hanlin-model-picker-search",tint: HanlinMorphStyle.azure)
            }
            ScrollView {
                VStack(alignment:.leading,spacing:4) {
                    if all {
                        ForEach(providers,id: \.self) { provider in
                            Text(provider).font(HanlinTypography.caption2.weight(.semibold))
                                .foregroundStyle(.secondary).padding(.top,8).padding(.horizontal,10)
                            ForEach(visible.filter { $0.provider == provider }) { row($0) }
                        }
                        if visible.isEmpty {
                            Text(hebrew ? "לא נמצאו מודלים" : "No models found")
                                .font(.caption).foregroundStyle(.secondary).padding(12)
                        }
                    } else {
                        ForEach(visible) { row($0) }
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            if !all {
                Divider()
                Button {
                    search = ""; all = true
                } label: {
                    HStack {
                        Image(systemName:"square.grid.2x2")
                        Text(hebrew ? "כל המודלים (\(LabModelChoice.allCases.count))" : "All models (\(LabModelChoice.allCases.count))")
                        Spacer()
                        Image(systemName:"chevron.forward")
                    }
                    .font(HanlinTypography.subheadline.weight(.medium))
                    .padding(10)
                    .background(HanlinMorphStyle.azure.opacity(0.08),in: RoundedRectangle(cornerRadius:12))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("hanlin-model-picker-all-models-button")
            }
        }
        .padding(12)
        .frame(idealWidth:340,idealHeight:all ? 430 : 360)
        .frame(minWidth: 280,maxWidth: 380,maxHeight: all ? 470 : 380)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-model-picker-popover")
    }

    private func row(_ model: LabModelChoice) -> some View {
        let selected = model == store.selectedModel
        return Button {
            store.selectModel(model)
            onClose()
        } label: {
            HStack(spacing:10) {
                Image(systemName:model.symbol)
                    .foregroundStyle(HanlinMorphStyle.azure)
                    .frame(width:28,height:28)
                VStack(alignment:.leading,spacing:3) {
                    Text(model.title).font(HanlinTypography.subheadline.weight(selected ? .semibold : .regular))
                        .foregroundStyle(selected ? HanlinMorphStyle.azure : .primary)
                    HStack(spacing:4) {
                        if model.supportsThinking { badge(hebrew ? "חשיבה" : "Thinking") }
                        if model.supportsTools { badge(hebrew ? "כלים" : "Tools") }
                        if model.supportsVision { badge(hebrew ? "תמונות" : "Vision") }
                        if model == .local { badge(hebrew ? "מקומי" : "Local") }
                    }
                }
                Spacer(minLength:4)
                if selected { Image(systemName:"checkmark.circle.fill").foregroundStyle(HanlinMorphStyle.azure) }
            }
            .padding(.horizontal,10).padding(.vertical,7)
            .frame(minHeight:44)
            .background(selected ? HanlinMorphStyle.azure.opacity(0.12) : Color.clear,
                in: RoundedRectangle(cornerRadius:HanlinControlMetrics.rowCornerRadius))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("lab-model-option-" + model.rawValue)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
    private func badge(_ text: String) -> some View {
        Text(text).font(HanlinTypography.caption2)
            .foregroundStyle(.secondary).padding(.horizontal,5).padding(.vertical,2)
            .background(Color.secondary.opacity(0.10),in: Capsule())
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
