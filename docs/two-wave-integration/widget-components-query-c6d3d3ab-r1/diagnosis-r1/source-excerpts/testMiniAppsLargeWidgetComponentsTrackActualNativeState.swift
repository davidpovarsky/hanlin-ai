    func testMiniAppsLargeWidgetComponentsTrackActualNativeState() throws {
        continueAfterFailure = false
        executionTimeAllowance = 420
        deadline = Date().addingTimeInterval(420)
        let orientationPreparation = try prepareWidgetFamilyInitialOrientation()
        let prior = XCUIDevice.shared.orientation
        let priorName = widgetFamilyOrientationName()
        let runID = UUID().uuidString.lowercased()
        let instanceName = "Components-systemLarge-" + runID
        let documents = try XCTUnwrap(FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first)
        let root = documents.appendingPathComponent("HanlinSystemSurfaceObservation", isDirectory: true)
        let directory = root.appendingPathComponent(runID, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        exchange = root; runDirectory = directory
        record = ["schema": 1, "runID": runID, "engine": "expo", "surface": "widgetComponents",
                  "fixtureTitle": "Widget Components Pilot", "instanceName": instanceName,
                  "expectedFamily": "systemLarge", "sizeLabel": "Large", "priorOrientation": priorName,
                  "status": "RUNNING", "test": name, "startedAt": widgetStateTimestamp()]
        if let orientationPreparation { record["orientationPreparation"] = orientationPreparation }
        var boundPlacement = false
        var removed = false
        var restored = false
        defer {
            if boundPlacement && !removed {
                do { record["cleanup"] = try removeWidgetComponents(named: instanceName); removed = true }
                catch { record["cleanupFailure"] = String(describing: error) }
            }
            if !restored {
                XCUIDevice.shared.orientation = prior
                if wait(25, until: { self.widgetFamilyOrientationName() == priorName && self.widgetFamilyScreenMatches(priorName) }) {
                    record["orientationRestoration"] = widgetFamilyRestoration(priorName)
                } else {
                    record["restorationFailure"] = "The initial orientation was assigned but not effectively observed."
                }
            }
            capture(mini, "widget-components-final-mini")
            capture(springboard, "widget-components-final-system")
            record["finishedAt"] = widgetStateTimestamp()
            try? writeJSON(record, filename: "case.json")
            try? checkpoint("finished")
        }
        do {
            try require(priorName != "unknown", "A real initial orientation is required for the component pilot.")
            try checkpoint("preparing")
            mini.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
            mini.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
            mini.launch()
            try importWidgetComponentsAndCreateInstance(named: instanceName)
            capture(mini, "widget-components-instance-created")
            try checkpoint("widget-components-instance-created")
            let identity = try response("identity.json", timeout: 25)
            try require(identity["status"] as? String == "READY", "The exact fresh component instance was not admitted.")
            record["attemptID"] = try string(identity, "attemptID")
            record["sourceSHA"] = try string(identity, "sourceSHA")
            record["installedIdentity"] = identity

            XCUIDevice.shared.press(.home)
            try setWidgetFamilyOrientation("portrait")
            _ = try XCTUnwrap(widgetHomeScreenIcon(), "The real Home page must precede component placement.")
            let componentCount = widgetFamilyVisible(widgetComponentQuery("count", in: springboard)).count
            try require(componentCount == 0, "An existing visible component widget cannot be reused or removed.")
            record["preComponentPlacement"] = ["visibleComponentCount": componentCount,
                "screenFrame": widgetStateFrame(springboard.frame), "orientation": widgetFamilyOrientationName(),
                "at": widgetStateTimestamp(), "uptime": ProcessInfo.processInfo.systemUptime]
            capture(springboard, "widget-components-before-placement")
            try openWidgetFamilyGallery(sizeLabel: "Large")
            try checkpoint("widget-components-arm-placement")
            let armed = try response("placement-armed.json", timeout: 25)
            try require(armed["status"] as? String == "READY", "The actual offered Large page was not armed.")
            let addWidget = try widgetFamilyUnique(springboard.buttons.matching(
                NSPredicate(format: "label MATCHES %@", "\\s*Add Widget\\s*")), "The actual gallery Add Widget action is ambiguous.")
            try tap(addWidget, "Place the actually offered Large widget.")
            record["addWidgetTappedAt"] = widgetStateTimestamp()
            record["unboundPlacementCreated"] = true
            if springboard.buttons["Done"].firstMatch.exists { try tap(springboard.buttons["Done"].firstMatch, "Finish the actual placement.") }
            let placeholders = springboard.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Choose a widget instance"))
            try require(wait(25) { self.widgetFamilyVisible(placeholders).count == 1 },
                        "The new configuration placeholder is missing or ambiguous.")
            let placeholder = try XCTUnwrap(widgetFamilyVisible(placeholders).first)
            capture(springboard, "widget-components-new-placeholder")
            placeholder.press(forDuration: 1.5)
            try tap(springboard.buttons["Edit Widget"].firstMatch, "Configure this new physical widget.")
            try tapWidgetInstanceChooseButton("Open this row's real Widget instance Choose button.")
            let entity = try widgetFamilyUnique(springboard.descendants(matching: .any).matching(
                NSPredicate(format: "label CONTAINS %@", instanceName)), "The exact fresh component instance is not offered.")
            try tap(entity, "Select this case's named component variant.")
            XCUIDevice.shared.press(.home)
            mini.terminate()
            try require(mini.state == .notRunning, "The component pilot requires a terminated host.")

            let initialAt = widgetStateTimestamp()
            let initialUptime = ProcessInfo.processInfo.systemUptime
            let initialBinding = try confirmWidgetComponents(named: instanceName, count: 0,
                                                              label: "widget-components-configuration-0")
            boundPlacement = true
            record["unboundPlacementCreated"] = false
            var observations = [try captureWidgetComponents(index: 0, count: 0, requestedAt: initialAt,
                requestedUptime: initialUptime, configuration: initialBinding)]
            record["observations"] = observations
            record["hostTerminated"] = mini.state == .notRunning
            try checkpoint("widget-components-placed")
            let placement = try response("observation-0.json", timeout: 35)
            try require(placement["status"] as? String == "READY", "The actual native components and fresh Large render were not admitted.")

            let actionID = UUID().uuidString.lowercased()
            record["actionID"] = actionID
            record["armConfiguration"] = try confirmWidgetComponents(named: instanceName, count: 0,
                                                                      label: "widget-components-arm-configuration")
            record["armUI"] = try widgetComponentsObservation(count: 0)
            try checkpoint("widget-components-arm-action")
            let arm = try response("action-armed.json", timeout: 25)
            try require(arm["status"] as? String == "READY", "The current real Add action was not armed.")
            let elements = try widgetComponentPlacement(count: 0)
            var tapObservation: [String: Any] = ["actionID": actionID, "beganAt": widgetStateTimestamp(),
                                                "beganUptime": ProcessInfo.processInfo.systemUptime]
            try tap(elements.add, "Invoke the native component widget Add action.")
            tapObservation["returnedAt"] = widgetStateTimestamp()
            tapObservation["returnedUptime"] = ProcessInfo.processInfo.systemUptime
            record["tap"] = tapObservation
            let requestedAt = widgetStateTimestamp()
            let requestedUptime = ProcessInfo.processInfo.systemUptime
            let configuration = try confirmWidgetComponents(named: instanceName, count: 1,
                                                              label: "widget-components-configuration-1")
            observations.append(try captureWidgetComponents(index: 1, count: 1, requestedAt: requestedAt,
                requestedUptime: requestedUptime, configuration: configuration))
            record["observations"] = observations
            record["hostTerminated"] = mini.state == .notRunning
            try checkpoint("widget-components-applied")
            let applied = try response("observation-1.json", timeout: 35)
            try require(applied["status"] as? String == "READY", "The real nonce/revision and individually observed updated components did not qualify.")

            record["cleanup"] = try removeWidgetComponents(named: instanceName)
            removed = true
            XCUIDevice.shared.orientation = prior
            try require(wait(25) { self.widgetFamilyOrientationName() == priorName && self.widgetFamilyScreenMatches(priorName) },
                        "The actual initial orientation was not restored.")
            record["orientationRestoration"] = widgetFamilyRestoration(priorName)
            capture(springboard, "widget-components-restored")
            restored = true
            try checkpoint("widget-components-complete")
            let completion = try response("completion.json", timeout: 30)
            try require(completion["status"] as? String == "EXECUTED_PASS", "Final component/source/container/cleanup qualification did not pass.")
            record["status"] = "EXECUTED_PASS"
        } catch {
            record["status"] = "FAILED"; record["error"] = String(describing: error)
            throw error
        }
    }
