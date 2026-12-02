import XCTest

@MainActor
final class MotionUITests: XCTestCase {
    private var app: XCUIApplication!
    private var originalReduceMotion: Bool?

    override func tearDown() async throws {
        if let originalReduceMotion {
            setSystemReduceMotion(originalReduceMotion)
        }
        XCUIDevice.shared.orientation = .portrait
        // Preserve an assertion failure while ending this test-owned process;
        // the next cold launch must not inherit a failed case's live application.
        app?.terminate()
    }

    private func setSystemReduceMotion(_ enabled: Bool) {
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.activate()
        let toggle = settings.switches["Reduce Motion"]
        if !toggle.waitForExistence(timeout: 2) {
            let accessibility = settings.staticTexts["Accessibility"].firstMatch
            for _ in 0..<6 {
                if accessibility.exists && accessibility.isHittable { break }
                if settings.tables.firstMatch.exists { settings.tables.firstMatch.swipeUp() }
                else { settings.swipeUp() }
            }
            XCTAssertTrue(accessibility.waitForExistence(timeout: 5))
            accessibility.tap()
            let motion = settings.staticTexts["Motion"].firstMatch
            XCTAssertTrue(motion.waitForExistence(timeout: 5)); motion.tap()
        }
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        guard let initialValue = toggle.value as? String,
              initialValue == "0" || initialValue == "1" else {
            XCTFail("Reduce Motion did not expose a native 0/1 value")
            return
        }
        let wasEnabled = initialValue == "1"
        if originalReduceMotion == nil { originalReduceMotion = wasEnabled }
        if wasEnabled != enabled {
            let frame = toggle.frame
            guard toggle.isHittable, frame.width.isFinite, frame.height.isFinite,
                  frame.width > 0, frame.height > 0 else {
                XCTFail("Reduce Motion has no hittable switch frame")
                return
            }
            // Settings exposes the whole row as the switch; its center can miss the control.
            let inset = min(frame.height, frame.width / 2)
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5))
                .withOffset(CGVector(dx: -inset, dy: 0)).tap()
        }
        let expectedValue = enabled ? "1" : "0"
        let changed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", expectedValue), object: toggle)
        guard XCTWaiter.wait(for: [changed], timeout: 5) == .completed else {
            XCTFail("Reduce Motion did not reach \(expectedValue); actual: \(String(describing: toggle.value))")
            return
        }
        app.activate()
    }

    override func setUp() async throws {
        continueAfterFailure = false
        originalReduceMotion = nil
        app = XCUIApplication()
        app.launchArguments = ["--reset-motion", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        XCTAssertTrue(app.buttons["proof-thinking"].waitForExistence(timeout: 10))
    }

    private func waitForGeometry(_ value: String, timeout: TimeInterval = 5) {
        let state = app.staticTexts["proof-geometry-state"]
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", value), object: state)
        let result = XCTWaiter.wait(for: [expectation], timeout: timeout)
        if result != .completed {
            let receipt = app.staticTexts["proof-action-receipt"]
            XCTFail("Expected geometry: \(value); actual geometry: \(state.label); status: \(String(describing: state.value)); native action receipt: \(String(describing: receipt.value))")
        }
    }

    private func waitForOrientation(landscape: Bool, timeout: TimeInterval = 5) {
        let state = app.staticTexts["proof-geometry-state"]
        let expected = landscape ? "orientation=landscape" : "orientation=portrait"
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS %@", expected), object: state)
        let result = XCTWaiter.wait(for: [expectation], timeout: timeout)
        if result != .completed {
            let receipt = app.staticTexts["proof-action-receipt"]
            XCTFail("Expected \(expected); actual geometry: \(state.label); status: \(String(describing: state.value)); native action receipt: \(String(describing: receipt.value))")
        }
    }

    private func selectPreset(_ title: String, id: String) {
        app.buttons["hanlin-chat-motion-preset"].tap()
        app.buttons[title].tap()
        let receipt = app.staticTexts["proof-persisted-preset"]
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", id), object: receipt)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 5), .completed)
    }

    private func attach(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }

    private func receiptField(_ key: String, in raw: String?) -> String? {
        guard let raw else { return nil }
        for part in raw.split(separator: ";") {
            let pair = part.split(separator: "=", maxSplits: 1)
            if pair.count == 2, pair[0] == key { return String(pair[1]) }
        }
        return nil
    }

    func testAAllFivePresetsTwentyCompleteCyclesEach() {
        let presets = [("Smooth and relaxed", "v1.relaxed"), ("Height reveal", "v1.height-reveal"),
            ("Gentle squeeze", "v1.gentle-squeeze"), ("Quiet fade", "v1.quiet-fade"), ("No animations", "v1.none")]
        for (title, id) in presets {
            selectPreset(title, id: id)
            for cycle in 0..<20 {
                app.buttons["proof-thinking"].tap(); waitForGeometry("expanded")
                XCTAssertTrue(app.staticTexts["proof-summary"].exists)
                if cycle == 0 { attach("\(id)-expanded") }
                app.buttons["proof-thinking"].tap(); waitForGeometry("collapsed")
                XCTAssertFalse(app.staticTexts["proof-summary"].exists)
            }
            attach("\(id)-closed-after20")
        }
        app.buttons["proof-save-timeline"].tap()
    }

    func testBRapidReversalPresetSwitchAndPersistence() {
        waitForGeometry("collapsed")
        let toggle = app.buttons["proof-thinking"]
        XCTAssertTrue(toggle.isHittable)
        // One authentic native expand/collapse prewarm so SwiftUI disclosure
        // layout caches are warm before the rapid 3-burst gesture.
        toggle.tap()
        waitForGeometry("expanded")
        XCTAssertTrue(app.staticTexts["proof-summary"].exists)
        toggle.tap()
        waitForGeometry("collapsed")
        XCTAssertFalse(app.staticTexts["proof-summary"].exists)

        let state = app.staticTexts["proof-geometry-state"]
        let receiptElement = app.staticTexts["proof-action-receipt"]
        let baselineValue = receiptElement.value as? String
        let baselineAttachment = XCTAttachment(string: "Pre-burst baseline: \(String(describing: baselineValue)); geometry: \(state.label)")
        baselineAttachment.name = "original-toggle-prewarm-baseline-receipt"
        baselineAttachment.lifetime = .keepAlways
        add(baselineAttachment)
        let baselineActions = Int(receiptField("actions", in: baselineValue) ?? "") ?? -1
        XCTAssertEqual(baselineActions, 2,
                       "Prewarm expand/collapse must record exactly two actions: \(String(describing: baselineValue))")
        XCTAssertEqual(receiptField("expanded", in: baselineValue), "false",
                       "Prewarm must finish collapsed before rapid 3-burst: \(String(describing: baselineValue))")
        XCTAssertEqual(state.label, "collapsed")

        toggle.tap(withNumberOfTaps: 3, numberOfTouches: 1)
        let rapidValue = receiptElement.value as? String
        let receipt = XCTAttachment(string: "Triple tap delivered: \(String(describing: rapidValue)); geometry: \(state.label)")
        receipt.name = "original-toggle-rapid-action-receipt"
        receipt.lifetime = .keepAlways
        add(receipt)
        let afterActions = Int(receiptField("actions", in: rapidValue) ?? "") ?? -1
        XCTAssertEqual(afterActions - baselineActions, 3,
                       "The original production button must receive an exact 3-action delta: \(String(describing: rapidValue))")
        XCTAssertEqual(receiptField("expanded", in: rapidValue), "true",
                       "Three rapid actions from collapsed must end expanded: \(String(describing: rapidValue))")
        let allGaps = (receiptField("gaps", in: rapidValue) ?? "")
            .split(separator: ",").compactMap { Double($0) }
        XCTAssertEqual(allGaps.count, max(0, afterActions - 1))
        let burstGaps = Array(allGaps.dropFirst(baselineActions))
        XCTAssertEqual(burstGaps.count, 2,
                       "Three rapid actions must report two inter-action gaps: \(String(describing: rapidValue))")
        XCTAssertTrue(burstGaps.allSatisfy { $0 < 0.5 },
                      "Warm rapid multi-tap gaps must remain sub-second (<0.5s): \(String(describing: rapidValue))")
        let allIntermediate = (receiptField("intermediate", in: rapidValue) ?? "").split(separator: ",")
        let burstIntermediate = Array(allIntermediate.dropFirst(baselineActions))
        XCTAssertEqual(burstIntermediate.count, 2,
                       "Three rapid actions must report two post-first-tap intermediate checks: \(String(describing: rapidValue))")
        XCTAssertTrue(burstIntermediate.contains("true"),
                      "Rapid reversal must observe at least one later burst action at intermediate geometry: \(String(describing: rapidValue))")
        let naturalHeight = Double(receiptField("natural", in: rapidValue) ?? "") ?? 0
        XCTAssertGreaterThan(naturalHeight, 0,
                             "Prewarmed disclosure must report positive natural height: \(String(describing: rapidValue))")
        let allVisible = (receiptField("actionVisible", in: rapidValue) ?? "")
            .split(separator: ",").compactMap { Double($0) }
        let burstVisible = Array(allVisible.dropFirst(baselineActions))
        XCTAssertEqual(burstVisible.count, 3,
                       "Three rapid actions must capture visible height at each action: \(String(describing: rapidValue))")
        XCTAssertLessThan(burstVisible.first ?? 999, 0.25,
                          "First burst action must begin from collapsed geometry: \(String(describing: rapidValue))")
        XCTAssertTrue(burstVisible.dropFirst().contains(where: { $0 > 0.25 && $0 < naturalHeight + 6 - 0.5 }),
                      "At least one later burst action must overlap intermediate rendered height: \(String(describing: rapidValue))")

        waitForGeometry("expanded")
        selectPreset("Height reveal", id: "v1.height-reveal")
        waitForGeometry("expanded")
        // An identifier on the whole native DisclosureGroup propagates to its
        // output and masks proof-tool-output. Address the actual header by label.
        app.buttons["Repeated tool name"].tap()
        XCTAssertTrue(app.staticTexts["proof-tool-output"].waitForExistence(timeout: 5))
        toggle.tap(); waitForGeometry("collapsed"); toggle.tap(); waitForGeometry("expanded")
        XCTAssertTrue(app.staticTexts["proof-tool-output"].exists)
        app.buttons["proof-count"].tap(); app.buttons["proof-count"].tap(); app.buttons["proof-count"].tap()
        waitForGeometry("expanded")
        // Negative scroll/drag check: immediate touch-down must still cancel the
        // button tap and scroll the transcript when a vertical drag starts on it.
        app.buttons["proof-long"].tap()
        app.buttons["proof-type"].tap()
        waitForGeometry("expanded")
        XCTAssertTrue(toggle.isHittable)
        let beforeDragValue = receiptElement.value as? String
        let beforeDragActions = Int(receiptField("actions", in: beforeDragValue) ?? "") ?? -1
        let beforeScrollY = Double(receiptField("scrollY", in: beforeDragValue) ?? "") ?? 0
        let dragStart = toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        dragStart.press(forDuration: 0.05, thenDragTo: dragStart.withOffset(CGVector(dx: 0, dy: -120)))
        let afterDragValue = receiptElement.value as? String
        let afterDragActions = Int(receiptField("actions", in: afterDragValue) ?? "") ?? -1
        let afterScrollY = Double(receiptField("scrollY", in: afterDragValue) ?? "") ?? 0
        let dragReceipt = XCTAttachment(string: "before=\(String(describing: beforeDragValue)); after=\(String(describing: afterDragValue))")
        dragReceipt.name = "scroll-drag-from-toggle-receipt"
        dragReceipt.lifetime = .keepAlways
        add(dragReceipt)
        XCTAssertEqual(beforeDragActions, afterActions + 2,
                       "Pre-drag actions must match prewarm + 3-burst + single cycle: \(String(describing: beforeDragValue))")
        XCTAssertEqual(afterDragActions, beforeDragActions,
                       "Dragging from ToggleButton must cancel the button touch without toggling: \(String(describing: afterDragValue))")
        XCTAssertEqual(receiptField("expanded", in: afterDragValue), "true",
                       "Dragging from ToggleButton must preserve expanded state: \(String(describing: afterDragValue))")
        XCTAssertGreaterThan(afterScrollY, beforeScrollY + 20,
                             "Containing ScrollView must still scroll when a vertical drag starts on ToggleButton: before=\(beforeScrollY) after=\(afterScrollY)")
        app.terminate()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        XCTAssertEqual(app.staticTexts["proof-persisted-preset"].label, "v1.height-reveal")
        app.terminate(); app.launchArguments.append("--invalid-motion"); app.launch()
        XCTAssertEqual(app.staticTexts["proof-persisted-preset"].label, "v1.relaxed")
        setSystemReduceMotion(true)
        XCTAssertEqual(app.staticTexts["proof-effective-motion"].label, "shimmer=false;numeric=false")
        app.buttons["proof-thinking"].tap(); waitForGeometry("expanded")
        app.buttons["proof-thinking"].tap(); waitForGeometry("collapsed")
        attach("reduce-motion-static")
    }

    func testCReadableLongContentRTLTypeOrientationAndCompletion() {
        app.buttons["proof-long"].tap(); app.buttons["proof-rtl"].tap()
        app.buttons["proof-type"].tap()
        app.buttons["proof-thinking"].tap(); waitForGeometry("expanded")
        attach("long-rtl-accessibility-type-portrait")
        XCUIDevice.shared.orientation = .landscapeLeft
        waitForOrientation(landscape: true)
        waitForGeometry("expanded"); attach("long-rtl-accessibility-type-landscape")
        let fullScreen = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        fullScreen.name = "long-rtl-accessibility-type-landscape-full-screen"
        fullScreen.lifetime = .keepAlways
        add(fullScreen)
        app.buttons["proof-finish"].tap()
        XCTAssertEqual(app.staticTexts["proof-effective-motion"].label, "shimmer=false;numeric=true")
        XCUIDevice.shared.orientation = .portrait
        waitForOrientation(landscape: false)
        waitForGeometry("expanded")
        let toggle = app.buttons["proof-thinking"]
        XCTAssertTrue(toggle.isHittable)
        toggle.tap(); waitForGeometry("collapsed")
        attach("completed-closed-portrait")
    }

    private struct RapidInputSample: Codable {
        let control: String
        let uptime: TimeInterval
        let wasExpanded: Bool?
        let isExpanded: Bool?
        let visibleHeight: Double?
        let naturalHeight: Double?
    }

    private struct ScrollTouchConfiguration: Codable, Equatable {
        let phase: String
        let originalDelaysContentTouches: Bool
        let delaysContentTouches: Bool
        let canCancelContentTouches: Bool
        let isScrollEnabled: Bool
    }

    private struct RapidInputReport: Encodable {
        let diagnosticOnly: Bool
        let phase: String
        let scrollConfiguration: ScrollTouchConfiguration
        let control: String
        let delivery: String
        let expectedActions: Int
        let observedActions: Int
        let observationSemantics: String
        let receiptLabel: String
        let receiptObservedThree: Bool
        let actionTimeGaps: [TimeInterval]
        let laterActionsAtIntermediateGeometry: [Bool]
        let samples: [RapidInputSample]
    }

    // Passing this method means the observations were retained, not that rapid
    // reversal passed. B still requires the original production button's exact
    // three callbacks. Coordinate taps may idle between actions: retain actual
    // uptime gaps and pre-action geometry instead of silently calling them rapid.
    func testDRapidInputDiagnosticOnly() throws {
        app.terminate()
        app.launchArguments.append("--rapid-input-diagnostic")
        app.launch()
        let receipt = app.staticTexts["rapid-input-receipt"]
        XCTAssertTrue(receipt.waitForExistence(timeout: 10))
        let cases = [
            ("rapid-native-outside", "multi-tap"),
            ("rapid-native-scroll", "multi-tap"),
            ("rapid-native-plain", "multi-tap"),
            ("rapid-production-static", "multi-tap"),
            ("rapid-production-animated", "multi-tap"),
            ("rapid-production-animated", "independent-coordinate-taps")
        ]
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        var reports: [RapidInputReport] = []
        let configurationElement = app.staticTexts["rapid-scroll-configuration"]
        let configurationToggle = app.buttons["rapid-scroll-delay-toggle"]
        var baselineConfiguration: ScrollTouchConfiguration?
        var changedTouchDelay = false
        defer {
            if changedTouchDelay && configurationToggle.exists {
                configurationToggle.tap()
            }
        }

        for phase in ["native-default", "immediate-touch-down"] {
            if phase == "immediate-touch-down" {
                configurationToggle.tap()
                changedTouchDelay = true
            }
            let configurationSnapshot = try configurationElement.snapshot()
            XCTAssertEqual(configurationSnapshot.label, phase,
                           "The actual containing UIScrollView must report the requested diagnostic phase")
            let configurationRaw = try XCTUnwrap(configurationSnapshot.value as? String)
            let configuration = try JSONDecoder().decode(ScrollTouchConfiguration.self,
                                                          from: Data(configurationRaw.utf8))
            XCTAssertEqual(configuration.phase, phase)
            let configurationAttachment = XCTAttachment(string: configurationRaw)
            configurationAttachment.name = "rapid-scroll-configuration-\(phase)"
            configurationAttachment.lifetime = .keepAlways
            add(configurationAttachment)
            XCTAssertTrue(configuration.canCancelContentTouches,
                          "Scroll cancellation must remain enabled during this experiment")
            XCTAssertTrue(configuration.isScrollEnabled)
            if let baselineConfiguration {
                XCTAssertEqual(configuration.originalDelaysContentTouches,
                               baselineConfiguration.originalDelaysContentTouches)
                XCTAssertEqual(configuration.canCancelContentTouches,
                               baselineConfiguration.canCancelContentTouches)
                XCTAssertFalse(configuration.delaysContentTouches)
            } else {
                baselineConfiguration = configuration
                XCTAssertEqual(configuration.delaysContentTouches,
                               configuration.originalDelaysContentTouches)
            }

            for (identifier, delivery) in cases {
                app.buttons["rapid-input-reset"].tap()
                let geometryElement = app.staticTexts["rapid-input-geometry"]
                let geometryReceiptElement = app.staticTexts["rapid-input-geometry-receipt"]
                // Reset is a setup transition, not an input-delivery deadline.
                // Allow the original disclosure to close before the next gesture;
                // keep the post-gesture action receipt a single native snapshot.
                let resetExpectation = XCTNSPredicateExpectation(
                    predicate: NSPredicate(format: "label == %@", "static=collapsed;animated=collapsed"),
                    object: geometryElement)
                let resetResult = XCTWaiter.wait(for: [resetExpectation], timeout: 5)
                let geometrySnapshot = try geometryElement.snapshot()
                let geometryReceiptSnapshot = try geometryReceiptElement.snapshot()
                let baseline = XCTAttachment(string:
                    "\(geometrySnapshot.label); geometry=\(String(describing: geometryReceiptSnapshot.value))")
                baseline.name = "\(phase)-\(identifier)-\(delivery)-reset-baseline"
                baseline.lifetime = .keepAlways
                add(baseline)
                XCTAssertEqual(resetResult, .completed,
                               "The original disclosure must finish reset within five seconds: \(geometrySnapshot.label)")
                XCTAssertEqual(geometrySnapshot.label, "static=collapsed;animated=collapsed")
                let button = app.buttons[identifier]
                XCTAssertTrue(button.isHittable)
                if delivery == "multi-tap" {
                    button.tap(withNumberOfTaps: 3, numberOfTouches: 1)
                } else {
                    let coordinate = button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                    for _ in 0..<3 { coordinate.tap() }
                }
                let receiptSnapshot = try receipt.snapshot()
                let raw = try XCTUnwrap(receiptSnapshot.value as? String)
                let samples = try JSONDecoder().decode([RapidInputSample].self, from: Data(raw.utf8))
                let observedLabelCount = try XCTUnwrap(Int(receiptSnapshot.label))
                XCTAssertEqual(observedLabelCount, samples.count,
                               "The receipt label and samples must describe the same native snapshot")
                let receiptObservedThree = observedLabelCount == 3
                XCTAssertTrue(samples.allSatisfy { $0.control == identifier })
                let gaps = zip(samples.dropFirst(), samples).map { $0.0.uptime - $0.1.uptime }
                let intermediate = samples.dropFirst().map { sample in
                    guard let visible = sample.visibleHeight, let natural = sample.naturalHeight,
                          natural > 0 else { return false }
                    return visible > 0.5 && visible < natural + 6 - 0.5
                }
                let report = RapidInputReport(diagnosticOnly: true, phase: phase,
                    scrollConfiguration: configuration, control: identifier, delivery: delivery,
                    expectedActions: 3, observedActions: samples.count,
                    observationSemantics: "single-native-snapshot-after-gesture;not-a-five-second-delivery-deadline",
                    receiptLabel: receiptSnapshot.label, receiptObservedThree: receiptObservedThree,
                    actionTimeGaps: gaps, laterActionsAtIntermediateGeometry: intermediate, samples: samples)
                reports.append(report)
                let attachment = XCTAttachment(string: String(decoding: try encoder.encode(report), as: UTF8.self))
                attachment.name = "\(phase)-\(identifier)-\(delivery)-input-observations"
                attachment.lifetime = .keepAlways
                add(attachment)
            }
            attach("rapid-input-\(phase)")
        }

        configurationToggle.tap()
        changedTouchDelay = false
        let restoredSnapshot = try configurationElement.snapshot()
        XCTAssertEqual(restoredSnapshot.label, "native-default")
        let restoredRaw = try XCTUnwrap(restoredSnapshot.value as? String)
        let restoredConfiguration = try JSONDecoder().decode(ScrollTouchConfiguration.self,
                                                              from: Data(restoredRaw.utf8))
        XCTAssertEqual(restoredConfiguration, try XCTUnwrap(baselineConfiguration),
                       "The probe must restore the original scroll-view configuration")
        let restoredAttachment = XCTAttachment(string: restoredRaw)
        restoredAttachment.name = "rapid-scroll-configuration-restored"
        restoredAttachment.lifetime = .keepAlways
        add(restoredAttachment)

        let attachment = XCTAttachment(string: String(decoding: try encoder.encode(reports), as: UTF8.self))
        attachment.name = "rapid-input-diagnostic-only"
        attachment.lifetime = .keepAlways
        add(attachment)
    }


    private struct DefaultToggleAction: Decodable {
        let sequence: Int
        let expanded: Bool
        let uptime: TimeInterval
    }

    private struct DefaultToggleRenderSample: Decodable {
        let sequence: Int
        let expanded: Bool
        let animationIsNil: Bool
        let matchesExpected: Bool
        let matchesOpening: Bool
        let matchesClosing: Bool
        let disablesAnimations: Bool
        let configuredDuration: Double
        let environmentReduceMotion: Bool
        let systemReduceMotion: Bool
        let animationDescription: String
    }

    private struct DefaultToggleReceipt: Decodable {
        let identity: String
        let expanded: Bool
        let chunk: Int
        let storedID: String?
        let environmentReduceMotion: Bool
        let systemReduceMotion: Bool
        let openingDuration: Double
        let closingDuration: Double
        let actions: [DefaultToggleAction]
        let renderSamples: [DefaultToggleRenderSample]
    }

    private func launchDefaultToggleProof() {
        app.terminate()
        app.launchArguments.append("--default-toggle-proof")
        app.launch()
        XCTAssertTrue(app.buttons["default-toggle-button"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["default-toggle-transaction-receipt"].waitForExistence(timeout: 5))
    }

    private func defaultToggleReceipt(_ name: String) throws -> DefaultToggleReceipt {
        let snapshot = try app.staticTexts["default-toggle-transaction-receipt"].snapshot()
        let raw = try XCTUnwrap(snapshot.value as? String)
        let receipt = try JSONDecoder().decode(DefaultToggleReceipt.self, from: Data(raw.utf8))
        XCTAssertEqual(snapshot.label, "actions=\(receipt.actions.count);expanded=\(receipt.expanded);systemReduceMotion=\(receipt.systemReduceMotion);environmentReduceMotion=\(receipt.environmentReduceMotion)")
        let attachment = XCTAttachment(string: raw)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        return receipt
    }

    private func waitForDefaultToggle(actions: Int, expanded: Bool) {
        let receipt = app.staticTexts["default-toggle-transaction-receipt"]
        let expected = "actions=\(actions);expanded=\(expanded);"
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label BEGINSWITH %@", expected), object: receipt)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 5), .completed)
    }

    private func waitForDefaultSystemReduceMotion(_ enabled: Bool) {
        let receipt = app.staticTexts["default-toggle-transaction-receipt"]
        let value = enabled ? "true" : "false"
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label ENDSWITH %@",
                "systemReduceMotion=\(value);environmentReduceMotion=\(value)"),
            object: receipt)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 5), .completed)
    }

    private func assertDefaultToggleSample(
        _ sample: DefaultToggleRenderSample, sequence: Int, expanded: Bool,
        duration: Double, reduceMotion: Bool, file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertEqual(sample.sequence, sequence, file: file, line: line)
        XCTAssertEqual(sample.expanded, expanded, file: file, line: line)
        XCTAssertEqual(sample.configuredDuration, duration, accuracy: 0.000_001, file: file, line: line)
        XCTAssertEqual(sample.animationIsNil, duration == 0, file: file, line: line)
        XCTAssertTrue(sample.matchesExpected, sample.animationDescription, file: file, line: line)
        XCTAssertEqual(sample.environmentReduceMotion, reduceMotion, file: file, line: line)
        XCTAssertEqual(sample.systemReduceMotion, reduceMotion, file: file, line: line)
        if duration > 0 {
            XCTAssertFalse(sample.disablesAnimations, file: file, line: line)
            XCTAssertEqual(sample.matchesOpening, expanded, file: file, line: line)
            XCTAssertEqual(sample.matchesClosing, !expanded, file: file, line: line)
        }
    }

    func testEDefaultToggleSavedNoneUsesNilActionTransaction() throws {
        launchDefaultToggleProof()
        setSystemReduceMotion(false)
        waitForDefaultSystemReduceMotion(false)
        selectPreset("No animations", id: "v1.none")
        let baseline = try defaultToggleReceipt("default-none-baseline")
        XCTAssertTrue(baseline.actions.isEmpty)
        XCTAssertTrue(baseline.renderSamples.isEmpty)
        XCTAssertEqual(baseline.storedID, "v1.none")
        let collapsedFooterY = app.staticTexts["default-toggle-footer"].frame.minY

        app.buttons["default-toggle-button"].tap()
        waitForDefaultToggle(actions: 1, expanded: true)
        XCTAssertTrue(app.buttons["default-toggle-content-action"].isHittable)
        let expanded = try defaultToggleReceipt("default-none-expanded")
        XCTAssertEqual(app.staticTexts["default-toggle-footer"].frame.minY - collapsedFooterY, 150, accuracy: 2)
        XCTAssertEqual(expanded.renderSamples.count, 1)
        assertDefaultToggleSample(try XCTUnwrap(expanded.renderSamples.last),
                                  sequence: 1, expanded: true, duration: 0, reduceMotion: false)
        app.buttons["default-toggle-button"].tap()
        waitForDefaultToggle(actions: 2, expanded: false)
        XCTAssertFalse(app.buttons["default-toggle-content-action"].exists)
        let collapsed = try defaultToggleReceipt("default-none-collapsed")
        XCTAssertEqual(app.staticTexts["default-toggle-footer"].frame.minY, collapsedFooterY, accuracy: 2)
        XCTAssertEqual(collapsed.renderSamples.count, 2)
        assertDefaultToggleSample(try XCTUnwrap(collapsed.renderSamples.last),
                                  sequence: 2, expanded: false, duration: 0, reduceMotion: false)
        XCTAssertEqual(collapsed.identity, baseline.identity)
        XCTAssertEqual(collapsed.storedID, "v1.none")
        attach("default-none-final")
    }

    func testFDefaultToggleUsesOpeningAndClosingMotionDuringUpdates() throws {
        launchDefaultToggleProof()
        setSystemReduceMotion(false)
        waitForDefaultSystemReduceMotion(false)
        selectPreset("Smooth and relaxed", id: "v1.relaxed")
        let baseline = try defaultToggleReceipt("default-relaxed-baseline")
        let collapsedFooterY = app.staticTexts["default-toggle-footer"].frame.minY
        let toggle = app.buttons["default-toggle-button"]

        toggle.tap()
        waitForDefaultToggle(actions: 1, expanded: true)
        let opening = try defaultToggleReceipt("default-relaxed-opening")
        XCTAssertEqual(app.staticTexts["default-toggle-footer"].frame.minY - collapsedFooterY, 150, accuracy: 2)
        assertDefaultToggleSample(try XCTUnwrap(opening.renderSamples.last),
                                  sequence: 1, expanded: true, duration: 0.410, reduceMotion: false)
        let contentIdentity = app.staticTexts["default-toggle-content-identity"].label
        XCTAssertFalse(contentIdentity.isEmpty)
        app.buttons["default-toggle-content-action"].tap()
        XCTAssertEqual(app.buttons["default-toggle-content-action"].label, "Content action 1")
        app.buttons["default-toggle-append"].tap()
        XCTAssertTrue(app.staticTexts["default-toggle-content"].label.contains("Stream chunk 1"))
        let streamed = try defaultToggleReceipt("default-relaxed-stream-update")
        XCTAssertEqual(streamed.chunk, 1)
        XCTAssertEqual(streamed.actions.count, 1)
        XCTAssertEqual(streamed.renderSamples.count, 1,
                       "A text update must not be reported as another disclosure action")
        XCTAssertEqual(app.staticTexts["default-toggle-content-identity"].label, contentIdentity)

        toggle.tap()
        waitForDefaultToggle(actions: 2, expanded: false)
        let closing = try defaultToggleReceipt("default-relaxed-closing")
        XCTAssertEqual(app.staticTexts["default-toggle-footer"].frame.minY, collapsedFooterY, accuracy: 2)
        assertDefaultToggleSample(try XCTUnwrap(closing.renderSamples.last),
                                  sequence: 2, expanded: false, duration: 0.300, reduceMotion: false)
        XCTAssertFalse(app.buttons["default-toggle-content-action"].exists)
        toggle.tap()
        waitForDefaultToggle(actions: 3, expanded: true)
        XCTAssertEqual(app.staticTexts["default-toggle-content-identity"].label, contentIdentity)
        XCTAssertEqual(app.buttons["default-toggle-content-action"].label, "Content action 1")

        toggle.tap(withNumberOfTaps: 3, numberOfTouches: 1)
        waitForDefaultToggle(actions: 6, expanded: false)
        let rapid = try defaultToggleReceipt("default-relaxed-rapid-actions")
        let burst = Array(rapid.actions.suffix(3))
        XCTAssertEqual(burst.map(\.sequence), [4, 5, 6])
        XCTAssertEqual(burst.map(\.expanded), [false, true, false])
        let gaps = zip(burst.dropFirst(), burst).map { $0.0.uptime - $0.1.uptime }
        XCTAssertEqual(gaps.count, 2)
        XCTAssertTrue(gaps.allSatisfy { $0 >= 0 && $0 < 0.5 },
                      "Retain actual action gaps; slow coordinate delivery is not a rapid burst: \(gaps)")
        // SwiftUI may coalesce rapid render updates. The action receipt above is
        // complete; it must not be confused with one render sample for every tap.
        XCTAssertTrue(rapid.renderSamples.allSatisfy(\.matchesExpected))
        XCTAssertEqual(rapid.identity, baseline.identity)
        toggle.tap()
        waitForDefaultToggle(actions: 7, expanded: true)
        XCTAssertEqual(app.staticTexts["default-toggle-content-identity"].label, contentIdentity)
        XCTAssertEqual(app.buttons["default-toggle-content-action"].label, "Content action 1")
        XCTAssertTrue(app.staticTexts["default-toggle-content"].label.contains("Stream chunk 1"))
        attach("default-relaxed-state-after-rapid-updates")
    }

    func testGDefaultToggleFollowsLiveSystemReduceMotion() throws {
        launchDefaultToggleProof()
        setSystemReduceMotion(false)
        waitForDefaultSystemReduceMotion(false)
        selectPreset("Height reveal", id: "v1.height-reveal")
        let baseline = try defaultToggleReceipt("default-system-baseline")
        let toggle = app.buttons["default-toggle-button"]
        toggle.tap()
        waitForDefaultToggle(actions: 1, expanded: true)
        let animated = try defaultToggleReceipt("default-system-initial-opening")
        assertDefaultToggleSample(try XCTUnwrap(animated.renderSamples.last),
                                  sequence: 1, expanded: true, duration: 0.450, reduceMotion: false)
        let contentIdentity = app.staticTexts["default-toggle-content-identity"].label

        // The app remains mounted while the original helper operates the real
        // Settings switch. tearDown restores its observed original value.
        setSystemReduceMotion(true)
        waitForDefaultSystemReduceMotion(true)
        toggle.tap()
        waitForDefaultToggle(actions: 2, expanded: false)
        let reducedClosing = try defaultToggleReceipt("default-system-reduced-closing")
        assertDefaultToggleSample(try XCTUnwrap(reducedClosing.renderSamples.last),
                                  sequence: 2, expanded: false, duration: 0, reduceMotion: true)
        XCTAssertEqual(reducedClosing.storedID, "v1.height-reveal")
        toggle.tap()
        waitForDefaultToggle(actions: 3, expanded: true)
        let reducedOpening = try defaultToggleReceipt("default-system-reduced-opening")
        assertDefaultToggleSample(try XCTUnwrap(reducedOpening.renderSamples.last),
                                  sequence: 3, expanded: true, duration: 0, reduceMotion: true)
        XCTAssertEqual(app.staticTexts["default-toggle-content-identity"].label, contentIdentity)

        setSystemReduceMotion(false)
        waitForDefaultSystemReduceMotion(false)
        toggle.tap()
        waitForDefaultToggle(actions: 4, expanded: false)
        let restored = try defaultToggleReceipt("default-system-restored-closing")
        assertDefaultToggleSample(try XCTUnwrap(restored.renderSamples.last),
                                  sequence: 4, expanded: false, duration: 0.330, reduceMotion: false)
        XCTAssertEqual(restored.identity, baseline.identity)
        XCTAssertEqual(restored.storedID, "v1.height-reveal")
        attach("default-system-motion-restored")
    }
}
