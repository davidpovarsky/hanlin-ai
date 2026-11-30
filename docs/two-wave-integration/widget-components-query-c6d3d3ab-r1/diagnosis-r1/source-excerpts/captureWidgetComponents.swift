    private func captureWidgetComponents(index: Int, count: Int, requestedAt: String,
                                         requestedUptime: TimeInterval, configuration: [String: Any]) throws -> [String: Any] {
        var row = try widgetComponentsObservation(count: count)
        row["index"] = index; row["requestedAt"] = requestedAt; row["requestedUptime"] = requestedUptime
        row["configuration"] = configuration
        let label = "widget-components-observation-" + String(index)
        row["attachmentLabel"] = label
        capture(springboard, label)
        row["capturedAt"] = widgetStateTimestamp(); row["capturedUptime"] = ProcessInfo.processInfo.systemUptime
        return row
    }
