import XCTest

/// Verifies a real tap when XCTest omits the visible point for a native editor.
@MainActor
struct HanlinNativeEditorTouchWitness {
    let app: XCUIApplication

    var readback: String? {
        let probe = app.descendants(matching: .any)["hanlin-dynamic-type-runtime"].firstMatch
        return probe.exists ? probe.value as? String : nil
    }

    func focusWithOneTap(_ input: XCUIElement, requiresCompactRoute: Bool,
                         validating routeAndDraft: () -> Bool) -> Bool {
        guard app.launchEnvironment["HANLIN_DYNAMIC_TYPE_ACCEPTANCE_PROBE"] == "1",
              routeAndDraft(), input.exists, input.isEnabled else { return false }

        let field = input.frame
        let window = app.frame
        guard let before = nativeEditor(requiresCompactRoute: requiresCompactRoute),
              !before.firstResponder, window.contains(before.visibleFrame),
              abs(before.visibleFrame.minX - field.minX) < 1,
              abs(before.visibleFrame.minY - field.minY) < 1,
              abs(before.visibleFrame.width - field.width) < 1,
              abs(before.visibleFrame.height - field.height) < 1 else { return false }

        let center = CGVector(dx: before.visibleFrame.midX - window.minX,
                              dy: before.visibleFrame.midY - window.minY)
        app.coordinate(withNormalizedOffset: .zero).withOffset(center).tap()

        // The keyboard can move the editor. Match its UIKit identity after the
        // tap and require it to remain visible in the current app window.
        let focused = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard let after = nativeEditor(requiresCompactRoute: requiresCompactRoute) else { return false }
            return after.identity == before.identity && after.firstResponder
                && app.frame.contains(after.visibleFrame)
        }, object: nil)
        return XCTWaiter.wait(for: [focused], timeout: 5) == .completed
            && input.exists && input.isEnabled && routeAndDraft()
    }

    private func nativeEditor(requiresCompactRoute: Bool)
        -> (identity: String, firstResponder: Bool, visibleFrame: CGRect)? {
        guard let readback,
              let snapshot = try? JSONSerialization.jsonObject(with: Data(readback.utf8)) as? [String: Any],
              snapshot["status"] as? String == "ready",
              let editors = snapshot["editors"] as? [[String: Any]],
              editors.count == 1, let editor = editors.first,
              editor["identifier"] as? String == "hanlin-chat-input",
              editor["nativeEditable"] as? Bool == true,
              editor["nativeInteractionEnabled"] as? Bool == true,
              editor["nativeAccessibilityElement"] as? Bool == true,
              editor["nativeAccessibilityElementsHidden"] as? Bool == false,
              let gates = editor["ancestorGates"] as? [[String: Any]], gates.isEmpty,
              let frame = editor["visibleFrame"] as? [String: Double],
              let x = frame["x"], let y = frame["y"],
              let width = frame["width"], let height = frame["height"],
              [x, y, width, height].allSatisfy(\.isFinite), width > 0, height > 0,
              let identity = editor["identity"] as? String, !identity.isEmpty,
              let firstResponder = editor["firstResponder"] as? Bool else { return nil }

        if requiresCompactRoute {
            guard let workspace = editor["workspaceGeometry"] as? [String: Double],
                  workspace["historyPresented"] == 0,
                  workspace["selectedConversation"] == 1,
                  workspace["mountedConversationEndpoint"] == 1,
                  workspace["expectedSessionMatchesRoute"] == 1 else { return nil }
        }
        return (identity, firstResponder, CGRect(x: x, y: y, width: width, height: height))
    }
}
