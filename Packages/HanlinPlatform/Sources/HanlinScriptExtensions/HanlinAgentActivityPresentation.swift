import Foundation

/// Data-only rendering values used by the widget, with no timer task or I/O.
public enum HanlinAgentActivityPresentation {
    public static func progressFraction(_ permille: Int?) -> Double? {
        guard let permille, (0...1000).contains(permille) else { return nil }
        return Double(permille) / 1000
    }

    /// The server uses Unix seconds. A passed deadline remains at zero;
    /// unexpected future dates outside the server's 72-hour window are hidden.
    public static func countdownInterval(
        endUnixSeconds: Int64?, now: Date
    ) -> ClosedRange<Date>? {
        guard let endUnixSeconds, endUnixSeconds >= 0,
              now.timeIntervalSince1970.isFinite else { return nil }
        let seconds = Double(endUnixSeconds)
        let remaining = seconds - now.timeIntervalSince1970
        guard remaining.isFinite, remaining <= 72 * 3600 else { return nil }
        if remaining <= 0 { return now...now }
        return now...Date(timeIntervalSince1970: seconds)
    }
}
