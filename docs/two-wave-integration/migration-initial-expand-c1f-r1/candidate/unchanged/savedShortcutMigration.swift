    private func savedShortcutMigration(_ engine: Engine) throws {
        continueAfterFailure = false
        executionTimeAllowance = 420
        deadline = Date().addingTimeInterval(420)
        let runID = UUID().uuidString.lowercased()
        let name = "Hanlin-migration-" + engine.rawValue + "-" + String(runID.prefix(8))
        let values: [Any] = ["שלום", runID, 7, 2.5, true, false]
        let documents = try XCTUnwrap(FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first)
        let root = documents.appendingPathComponent("HanlinSystemSurfaceObservation", isDirectory: true)
        let directory = root.appendingPathComponent(runID, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        exchange = root; runDirectory = directory
        record = ["schema": 1, "runID": runID, "engine": engine.rawValue, "surface": "shortcutMigration",
                  "fixtureAppID": "hanlin.shortcutlists." + engine.rawValue,
                  "testMethod": engine == .nativescript ?
                    "testNativeScriptSavedJSONListSurvivesFiveToNineParameterAppUpgrade" :
                    "testExpoSavedJSONListSurvivesFiveToNineParameterAppUpgrade",
                  "savedShortcutName": name, "startedAt": timestamp(), "status": "RUNNING"]
        try checkpoint("preparing")
        defer {
            capture(shortcuts, "migration-final-shortcuts")
            capture(mini, "migration-final-miniapps")
            try? writeJSON(record, filename: "case.json")
            try? checkpoint("finished")
        }
        do {
            // The runner has installed the genuine admitted old-five product.
            // This existing importer is called exactly once, before the upgrade.
            mini.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
            mini.launch()
            try openNativeListFixture(engine)
            try checkpoint("migration-installed")
            let identity = try response("identity.json", timeout: 30)
            try require(identity["status"] as? String == "READY" &&
                        identity["oldParameterCount"] as? Int == 5,
                        "The actual old five-parameter product/fixture was not admitted.")
            try requireSystemApp("shortcuts", identity: identity)
            try createMigrationJSONShortcut(identity: identity, values: values, name: name)
            record["builtInChain"] = ["Get Text from Input", "Show Result"]
            try tap(firstButton(shortcuts, ["Done"]), "Save the original five-parameter Shortcut once.")
            capture(shortcuts, "migration-old-saved")
            shortcuts.terminate(); mini.terminate()
            for step in 0...1 {
                // Only the first branch above creates/imports/configures anything.
                // Both branches now reopen the same unique saved system Shortcut.
                shortcuts.launch()
                let saved = try reopenMigrationShortcut(name)
                record["editor"] = try readMigrationEditor(
                    identity: identity, values: values, name: name, saved: saved)
                record["step"] = step
                record["systemLaunchObserved"] = false
                capture(shortcuts, "migration-saved-editor-\(step)")
                try checkpoint("migration-arm")
                let armed = try response("armed-\(step).json", timeout: 30)
                try require(armed["status"] as? String == "ARMED" && armed["step"] as? Int == step,
                            "The observer did not arm this exact saved old/current action.")
                try require(shortcuts.state == .runningForeground && mini.state != .runningForeground,
                            "The real Shortcuts application must own the saved action's execution.")
                try tap(firstButton(shortcuts, ["Run Shortcut", "Run"]),
                        "Execute the unchanged saved legacy JSON action through its real built-in chain.")
                record["systemLaunchObserved"] = true
                try checkpoint("migration-sent")
                let completion = try nativeListCompletion(step)
                try require(completion["status"] as? String == "EXECUTED_PASS",
                            "The saved migration action did not produce its genuine native result.")
                let result = try XCTUnwrap(completion["result"] as? [String: Any])
                record["renderedResult"] = try readNativeListShownResult(result, step: step)
                let systemForeground = shortcuts.state == .runningForeground
                let miniForeground = mini.state == .runningForeground
                try require(systemForeground && !miniForeground,
                            "The saved background migration action changed its actual presentation.")
                record["shortcutsForeground"] = systemForeground
                record["miniAppsForeground"] = miniForeground
                try checkpoint("migration-chain-read")
                if step == 0 {
                    let baseline = try response("baseline.json", timeout: 15)
                    try require(baseline["status"] as? String == "BASELINE_VERIFIED",
                                "The genuine old-app native/private/visible result was not acknowledged.")
                    record["baseline"] = baseline
                    try tap(firstButton(shortcuts, ["Done", "Close"]), "Dismiss the actual old-app Show Result.")
                    shortcuts.terminate(); mini.terminate()
                    let shortcutState = shortcuts.state
                    let miniState = mini.state
                    try require(shortcutState == .notRunning && miniState == .notRunning,
                                "Both actual apps must stop before the one in-place installation.")
                    record["shortcutsNotRunning"] = shortcutState == .notRunning
                    record["miniAppsNotRunning"] = miniState == .notRunning
                    record["shortcutsStateBeforeUpgrade"] = shortcutState.rawValue
                    record["miniAppsStateBeforeUpgrade"] = miniState.rawValue
                    capture(springboard, "migration-before-upgrade")
                    try checkpoint("migration-upgrade-requested")
                    // The separate setup owns one original install300. This wait
                    // still shares this new case's single 420-second deadline.
                    let upgraded = try response("upgraded.json", timeout: 300)
                    try require(upgraded["status"] as? String == "UPGRADED" &&
                                upgraded["oldParameterCount"] as? Int == 5 &&
                                upgraded["currentParameterCount"] as? Int == 9,
                                "The original one-time upgrade or preserved storage admission failed.")
                    record["upgrade"] = upgraded
                } else {
                    let final = try response("completion.json", timeout: 15)
                    try require(final["status"] as? String == "EXECUTED_PASS" &&
                                final["nativeExecutions"] as? Int == 2,
                                "Both actual executions of this same saved Shortcut must pass.")
                    record["completion"] = final
                }
            }
            record["status"] = "EXECUTED_PASS"
        } catch {
            record["status"] = "FAILED"; record["error"] = String(describing: error)
            throw error
        }
    }

