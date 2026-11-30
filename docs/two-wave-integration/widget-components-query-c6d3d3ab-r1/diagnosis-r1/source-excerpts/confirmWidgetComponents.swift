    private func confirmWidgetComponents(named name: String, count: Int, label: String) throws -> [String: Any] {
        let before = try widgetComponentPlacement(count: count)
        let frame = before.container.frame; let windowFrame = before.window.frame
        before.container.press(forDuration: 1.5)
        try tap(springboard.buttons["Edit Widget"].firstMatch, "Read this component widget's exact saved name.")
        let selected = try widgetFamilyUnique(springboard.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", name, name)),
            "The actual configuration does not expose this case's fresh named component variant.")
        let selectedLabel = selected.label; let value = selected.value as? String ?? ""
        try require(selectedLabel.contains(name) || value.contains(name), "A different configured instance cannot qualify this component widget.")
        capture(springboard, label)
        XCUIDevice.shared.press(.home)
        let after = try widgetComponentPlacement(count: count)
        try require(after.container.frame == frame && after.window.frame == windowFrame,
                    "Reading configuration changed the actual widget/window association.")
        return ["instanceName": name, "label": selectedLabel, "value": value, "frame": widgetStateFrame(frame),
                "verifiedAt": widgetStateTimestamp(), "verifiedUptime": ProcessInfo.processInfo.systemUptime,
                "attachmentLabel": label]
    }
