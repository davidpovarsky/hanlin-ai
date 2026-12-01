import Foundation
import HanlinScriptDeviceServices

/// The native service owns the canonical EventKit schema for every consumer.
func calendarOperationToolSchema() -> [String: Any] {
    HanlinCalendarOperationSchema.toolSchema()
}
