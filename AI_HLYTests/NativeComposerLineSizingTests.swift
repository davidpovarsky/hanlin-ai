import Observation
import SwiftUI
import UIKit
import Testing
import HanlinPresentationKit
@testable import AI_Hanlin
@testable import HanlinChatUI

@MainActor
@Suite("Native composer automatic line sizing")
struct NativeComposerLineSizingTests {
    private func independentTextKit2Layout(_ manager: NSTextLayoutManager) throws -> (bottoms: [CGFloat], ranges: [Range<Int>], documentLength: Int) {
        let content = try #require(manager.textContentManager)
        let document = content.documentRange
        let length = content.offset(from: document.location, to: document.endLocation)
        var bottoms: [CGFloat] = []
        var ranges: [Range<Int>] = []
        var validRanges = true
        manager.enumerateTextLayoutFragments(from: nil, options: [.ensuresLayout, .ensuresExtraLineFragment]) { fragment in
            let start = content.offset(from: document.location, to: fragment.rangeInElement.location)
            let end = content.offset(from: document.location, to: fragment.rangeInElement.endLocation)
            guard start >= 0, end >= start, end <= length else { validRanges = false; return false }
            ranges.append(start..<end)
            for line in fragment.textLineFragments {
                bottoms.append(fragment.layoutFragmentFrame.minY + line.typographicBounds.maxY)
            }
            return true
        }
        #expect(validRanges)
        var cursor = 0
        for range in ranges {
            #expect(range.lowerBound == cursor)
            cursor = range.upperBound
        }
        #expect(cursor == length)
        return (bottoms, ranges, length)
    }

    @Test("Editing and focus loss preserve pasted text, selection and whitespace drafts")
    func editingKeepsDraftAndSelection() {
        var draft = ""
        var height: CGFloat = 0
        let editor = NativeMultilineTextEditor(
            text: Binding(get: { draft }, set: { draft = $0 }),
            textHeight: Binding(get: { height }, set: { height = $0 }),
            maxHeight: 1000,
            usesAutomaticLineLimits: true
        )
        let coordinator = NativeMultilineTextEditor.Coordinator(editor)
        let view = UITextView(frame: CGRect(x: 0, y: 0, width: 160, height: 100))
        view.font = .preferredFont(forTextStyle: .body)
        view.textColor = .label
        let pasted = String(repeating: "Pasted draft ", count: 40)
        view.text = pasted
        view.selectedRange = NSRange(location: 4, length: 3)
        coordinator.textViewDidChange(view)
        #expect(draft == pasted)
        #expect(view.selectedRange == NSRange(location: 4, length: 3))
        #expect(view.isScrollEnabled)

        draft = "   "
        view.text = draft
        coordinator.textViewDidEndEditing(view)
        #expect(view.text == "   ")
        #expect(draft == "   ")
    }

    @Test("A layout update cannot replace a native edit before its delegate publishes the binding",
          arguments: ["Model picker keeps this draft", "שלום 👋 טיוטה ארוכה", String(repeating: "Wrapped accessible draft text ", count: 35)])
    func layoutDuringNativeEditPreservesCharactersAndCursor(_ input: String) {
        var draft = ""
        let editor = NativeMultilineTextEditor(
            text: Binding(get: { draft }, set: { draft = $0 }),
            textHeight: .constant(0), maxHeight: 300, usesAutomaticLineLimits: true
        )
        let coordinator = NativeMultilineTextEditor.Coordinator(editor)
        let view = MultilineInnerTextView(frame: CGRect(x: 0, y: 0, width: 220, height: 100))
        view.font = .preferredFont(forTextStyle: .body)
        view.textColor = .label
        coordinator.textViewDidBeginEditing(view)
        // Keep the real UIKit mutation and delegate notification separate so a
        // representable layout update can occur at the observed vulnerable boundary.
        for character in input {
            view.insertText(String(character))
            let cursor = view.selectedRange
            let nativeText = view.text
            coordinator.synchronizeText(in: view)
            #expect(view.text == nativeText)
            #expect(view.selectedRange == cursor)
            coordinator.textViewDidChange(view)
            coordinator.synchronizeText(in: view)
        }
        #expect(view.text == input)
        #expect(draft == input)
        #expect(view.selectedRange == NSRange(location: (input as NSString).length, length: 0))
        draft = ""
        coordinator.synchronizeText(in: view)
        #expect(view.text.isEmpty)
    }

    @Test("Consecutive native edits survive coalesced SwiftUI layout updates",
          arguments: ["Run the local Python acceptance tool and report the result.",
                      "Draft preserved across switch", "שלום 👋🏽 טיוטה ארוכה"])
    func coalescedNativeEditsPreserveTextAndSelection(_ input: String) {
        var draft = ""
        let editor = NativeMultilineTextEditor(
            text: Binding(get: { draft }, set: { draft = $0 }),
            textHeight: .constant(0), maxHeight: 300, usesAutomaticLineLimits: true
        )
        let coordinator = NativeMultilineTextEditor.Coordinator(editor)
        let view = MultilineInnerTextView(frame: CGRect(x: 0, y: 0, width: 220, height: 100))
        view.font = .preferredFont(forTextStyle: .body)
        view.textColor = .label
        coordinator.textViewDidBeginEditing(view)

        for character in input {
            view.insertText(String(character))
            let nativeText = view.text
            let selection = view.selectedRange

            // The previous edit has published its binding, but SwiftUI can
            // coalesce that render until the next native edit is underway.
            coordinator.synchronizeText(in: view)
            #expect(view.text == nativeText)
            #expect(view.selectedRange == selection)
            coordinator.textViewDidChange(view)
            // Intentionally no immediate synchronizeText here: the next loop
            // exercises the production ordering missed by the earlier test.
        }

        #expect(view.text == input)
        #expect(draft == input)
        #expect(view.selectedRange == NSRange(location: (input as NSString).length, length: 0))
        coordinator.synchronizeText(in: view)
        #expect(view.text == input)
    }

    @Test("Retained render snapshots cannot replay over a newer native draft",
          arguments: ["PAIRED_CANCEL_12345678-1234-1234-1234-123456789ABC",
                      "PAIRED_OPEN_12345678-1234-1234-1234-123456789ABC",
                      "שלום 👋🏽 טיוטה\nשורה שנייה"])
    func retainedRenderSnapshotPreservesNativeDraftAndCursor(_ input: String) {
        let draft = HanlinComposerDraft()
        var renderedText = ""
        let editor = NativeMultilineTextEditor(
            text: Binding(get: { renderedText }, set: { draft.text = $0 }),
            textHeight: .constant(0), maxHeight: 300, usesAutomaticLineLimits: true,
            readCurrentTextState: { draft.snapshot }
        )
        let coordinator = NativeMultilineTextEditor.Coordinator(editor)
        let view = MultilineInnerTextView(frame: CGRect(x: 0, y: 0, width: 220, height: 100))
        view.font = .preferredFont(forTextStyle: .body)
        view.textColor = .label
        coordinator.textViewDidBeginEditing(view)

        for character in input {
            let precedingDraft = draft.text
            view.insertText(String(character))
            let nativeText = view.text
            let selection = view.selectedRange
            // A layout can arrive both before and after the real UIKit delegate.
            coordinator.synchronizeText(in: view)
            #expect(view.text == nativeText)
            #expect(view.selectedRange == selection)
            coordinator.textViewDidChange(view)
            #expect(draft.text == nativeText)

            // Exact observed boundary: the write has reached the owner, but the
            // retained render still reads the preceding value (initially empty).
            renderedText = precedingDraft
            coordinator.synchronizeText(in: view)
            #expect(view.text == nativeText)
            #expect(view.selectedRange == selection)
        }

        renderedText = draft.text
        coordinator.synchronizeText(in: view)
        #expect(view.text == input)
        #expect(draft.text == input)
        #expect(view.selectedRange == NSRange(location: (input as NSString).length, length: 0))
    }

    @Test("Synchronous draft observation cannot replay over the native edit being published")
    func synchronousDraftObservationPreservesNativeDraftAndCursor() {
        @MainActor
        final class ObservationWitness {
            var calls = 0
        }

        let draft = HanlinComposerDraft(text: "PRO")
        let parent = editor(for: draft)
        let coordinator = NativeMultilineTextEditor.Coordinator(parent)
        let view = MultilineInnerTextView(frame: CGRect(x: 0, y: 0, width: 220, height: 100))
        view.font = .preferredFont(forTextStyle: .body)
        view.textColor = .label
        view.text = draft.text
        view.selectedRange = NSRange(location: 3, length: 0)
        coordinator.textViewDidBeginEditing(view)
        let baseline = draft.snapshot
        let witness = ObservationWitness()

        // Observation calls onChange before the original snapshot stores its new
        // value. Reenter the actual reconciler at that synchronous boundary.
        let reconcileDuringPublication: @MainActor @Sendable () -> Void = {
            witness.calls += 1
            #expect(draft.snapshot == baseline)
            #expect(view.text == "PROM")
            #expect(view.selectedRange == NSRange(location: 4, length: 0))
            coordinator.synchronizeText(in: view)
            #expect(draft.snapshot == baseline)
            #expect(view.text == "PROM")
            #expect(view.selectedRange == NSRange(location: 4, length: 0))
        }
        withObservationTracking {
            _ = draft.snapshot
        } onChange: {
            // This notification comes directly from the MainActor draft setter;
            // an async hop would miss the pre-storage boundary under test.
            MainActor.assumeIsolated { reconcileDuringPublication() }
        }

        view.insertText("M")
        coordinator.textViewDidChange(view)
        #expect(witness.calls == 1)
        #expect(draft.snapshot.ownerID == baseline.ownerID)
        #expect(draft.snapshot.revision != baseline.revision)
        #expect(draft.text == "PROM")
        #expect(view.text == "PROM")
        #expect(view.selectedRange == NSRange(location: 4, length: 0))

        // Continue real native input after the observed publication. A character
        // discarded during reentry must not be hidden by a later model replay.
        for character in "PT" {
            view.insertText(String(character))
            coordinator.textViewDidChange(view)
        }
        coordinator.synchronizeText(in: view)
        #expect(witness.calls == 1)
        #expect(draft.text == "PROMPT")
        #expect(view.text == "PROMPT")
        #expect(view.selectedRange == NSRange(location: 6, length: 0))
    }

    @Test("Reentrant authoritative clear or owner change retains the next native edit",
          arguments: [false, true])
    func reentrantAuthorityDuringPublicationAdmitsNextNativeEdit(_ switchesOwner: Bool) {
        let first = HanlinComposerDraft()
        let second = HanlinComposerDraft(text: "NEXT")
        let baseline = first.snapshot
        var afterPublication: (@MainActor () -> Void)?
        var authorityCalls = 0
        let parent = NativeMultilineTextEditor(
            text: Binding(get: { first.text }, set: {
                first.text = $0
                afterPublication?()
            }),
            textHeight: .constant(0), maxHeight: 300,
            readCurrentTextState: { first.snapshot }
        )
        let coordinator = NativeMultilineTextEditor.Coordinator(parent)
        let view = MultilineInnerTextView(frame: CGRect(x: 0, y: 0, width: 220, height: 100))
        view.font = .preferredFont(forTextStyle: .body)
        view.textColor = .label
        view.text = ""
        coordinator.textViewDidBeginEditing(view)

        afterPublication = {
            afterPublication = nil
            authorityCalls += 1
            #expect(first.text == "PROM")
            #expect(view.text == "PROM")
            if switchesOwner {
                coordinator.rebind(to: self.editor(for: second), in: view)
            } else {
                // The text equals the pre-publication empty baseline, but this
                // is a genuine new revision that must reconcile immediately.
                first.text = ""
                #expect(first.snapshot.ownerID == baseline.ownerID)
                #expect(first.snapshot.revision != baseline.revision)
                coordinator.synchronizeText(in: view)
            }
        }

        view.insertText("PROM")
        coordinator.textViewDidChange(view)
        let current = switchesOwner ? second : first
        let authoritativeText = switchesOwner ? "NEXT" : ""
        #expect(authorityCalls == 1)
        #expect(current.text == authoritativeText)
        #expect(view.text == authoritativeText)
        #expect(view.selectedRange == NSRange(location: authoritativeText.utf16.count, length: 0))

        // An outer publication must not overwrite the inner reconciliation's
        // acknowledgement and then reject the next genuine native character.
        view.insertText("X")
        coordinator.textViewDidChange(view)
        coordinator.synchronizeText(in: view)
        #expect(authorityCalls == 1)
        #expect(current.text == authoritativeText + "X")
        #expect(view.text == authoritativeText + "X")
        #expect(view.selectedRange == NSRange(location: authoritativeText.utf16.count + 1, length: 0))
        if switchesOwner { #expect(first.text == "PROM") }
    }

    @Test("A legacy same-value clear during publication remains authoritative")
    func legacySameValueClearDuringPublicationAdmitsNextNativeEdit() {
        var draft = ""
        var afterPublication: (@MainActor () -> Void)?
        var authorityCalls = 0
        let parent = NativeMultilineTextEditor(
            text: Binding(get: { draft }, set: {
                draft = $0
                afterPublication?()
            }),
            textHeight: .constant(0), maxHeight: 300
        )
        let coordinator = NativeMultilineTextEditor.Coordinator(parent)
        let view = MultilineInnerTextView(frame: CGRect(x: 0, y: 0, width: 220, height: 100))
        view.font = .preferredFont(forTextStyle: .body)
        view.textColor = .label
        view.text = ""
        coordinator.textViewDidBeginEditing(view)

        afterPublication = {
            afterPublication = nil
            authorityCalls += 1
            #expect(draft == "PROM")
            #expect(view.text == "PROM")
            // There is no TextState/revision on this original legacy Binding.
            // The same empty text cannot identify a stale pre-storage snapshot.
            draft = ""
            coordinator.synchronizeText(in: view)
        }

        view.insertText("PROM")
        coordinator.textViewDidChange(view)
        #expect(authorityCalls == 1)
        #expect(draft.isEmpty)
        #expect(view.text.isEmpty)
        #expect(view.selectedRange == NSRange(location: 0, length: 0))

        view.insertText("X")
        coordinator.textViewDidChange(view)
        coordinator.synchronizeText(in: view)
        #expect(authorityCalls == 1)
        #expect(draft == "X")
        #expect(view.text == "X")
        #expect(view.selectedRange == NSRange(location: 1, length: 0))
    }

    @Test("A genuine clear before render acknowledgement and another draft are authoritative")
    func liveOwnerClearAndReplacementBeforeRenderAcknowledgement() {
        let draft = HanlinComposerDraft()
        var renderedText = ""
        let editor = NativeMultilineTextEditor(
            text: Binding(get: { renderedText }, set: { draft.text = $0 }),
            textHeight: .constant(0), placeholderText: "Message", maxHeight: 300,
            readCurrentTextState: { draft.snapshot }
        )
        let coordinator = NativeMultilineTextEditor.Coordinator(editor)
        let view = MultilineInnerTextView(frame: CGRect(x: 0, y: 0, width: 220, height: 100))
        view.font = .preferredFont(forTextStyle: .body)
        view.textColor = .label
        coordinator.textViewDidBeginEditing(view)
        view.insertText("P")
        coordinator.textViewDidChange(view)
        #expect(draft.text == "P")
        #expect(renderedText.isEmpty)

        // Unlike the stale render's identical empty value, this is an actual
        // write to the current owner. No acknowledgement or timeout is needed.
        draft.text = ""
        coordinator.synchronizeText(in: view)
        #expect(view.text.isEmpty)
        #expect(view.selectedRange == NSRange(location: 0, length: 0))

        draft.text = "שיחה אחרת 👋"
        coordinator.synchronizeText(in: view)
        #expect(view.text == draft.text)
        view.selectedRange = NSRange(location: (draft.text as NSString).length, length: 0)
        renderedText = draft.text
        draft.text = "אב"
        coordinator.synchronizeText(in: view)
        #expect(view.text == "אב")
        #expect(view.selectedRange == NSRange(location: 2, length: 0))

        draft.text = "   "
        coordinator.textViewDidEndEditing(view)
        coordinator.synchronizeText(in: view)
        #expect(view.text == "   ")
        #expect(draft.text == "   ")
    }

    private func withFocusedNativeEditor(
        _ body: (MultilineInnerTextView) throws -> Void
    ) throws {
        let scene = try #require(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive })
        let previousKeyWindow = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        let root = UIViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()
        root.loadViewIfNeeded()
        let view = MultilineInnerTextView(frame: CGRect(x: 0, y: 0, width: 220, height: 100))
        view.font = .preferredFont(forTextStyle: .body)
        view.textColor = .label
        root.view.addSubview(view)
        root.view.layoutIfNeeded()
        view.layoutIfNeeded()
        defer {
            view.resignFirstResponder()
            window.isHidden = true
            window.rootViewController = nil
            previousKeyWindow?.makeKey()
        }
        try #require(window.isKeyWindow && !window.isHidden)
        try #require(view.window === window)
        try #require(scene.activationState == .foregroundActive)
        try #require(view.becomeFirstResponder())
        try #require(view.isFirstResponder)
        try body(view)
    }

    private func editor(for draft: HanlinComposerDraft,
                        onFocusChange: ((Bool) -> Void)? = nil,
                        selectionRequest: NativeMultilineTextEditor.SelectionRequest? = nil) -> NativeMultilineTextEditor {
        NativeMultilineTextEditor(
            text: Binding(get: { draft.text }, set: { draft.text = $0 }),
            textHeight: .constant(0), placeholderText: "Message", maxHeight: 300,
            onFocusChange: onFocusChange,
            readCurrentTextState: { draft.snapshot },
            selectionRequest: selectionRequest
        )
    }


    @Test("A caret-only request preserves the unfocused native editor")
    func selectionRequestDefaultsToCaretOnly() throws {
        let prefix = "Prefix שלום 🌍 "
        let draft = HanlinComposerDraft(text: prefix + " suffix")
        let request = NativeMultilineTextEditor.SelectionRequest(
            text: draft.text, range: NSRange(location: (prefix as NSString).length, length: 0),
            ownerID: draft.snapshot.ownerID)
        #expect(!request.requestsFocus)
        var focus: [Bool] = []
        let coordinator = NativeMultilineTextEditor.Coordinator(editor(
            for: draft, onFocusChange: { focus.append($0) }, selectionRequest: request))
        try withFocusedNativeEditor { view in
            view.text = draft.text
            view.delegate = coordinator
            defer { view.delegate = nil }
            try #require(view.resignFirstResponder())
            try #require(!view.isFirstResponder && !coordinator.isEditing)
            focus.removeAll()
            view.selectedRange = NSRange(location: (draft.text as NSString).length, length: 0)
            let unchanged = draft.snapshot

            coordinator.applySelectionRequest(in: view)

            #expect(view.selectedRange == request.range)
            #expect(!view.isFirstResponder && !coordinator.isEditing)
            #expect(focus.isEmpty)
            #expect(draft.snapshot == unchanged)
        }
    }

    @Test("An explicit focus request restores the UTF-16 caret once and real native typing")
    func explicitSelectionFocusIsOneShotAndPreservesInsertionPoint() throws {
        let prefix = "Prefix שלום 🌍 "
        let suffix = " suffix"
        let draft = HanlinComposerDraft(text: prefix + suffix)
        let range = NSRange(location: (prefix as NSString).length, length: 0)
        let request = NativeMultilineTextEditor.SelectionRequest(
            text: draft.text, range: range, ownerID: draft.snapshot.ownerID, requestsFocus: true)
        var focus: [Bool] = []
        let coordinator = NativeMultilineTextEditor.Coordinator(editor(
            for: draft, onFocusChange: { focus.append($0) }, selectionRequest: request))
        try withFocusedNativeEditor { view in
            view.text = draft.text
            view.delegate = coordinator
            defer { view.delegate = nil }
            try #require(view.resignFirstResponder())
            try #require(!view.isFirstResponder)
            focus.removeAll()
            let end = NSRange(location: (draft.text as NSString).length, length: 0)
            view.selectedRange = end
            let unchanged = draft.snapshot

            coordinator.applySelectionRequest(in: view)

            try #require(view.isFirstResponder && coordinator.isEditing)
            #expect(view.selectedRange == range)
            #expect(focus == [true])
            #expect(draft.snapshot == unchanged)

            // Keep the same owner and exact text so this proves consumption of
            // this request ID, rather than rejection of a later text mismatch.
            try #require(view.resignFirstResponder())
            view.selectedRange = end
            coordinator.applySelectionRequest(in: view)
            #expect(!view.isFirstResponder && !coordinator.isEditing)
            #expect(view.selectedRange == end)
            #expect(focus == [true, false])
            #expect(draft.snapshot == unchanged)

            let next = NativeMultilineTextEditor.SelectionRequest(
                text: draft.text, range: range, ownerID: draft.snapshot.ownerID, requestsFocus: true)
            coordinator.rebind(to: editor(for: draft, onFocusChange: { focus.append($0) },
                                         selectionRequest: next), in: view)
            coordinator.applySelectionRequest(in: view)
            try #require(view.isFirstResponder && coordinator.isEditing)
            try #require(view.selectedRange == range)
            #expect(focus == [true, false, true])
            view.insertText("כאן")
            #expect(view.text == prefix + "כאן" + suffix)
            #expect(draft.text == prefix + "כאן" + suffix)
            #expect(draft.snapshot.revision != unchanged.revision)
            #expect(view.selectedRange == NSRange(location: range.location + ("כאן" as NSString).length,
                                                  length: 0))
        }
    }

    @Test("A stale owner cannot focus or move another draft's identical native text")
    func selectionFocusRejectsStaleOwner() throws {
        let a = HanlinComposerDraft(text: "Same שלום 🌍")
        let b = HanlinComposerDraft(text: a.text)
        let request = NativeMultilineTextEditor.SelectionRequest(
            text: a.text, range: NSRange(location: 0, length: 0),
            ownerID: a.snapshot.ownerID, requestsFocus: true)
        var focus: [Bool] = []
        let coordinator = NativeMultilineTextEditor.Coordinator(editor(
            for: b, onFocusChange: { focus.append($0) }, selectionRequest: request))
        try withFocusedNativeEditor { view in
            view.text = b.text
            view.delegate = coordinator
            defer { view.delegate = nil }
            try #require(view.resignFirstResponder())
            focus.removeAll()
            let selection = NSRange(location: (b.text as NSString).length, length: 0)
            view.selectedRange = selection
            let unchangedA = a.snapshot
            let unchangedB = b.snapshot
            try #require(unchangedA.ownerID != unchangedB.ownerID)

            coordinator.applySelectionRequest(in: view)

            #expect(!view.isFirstResponder && !coordinator.isEditing)
            #expect(view.selectedRange == selection)
            #expect(focus.isEmpty)
            #expect(a.snapshot == unchangedA)
            #expect(b.snapshot == unchangedB)
        }
    }

    @Test("Focus requires the exact bytes of both native text and the current owner",
          arguments: [false, true])
    func selectionFocusRejectsCanonicalEquivalentByteMismatch(_ nativeMatchesRequest: Bool) throws {
        let composed = "\u{e9} שלום"
        let decomposed = "e\u{301} שלום"
        try #require(composed == decomposed)
        try #require(!composed.utf8.elementsEqual(decomposed.utf8))
        let draft = HanlinComposerDraft(text: decomposed)
        let request = NativeMultilineTextEditor.SelectionRequest(
            text: composed, range: NSRange(location: 0, length: 0),
            ownerID: draft.snapshot.ownerID, requestsFocus: true)
        var focus: [Bool] = []
        let coordinator = NativeMultilineTextEditor.Coordinator(editor(
            for: draft, onFocusChange: { focus.append($0) }, selectionRequest: request))
        try withFocusedNativeEditor { view in
            // The second argument models a pending native value that matches
            // the request while the actual owner has different UTF-8 bytes.
            let native = nativeMatchesRequest ? composed : decomposed
            view.text = native
            view.delegate = coordinator
            defer { view.delegate = nil }
            try #require(view.resignFirstResponder())
            focus.removeAll()
            let selection = NSRange(location: (native as NSString).length, length: 0)
            view.selectedRange = selection
            let unchanged = draft.snapshot

            coordinator.applySelectionRequest(in: view)

            #expect(!view.isFirstResponder && !coordinator.isEditing)
            #expect(view.selectedRange == selection)
            #expect(view.text.utf8.elementsEqual(native.utf8))
            #expect(focus.isEmpty)
            #expect(draft.snapshot == unchanged)
        }
    }

    private enum IneligibleSelectionFocus: CaseIterable, Sendable {
        case interactionDisabled
        case readOnly
        case detached
    }

    @Test("Disabled, read-only and detached native editors refuse focus requests",
          arguments: IneligibleSelectionFocus.allCases)
    private func selectionFocusRejectsIneligibleNativeView(_ reason: IneligibleSelectionFocus) throws {
        let draft = HanlinComposerDraft(text: "Retained שלום 🌍")
        let request = NativeMultilineTextEditor.SelectionRequest(
            text: draft.text, range: NSRange(location: 0, length: 0),
            ownerID: draft.snapshot.ownerID, requestsFocus: true)
        var focus: [Bool] = []
        let coordinator = NativeMultilineTextEditor.Coordinator(editor(
            for: draft, onFocusChange: { focus.append($0) }, selectionRequest: request))
        try withFocusedNativeEditor { view in
            view.text = draft.text
            view.delegate = coordinator
            defer { view.delegate = nil }
            try #require(view.resignFirstResponder())
            try #require(!view.isFirstResponder)
            focus.removeAll()
            switch reason {
            case .interactionDisabled:
                view.isUserInteractionEnabled = false
                try #require(view.window?.isKeyWindow == true && !view.isUserInteractionEnabled)
            case .readOnly:
                view.isEditable = false
                try #require(view.window?.isKeyWindow == true && !view.isEditable)
            case .detached:
                NativeMultilineTextEditor.dismantleUIView(view, coordinator: coordinator)
                view.removeFromSuperview()
                try #require(view.window == nil)
            }
            let selection = NSRange(location: (draft.text as NSString).length, length: 0)
            view.selectedRange = selection
            let unchanged = draft.snapshot

            coordinator.applySelectionRequest(in: view)

            #expect(!view.isFirstResponder && !coordinator.isEditing)
            #expect(view.selectedRange == selection)
            #expect(focus.isEmpty)
            #expect(draft.snapshot == unchanged)
        }
    }

    @Test("A synchronous focus callback cannot apply a superseded owner's request")
    func selectionFocusRevalidatesAfterSynchronousOwnerChange() throws {
        let a = HanlinComposerDraft(text: "Same שלום 🌍")
        let b = HanlinComposerDraft(text: a.text)
        let requestA = NativeMultilineTextEditor.SelectionRequest(
            text: a.text, range: NSRange(location: 0, length: 0),
            ownerID: a.snapshot.ownerID, requestsFocus: true)
        let requestB = NativeMultilineTextEditor.SelectionRequest(
            text: b.text, range: NSRange(location: 5, length: 0),
            ownerID: b.snapshot.ownerID, requestsFocus: true)
        let replacement = editor(for: b, selectionRequest: requestB)
        weak var activeCoordinator: NativeMultilineTextEditor.Coordinator?
        weak var activeView: UITextView?
        var focus: [Bool] = []
        var selectionAtOwnerChange: NSRange?
        let coordinator = NativeMultilineTextEditor.Coordinator(editor(
            for: a, onFocusChange: { focused in
                focus.append(focused)
                guard focused, let current = activeCoordinator, let native = activeView else { return }
                current.rebind(to: replacement, in: native)
                selectionAtOwnerChange = native.selectedRange
                // Exercise the real synchronous reentry while the first request
                // is still being applied; it must not consume the new request.
                current.applySelectionRequest(in: native)
            }, selectionRequest: requestA))
        activeCoordinator = coordinator
        try withFocusedNativeEditor { view in
            activeView = view
            view.text = a.text
            view.delegate = coordinator
            defer { view.delegate = nil }
            try #require(view.resignFirstResponder())
            focus.removeAll()
            view.selectedRange = NSRange(location: (a.text as NSString).length, length: 0)
            let unchangedA = a.snapshot
            let unchangedB = b.snapshot

            coordinator.applySelectionRequest(in: view)

            try #require(view.isFirstResponder && coordinator.isEditing)
            let duringCallback = try #require(selectionAtOwnerChange)
            try #require(duringCallback != requestA.range && duringCallback != requestB.range)
            #expect(view.selectedRange == duringCallback)
            #expect(focus == [true])
            #expect(a.snapshot == unchangedA)
            #expect(b.snapshot == unchangedB)

            coordinator.applySelectionRequest(in: view)
            #expect(view.selectedRange == requestB.range)
            #expect(view.isFirstResponder)
            #expect(a.snapshot == unchangedA)
            #expect(b.snapshot == unchangedB)
        }
    }

    @Test("An empty real draft can regain focus from its authentic native placeholder")
    func selectionFocusAcceptsEmptyDraftPlaceholder() throws {
        let draft = HanlinComposerDraft()
        let request = NativeMultilineTextEditor.SelectionRequest(
            text: "", range: NSRange(location: 0, length: 0),
            ownerID: draft.snapshot.ownerID, requestsFocus: true)
        var focus: [Bool] = []
        let coordinator = NativeMultilineTextEditor.Coordinator(editor(
            for: draft, onFocusChange: { focus.append($0) }, selectionRequest: request))
        try withFocusedNativeEditor { view in
            view.text = ""
            view.delegate = coordinator
            defer { view.delegate = nil }
            // The actual end-editing callback installs the production placeholder.
            try #require(view.resignFirstResponder())
            try #require(!view.isFirstResponder && !coordinator.isEditing)
            try #require(view.text == "Message" && view.textColor == .placeholderText)
            focus.removeAll()
            let unchanged = draft.snapshot

            coordinator.applySelectionRequest(in: view)

            try #require(view.isFirstResponder && coordinator.isEditing)
            #expect(view.text.isEmpty && view.textColor == .label)
            #expect(view.selectedRange == NSRange(location: 0, length: 0))
            #expect(focus == [true])
            #expect(draft.snapshot == unchanged)
            view.insertText("א")
            #expect(view.text == "א")
            #expect(draft.text == "א")
        }
    }

    @Test("Equal-string A-to-B rebinding commits pending native input only to A")
    func equalStringOwnerSwitchKeepsPendingInputAndLateDelegateScoped() throws {
        let a = HanlinComposerDraft(text: "Same")
        let b = HanlinComposerDraft(text: "Same")
        var focusA: [Bool] = []
        var focusB: [Bool] = []
        let editorA = editor(for: a, onFocusChange: { focusA.append($0) })
        let editorB = editor(for: b, onFocusChange: { focusB.append($0) })
        let coordinator = NativeMultilineTextEditor.Coordinator(editorA)
        try withFocusedNativeEditor { view in
            view.text = a.text
            view.selectedRange = NSRange(location: 4, length: 0)
            coordinator.textViewDidBeginEditing(view)
            // The original native mutation has happened; its delegate has not.
            view.insertText(" A")
            #expect(view.text == "Same A")
            #expect(a.text == "Same")
            let untouchedB = b.snapshot
            view.delegate = coordinator
            coordinator.rebind(to: editorB, in: view)
            #expect(a.text == "Same A")
            #expect(b.snapshot == untouchedB)
            #expect(view.text == "Same")
            #expect(view.selectedRange == NSRange(location: 4, length: 0))
            #expect(view.isFirstResponder && coordinator.isEditing)
            let committedA = a.snapshot
            // A queued UITextViewDelegate callback carries the same native view,
            // not a captured old string. It must not write a new B revision.
            coordinator.textViewDidChange(view)
            #expect(a.snapshot == committedA)
            #expect(b.snapshot == untouchedB)
            #expect(focusA == [true])
            #expect(focusB.isEmpty)
            view.delegate = nil
            view.insertText(" ב")
            coordinator.textViewDidChange(view)
            #expect(b.text == "Same ב")
            #expect(a.snapshot == committedA)
            coordinator.rebind(to: editorA, in: view)
            #expect(view.text == "Same A")
            #expect(view.isFirstResponder && coordinator.isEditing)
        }
    }

    @Test("Canonically equivalent drafts preserve exact native bytes and UTF-16 selection")
    func canonicalEquivalentOwnerAndNativeReplacementsPreserveExactText() throws {
        let composed = "\u{e9}"
        let decomposed = "e\u{301}"
        #expect(composed == decomposed)
        #expect(!composed.utf8.elementsEqual(decomposed.utf8))
        let a = HanlinComposerDraft(text: decomposed)
        let b = HanlinComposerDraft(text: composed)
        let coordinator = NativeMultilineTextEditor.Coordinator(editor(for: a))
        try withFocusedNativeEditor { view in
            view.text = decomposed
            view.selectedRange = NSRange(location: 2, length: 0)
            coordinator.textViewDidBeginEditing(view)
            let unchangedA = a.snapshot
            let untouchedB = b.snapshot
            coordinator.rebind(to: editor(for: b), in: view)
            #expect(view.text.utf8.elementsEqual(composed.utf8))
            #expect(view.selectedRange == NSRange(location: 1, length: 0))
            #expect(a.snapshot == unchangedA)
            #expect(b.snapshot == untouchedB)
            coordinator.textViewDidChange(view)
            #expect(b.snapshot == untouchedB)

            // This is a real native replacement with a canonically equivalent
            // value whose bytes and UTF-16 length differ.
            view.selectedRange = NSRange(location: 0, length: 1)
            view.insertText(decomposed)
            #expect(view.text.utf8.elementsEqual(decomposed.utf8))
            #expect(view.selectedRange == NSRange(location: 2, length: 0))
            coordinator.textViewDidChange(view)
            #expect(b.text.utf8.elementsEqual(decomposed.utf8))
            #expect(b.snapshot.revision != untouchedB.revision)
            coordinator.synchronizeText(in: view)
            #expect(view.text.utf8.elementsEqual(decomposed.utf8))
            #expect(view.selectedRange == NSRange(location: 2, length: 0))

            b.text = composed
            coordinator.synchronizeText(in: view)
            #expect(view.text.utf8.elementsEqual(composed.utf8))
            #expect(view.selectedRange == NSRange(location: 1, length: 0))
            #expect(a.snapshot == unchangedA)
            #expect(view.isFirstResponder && coordinator.isEditing)
        }
    }

    @Test("An explicit same-value clear defeats an older native mutation before its delegate",
          arguments: [false, true])
    func sameValueClearPrecedesLateNativeDelegate(_ switchOwner: Bool) throws {
        let a = HanlinComposerDraft()
        let b = HanlinComposerDraft()
        let coordinator = NativeMultilineTextEditor.Coordinator(editor(for: a))
        try withFocusedNativeEditor { view in
            view.text = ""
            coordinator.textViewDidBeginEditing(view)
            view.insertText("P")
            #expect(view.text == "P")
            #expect(a.text.isEmpty)
            let initialRevision = a.snapshot.revision
            // This real owner write is distinct from an unchanged empty render.
            a.text = ""
            let clearedA = a.snapshot
            let untouchedB = b.snapshot
            #expect(clearedA.revision != initialRevision)
            if switchOwner {
                coordinator.rebind(to: editor(for: b), in: view)
            }
            coordinator.textViewDidChange(view)
            #expect(view.text.isEmpty)
            #expect(view.selectedRange == NSRange(location: 0, length: 0))
            #expect(a.snapshot == clearedA)
            #expect(b.snapshot == untouchedB)
            #expect(view.isFirstResponder && coordinator.isEditing)
            coordinator.textViewDidChange(view)
            #expect(a.snapshot == clearedA)
            #expect(b.snapshot == untouchedB)
        }
    }

    @Test("Real marked text finishes in its original owner without crossing into another draft",
          arguments: [false, true])
    func markedTextOwnerSwitchPreservesCompositionAndAuthoritativeClear(_ clearOriginal: Bool) throws {
        let a = HanlinComposerDraft(text: "A ")
        let b = HanlinComposerDraft(text: "B")
        let coordinator = NativeMultilineTextEditor.Coordinator(editor(for: a))
        try withFocusedNativeEditor { view in
            view.text = a.text
            view.selectedRange = NSRange(location: 2, length: 0)
            coordinator.textViewDidBeginEditing(view)
            view.setMarkedText("אב", selectedRange: NSRange(location: 2, length: 0))
            try #require(view.markedTextRange != nil)
            #expect(view.text == "A אב")
            coordinator.textViewDidChange(view)
            #expect(a.text == "A ")
            if clearOriginal { a.text = "" }
            let originalBeforeSwitch = a.snapshot
            let untouchedB = b.snapshot
            // Install the real delegate for any synchronous unmark notification.
            view.delegate = coordinator
            coordinator.rebind(to: editor(for: b), in: view)
            #expect(view.markedTextRange == nil)
            #expect(a.text == (clearOriginal ? "" : "A אב"))
            if clearOriginal { #expect(a.snapshot == originalBeforeSwitch) }
            #expect(b.snapshot == untouchedB)
            #expect(view.text == "B")
            #expect(view.isFirstResponder && coordinator.isEditing)
            let finishedA = a.snapshot
            coordinator.textViewDidChange(view)
            #expect(a.snapshot == finishedA)
            #expect(b.snapshot == untouchedB)
        }
    }

    @Test("Sending clears an editing UIKit draft and restored text keeps a valid cursor")
    func programmaticDraftUpdatesWhileEditing() {
        var draft = "Sent message"
        let editor = NativeMultilineTextEditor(
            text: Binding(get: { draft }, set: { draft = $0 }),
            textHeight: .constant(0), placeholderText: "Message", maxHeight: 1000
        )
        let coordinator = NativeMultilineTextEditor.Coordinator(editor)
        let view = UITextView()
        view.textColor = .label
        view.text = draft
        view.selectedRange = NSRange(location: 4, length: 3)
        coordinator.textViewDidBeginEditing(view)
        coordinator.synchronizeText(in: view)
        #expect(view.selectedRange == NSRange(location: 4, length: 3))

        draft = ""
        coordinator.synchronizeText(in: view)
        #expect(view.text == "")
        #expect(view.textColor == .label)
        #expect(view.selectedRange == NSRange(location: 0, length: 0))

        draft = "שלום 👋"
        coordinator.synchronizeText(in: view)
        #expect(view.text == draft)
        view.selectedRange = NSRange(location: (draft as NSString).length, length: 0)
        draft = "אב"
        coordinator.synchronizeText(in: view)
        #expect(view.text == draft)
        #expect(view.selectedRange == NSRange(location: 2, length: 0))

        draft = ""
        coordinator.textViewDidEndEditing(view)
        coordinator.synchronizeText(in: view)
        #expect(view.text == "Message")
        #expect(draft.isEmpty)
    }

    @Test("Wrapped text grows through six lines and scrolls at seven, including RTL")
    func wrappedLinesAndScrolling() {
        let editor = NativeMultilineTextEditor(text: .constant(""), textHeight: .constant(0), maxHeight: 1000, usesAutomaticLineLimits: true)
        for sample in ["word ", "שלום "] {
            let view = MultilineInnerTextView(frame: CGRect(x: 0, y: 0, width: 160, height: 100))
            view.font = .preferredFont(forTextStyle: .body)
            view.textContainerInset = UIEdgeInsets(top: 8, left: 4, bottom: 8, right: 4)
            view.textContainer.lineFragmentPadding = 0
            view.isScrollEnabled = false
            // Enumerating glyphs opts this test view into its TextKit 1 layout
            // manager; establish that manager before configuring its container.
            let layoutManager = view.layoutManager
            view.layoutIfNeeded()
            // Count the full laid-out text, not only glyphs fitting in the
            // 100-point view. Keep the content width equal to the real editor's
            // bounds minus its horizontal text-container insets.
            view.textContainer.widthTracksTextView = false
            view.textContainer.heightTracksTextView = false
            let contentWidth = view.bounds.width - view.textContainerInset.left - view.textContainerInset.right
            if sample != "word " { view.semanticContentAttribute = .forceRightToLeft }
            view.text = "a"
            let minimum = NativeMultilineTextEditor.automaticHeightBounds(for: view, isEmpty: false, availableHeight: 1000).min
            #expect(editor.measuredHeight(for: view, isEmpty: false) >= minimum)
            var sixLineHeight: CGFloat?
            var sixTrace: NativeMultilineTextEditor.MeasurementTrace?
            var constrainedTrace: NativeMultilineTextEditor.MeasurementTrace?
            for target in [6, 7] {
                var found = false
                for count in 1...500 {
                    view.text = String(repeating: sample, count: count)
                    view.textContainer.size = CGSize(width: contentWidth, height: 10_000)
                    layoutManager.ensureLayout(for: view.textContainer)
                    var lines = 0
                    let range = layoutManager.glyphRange(for: view.textContainer)
                    layoutManager.enumerateLineFragments(forGlyphRange: range) { _, _, _, _, _ in lines += 1 }
                    if lines == target {
                        #expect(range.location == 0 && range.length == layoutManager.numberOfGlyphs)
                        var currentTrace: NativeMultilineTextEditor.MeasurementTrace?
                        let height = editor.measuredHeight(for: view, isEmpty: false) { currentTrace = $0 }
                        let signedDeltaText = sixLineHeight.map { String(describing: height - $0) } ?? "n/a"
                        print("COMPOSER_LAYOUT script=\(sample) target=\(target) trace=\(String(describing: currentTrace)) signedDelta=\(signedDeltaText)")
                        #expect(view.isScrollEnabled == (target == 7))
                        if target == 6 {
                            #expect(height > minimum)
                            sixLineHeight = height
                            sixTrace = currentTrace
                            let constrained = NativeMultilineTextEditor(text: .constant(""), textHeight: .constant(0), maxHeight: height / 2, usesAutomaticLineLimits: true)
                            let constrainedHeight = constrained.measuredHeight(for: view, isEmpty: false) { constrainedTrace = $0 }
                            #expect(constrainedHeight == height / 2)
                            #expect(view.isScrollEnabled)
                            view.isScrollEnabled = false
                        } else if let sixLineHeight {
                            #expect(abs(height - sixLineHeight) <= 2,
                                "script=\(sample) six=\(String(describing: sixTrace)) constrained=\(String(describing: constrainedTrace)) seven=\(String(describing: currentTrace)) signedDelta=\(height - sixLineHeight)")
                        }
                        found = true
                        break
                    }
                }
                #expect(found)
            }
        }
    }

    @Test("TextKit 2 retains its layout manager while wrapped six and seven lines are measured")
    func textKit2WrappedLinesKeepNativeLayout() throws {
        let editor = NativeMultilineTextEditor(text: .constant(""), textHeight: .constant(0), maxHeight: 1000, usesAutomaticLineLimits: true)
        for sample in ["word ", "שלום "] {
            let view = UITextView(usingTextLayoutManager: true)
            view.frame = CGRect(x: 0, y: 0, width: 160, height: 100)
            view.font = .preferredFont(forTextStyle: .body)
            view.textContainerInset = UIEdgeInsets(top: 8, left: 4, bottom: 8, right: 4)
            view.textContainer.lineFragmentPadding = 0
            view.isScrollEnabled = false
            view.layoutIfNeeded()
            view.textContainer.widthTracksTextView = false
            view.textContainer.heightTracksTextView = false
            let manager = try #require(view.textLayoutManager)
            for target in [6, 7] {
                var found = false
                for count in 1...500 {
                    view.text = String(repeating: sample, count: count)
                    view.textContainer.size = CGSize(width: 152, height: 10_000)
                    let lines = try independentTextKit2Layout(manager)
                    if lines.bottoms.count == target {
                        #expect(lines.bottoms[5] > 0)
                        let height = editor.measuredHeight(for: view, isEmpty: false)
                        #expect(view.isScrollEnabled == (target == 7))
                        if target == 7 {
                            let expected = ceil(lines.bottoms[5] + view.textContainerInset.top + view.textContainerInset.bottom)
                            #expect(height == expected)
                        }
                        #expect(view.textLayoutManager === manager)
                        found = true
                        break
                    }
                }
                #expect(found)
            }
        }
    }

    @Test("TextKit 2 paragraph and trailing empty line coverage rejects an omitted fragment")
    func textKit2ParagraphCoverageAndConservativeFallback() throws {
        let view = UITextView(usingTextLayoutManager: true)
        view.frame = CGRect(x: 0, y: 0, width: 160, height: 100)
        view.font = .preferredFont(forTextStyle: .body)
        view.isScrollEnabled = false
        view.layoutIfNeeded()
        view.textContainer.widthTracksTextView = false
        view.textContainer.heightTracksTextView = false
        view.textContainer.size = CGSize(width: 152, height: 10_000)
        view.text = "one\ntwo\nthree\n"
        let manager = try #require(view.textLayoutManager)
        let native = try independentTextKit2Layout(manager)
        #expect(native.bottoms.count == 4)
        #expect(native.ranges.count >= 2)
        #expect(NativeMultilineTextEditor.hasContiguousCoverage(native.ranges, documentLength: native.documentLength))
        let actual = NativeMultilineTextEditor.visualLineLimit(for: view)
        #expect(actual.complete)
        #expect(actual.count == native.bottoms.count)
        let omitted = Array(native.ranges.dropFirst())
        let complete = NativeMultilineTextEditor.hasContiguousCoverage(omitted, documentLength: native.documentLength)
        #expect(!complete)
        let fallback = NativeMultilineTextEditor.automaticLimit(fittingHeight: 300, availableHeight: 500,
            minimumHeight: 60, verticalInsets: 16, count: native.bottoms.count, sixthBottom: nil, complete: complete)
        #expect(fallback.forceScroll)
        #expect(fallback.maximum == 60)
        #expect(view.textLayoutManager === manager)
    }


    @Test("The original surface measures its explicit native Dynamic Type before compact layout")
    func originalSurfaceExplicitDynamicTypeFitsNativeLineAndControls() throws {
        let surface = HanlinHostSurface.original
        let nativeInsets = UIEdgeInsets(top: 8, left: 4, bottom: 8, right: 4)
        let cases: [(DynamicTypeSize, UIContentSizeCategory)] = [
            (.large, .large),
            (.accessibility5, .accessibilityExtraExtraExtraLarge)
        ]
        var minimumLines: [CGFloat] = []
        for (size, category) in cases {
            // Exercise the real system-font fallback, not a profile typography
            // override. UIKit is the independent expected font for each size.
            try #require(surface.uiFont(for: .composer, dynamicTypeSize: size) == nil)
            let traits = UITraitCollection(preferredContentSizeCategory: category)
            let expectedFont = UIFont.preferredFont(forTextStyle: .body, compatibleWith: traits)
            let font = HanlinTypography.uiFont(.body, compatibleWith: traits)
            #expect(font.pointSize == expectedFont.pointSize)
            #expect(abs(font.lineHeight - expectedFont.lineHeight) < 0.001)
            let expectedLine = ceil(expectedFont.lineHeight + nativeInsets.top + nativeInsets.bottom)
            let minimum = NativeMultilineTextEditor.minimumLineHeight(
                surface: surface, dynamicTypeSize: size)
            #expect(minimum == expectedLine)
            minimumLines.append(minimum)
        }
        try #require(minimumLines.count == 2)
        #expect(minimumLines[1] > minimumLines[0])

        // This is the compact input's 138-point budget with its separate
        // accessory/capability overhead absent, not a replacement UI oracle.
        // Feed the actual explicit font measurement into the existing geometry
        // instead of supplying the old test's fixed 80-point line constant.
        let available: CGFloat = 138
        let line = minimumLines[1]
        let layout = HanlinMorphGeometry.layout(
            availableHeight: available, accessoryNaturalHeight: 0,
            capabilitiesHeight: 0, naturalEditorHeight: HanlinMorphStyle.editorMinimumHeight,
            toolbarHeight: HanlinMorphStyle.inputControlHitSize,
            isPanelExpanded: false, isEditorExpanded: false, minimumLineHeight: line)
        #expect(layout.editorHeight >= line)
        #expect(layout.editorMaximumHeight >= line)
        #expect(layout.inputHeight - layout.editorHeight >= HanlinMorphStyle.inputControlHitSize)
        #expect(layout.inputSpacingScale < 1)
        let outer = HanlinMorphStyle.topInset + HanlinMorphStyle.bottomInset
        #expect(layout.hostOverhead + layout.inputHeight
            + outer * layout.inputSpacingScale <= available + 0.001)
    }

    @Test("Wide shallow original geometry keeps all capability chips beside a full native line")
    func wideShallowCapabilitiesPreserveNativeLineAndControlBudget() throws {
        let width: CGFloat = 832
        let chipHeight: CGFloat = 36
        let chipCount = 3
        let hit = HanlinMorphStyle.inputControlHitSize
        let line = NativeMultilineTextEditor.minimumLineHeight(
            surface: .original, dynamicTypeSize: .accessibility5)

        // Exercise both compact landscape budgets, with and without the original quick-thinking action.
        for height in [CGFloat(124), CGFloat(138)] {
            for fixedControls in [3, 4] {
                let side = try #require(HanlinMorphGeometry.capabilitySideWidth(
                    availableWidth: width, availableHeight: height,
                    capabilitiesHeight: chipHeight, capabilityCount: chipCount,
                    minimumLineHeight: line, fixedControlCount: fixedControls))
                let chipContentWidth = side - HanlinMorphStyle.capabilityHorizontalInset * 2
                #expect(chipContentWidth >= CGFloat(chipCount) * hit
                    + CGFloat(chipCount - 1) * HanlinMorphStyle.hostSpacing)
                #expect(side <= width / 3)

                // Pass the remaining real row width to the existing control
                // layout rather than accepting a side column that crushes it.
                let composerWidth = width - side - HanlinMorphStyle.hostSpacing
                let rowWidth = composerWidth - HanlinMorphStyle.horizontalInset * 2
                    - HanlinMorphStyle.launcherSize - HanlinMorphStyle.launcherInputSpacing
                    - HanlinMorphStyle.inputControlsInset * 2
                let controls = HanlinMorphGeometry.controlRowBudget(
                    width: rowWidth, fixedControlCount: fixedControls,
                    spacing: HanlinMorphStyle.inputControlsSpacing)
                #expect(controls.controlWidth == hit)
                #expect(controls.spacing == HanlinMorphStyle.inputControlsSpacing)
                #expect(controls.modelMaximumWidth >= hit * 2)

                let stacked = HanlinMorphGeometry.layout(
                    availableHeight: height, accessoryNaturalHeight: 0,
                    capabilitiesHeight: chipHeight, naturalEditorHeight: line,
                    toolbarHeight: hit, isPanelExpanded: false,
                    isEditorExpanded: false, minimumLineHeight: line)
                #expect(stacked.editorHeight < line)
                let beside = HanlinMorphGeometry.layout(
                    availableHeight: height, accessoryNaturalHeight: 0,
                    capabilitiesHeight: 0, naturalEditorHeight: line,
                    toolbarHeight: hit, isPanelExpanded: false,
                    isEditorExpanded: false, minimumLineHeight: line)
                #expect(beside.hostOverhead == 0)
                #expect(beside.editorHeight >= line)
                #expect(beside.editorMaximumHeight >= line)
                #expect(beside.inputHeight - beside.editorHeight >= hit)
                let outer = HanlinMorphStyle.topInset + HanlinMorphStyle.bottomInset
                #expect(beside.inputHeight + outer * beside.inputSpacingScale <= height + 0.001)
            }
        }

        // Keep the original vertical arrangement when it already fits, and
        // reject side placement that would shrink native actions on a narrow host.
        #expect(HanlinMorphGeometry.capabilitySideWidth(
            availableWidth: 440, availableHeight: 600,
            capabilitiesHeight: chipHeight, capabilityCount: chipCount,
            minimumLineHeight: line, fixedControlCount: 4) == nil)
        #expect(HanlinMorphGeometry.capabilitySideWidth(
            availableWidth: 320, availableHeight: 138,
            capabilitiesHeight: chipHeight, capabilityCount: chipCount,
            minimumLineHeight: line, fixedControlCount: 4) == nil)
        let normalLine = NativeMultilineTextEditor.minimumLineHeight(
            surface: .original, dynamicTypeSize: .large)
        #expect(HanlinMorphGeometry.capabilitySideWidth(
            availableWidth: width, availableHeight: 138,
            capabilitiesHeight: chipHeight, capabilityCount: chipCount,
            minimumLineHeight: normalLine, fixedControlCount: 4) == nil)
    }

    @Test("Landscape dock budget keeps original chips and controls below the navigation bar")
    func landscapeDockUsesItsActualVisibleBottom() throws {
        // The recorded iPhone Large-text rotation reported a 191-point
        // workspace, a navigation bar ending at y=65, and a keyboard at y=178.
        let height = HanlinCompactChatWorkspace.composerViewportHeight(
            bottom: 178, navigationTop: 65, safeAreaTop: 0)
        #expect(height == 113)
        #expect(HanlinCompactChatWorkspace.composerViewportHeight(
            bottom: 178, navigationTop: 0, safeAreaTop: 65) == height)
        #expect(HanlinCompactChatWorkspace.composerViewportHeight(
            bottom: 60, navigationTop: 65, safeAreaTop: 0) == 0)
        let width: CGFloat = 750
        let hit = HanlinMorphStyle.inputControlHitSize
        let spacing = HanlinMorphStyle.hostSpacing
        let outer = HanlinMorphStyle.topInset + HanlinMorphStyle.bottomInset
        let line = NativeMultilineTextEditor.minimumLineHeight(
            surface: .original, dynamicTypeSize: .large)
        #expect(HanlinMorphGeometry.capabilitySideWidth(
            availableWidth: width, availableHeight: 191 - 65, capabilitiesHeight: 36,
            capabilityCount: 3, minimumLineHeight: line, fixedControlCount: 4) == nil)
        _ = try #require(HanlinMorphGeometry.capabilitySideWidth(
            availableWidth: width, availableHeight: height, capabilitiesHeight: 36,
            capabilityCount: 3, minimumLineHeight: line, fixedControlCount: 4))

        // The largest editor may also need to share its row with the quick bar.
        let accessibleLine = NativeMultilineTextEditor.minimumLineHeight(
            surface: .original, dynamicTypeSize: .accessibility5)
        let tightHeight = min(height, accessibleLine + hit - 1)
        let side = try #require(HanlinMorphGeometry.capabilitySideWidth(
            availableWidth: width, availableHeight: tightHeight, capabilitiesHeight: 36,
            capabilityCount: 7, minimumLineHeight: accessibleLine, fixedControlCount: 4))
        #expect(side <= width / 3)
        #expect(side >= hit + HanlinMorphStyle.capabilityHorizontalInset * 2)
        let composerWidth = width - side - spacing
        let controlWidth = try #require(HanlinMorphGeometry.controlsSideWidth(
            availableWidth: composerWidth, availableHeight: tightHeight,
            minimumLineHeight: accessibleLine, fixedControlCount: 4))
        let controlBudget = HanlinMorphGeometry.controlRowBudget(
            width: controlWidth - HanlinMorphStyle.inputControlsInset * 2,
            fixedControlCount: 4, spacing: HanlinMorphStyle.inputControlsSpacing)
        #expect(controlBudget.controlWidth == hit)
        #expect(controlBudget.modelMaximumWidth >= hit * 2)
        let accessible = HanlinMorphGeometry.layout(
            availableHeight: tightHeight, accessoryNaturalHeight: 0,
            capabilitiesHeight: 0, naturalEditorHeight: 400, toolbarHeight: hit,
            isPanelExpanded: false, isEditorExpanded: false, minimumLineHeight: accessibleLine,
            controlsBesideEditor: true)
        #expect(accessible.editorHeight >= accessibleLine)
        #expect(accessible.inputHeight + outer * accessible.inputSpacingScale <= tightHeight + 0.001)
        #expect(HanlinMorphGeometry.controlsSideWidth(
            availableWidth: 320, availableHeight: tightHeight,
            minimumLineHeight: accessibleLine, fixedControlCount: 4) == nil)
    }

    @Test("Empty, accessibility font, and constrained viewport use current font metrics")
    func fontAndViewport() {
        let view = UITextView()
        view.textContainerInset = UIEdgeInsets(top: 8, left: 4, bottom: 8, right: 4)
        view.font = UIFont.preferredFont(forTextStyle: .body, compatibleWith: UITraitCollection(preferredContentSizeCategory: .large))
        let empty = NativeMultilineTextEditor.automaticHeightBounds(for: view, isEmpty: true, availableHeight: 1000)
        let normal = NativeMultilineTextEditor.automaticHeightBounds(for: view, isEmpty: false, availableHeight: 1000)
        #expect(empty.min == empty.max)
        #expect(normal.min > empty.min)
        view.font = UIFont.preferredFont(forTextStyle: .body, compatibleWith: UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge))
        let accessible = NativeMultilineTextEditor.automaticHeightBounds(for: view, isEmpty: false, availableHeight: 1000)
        #expect(accessible.min > normal.min)
        let constrained = NativeMultilineTextEditor.automaticHeightBounds(for: view, isEmpty: false, availableHeight: accessible.min + 10)
        #expect(constrained.max == accessible.min + 10)
        let veryConstrained = NativeMultilineTextEditor.automaticHeightBounds(for: view, isEmpty: false, availableHeight: accessible.min / 2)
        #expect(veryConstrained.min == accessible.min / 2)
        #expect(veryConstrained.max == accessible.min / 2)
    }
}
