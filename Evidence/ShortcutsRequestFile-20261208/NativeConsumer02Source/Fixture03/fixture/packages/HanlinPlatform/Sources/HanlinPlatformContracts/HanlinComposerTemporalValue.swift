import Foundation

/// Canonical wire values for native composer temporal fields. Civil dates and
/// wall-clock times stay independent of the device's current time zone; an
/// absolute date/time always carries an explicit offset. Rendering is localized.
public enum HanlinComposerTemporalValue {
    public static func isValidDate(_ raw: String) -> Bool {
        guard matches("^[0-9]{4}-[0-9]{2}-[0-9]{2}$", raw) else { return false }
        let parts = raw.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1...9999).contains(parts[0]) else { return false }
        let year = parts[0], month = parts[1], day = parts[2]
        let leap = year.isMultiple(of: 4) && (!year.isMultiple(of: 100) || year.isMultiple(of: 400))
        let days = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        return (1...12).contains(month) && day >= 1 && day <= days[month - 1]
    }

    public static func isValidTime(_ raw: String) -> Bool {
        guard matches("^[0-9]{2}:[0-9]{2}:[0-9]{2}$", raw) else { return false }
        let parts = raw.split(separator: ":").compactMap { Int($0) }
        return parts.count == 3 && (0...23).contains(parts[0])
            && (0...59).contains(parts[1]) && (0...59).contains(parts[2])
    }

    public static func dateTime(_ raw: String) -> Date? {
        guard matches(
            "^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\\.[0-9]{1,9})?(Z|[+-][0-9]{2}:[0-9]{2})$",
            raw
        ), isValidDate(String(raw.prefix(10))),
           isValidTime(String(raw.dropFirst(11).prefix(8))) else { return nil }
        if !raw.hasSuffix("Z") {
            let offset = raw.suffix(5).split(separator: ":").compactMap { Int($0) }
            guard offset.count == 2, offset[0] < 24, offset[1] < 60 else { return nil }
        }
        return try? Date(raw, strategy: Date.ISO8601FormatStyle(
            includingFractionalSeconds: raw.contains(".")
        ))
    }

    public static func dateRange(_ value: HanlinJSONValue) -> DateInterval? {
        guard case let .object(values) = value,
              values.count == 2,
              case let .string(startText)? = values["start"],
              case let .string(endText)? = values["end"],
              let start = dateTime(startText), let end = dateTime(endText),
              let startOrder = timestampOrder(startText), let endOrder = timestampOrder(endText),
              endOrder.seconds > startOrder.seconds
                || (endOrder.seconds == startOrder.seconds && endOrder.nanoseconds >= startOrder.nanoseconds)
        else { return nil }
        return DateInterval(start: start, end: end)
    }

    public static func date(
        from value: HanlinJSONValue?,
        kind: HanlinComposerField.Kind,
        timeZone: TimeZone = .current
    ) -> Date? {
        guard case let .string(raw)? = value else { return nil }
        if kind == .dateTime { return dateTime(raw) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        switch kind {
        case .date:
            guard isValidDate(raw) else { return nil }
            let parts = raw.split(separator: "-").compactMap { Int($0) }
            // Noon keeps the chosen civil day stable across midnight DST changes.
            return calendar.date(from: DateComponents(
                year: parts[0], month: parts[1], day: parts[2], hour: 12
            ))
        case .time:
            guard isValidTime(raw) else { return nil }
            let parts = raw.split(separator: ":").compactMap { Int($0) }
            return calendar.date(from: DateComponents(
                year: 2001, month: 1, day: 1, hour: parts[0], minute: parts[1], second: parts[2]
            ))
        default:
            return nil
        }
    }

    public static func value(
        from date: Date,
        kind: HanlinComposerField.Kind,
        timeZone: TimeZone = .current
    ) -> HanlinJSONValue? {
        guard date.timeIntervalSinceReferenceDate.isFinite else { return nil }
        if kind == .dateTime {
            let raw = date.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
            return dateTime(raw) == nil ? nil : .string(raw)
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        switch kind {
        case .date:
            let parts = calendar.dateComponents([.year, .month, .day], from: date)
            guard let year = parts.year, let month = parts.month, let day = parts.day,
                  (1...9999).contains(year) else { return nil }
            return .string(String(format: "%04d-%02d-%02d", year, month, day))
        case .time:
            let parts = calendar.dateComponents([.hour, .minute, .second], from: date)
            guard let hour = parts.hour, let minute = parts.minute, let second = parts.second else { return nil }
            return .string(String(format: "%02d:%02d:%02d", hour, minute, second))
        default:
            return nil
        }
    }

    /// Keep ordering at wire precision even when Foundation Date rounds a
    /// nanosecond fraction. Calendar values themselves still use native Date.
    private static func timestampOrder(_ raw: String) -> (seconds: TimeInterval, nanoseconds: Int)? {
        let suffix = raw.dropFirst(19)
        let zone = raw.hasSuffix("Z") ? "Z" : String(raw.suffix(6))
        let base = String(raw.prefix(19)) + zone
        guard let seconds = try? Date(base, strategy: Date.ISO8601FormatStyle()).timeIntervalSince1970 else {
            return nil
        }
        let digits = suffix.hasPrefix(".") ? String(suffix.dropFirst().prefix { $0.isNumber }) : ""
        let nanoseconds = Int(digits + String(repeating: "0", count: 9 - digits.count)) ?? 0
        return (seconds, nanoseconds)
    }

    private static func matches(_ pattern: String, _ raw: String) -> Bool {
        raw.range(of: pattern, options: .regularExpression) == (raw.startIndex..<raw.endIndex)
    }
}
