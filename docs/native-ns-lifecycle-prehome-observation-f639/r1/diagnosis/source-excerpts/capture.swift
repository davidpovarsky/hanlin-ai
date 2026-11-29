    private func capture(_ app: XCUIApplication, _ label: String) -> String? {
        guard let directory = runDirectory else { return nil }
        let tree = app.state == .runningForeground ? app.debugDescription : "Observed application state: \(app.state.rawValue)"
        let text = XCTAttachment(string: tree)
        text.name = label + "-accessibility"; text.lifetime = .keepAlways; add(text)
        try? Data(tree.utf8).write(to: directory.appendingPathComponent(label + "-accessibility.txt"), options: .atomic)
        let screenshot = XCUIScreen.main.screenshot()
        let image = XCTAttachment(screenshot: screenshot)
        image.name = label; image.lifetime = .keepAlways; add(image)
        try? screenshot.pngRepresentation.write(to: directory.appendingPathComponent(label + ".png"), options: .atomic)
        return tree
    }

