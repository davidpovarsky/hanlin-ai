import XCTest

// The Files picker is part of the shipping import path. These helpers operate
// on actual system UI; they never call the importer or stage a preview directly.
@MainActor
extension XCUIApplication {
    /// The original Files picker can place Cancel in its native overflow menu.
    /// Bind the visible system picker before exposing that same cancel action.
    func hanlinPackagePickerCancel(
        file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIElement {
        let picker = otherElements["Browse View (Picker)"].firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 15),
                      "Direct import must present the original system Files picker.", file: file, line: line)
        let cancel = buttons.matching(NSPredicate(
            format: "label IN %@", ["Cancel", "ביטול"])).firstMatch
        if !cancel.exists || !cancel.isHittable {
            let overflow = picker.navigationBars.buttons["TopOverflowBarButtonItem"].firstMatch
            XCTAssertTrue(overflow.waitForExistence(timeout: 10) && overflow.isHittable,
                          "Use the actual Files overflow action when Cancel is not directly visible.", file: file, line: line)
            overflow.tap()
        }
        XCTAssertTrue(cancel.waitForExistence(timeout: 10) && cancel.isHittable,
                      "The native Files Cancel action must be visible and usable.", file: file, line: line)
        return cancel
    }

    func hanlinSelectPackageArchive(
        _ name: String, file: StaticString = #filePath, line: UInt = #line
    ) {
        let files = XCUIApplication(bundleIdentifier: "com.apple.DocumentsApp")
        let names = [name, name + ".scripting", name + ".hanlinNativeScript",
                     name + ".hanlinExpo", name + ".zip"]
        let predicate = NSPredicate(format: "label IN %@ OR identifier IN %@", names, names)
        // The document picker normally belongs to this app; Files may not be running.
        // Enumerate a foreign application only while its actual process is available.
        var surfaces: [XCUIApplication] {
            switch files.state {
            case .runningForeground, .runningBackground, .runningBackgroundSuspended:
                return [self, files]
            default:
                return [self]
            }
        }

        func fileItemTarget(_ cell: XCUIElement) -> XCUIElement {
            let thumbnails = cell.images.allElementsBoundByIndex.filter { $0.exists && $0.isHittable }
            return thumbnails.count == 1 ? thumbnails[0] : cell
        }
        let filenamePredicate = NSPredicate(
            format: "elementType == %@ AND (label IN %@ OR identifier IN %@)",
            NSNumber(value: XCUIElement.ElementType.staticText.rawValue), names, names)
        func archiveCells(on surface: XCUIApplication) -> XCUIElementQuery {
            surface.cells.containing(filenamePredicate)
        }
        func originalCandidates(on surface: XCUIApplication) -> [XCUIElement] {
            [
                surface.cells.matching(predicate).firstMatch,
                surface.buttons.matching(predicate).firstMatch,
                surface.staticTexts.matching(predicate).firstMatch
            ]
        }
        func archiveIsPresent() -> Bool {
            for surface in surfaces {
                if archiveCells(on: surface).firstMatch.exists
                    || originalCandidates(on: surface).contains(where: { $0.exists }) { return true }
            }
            return false
        }
        func archive() -> XCUIElement? {
            for surface in surfaces {
                // Resolve the exact filename's unique visible cell after readiness polling.
                // Enumerating remote snapshots inside a short waiter can interrupt that query.
                let query = archiveCells(on: surface)
                if query.firstMatch.exists {
                    let cells = query.allElementsBoundByIndex.filter { $0.exists && $0.isHittable }
                    if !cells.isEmpty {
                        guard cells.count == 1 else { return nil }
                        return fileItemTarget(cells[0])
                    }
                }
                if let value = originalCandidates(on: surface).first(where: { $0.exists && $0.isHittable }) {
                    return value
                }
            }
            return nil
        }
        func waitForArchive(_ timeout: TimeInterval) -> XCUIElement? {
            let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in archiveIsPresent() }, object: nil)
            _ = XCTWaiter.wait(for: [ready], timeout: timeout)
            return archive()
        }
        func selectByBrowsingOriginalProvider() -> Bool {
            for surface in surfaces {
                let picker = surface.otherElements["Browse View (Picker)"].firstMatch
                guard picker.exists else { continue }
                let search = picker.searchFields.matching(NSPredicate(
                    format: "label IN %@", ["Search", "חיפוש"])).firstMatch
                if search.exists {
                    let value = search.value as? String ?? ""
                    guard value.isEmpty || value == search.placeholderValue else { continue }
                }
                let provider = picker.otherElements.matching(NSPredicate(
                    format: "identifier IN %@", [
                        "DOC.browsingRoot Source: com.apple.FileProvider.LocalStorage, Title: On My iPhone",
                        "DOC.browsingRoot Source: com.apple.FileProvider.LocalStorage, Title: On My iPad"
                    ])).firstMatch
                guard provider.exists else { continue }
                let grids = provider.collectionViews.matching(identifier: "File View")
                    .allElementsBoundByIndex.filter { $0.exists && $0.isHittable }
                guard grids.count == 1 else { continue }
                let grid = grids[0]
                var previousVisibleNames: [String]?
                // The original 23-file provider grid extends below the viewport.
                // Browse that native collection before the existing search fallback.
                for _ in 0..<8 {
                    if let selected = archive() { selected.tap(); return true }
                    let visibleNames = grid.cells.allElementsBoundByIndex
                        .filter { $0.exists && $0.isHittable }
                        .map(\.identifier)
                    guard !visibleNames.isEmpty, visibleNames != previousVisibleNames else { break }
                    previousVisibleNames = visibleNames
                    grid.swipeUp()
                    if let selected = waitForArchive(1) { selected.tap(); return true }
                }
            }
            return false
        }
        if let selected = waitForArchive(3) { selected.tap(); return }
        if selectByBrowsingOriginalProvider() { return }

        // Provider roots differ on iPhone/iPad and on a fresh Files installation.
        // Navigate only existing system rows, then select the exact fixture name.
        for title in ["Browse", "Browse", "On My iPad", "On My iPhone",
                      "Hanlin MiniApps", "Hanlin AI", "Hanlin"] {
            for surface in surfaces {
                // Tapping a folder's text can leave the system icon cell selected
                // without opening it. Use the original file-provider container.
                let folder = surface.cells.matching(identifier: title + ", Container").firstMatch
                if folder.exists && folder.isHittable { fileItemTarget(folder).tap(); break }
                let row = surface.descendants(matching: .any).matching(
                    NSPredicate(format: "label == %@", title)).firstMatch
                if row.exists && row.isHittable { row.tap(); break }
            }
            if let selected = waitForArchive(1) { selected.tap(); return }
            if selectByBrowsingOriginalProvider() { return }
        }
        for surface in surfaces {
            let search = surface.searchFields.matching(NSPredicate(
                format: "label IN %@", ["Search", "חיפוש"])).firstMatch
            if search.exists && search.isHittable {
                search.tap()
                let current = search.value as? String ?? ""
                if !current.isEmpty && current != search.placeholderValue {
                    search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count))
                }
                search.typeText(name + "\n")
                // Fresh Files history may leave Recents selected even after browsing
                // local storage. Search the visible native provider scope explicitly.
                let scopeQuery = surface.otherElements["Browse View (Picker)"].navigationBars.buttons.matching(
                    NSPredicate(format: "label IN %@",
                                ["On My iPhone", "On My iPad", "Hanlin MiniApps", "Hanlin AI", "Hanlin"]))
                if scopeQuery.firstMatch.exists {
                    let scopes = scopeQuery.allElementsBoundByIndex.filter {
                        $0.exists && $0.isHittable && $0.isEnabled
                    }
                    if scopes.count == 1 && !scopes[0].isSelected { scopes[0].tap() }
                }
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
