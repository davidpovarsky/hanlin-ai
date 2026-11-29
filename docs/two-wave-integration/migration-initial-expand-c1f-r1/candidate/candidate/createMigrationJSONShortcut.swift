    private func createMigrationJSONShortcut(identity: [String: Any], values: [Any], name: String) throws {
        shortcuts.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        shortcuts.launch()
        try createSystemShortcut("Create the genuine old-app system Shortcut.")
        let search = try findShortcutActionSearch("Search the actual old-app action gallery.")
        search.typeText("Hanlin MiniApps")
        try tap(shortcuts.staticTexts["Hanlin MiniApps"].firstMatch, "Open the original indexed app.")
        try tapRunMiniAppAction("Add the original five-parameter action.")
        try tap(firstButton(shortcuts, ["Action", "Script Action"]), "Choose the original installed action once.")
        try tapShortcutActionEntity(identity,
                "Select the actual old installed array-echo entity once.")
        if shortcuts.buttons["Show More"].firstMatch.exists { shortcuts.buttons["Show More"].firstMatch.tap() }
        else { expandInitialShortcutParameters(identity) }
        try tap(shortcuts.buttons["Input Type"].firstMatch, "Select the original legacy JSON input mode.")
        try tap(shortcuts.staticTexts["Dictionary or List (JSON)"].firstMatch,
                "Use the real pre-change dictionary/list JSON choice.")
        let raw = try XCTUnwrap(String(data: JSONSerialization.data(withJSONObject: values, options: [.sortedKeys]),
                                       encoding: .utf8))
        try fillShortcutParameter("Input", value: raw)
        let mode = try shortcutModeSwitch()
        let actualBackground = try observedSwitchValue(mode)
        try require(actualBackground == false, "The actual old action must default to background.")
        try addShortcutAction("Get Text from Input")
        try addShortcutAction("Show Result")
        try renameShortcut(name)
    }

