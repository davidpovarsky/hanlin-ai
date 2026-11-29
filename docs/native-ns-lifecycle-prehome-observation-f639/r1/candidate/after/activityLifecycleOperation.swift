    private func activityLifecycleOperation(_ operation: String, ordinal: Int,
        phase: String = "activity-lifecycle-operation") throws -> [String: Any] {
        mini.activate()
        let query = mini.buttons.matching(identifier: "activity-lifecycle-" + operation)
        try require(wait(12) { query.count == 1 }, "The exact original lifecycle control is absent or ambiguous.")
        let viewports = mini.scrollViews.containing(.button, identifier: "activity-lifecycle-" + operation)
        try require(viewports.count == 1, "The exact original lifecycle control must belong to one actual scroll view.")
        do {
            try reveal(query.element, in: viewports.element, message: "The actual lifecycle control is not visible.")
        } catch {
            let requested = Date()
            let label = "activity-lifecycle-visibility-failure-" + String(ordinal)
            var observation: [String: Any] = [
                "operation": operation,
                "ordinal": ordinal,
                "targetIdentifier": "activity-lifecycle-" + operation,
                "attachmentLabel": label,
                "captureRequestedAt": widgetStateTimestamp(),
                "captureRequestedUptime": ProcessInfo.processInfo.systemUptime,
                "remainingOriginalCaseSecondsAtRequest": max(0, deadline.timeIntervalSince(requested))
            ]
            if requested < deadline {
                observation["status"] = "CAPTURE_REQUESTED"
                record["lifecycleVisibilityFailure"] = observation
                let text = capture(mini, label)
                observation["status"] = "CAPTURE_CALL_RETURNED"
                observation["captureReturnedAt"] = widgetStateTimestamp()
                observation["captureReturnedUptime"] = ProcessInfo.processInfo.systemUptime
                observation["captureReturnedBeforeOriginalDeadline"] = Date() < deadline
                observation["textReturned"] = text != nil
            } else {
                observation["status"] = "SKIPPED_ORIGINAL_CASE_DEADLINE"
            }
            record["lifecycleVisibilityFailure"] = observation
            throw error
        }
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

