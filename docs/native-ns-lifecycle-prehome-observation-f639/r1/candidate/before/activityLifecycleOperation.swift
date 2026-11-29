    private func activityLifecycleOperation(_ operation: String, ordinal: Int,
        phase: String = "activity-lifecycle-operation") throws -> [String: Any] {
        mini.activate()
        let query = mini.buttons.matching(identifier: "activity-lifecycle-" + operation)
        try require(wait(12) { query.count == 1 }, "The exact original lifecycle control is absent or ambiguous.")
        let viewports = mini.scrollViews.containing(.button, identifier: "activity-lifecycle-" + operation)
        try require(viewports.count == 1, "The exact original lifecycle control must belong to one actual scroll view.")
        try reveal(query.element, in: viewports.element, message: "The actual lifecycle control is not visible.")
        let began = widgetStateTimestamp()
        let beganUptime = ProcessInfo.processInfo.systemUptime
        try tap(query.element, "Invoke only the original authored " + operation + " control.")
        record["operation"] = ["name": operation, "ordinal": ordinal,
            "beganAt": began, "returnedAt": widgetStateTimestamp(),
            "beganUptime": beganUptime, "returnedUptime": ProcessInfo.processInfo.systemUptime]
        capture(mini, operation == "prepare" ? "activity-lifecycle-prepared" : "activity-lifecycle-operation-" + String(ordinal))
        try checkpoint(phase)
        let value = try response(operation == "prepare" ? "identity.json" : "operation-" + String(ordinal) + ".json", timeout: 25)
        try require(value["status"] as? String == "READY" && value["ordinal"] as? Int == ordinal,
                    "The observer must admit this exact real tap and returned original native calls.")
        return value
    }

