#if canImport(UIKit)
import SwiftUI
import Testing
import UIKit
@testable import HanlinChatUI

/// The height is kept outside SwiftUI's sight on purpose: publishing it must not
/// cause the update that would hide a lost measurement.
@MainActor
@Suite("Composer height follows its width", .serialized)
struct NativeMultilineTextEditorHeightTests {
    private final class Box { var height: CGFloat = 36 }

    private func withEditor(_ text: String, width: CGFloat,
                            _ body: (UIViewController, Box) async throws -> Void) async throws {
        let box = Box()
        let draft = HanlinComposerDraft(text: text)
        let editor = NativeMultilineTextEditor(
            text: Binding(get: { draft.text }, set: { draft.text = $0 }),
            textHeight: Binding(get: { box.height }, set: { box.height = $0 }),
            minHeight: 36, maxHeight: 400,
            readCurrentTextState: { draft.snapshot })
        let host = UIHostingController(rootView: editor)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: width, height: 200))
        window.rootViewController = host
        window.isHidden = false
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }
        host.view.layoutIfNeeded()
        try await body(host, box)
    }

    private func resize(_ host: UIViewController, to width: CGFloat) {
        host.view.frame.size.width = width
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
    }

    private func settle(until done: () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(2))
        while !done(), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    @Test("A quotation present at opening is measured even when the first layout changes the width")
    func widthChangeBeforeTheHeightIsPublished() async throws {
        try await withEditor("בראשית א׳:ג׳\n\n> אור", width: 320) { host, box in
            // Same turn: the height still waiting belongs to the old width.
            resize(host, to: 280)
            try await settle { box.height > 60 }
            #expect(box.height > 60, "three lines, not one: \(box.height)")
        }
    }

    @Test("Text that wraps more after a later resize gets a higher box")
    func laterWidthChange() async throws {
        try await withEditor(String(repeating: "מילה ", count: 20), width: 390) { host, box in
            try await settle { box.height > 36 }
            try await Task.sleep(for: .milliseconds(100))
            let wide = box.height
            resize(host, to: 180)
            try await settle { box.height > wide + 10 }
            #expect(box.height > wide + 10, "wide \(wide), narrow \(box.height)")
        }
    }

    // MARK: Six-line limit, as the hosts use it

    /// The draft that was cut in Maayanot: its last word wraps to a fourth line in a narrow box.
    private static let verse = "בראשית א׳:ג׳\n\n> יֹּ֥אמֶר אֱלֹהִ֖ים יְהִ֣י א֑וֹר וַֽיְהִי־אֽוֹר:"

    private func makeTextView(_ text: String, textKit1: Bool = false) -> UITextView {
        let view = textKit1 ? UITextView(usingTextLayoutManager: false) : UITextView()
        view.font = .preferredFont(forTextStyle: .body)
        view.textContainerInset = UIEdgeInsets(top: 8, left: 4, bottom: 8, right: 4)
        view.textContainer.lineFragmentPadding = 0
        view.isScrollEnabled = false
        view.text = text
        return view
    }

    @Test("Lines that no longer fit in the box are still counted", arguments: [false, true])
    func countsLinesBelowTheBox(textKit1: Bool) {
        let view = makeTextView(Self.verse, textKit1: textKit1)
        let wide = view.sizeThatFits(CGSize(width: 240, height: CGFloat.greatestFiniteMagnitude)).height
        view.frame = CGRect(x: 0, y: 0, width: 180, height: wide)
        view.layoutIfNeeded()
        let fitting = view.sizeThatFits(CGSize(width: 180, height: CGFloat.greatestFiniteMagnitude)).height
        #expect(fitting > wide + 10, "the text must need one more line at 180 pt")
        let size = view.textContainer.size
        let tracks = view.textContainer.heightTracksTextView
        let lines = NativeMultilineTextEditor.visualLineLimit(for: view, fittingHeight: fitting)
        #expect(lines.complete)
        #expect(lines.count == 4)
        #expect(view.textContainer.size == size)
        #expect(view.textContainer.heightTracksTextView == tracks)
    }

    /// Expected height from a separate text view, and no line left out of the visible one.
    private func expectWhole(_ model: Model, in host: UIViewController, _ step: String) async throws {
        host.view.layoutIfNeeded()
        let view = try #require(textView(in: host.view))
        func expected() -> CGFloat {
            let width = view.bounds.width
            func height(_ text: String) -> CGFloat {
                makeTextView(text).sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
            }
            return max(height("א\nא"), height(model.draft.text))
        }
        try await settle { abs(model.height - expected()) <= 1 && abs(view.bounds.height - model.height) <= 1 }
        #expect(abs(model.height - expected()) <= 1, "\(step): height \(model.height), needed \(expected())")
        #expect(abs(view.bounds.height - model.height) <= 1, "\(step): box \(view.bounds.height)")
        #expect(!view.isScrollEnabled, "\(step): scrolls")
        #expect(NativeMultilineTextEditor.visualLineLimit(for: view).complete, "\(step): a line is not laid out")
    }

    private func textView(in view: UIView) -> MultilineInnerTextView? {
        (view as? MultilineInnerTextView) ?? view.subviews.lazy.compactMap { textView(in: $0) }.first
    }

    private func withComposer(width: CGFloat, _ body: (UIViewController, Model) async throws -> Void) async throws {
        let model = Model(text: Self.verse, width: width)
        let host = UIHostingController(rootView: ComposerHost(model: model))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 520, height: 700))
        window.rootViewController = host
        window.isHidden = false
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }
        host.view.layoutIfNeeded()
        try await body(host, model)
    }

    /// Widths of an iPhone sheet and of a side column on iPad.
    @Test("The composer shows the whole draft at opening",
          arguments: Array(stride(from: CGFloat(300), through: 500, by: 10)))
    func wholeDraftAtOpening(width: CGFloat) async throws {
        try await withComposer(width: width) { host, model in
            try await expectWhole(model, in: host, "opening")
        }
    }

    @Test("The composer follows a narrower and wider box and a shorter text", arguments: [CGFloat(320), 360, 390])
    func followsResizeAndDeletion(width: CGFloat) async throws {
        try await withComposer(width: 480) { host, model in
            try await expectWhole(model, in: host, "wide")
            withAnimation(.linear(duration: 0.15)) { model.width = width }
            try await expectWhole(model, in: host, "narrow")
            model.width = 480
            try await expectWhole(model, in: host, "wide again")
            model.width = width
            try await expectWhole(model, in: host, "narrow again")
            model.draft.text = "אור"
            try await expectWhole(model, in: host, "after deletion")
            model.draft.text = Self.verse
            try await expectWhole(model, in: host, "text back")
        }
    }
}

@MainActor @Observable
private final class Model {
    var height: CGFloat = 38
    var width: CGFloat
    let draft: HanlinComposerDraft
    init(text: String, width: CGFloat) {
        draft = HanlinComposerDraft(text: text)
        self.width = width
    }
}

/// The hosting composer with the frame, budget and measured input height that Maayanot gives it.
private struct ComposerHost: View {
    @Bindable var model: Model
    @State private var isExpanded = false
    @State private var page: String?
    @State private var inputHeight: CGFloat = 52

    var body: some View {
        GeometryReader { geometry in
            VStack {
                Spacer(minLength: 0)
                composer(availableHeight: geometry.size.height)
            }
        }
        .frame(width: model.width)
    }

    private func composer(availableHeight: CGFloat) -> some View {
        let budget = max(38, HanlinMorphGeometry.editorBudget(availableHeight: availableHeight, accessoryHeight: 0,
            inputHeight: inputHeight, editorHeight: model.height, toolbarHeight: 44, isExpanded: isExpanded))
        return HanlinMorphComposer(isExpanded: $isExpanded, activePage: $page, availableHeight: availableHeight,
            accessoryHeight: 0, inputHeight: inputHeight, title: { _ in "" }, subtitle: { _ in "" },
            backIdentifier: { _ in "back" }, onOpen: {}, onBackgroundTap: {}, onToolbarHeightChange: { _ in },
            home: { EmptyView() }, detail: { _ in EmptyView() }, input: {
                HStack(alignment: .bottom, spacing: 10) {
                    NativeMultilineTextEditor(
                        text: Binding(get: { model.draft.text }, set: { model.draft.text = $0 }),
                        textHeight: $model.height, maxHeight: budget, usesAutomaticLineLimits: true,
                        readCurrentTextState: { model.draft.snapshot })
                        .frame(height: min(model.height, budget))
                    Circle().frame(width: 31, height: 31)
                }
                .padding(10)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { inputHeight = $0 }
            })
            .padding(12)
    }
}
#endif
