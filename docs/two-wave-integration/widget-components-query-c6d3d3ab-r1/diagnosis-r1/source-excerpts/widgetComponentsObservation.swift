    private func widgetComponentsObservation(count: Int) throws -> [String: Any] {
        let placement = try widgetComponentPlacement(count: count)
        var components: [String: Any] = [:]
        for name in ["count", "add", "progress", "gauge", "chart", "symbol", "link"] {
            let rows = widgetFamilyVisible(widgetComponentQuery(name, in: placement.container))
            try require(rows.count == 1, "The actual component identifier is missing or ambiguous: " + name)
            let element = try XCTUnwrap(rows.first)
            try require(placement.container.frame.contains(element.frame), "The native component lies outside its owned widget.")
            components[name] = widgetComponentAttributes(element)
        }
        return ["visibleComponentCount": widgetFamilyVisible(widgetComponentQuery("count", in: springboard)).count,
                "hostTerminated": mini.state == .notRunning, "orientation": widgetFamilyOrientationName(),
                "screenFrame": widgetStateFrame(springboard.frame), "widgetFrame": widgetStateFrame(placement.container.frame),
                "window": ["owner": "com.apple.springboard", "matchingWindowCount": 1,
                           "identifier": placement.window.identifier, "exists": placement.window.exists,
                           "hittable": placement.window.isHittable, "frame": widgetStateFrame(placement.window.frame)],
                "components": components]
    }
