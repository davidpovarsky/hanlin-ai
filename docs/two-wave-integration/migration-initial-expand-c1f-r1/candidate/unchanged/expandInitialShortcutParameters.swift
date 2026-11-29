    private func expandInitialShortcutParameters(_ identity: [String: Any]) {
        guard Date() < deadline, shortcuts.state == .runningForeground,
              let title = identity["actionDisplayName"] as? String, !title.isEmpty else { return }
        let editors = shortcuts.otherElements.matching(identifier: "editor")
        guard editors.count == 1 else { return }
        let editor = editors.element(boundBy: 0)
        guard editor.exists else { return }
        let expectedLabel = "Run , " + title + ",  with , Input"
        let rows = editor.otherElements.matching(NSPredicate(format: "label == %@", expectedLabel))
        guard rows.count == 1 else { return }
        let row = rows.element(boundBy: 0)
        let actions = row.buttons.matching(
            NSPredicate(format: "identifier == %@ AND label == %@", "enum", "Action"))
        let inputs = row.buttons.matching(
            NSPredicate(format: "identifier == %@ AND label == %@", "textInput", "Input"))
        let expands = row.buttons.matching(NSPredicate(format: "label == %@", "Expand"))
        guard actions.count == 1, inputs.count == 1, expands.count == 1 else { return }
        let expand = expands.element(boundBy: 0)
        guard row.exists, row.label == expectedLabel,
              actions.element(boundBy: 0).exists, inputs.element(boundBy: 0).exists,
              expand.exists, expand.isEnabled, expand.isHittable,
              shortcuts.state == .runningForeground, Date() < deadline else { return }
        expand.tap()
    }

