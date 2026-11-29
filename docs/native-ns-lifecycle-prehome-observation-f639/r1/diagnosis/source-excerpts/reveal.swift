    private func reveal(_ element: XCUIElement, in container: XCUIElement,
                        message: String, horizontal: Bool = false) throws {
        for _ in 0..<6 {
            if element.exists && element.isHittable { break }
            if horizontal { container.swipeLeft() } else { container.swipeUp() }
        }
        try require(element.exists && element.isHittable, message)
    }

