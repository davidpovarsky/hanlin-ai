import XCTest

final class MiniAppsProviderUITests: XCTestCase {
    @MainActor
    private func launchLibrary() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let parity = app.descendants(matching: .any)["hanlin-package-card-Swift Parity"].firstMatch
        XCTAssertTrue(parity.waitForExistence(timeout: 45), "The real canonical library did not load")
        return app
    }

    @MainActor
    func testCanonicalLibraryLaunchesRealCompiledSwiftApp() {
        let app = launchLibrary()
        app.descendants(matching: .any)["hanlin-package-card-Swift Parity"].firstMatch.tap()
        XCTAssertTrue(app.steppers.firstMatch.waitForExistence(timeout: 20), "The actual Swift Parity view did not appear")
        XCTAssertTrue(app.buttons["Save"].exists)
        XCTAssertTrue(app.buttons["Reload"].exists)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Real compiled Swift Parity application"
        attachment.lifetime = .keepAlways
        add(attachment)
        let close = app.buttons["hanlin-miniapps-app-close"]
        XCTAssertTrue(close.exists)
        close.tap()
        XCTAssertTrue(app.buttons["hanlin-package-card-Swift Parity"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testManagementPresentsExistingPackageImportScreen() {
        let app = launchLibrary()
        app.buttons["hanlin-apps-add"].tap()
        let cancel = app.buttons["Cancel"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 10), "Plus must open the original system picker.")
        XCTAssertFalse(app.buttons["hanlin-import-script-package"].exists)
        XCTAssertFalse(app.buttons["hanlin-file-importer"].exists)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Direct system package picker"
        attachment.lifetime = .keepAlways
        add(attachment)
        cancel.tap()
        app.buttons["hanlin-apps-more"].tap()
        XCTAssertTrue(app.buttons["hanlin-share-inbox-link"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["hanlin-hidden-apps"].exists)
    }

    @MainActor
    func testOrdinaryInstalledScriptUICatalogAndStatefulLaunch() {
        let app = launchLibrary()
        app.buttons["hanlin-apps-add"].tap()
        app.hanlinSelectPackageArchive("MiniApps-Ordinary-ScriptUI")
        let install = app.buttons["hanlin-package-install"]
        XCTAssertTrue(install.waitForExistence(timeout: 90), "Canonical package preview/compilation did not succeed")
        XCTAssertTrue(install.isEnabled)
        install.tap()
        let installed = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: install)
        wait(for: [installed], timeout: 90)
        app.hanlinFinishPackageImport()
        let card = app.buttons["hanlin-package-card-Production ScriptUI TSX"].firstMatch
        for _ in 0..<5 {
            if card.exists && card.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(card.waitForExistence(timeout: 30), "An ordinary installed default-JSC app is absent from the canonical catalog")
        card.tap()
        XCTAssertTrue(app.staticTexts["Count 0"].waitForExistence(timeout: 30), "The actual ScriptUI runtime did not render the installed app")
        app.buttons["Increment"].tap()
        XCTAssertTrue(app.staticTexts["Count 1"].waitForExistence(timeout: 10), "Actual ScriptUI callback/state did not update")
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Ordinary installed default-JSC app running real state callback"
        attachment.lifetime = .keepAlways
        add(attachment)
        app.buttons["hanlin-script-app-close"].tap()
    }
}

// The Files picker is part of the shipping import path. These helpers operate
// on actual system UI; they never call the importer or stage a preview directly.
@MainActor
extension XCUIApplication {
    func hanlinSelectPackageArchive(
        _ name: String, file: StaticString = #filePath, line: UInt = #line
    ) {
        let files = XCUIApplication(bundleIdentifier: "com.apple.DocumentsApp")
        let names = [name, name + ".scripting", name + ".hanlinNativeScript",
                     name + ".hanlinExpo", name + ".zip"]
        let predicate = NSPredicate(format: "label IN %@ OR identifier IN %@", names, names)
        let surfaces = [self, files]

        func archive() -> XCUIElement? {
            for surface in surfaces {
                let candidates = [
                    surface.cells.matching(predicate).firstMatch,
                    surface.buttons.matching(predicate).firstMatch,
                    surface.staticTexts.matching(predicate).firstMatch
                ]
                if let value = candidates.first(where: { $0.exists && $0.isHittable }) { return value }
            }
            return nil
        }
        func waitForArchive(_ timeout: TimeInterval) -> XCUIElement? {
            let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in archive() != nil }, object: nil)
            _ = XCTWaiter.wait(for: [ready], timeout: timeout)
            return archive()
        }
        if let selected = waitForArchive(3) { selected.tap(); return }

        // Provider roots differ on iPhone/iPad and on a fresh Files installation.
        // Navigate only existing system rows, then select the exact fixture name.
        for title in ["Browse", "Browse", "On My iPad", "On My iPhone",
                      "Hanlin MiniApps", "Hanlin AI", "Hanlin"] {
            for surface in surfaces {
                let row = surface.descendants(matching: .any).matching(
                    NSPredicate(format: "label == %@", title)).firstMatch
                if row.exists && row.isHittable { row.tap(); break }
            }
            if let selected = waitForArchive(1) { selected.tap(); return }
        }
        for surface in surfaces {
            let search = surface.searchFields.firstMatch
            if search.exists && search.isHittable {
                search.tap()
                let current = search.value as? String ?? ""
                if !current.isEmpty && current != search.placeholderValue {
                    search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count))
                }
                search.typeText(name + "\n")
                if let selected = waitForArchive(10) { selected.tap(); return }
            }
        }
        XCTContext.runActivity(named: "Package missing from the system Files picker") { activity in
            let snapshot = XCTAttachment(screenshot: screenshot())
            snapshot.lifetime = .keepAlways
            activity.add(snapshot)
            let tree = XCTAttachment(string: debugDescription)
            tree.lifetime = .keepAlways
            activity.add(tree)
        }
        XCTFail("The system Files picker did not expose the exact staged archive \(name).", file: file, line: line)
    }

    func hanlinFinishPackageImport(file: StaticString = #filePath, line: UInt = #line) {
        let done = buttons["hanlin-package-import-done"].firstMatch
        if done.exists && done.isHittable { done.tap() }
        let catalog = descendants(matching: .any)["hanlin-apps-catalog"].firstMatch
        XCTAssertTrue(catalog.waitForExistence(timeout: 20),
                      "Import must return to the original catalog.", file: file, line: line)
        XCTAssertTrue(buttons["hanlin-apps-add"].firstMatch.isHittable, file: file, line: line)
    }
}
