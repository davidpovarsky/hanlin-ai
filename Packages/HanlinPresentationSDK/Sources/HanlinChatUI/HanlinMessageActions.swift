#if canImport(UIKit)
import SwiftUI
import HanlinLocalization

/// The UI owns labels, ordering and presentation. A host supplies only actions
/// it can perform; omitted callbacks never become visible, inert menu entries.
@MainActor
public struct HanlinMessageAction: Identifiable {
    public let id: String
    public let title: String
    public let symbol: String
    public var role: ButtonRole?
    public var isEnabled: Bool
    public let perform: @MainActor () -> Void

    public init(id: String, title: String, symbol: String, role: ButtonRole? = nil,
                isEnabled: Bool = true, perform: @escaping @MainActor () -> Void) {
        self.id = id; self.title = title; self.symbol = symbol
        self.role = role; self.isEnabled = isEnabled; self.perform = perform
    }
}

public struct HanlinMessageActionState: Equatable, Sendable {
    public var isCopied: Bool
    public var copyFeedback: Bool
    public var isSpeechPreparing: Bool
    public var isSpeaking: Bool
    public var isTranslating: Bool
    public var isTranslated: Bool
    public var isPersonallySaved: Bool
    public var canSavePersonal: Bool
    public var isResponding: Bool

    public init(isCopied: Bool = false, copyFeedback: Bool = false,
                isSpeechPreparing: Bool = false, isSpeaking: Bool = false,
                isTranslating: Bool = false, isTranslated: Bool = false,
                isPersonallySaved: Bool = false, canSavePersonal: Bool = true,
                isResponding: Bool = false) {
        self.isCopied = isCopied; self.copyFeedback = copyFeedback
        self.isSpeechPreparing = isSpeechPreparing; self.isSpeaking = isSpeaking
        self.isTranslating = isTranslating; self.isTranslated = isTranslated
        self.isPersonallySaved = isPersonallySaved; self.canSavePersonal = canSavePersonal
        self.isResponding = isResponding
    }
}

@MainActor
public struct HanlinMessageActions {
    public var copy: (() -> Void)?
    public var select: (() -> Void)?
    public var edit: (() -> Void)?
    public var fork: (() -> Void)?
    public var quote: (() -> Void)?
    public var speech: (() -> Void)?
    public var translate: (() -> Void)?
    public var savePersonal: (() -> Void)?
    public var saveKnowledge: (() -> Void)?
    public var delete: (() -> Void)?
    public var retry: (() -> Void)?
    public var continueResponse: (() -> Void)?

    public init(copy: (() -> Void)? = nil, select: (() -> Void)? = nil,
                speech: (() -> Void)? = nil, translate: (() -> Void)? = nil,
                savePersonal: (() -> Void)? = nil, saveKnowledge: (() -> Void)? = nil,
                delete: (() -> Void)? = nil, retry: (() -> Void)? = nil,
                continueResponse: (() -> Void)? = nil, quote: (() -> Void)? = nil) {
        self.copy = copy; self.select = select; self.speech = speech
        self.translate = translate; self.savePersonal = savePersonal
        self.saveKnowledge = saveKnowledge; self.delete = delete
        self.retry = retry; self.continueResponse = continueResponse; self.quote = quote
    }

    public var forkAction: HanlinMessageAction? {
        action("fork", "Branch into new chat", "arrow.triangle.branch", fork)
    }

    public var userMenu: [HanlinMessageAction] {
        [
            action("copy", "复制内容", "square.on.square", copy),
            action("select", "选择文本", "text.redaction", select),
            edit.map { perform in
                HanlinMessageAction(id: "edit", title: HanlinRevisionText.edit,
                                    symbol: "pencil") { perform() }
            },
            forkAction,
            action("knowledge", "存为知识", "backpack", saveKnowledge),
            action("delete", "删除消息", "trash", delete)
        ].compactMap { $0 }
    }

    public func assistantMenu(state: HanlinMessageActionState = .init()) -> [HanlinMessageAction] {
        [
            action("copy", "复制内容", "square.on.square", copy),
            action("select", "选择文本", "text.redaction", select),
            quote.map { perform in
                HanlinMessageAction(id: "quote", title: HanlinQuoteCopyStrings.quote,
                    symbol: "quote.bubble") { perform() }
            },
            action("speech", "生成语音", "waveform", speech),
            action("translate", state.isTranslated ? "删除译文" : "翻译内容",
                   "character.bubble", translate, enabled: !state.isTranslating),
            action("save-personal", "Save for myself", "bookmark",
                   savePersonal, enabled: state.canSavePersonal),
            forkAction,
            action("knowledge", "存为知识", "backpack", saveKnowledge),
            action("delete", "删除消息", "trash", delete, role: .destructive)
        ].compactMap { $0 }
    }

    private func action(_ id: String, _ key: String.LocalizationValue, _ symbol: String,
                        _ perform: (() -> Void)?, role: ButtonRole? = nil,
                        enabled: Bool = true) -> HanlinMessageAction? {
        guard let perform else { return nil }
        return .init(id: id, title: String(localized: key, bundle: HanlinLocalization.bundle),
                     symbol: symbol, role: role, isEnabled: enabled) { perform() }
    }
}

private enum HanlinRevisionText {
    static let edit = String(localized: "Edit", table: "MessageRevision", bundle: HanlinLocalization.bundle)
}

/// The host supplies ordered alternatives and owns the write transaction.
public struct HanlinRevisionPicker: View {
    private let index: Int
    private let count: Int
    private let select: (Int) -> Void

    public init(index: Int, count: Int, select: @escaping (Int) -> Void) {
        self.index = index
        self.count = count
        self.select = select
    }

    public var body: some View {
        if count > 1 {
            HStack(spacing: 4) {
                Button { select(index - 1) } label: {
                    Image(systemName: "chevron.backward").frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel(String(localized: "Previous version", table: "MessageRevision", bundle: HanlinLocalization.bundle))
                .disabled(index == 0)
                Text(verbatim: "\(index + 1)/\(count)").monospacedDigit()
                Button { select(index + 1) } label: {
                    Image(systemName: "chevron.forward").frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel(String(localized: "Next version", table: "MessageRevision", bundle: HanlinLocalization.bundle))
                .disabled(index + 1 >= count)
            }
            .buttonStyle(.plain)
            .font(.footnote)
        }
    }
}

public struct HanlinRevisionEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var text: String
    private let submit: (String) -> Void

    public init(text: String, submit: @escaping (String) -> Void) {
        _text = State(initialValue: text)
        self.submit = submit
    }

    public var body: some View {
        NavigationStack {
            TextEditor(text: $text)
                .padding()
                .navigationTitle(HanlinRevisionText.edit)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(String(localized: "Cancel", table: "MessageRevision", bundle: HanlinLocalization.bundle)) { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(String(localized: "Send", table: "MessageRevision", bundle: HanlinLocalization.bundle)) {
                            submit(text)
                            dismiss()
                        }
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
        }
    }
}

/// Original native menu labels and order, reusable by the user bubble and
/// attachment menus without a second host-specific SwiftUI implementation.
public struct HanlinMessageActionMenu: View {
    private let actions: [HanlinMessageAction]
    public init(actions: [HanlinMessageAction]) { self.actions = actions }
    public var body: some View {
        ForEach(actions) { action in
            Button(role: action.role, action: action.perform) {
                Label(action.title, systemImage: action.symbol)
            }
            .disabled(!action.isEnabled)
            .accessibilityIdentifier("hanlin-message-menu-" + action.id)
        }
    }
}
#endif
