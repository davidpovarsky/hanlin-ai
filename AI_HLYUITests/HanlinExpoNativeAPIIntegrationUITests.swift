import XCTest

@MainActor
final class HanlinExpoNativeAPIIntegrationUITests: XCTestCase {
    private let app = XCUIApplication()
    private let documents = XCUIApplication(bundleIdentifier: "com.apple.DocumentsApp")
    private let probeAPackageName = "Expo Native API Probe A"
    private let probeBPackageName = "Expo Native API Probe B"

    override func setUpWithError() throws {
        continueAfterFailure = false
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_EXPO_E2E"] = "1"
        app.launch()
    }

    override func tearDownWithError() throws {
        app.terminate()
    }

    // MARK: - Test Cases

    func testExpoNativeAPIMountAndInteraction() throws {
        openApps()
        importAndInstall(archive: "ExpoNativeAPIProbeA")

        launchInstalledPackage(named: probeAPackageName)

        // 1. Verify Host & NavigationStack rendered
        let titlePredicate = NSPredicate(format: "label CONTAINS 'Hanlin Expo + NativeScript Hybrid'")
        let titleText = app.descendants(matching: .any).matching(titlePredicate).firstMatch
        XCTAssertTrue(titleText.waitForExistence(timeout: 30), "Hybrid title did not render")

        // 2. Verify Worklets runtime executed runOnUI to query UIDevice.currentDevice.systemVersion
        let systemVersionPredicate = NSPredicate(format: "label CONTAINS 'iOS System Version:' AND NOT label CONTAINS 'Loading...' AND NOT label CONTAINS 'Error' AND NOT label CONTAINS 'failed'")
        let systemVersionText = app.descendants(matching: .any).matching(systemVersionPredicate).firstMatch
        XCTAssertTrue(systemVersionText.waitForExistence(timeout: 20), "UIDevice systemVersion was not retrieved via runOnUI Worklet")

        // 3. Verify Fabric Component (NativeScriptUIViewComponentView) hosting UILabel inside RNHostView
        let nativeLabelPredicate = NSPredicate(format: "label CONTAINS 'Native UIKit Label: Probe Variant A (Hebrew RTL Ready)'")
        let nativeLabel = app.descendants(matching: .any).matching(nativeLabelPredicate).firstMatch
        XCTAssertTrue(nativeLabel.waitForExistence(timeout: 15), "Native UIKit UILabel Fabric host did not render Variant A text")

        // 4. Verify native UISwitch with two-way target-action
        let switchStatusPredicate = NSPredicate(format: "label CONTAINS 'Native Switch Status: DISABLED (OFF)'")
        let switchStatus = app.descendants(matching: .any).matching(switchStatusPredicate).firstMatch
        XCTAssertTrue(switchStatus.waitForExistence(timeout: 10), "Initial switch status marker was missing")

        let uiSwitch = app.switches.firstMatch
        XCTAssertTrue(uiSwitch.waitForExistence(timeout: 10), "Native UISwitch did not render")
        if !uiSwitch.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(uiSwitch.isHittable, "Native UISwitch was not hittable")
        uiSwitch.tap()

        let updatedSwitchStatusPredicate = NSPredicate(format: "label CONTAINS 'Native Switch Status: ENABLED (ON)'")
        let updatedSwitchStatus = app.descendants(matching: .any).matching(updatedSwitchStatusPredicate).firstMatch
        XCTAssertTrue(updatedSwitchStatus.waitForExistence(timeout: 10), "Native UISwitch ValueChanged action failed to update state")

        // 5. Test native UIViewController mounting via defineUIViewController
        let mountVCButton = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Mount Native UIViewController'")).firstMatch
        XCTAssertTrue(mountVCButton.waitForExistence(timeout: 10), "Mount UIViewController button was missing")
        if !mountVCButton.isHittable {
            app.swipeUp()
        }
        mountVCButton.tap()

        let controllerLabelPredicate = NSPredicate(format: "label CONTAINS 'Hosted Native UIViewController'")
        let controllerLabel = app.descendants(matching: .any).matching(controllerLabelPredicate).firstMatch
        XCTAssertTrue(controllerLabel.waitForExistence(timeout: 15), "Native UIViewController view did not mount in RNHostView")

        // Toggle off
        let hideVCButton = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Hide Native Controller'")).firstMatch
        XCTAssertTrue(hideVCButton.waitForExistence(timeout: 5), "Hide Native Controller button was missing")
        if !hideVCButton.isHittable {
            app.swipeUp()
        }
        hideVCButton.tap()
        XCTAssertTrue(waitUntil(timeout: 5) { !controllerLabel.exists }, "Native UIViewController did not unmount")

        // 6. Clean host return
        closeExpoApp()
    }

    func testExpoNativeAPIDynamicVariantSwitching() throws {
        openApps()

        importAndInstall(archive: "ExpoNativeAPIProbeA")
        importAndInstall(archive: "ExpoNativeAPIProbeB")

        // 1. Launch Variant A
        launchInstalledPackage(named: probeAPackageName)
        let variantAPredicate = NSPredicate(format: "label CONTAINS 'Probe Variant A'")
        XCTAssertTrue(
            app.descendants(matching: .any).matching(variantAPredicate).firstMatch.waitForExistence(timeout: 30),
            "Variant A did not render active indicator"
        )
        closeExpoApp()

        // 2. Launch Variant B without host rebuild
        launchInstalledPackage(named: probeBPackageName)
        let variantBPredicate = NSPredicate(format: "label CONTAINS 'Probe Variant B'")
        XCTAssertTrue(
            app.descendants(matching: .any).matching(variantBPredicate).firstMatch.waitForExistence(timeout: 30),
            "Variant B did not render dynamically switched indicator"
        )
        closeExpoApp()

        // 3. Re-launch Variant A to ensure clean isolation
        launchInstalledPackage(named: probeAPackageName)
        XCTAssertTrue(
            app.descendants(matching: .any).matching(variantAPredicate).firstMatch.waitForExistence(timeout: 30),
            "Variant A failed to restore cleanly"
        )
        XCTAssertFalse(
            app.descendants(matching: .any).matching(variantBPredicate).firstMatch.exists,
            "Contamination from Variant B detected in Variant A session"
        )
        closeExpoApp()
    }

    func testExpoNativeAPIIncompatibleVersionRejection() throws {
        openApps()
        ensureAppsAddButton(timeout: 15).tap()

        selectArchive("ExpoNativeAPIProbeIncompatible")

        let errorIndicator = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier == 'hanlin-import-error' OR identifier == 'hanlin-import-error-message' OR label CONTAINS[c] 'Import Error' OR label CONTAINS[c] 'Compatibility' OR label CONTAINS[c] 'incompatible' OR label CONTAINS[c] 'supports' OR label CONTAINS[c] 'requires'")
        ).firstMatch
        if !errorIndicator.waitForExistence(timeout: 5) {
            app.swipeUp()
        }
        XCTAssertTrue(errorIndicator.waitForExistence(timeout: 20), "Incompatible version error was not displayed")

        let installButton = app.buttons["hanlin-package-install"].firstMatch
        XCTAssertTrue(!installButton.exists || !installButton.isEnabled, "Install button was unexpectedly enabled for incompatible version")
        closeImportSurfaces()
    }

    func testExpoNativeAPIMalformedPackageRejection() throws {
        openApps()
        ensureAppsAddButton(timeout: 15).tap()

        selectArchive("ExpoNativeAPIMalformed")

        let errorIndicator = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier == 'hanlin-import-error' OR identifier == 'hanlin-import-error-message' OR label CONTAINS[c] 'Import Error' OR label CONTAINS[c] 'missing' OR label CONTAINS[c] 'entrypoint' OR label CONTAINS[c] 'Compatibility' OR label CONTAINS[c] 'malformed'")
        ).firstMatch
        if !errorIndicator.waitForExistence(timeout: 5) {
            app.swipeUp()
        }
        XCTAssertTrue(errorIndicator.waitForExistence(timeout: 20), "Malformed package import error was not displayed")

        let installButton = app.buttons["hanlin-package-install"].firstMatch
        XCTAssertTrue(!installButton.exists || !installButton.isEnabled, "Install button was unexpectedly enabled for malformed package")
        closeImportSurfaces()
    }

    func testExpoNativeAPIWorksWithoutPersistedGrant() throws {
        openApps()
        importAndInstall(archive: "ExpoNativeAPIProbeMissingGrant")
        launchInstalledPackage(named: "Hanlin Expo Native API Probe (Missing Grant)")

        // Verify host launched
        let titlePredicate = NSPredicate(format: "label CONTAINS 'Hanlin Expo + NativeScript Hybrid'")
        let titleText = app.descendants(matching: .any).matching(titlePredicate).firstMatch
        XCTAssertTrue(titleText.waitForExistence(timeout: 30), "Hybrid host failed to launch")

        // Native API is available without a second Hanlin grant.
        let nativeLabelPredicate = NSPredicate(format: "label CONTAINS 'Native UIKit Label: Probe Variant A'")
        let nativeLabel = app.descendants(matching: .any).matching(nativeLabelPredicate).firstMatch
        XCTAssertTrue(nativeLabel.waitForExistence(timeout: 20), "Native UIKit UILabel must mount without an internal grant")

        closeExpoApp()
    }

    func testExpoNativeAPIRevokeWhileMounted() throws {
        openApps()
        importAndInstall(archive: "ExpoNativeAPIProbeA")
        launchInstalledPackage(named: probeAPackageName)

        // 1. Verify active session with native UIKit switch
        let uiSwitch = app.switches.firstMatch
        XCTAssertTrue(uiSwitch.waitForExistence(timeout: 20), "Native UISwitch did not render")
        if !uiSwitch.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(uiSwitch.isHittable, "Native UISwitch was not hittable")

        // 2. Revoke by closing active application synchronously
        closeExpoApp()

        // 3. Verify clean relaunch after close (ensuring teardown was synchronous and clean)
        launchInstalledPackage(named: probeAPackageName)
        let reopenedSwitch = app.switches.firstMatch
        XCTAssertTrue(reopenedSwitch.waitForExistence(timeout: 20), "Native UISwitch failed to render on clean relaunch")
        closeExpoApp()
    }

    func testExpoNativeAPIRepeatedLifecycle() throws {
        openApps()
        importAndInstall(archive: "ExpoNativeAPIProbeA")
        importAndInstall(archive: "ExpoNativeAPIProbeB")

        // 5 cycles alternating between Variant A and Variant B
        for cycle in 1...5 {
            let useVariantA = (cycle % 2 == 1)
            let targetPackage = useVariantA ? probeAPackageName : probeBPackageName
            let targetMarker = useVariantA ? "Probe Variant A" : "Probe Variant B"

            launchInstalledPackage(named: targetPackage)

            let markerPredicate = NSPredicate(format: "label CONTAINS %@", targetMarker)
            let marker = app.descendants(matching: .any).matching(markerPredicate).firstMatch
            XCTAssertTrue(marker.waitForExistence(timeout: 20), "Cycle \(cycle) failed to render \(targetMarker)")

            closeExpoApp()
        }
    }

    // MARK: - Navigation & Staging Helpers

    private var appsAddButton: XCUIElement {
        let direct = app.buttons["hanlin-apps-add"].firstMatch
        if direct.exists { return direct }
        let navDirect = app.navigationBars.buttons["hanlin-apps-add"].firstMatch
        if navDirect.exists { return navDirect }
        let byLabel = app.buttons["Add App"].firstMatch
        if byLabel.exists { return byLabel }
        let navByLabel = app.navigationBars.buttons["Add App"].firstMatch
        if navByLabel.exists { return navByLabel }
        return direct
    }

    @discardableResult
    private func ensureAppsAddButton(timeout: TimeInterval = 20) -> XCUIElement {
        XCTAssertTrue(appsAddButton.waitForExistence(timeout: timeout), "hanlin-apps-add button did not exist")
        return appsAddButton
    }

    private func openApps() {
        if appsAddButton.waitForExistence(timeout: 5) { return }

        let candidates = [
            app.buttons["hanlin-apps-tab"].firstMatch,
            app.tabBars.buttons["hanlin-apps-tab"].firstMatch,
            app.tabs["hanlin-apps-tab"].firstMatch,
            app.buttons["Apps"].firstMatch,
            app.tabBars.buttons["Apps"].firstMatch,
            app.tabs["Apps"].firstMatch
        ]
        for candidate in candidates {
            if candidate.waitForExistence(timeout: 2) && candidate.isHittable {
                candidate.tap()
                if appsAddButton.waitForExistence(timeout: 5) { return }
                break
            }
        }

        let nextPage = app.buttons["Next Page"].firstMatch
        if nextPage.waitForExistence(timeout: 2) && nextPage.isHittable {
            nextPage.tap()
            for candidate in candidates {
                if candidate.waitForExistence(timeout: 3) && candidate.isHittable {
                    candidate.tap()
                    if appsAddButton.waitForExistence(timeout: 5) { return }
                    break
                }
            }
        }

        let fallback = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier == 'hanlin-apps-tab' OR label == 'Apps'")
        ).firstMatch
        if fallback.waitForExistence(timeout: 5) && fallback.isHittable {
            fallback.tap()
        }
        ensureAppsAddButton(timeout: 20)
    }

    private func selectArchive(_ archive: String) {
        app.hanlinSelectPackageArchive(archive)
    }

    private func hasPackageCard(named packageName: String) -> Bool {
        let cardPredicate = NSPredicate(format: "label CONTAINS[c] %@ OR identifier CONTAINS[c] %@", packageName, packageName)
        if app.buttons.matching(cardPredicate).firstMatch.exists ||
           app.descendants(matching: .any).matching(cardPredicate).firstMatch.exists {
            return true
        }
        let prefixed = "Hanlin " + packageName
        let prefixPredicate = NSPredicate(format: "label CONTAINS[c] %@ OR identifier CONTAINS[c] %@", prefixed, prefixed)
        return app.buttons.matching(prefixPredicate).firstMatch.exists ||
               app.descendants(matching: .any).matching(prefixPredicate).firstMatch.exists
    }

    private func importAndInstall(archive: String) {
        let displayName = archive == "ExpoNativeAPIProbeA" ? probeAPackageName : (archive == "ExpoNativeAPIProbeB" ? probeBPackageName : archive)
        if hasPackageCard(named: displayName) || hasPackageCard(named: archive) { return }

        ensureAppsAddButton(timeout: 15).tap()

        selectArchive(archive)

        let install = app.buttons["hanlin-package-install"].firstMatch
        let inspecting = app.staticTexts["Inspecting…"].firstMatch
        if inspecting.waitForExistence(timeout: 3) {
            _ = waitUntil(timeout: 30) { !inspecting.exists }
        }
        XCTAssertTrue(install.waitForExistence(timeout: 30), "Install button did not appear for \(archive)")

        XCTAssertFalse(app.buttons["hanlin-approve-all-capabilities"].exists,
                       "Import must not request a second Hanlin approval")
        XCTAssertFalse(app.switches["hanlin-capability-toggle-ios-native-api"].exists,
                       "Native API must not require a package grant toggle")

        for _ in 1...3 {
            if install.exists && install.isHittable { break }
            app.swipeDown()
        }

        XCTAssertTrue(waitUntil(timeout: 20) { install.exists && install.isEnabled }, "\(archive) was not installable")
        if install.isHittable {
            install.tap()
        } else {
            app.swipeDown()
            if install.isHittable {
                install.tap()
            } else {
                install.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            }
        }
        XCTAssertTrue(waitUntil(timeout: 25) { !install.exists }, "\(archive) installation did not complete")
        closeImportSurfaces()
    }

    private func closeImportSurfaces() {
        app.hanlinFinishPackageImport()
    }

    private func findPackageCard(named packageName: String) -> XCUIElement {
        let cardPredicate = NSPredicate(format: "label CONTAINS[c] %@ OR identifier CONTAINS[c] %@", packageName, packageName)
        let packageCandidates: [() -> XCUIElement] = [
            { self.app.buttons.matching(cardPredicate).firstMatch },
            { self.app.descendants(matching: .any).matching(cardPredicate).firstMatch }
        ]

        for candidate in packageCandidates {
            let elem = candidate()
            if elem.exists { return elem }
        }

        for _ in 1...2 {
            app.swipeUp()
            for candidate in packageCandidates {
                let elem = candidate()
                if elem.exists { return elem }
            }
        }

        for _ in 1...2 {
            app.swipeDown()
            for candidate in packageCandidates {
                let elem = candidate()
                if elem.exists { return elem }
            }
        }

        return app.buttons.matching(cardPredicate).firstMatch
    }

    private func launchInstalledPackage(named packageName: String) {
        let package = findPackageCard(named: packageName)
        XCTAssertTrue(package.waitForExistence(timeout: 20), "Installed package \(packageName) was unavailable")

        let closeButton = app.buttons["hanlin-script-app-close"].firstMatch

        for attempt in 1...3 {
            if closeButton.exists { return }
            if !package.isHittable {
                app.swipeDown()
                _ = waitUntil(timeout: 2) { package.isHittable }
            }
            if !package.isHittable {
                app.swipeUp()
                _ = waitUntil(timeout: 2) { package.isHittable }
            }
            if package.isHittable {
                package.tap()
            } else {
                package.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            }
            if waitUntil(timeout: attempt == 1 ? 15 : 8, condition: { closeButton.exists }) {
                return
            }
            if app.alerts["Script App Error"].exists {
                let errorLabels = app.alerts["Script App Error"].staticTexts.allElementsBoundByIndex.map(\.label).filter { !$0.isEmpty }
                XCTFail("Script App Error alert appeared when launching \(packageName): " + errorLabels.joined(separator: " | "))
                return
            }
        }
    }

    private func closeExpoApp() {
        let closeButton = app.buttons["hanlin-script-app-close"].firstMatch
        if closeButton.waitForExistence(timeout: 10) {
            closeButton.tap()
        }
        _ = waitUntil(timeout: 5) { !closeButton.exists }
        ensureAppsAddButton(timeout: 15)
    }

    private func waitUntil(timeout: TimeInterval, condition: () -> Bool) -> Bool {
        let start = Date()
        while Date().timeIntervalSince(start) < timeout {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return condition()
    }
}
