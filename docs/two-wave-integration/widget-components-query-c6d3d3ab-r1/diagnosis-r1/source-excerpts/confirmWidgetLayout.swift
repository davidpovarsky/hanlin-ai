    private func confirmWidgetLayout(named name: String, count: Int, label: String) throws -> [String: Any] {
        let before = try widgetLayoutElements(count: count)
        let frame = before.controls.container.frame
        let windowFrame = before.window.frame
        before.controls.container.press(forDuration: 1.5)
        try tap(springboard.buttons["Edit Widget"].firstMatch, "Read this layout's exact saved named configuration.")
        let selected = try widgetFamilyUnique(springboard.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", name, name)),
            "The actual configuration does not expose this fresh named layout instance.")
        let selectedLabel = selected.label; let value = selected.value as? String ?? ""
        try require(selectedLabel.contains(name) || value.contains(name), "A different instance cannot qualify this layout.")
        capture(springboard, label)
        XCUIDevice.shared.press(.home)
        let after = try widgetLayoutElements(count: count)
        try require(after.controls.container.frame == frame && after.window.frame == windowFrame
                    && mini.state == .notRunning, "Reading configuration changed the physical association or opened MiniApps.")
        return ["instanceName": name, "label": selectedLabel, "value": value,
                "frame": widgetStateFrame(frame), "verifiedAt": widgetStateTimestamp(),
                "verifiedUptime": ProcessInfo.processInfo.systemUptime, "attachmentLabel": label]
    }
