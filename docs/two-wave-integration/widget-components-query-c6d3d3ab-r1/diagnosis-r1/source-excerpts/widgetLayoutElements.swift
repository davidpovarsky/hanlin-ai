    private func widgetLayoutElements(count: Int) throws
        -> (controls: WidgetStateControls, marker: XCUIElement, window: XCUIElement) {
        let label = "Matrix count: " + String(count)
        let query = springboard.staticTexts.matching(NSPredicate(format: "label == %@", label))
        try require(wait(25) { self.widgetFamilyMarkerCount() == 1 && self.widgetFamilyVisible(query).count == 1 },
                    "A second or stale Matrix could alias this actual layout; require one visible marker.")
        let controls = try widgetStateControls(count: count)
        let marker = try XCTUnwrap(widgetFamilyVisible(query).first)
        let windows = springboard.windows.containing(.staticText, identifier: label).allElementsBoundByIndex.filter {
            $0.exists && $0.isHittable && $0.frame.width > 0 && $0.frame.height > 0
                && springboard.frame.contains($0.frame) && $0.frame.contains(controls.container.frame)
        }
        try require(windows.count == 1, "The real AX hierarchy must bind this widget to one visible SpringBoard window.")
        let window = try XCTUnwrap(windows.first)
        try require(controls.container.frame != springboard.frame && controls.container.frame.contains(marker.frame)
                    && mini.state == .notRunning, "The actual widget/container/host association is invalid.")
        return (controls, marker, window)
    }
