    private func observeLiveActivityLifecycle(_ engine: Engine, method: String) throws {
        continueAfterFailure = false
        executionTimeAllowance = 420
        deadline = Date().addingTimeInterval(420)
        let runID = UUID().uuidString.lowercased()
        let documents = try XCTUnwrap(FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first)
        let root = documents.appendingPathComponent("HanlinSystemSurfaceObservation", isDirectory: true)
        let directory = root.appendingPathComponent(runID, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        exchange = root; runDirectory = directory
        let title = "Live Activity Lifecycle " + (engine == .expo ? "Expo" : "NativeScript")
        record = ["schema": 1, "runID": runID, "engine": engine.rawValue,
                  "surface": "liveActivityLifecycle", "fixtureAppID": "hanlin.activity.lifecycle." + engine.rawValue,
                  "fixtureTitle": title, "testMethod": method, "startedAt": widgetStateTimestamp(),
                  "status": "RUNNING", "phase": "preparing"]
        try checkpoint("preparing")
        var originalOrientation: UIDeviceOrientation?
        var ownedIDs: [String: String] = [:]
        var endRequested = Set<String>()
        var restored = false
        defer {
            if record["status"] as? String != "EXECUTED_PASS" {
                var cleanup: [[String: Any]] = []
                for slot in ["A", "B"] where ownedIDs[slot] != nil && !endRequested.contains(slot) {
                    guard Date() < deadline else {
                        cleanup.append(["slot": slot, "status": "NOT_ATTEMPTED_ORIGINAL_CASE_DEADLINE"])
                        continue
                    }
                    do {
                        mini.activate()
                        let status = mini.descendants(matching: .any).matching(identifier: "activity-lifecycle-status")
                        try require(status.count == 1 &&
                                    (status.element.label == "Run: " + runID || status.element.value as? String == "Run: " + runID),
                                    "Cleanup must still belong to this exact foreground challenge.")
                        let button = mini.buttons.matching(identifier: "activity-lifecycle-end-" + slot.lowercased())
                        try require(button.count == 1, "Cleanup must have one actual own-slot End control.")
                        try reveal(button.element, in: mini, message: "The actual own-slot cleanup control is not visible.")
                        endRequested.insert(slot) // Never retry an uncertain actual end.
                        try tap(button.element, "End only this case's observed actual activity.")
                        cleanup.append(["slot": slot, "activityID": ownedIDs[slot]!,
                                        "status": "REAL_END_TAP_ONLY_NO_DISMISSAL_CLAIM",
                                        "at": widgetStateTimestamp()])
                    } catch {
                        cleanup.append(["slot": slot, "status": "FAILED", "error": String(describing: error)])
                    }
                }
                record["failureCleanup"] = cleanup
            }
            if !restored, let initial = originalOrientation, Date() < deadline {
                XCUIDevice.shared.press(.home)
                XCUIDevice.shared.orientation = initial
                let observed = wait(12) { XCUIDevice.shared.orientation == initial }
                record["failureOrientationRestoration"] = ["requestedRaw": initial.rawValue,
                    "observedRaw": XCUIDevice.shared.orientation.rawValue, "observed": observed]
            }
            capture(mini, "activity-lifecycle-final-mini")
            capture(springboard, "activity-lifecycle-final-system")
            record["finishedAt"] = widgetStateTimestamp()
            try? writeJSON(record, filename: "case.json")
            try? checkpoint("finished")
        }
        do {
            if let prepared = try prepareWidgetFamilyInitialOrientation() {
                record["initialOrientationPreparation"] = prepared
            }
            originalOrientation = XCUIDevice.shared.orientation
            try require(originalOrientation != .unknown, "The owned iPhone starting orientation must be observed.")
            XCUIDevice.shared.press(.home)
            XCUIDevice.shared.orientation = .portrait
            try require(wait(12) { self.widgetFamilyOrientationName() == "portrait"
                        && self.widgetFamilyScreenMatches("portrait") },
                        "The new lifecycle pilot requires actual portrait device and Home geometry.")
            mini.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
            mini.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
            mini.launch()
            try openLiveActivityLifecycleFixture(engine)
            record["ownerProcessID"] = try observedConcurrencyPID("activity-lifecycle-own-process")
            let fields = mini.textFields.matching(identifier: "activity-lifecycle-challenge")
            try require(fields.count == 1, "The fresh lifecycle UUID needs its one actual native text field.")
            try reveal(fields.element, in: mini, message: "The fresh lifecycle field is not visible.")
            try tap(fields.element, "Enter this case's fresh UUID.")
            fields.element.typeText(runID)
            try require(fields.element.value as? String == runID,
                        "The actual lifecycle text field did not retain this case's exact fresh UUID.")
            let first = try activityLifecycleOperation("prepare", ordinal: 1, phase: "activity-lifecycle-prepared")
            record["attemptID"] = try string(first, "attemptID")
            record["sourceSHA"] = try string(first, "sourceSHA")
            record["installedIdentity"] = first
            var ordinal = 1
            var presentations: [[String: Any]] = []

            let startedA = try activityLifecycleOperation("start-a", ordinal: ordinal + 1)
            ordinal += 1
            ownedIDs["A"] = try activityLifecycleID(startedA, slot: "A")
            try activityLifecycleListUntilSettled(ordinal: &ordinal)
            presentations.append(try activityLifecycleSystemCapture(
                name: "compact-a", index: 0, context: "compact-home",
                expected: [("A", "compact-leading", 0), ("A", "compact-trailing", 0)],
                forbidden: [], ordinal: ordinal))
            presentations.append(try activityLifecycleSystemCapture(
                name: "expanded-a", index: 1, context: "expanded-island",
                expected: [("A", "expanded-leading", 0), ("A", "expanded-trailing", 0),
                           ("A", "expanded-center", 0), ("A", "expanded-bottom", 0)],
                forbidden: [], ordinal: ordinal))

            let startedB = try activityLifecycleOperation("start-b", ordinal: ordinal + 1)
            ordinal += 1
            ownedIDs["B"] = try activityLifecycleID(startedB, slot: "B")
            try require(ownedIDs["A"] != ownedIDs["B"], "The two actual starts must return distinct IDs.")
            try activityLifecycleListUntilSettled(ordinal: &ordinal)
            presentations.append(try activityLifecycleSystemCapture(
                name: "banner-both", index: 2, context: "notification-centre-pull-down",
                expected: [("A", "banner", 0), ("B", "banner", 0)], forbidden: [], ordinal: ordinal))

            let updated = try activityLifecycleOperation("update-a", ordinal: ordinal + 1)
            ordinal += 1
            let updatedA = try activityLifecycleID(updated, slot: "A")
            let unchangedB = try activityLifecycleID(updated, slot: "B")
            try require(updatedA == ownedIDs["A"] && unchangedB == ownedIDs["B"],
                        "Update A must preserve both actual activity IDs.")
            try activityLifecycleListUntilSettled(ordinal: &ordinal)
            presentations.append(try activityLifecycleSystemCapture(
                name: "banner-updated-a", index: 3, context: "notification-centre-pull-down",
                expected: [("A", "banner", 1), ("B", "banner", 0)], forbidden: [], ordinal: ordinal))

            endRequested.insert("A")
            _ = try activityLifecycleOperation("end-a", ordinal: ordinal + 1)
            ordinal += 1
            try activityLifecycleListUntilSettled(ordinal: &ordinal)
            presentations.append(try activityLifecycleSystemCapture(
                name: "banner-only-b", index: 4, context: "notification-centre-pull-down",
                expected: [("B", "banner", 0)], forbidden: ["A"], ordinal: ordinal))

            endRequested.insert("B")
            _ = try activityLifecycleOperation("end-b", ordinal: ordinal + 1)
            ordinal += 1
            try activityLifecycleListUntilSettled(ordinal: &ordinal)
            presentations.append(try activityLifecycleSystemCapture(
                name: "home-empty", index: 5, context: "home",
                expected: [], forbidden: ["A", "B"], ordinal: ordinal))
            presentations.append(try activityLifecycleSystemCapture(
                name: "banner-empty", index: 6, context: "notification-centre-pull-down",
                expected: [], forbidden: ["A", "B"], ordinal: ordinal))
            record["presentations"] = presentations
            let initial = try XCTUnwrap(originalOrientation)
            XCUIDevice.shared.press(.home)
            XCUIDevice.shared.orientation = initial
            restored = wait(12) { XCUIDevice.shared.orientation == initial }
            record["orientationRestoration"] = ["requestedRaw": initial.rawValue,
                "observedRaw": XCUIDevice.shared.orientation.rawValue, "observed": restored]
            try require(restored, "The actual initial owned-device orientation must be restored.")
            try checkpoint("activity-lifecycle-complete")
            let completion = try response("completion.json", timeout: 20)
            try require(completion["status"] as? String == "EXECUTED_PASS",
                        "Actual native ownership, distinct IDs, lifecycle and all system observations must agree.")
            record["observerCompletion"] = completion
            record["status"] = "EXECUTED_PASS"
        } catch {
            record["status"] = "FAILED"
            record["reason"] = String(describing: error)
            throw error
        }
    }

