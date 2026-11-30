    private func widgetComponentPlacement(count: Int) throws
        -> (container: XCUIElement, marker: XCUIElement, add: XCUIElement, window: XCUIElement) {
        let markers = widgetComponentQuery("count", in: springboard)
        try require(wait(25) {
            let rows = self.widgetFamilyVisible(markers)
            return rows.count == 1 && rows[0].label == "Components count: " + String(count)
                && rows[0].value as? String == String(count)
        }, "The real component marker is absent, stale or ambiguous.")
        let marker = try XCTUnwrap(widgetFamilyVisible(markers).first)
        let addQuery = springboard.buttons.matching(NSPredicate(format: "identifier == %@", "hanlin-component-add"))
        let additions = widgetFamilyVisible(addQuery)
        try require(additions.count == 1 && additions[0].isEnabled, "The actual native Add button is absent or ambiguous.")
        let add = try XCTUnwrap(additions.first)
        let candidates = springboard.descendants(matching: .any).containing(
            NSPredicate(format: "identifier == %@", "hanlin-component-count")).allElementsBoundByIndex
        try require(candidates.count <= 32, "The observed marker ancestor query exceeded its finite bound.")
        let screenBounds = springboard.frame
        let markerBounds = marker.frame
        let addBounds = add.frame
        let containers = candidates.compactMap { candidate -> (element: XCUIElement, bounds: CGRect)? in
            guard candidate.exists && candidate.isHittable else { return nil }
            let bounds = candidate.frame
            guard bounds.width > 0 && bounds.height > 0
                && bounds != screenBounds && screenBounds.contains(bounds)
                && bounds.contains(markerBounds) && bounds.contains(addBounds)
                && widgetComponentQuery("count", in: candidate).count == 1
                && widgetComponentQuery("add", in: candidate).count == 1 else { return nil }
            return (candidate, bounds)
        }.sorted { $0.bounds.width * $0.bounds.height < $1.bounds.width * $1.bounds.height }
        let selected = try XCTUnwrap(containers.first, "The native AX tree does not expose a contained component widget.")
        let container = selected.element
        let area = selected.bounds.width * selected.bounds.height
        try require(containers.filter { $0.bounds.width * $0.bounds.height == area }.allSatisfy { $0.bounds == selected.bounds },
                    "The smallest actual component container is ambiguous.")
        let windows = springboard.windows.containing(NSPredicate(format: "identifier == %@", "hanlin-component-count"))
            .allElementsBoundByIndex.filter {
                guard $0.exists && $0.isHittable else { return false }
                let bounds = $0.frame
                return screenBounds.contains(bounds) && bounds.contains(selected.bounds)
            }
        try require(windows.count == 1 && mini.state == .notRunning, "The physical widget must belong to one actual window with its host terminated.")
        return (container, marker, add, try XCTUnwrap(windows.first))
    }
