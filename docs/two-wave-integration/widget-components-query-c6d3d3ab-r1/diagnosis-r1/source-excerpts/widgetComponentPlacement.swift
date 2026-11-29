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
        let containers = candidates.filter {
            $0.exists && $0.isHittable && $0.frame.width > 0 && $0.frame.height > 0
                && $0.frame != springboard.frame && springboard.frame.contains($0.frame)
                && $0.frame.contains(marker.frame) && $0.frame.contains(add.frame)
                && widgetComponentQuery("count", in: $0).count == 1 && widgetComponentQuery("add", in: $0).count == 1
        }.sorted { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }
        let container = try XCTUnwrap(containers.first, "The native AX tree does not expose a contained component widget.")
        let area = container.frame.width * container.frame.height
        try require(containers.filter { $0.frame.width * $0.frame.height == area }.allSatisfy { $0.frame == container.frame },
                    "The smallest actual component container is ambiguous.")
        let windows = springboard.windows.containing(NSPredicate(format: "identifier == %@", "hanlin-component-count"))
            .allElementsBoundByIndex.filter {
                $0.exists && $0.isHittable && springboard.frame.contains($0.frame) && $0.frame.contains(container.frame)
            }
        try require(windows.count == 1 && mini.state == .notRunning, "The physical widget must belong to one actual window with its host terminated.")
        return (container, marker, add, try XCTUnwrap(windows.first))
    }
