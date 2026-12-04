import XCTest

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
