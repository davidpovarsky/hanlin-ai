import Foundation

/// Trusted Swift policy for local notification scheduling input. This value is
/// deliberately not Codable: request JSON cannot grant itself larger limits.
/// Limits describe admitted input, not Foundation/system allocation or delivery.
public struct HanlinAppleNotificationInputBudget: Hashable, Sendable {
    public static let standard = Self()

    public let maximumWireByteCount: Int
    public let maximumStringByteCount: Int
    public let maximumTotalStringByteCount: Int
    public let maximumUserInfoByteCount: Int

    public init(
        maximumWireByteCount: Int = 64 * 1_024 * 1_024,
        maximumStringByteCount: Int = 1_024 * 1_024,
        maximumTotalStringByteCount: Int = 8 * 1_024 * 1_024,
        maximumUserInfoByteCount: Int = 8 * 1_024 * 1_024
    ) {
        self.maximumWireByteCount = maximumWireByteCount
        self.maximumStringByteCount = maximumStringByteCount
        self.maximumTotalStringByteCount = maximumTotalStringByteCount
        self.maximumUserInfoByteCount = maximumUserInfoByteCount
    }

    /// Hosts can use the same admission before their own known-schedule parser.
    public func validateWireByteCount(_ count: Int) throws {
        try validatePolicy()
        guard count >= 0, count <= maximumWireByteCount else {
            throw HanlinAppleDeviceServiceError.invalidRequest("notification_input_wire")
        }
    }

    func validatePolicy() throws {
        guard maximumWireByteCount > 0, maximumStringByteCount > 0,
              maximumTotalStringByteCount > 0, maximumUserInfoByteCount > 0 else {
            throw HanlinAppleDeviceServiceError.invalidRequest("notification_input_policy")
        }
    }

    func validateNotification(_ notification: HanlinScriptLocalNotification) throws {
        try validatePolicy()
        var strings = HanlinAppleNotificationStringAdmission(budget: self)
        try strings.admit(notification.id)
        try strings.admit(notification.title)
        try strings.admit(notification.subtitle)
        try strings.admit(notification.body)
        try strings.admit(notification.interruptionLevel)
        try strings.admit(notification.threadIdentifier)
        try strings.admit(notification.categoryIdentifier)
        try strings.admit(notification.soundName)
        try admitTrigger(.init(nativeValue: notification.trigger), strings: &strings)
        // Opaque userInfo has its own actual Data budget. Its nested strings,
        // arrays, numbers and nulls keep the original Foundation JSON semantics.
        if let data = notification.userInfoJSON, data.count > maximumUserInfoByteCount {
            throw HanlinAppleDeviceServiceError.invalidRequest("notification_input_user_info")
        }
    }

    func validateTrigger(_ trigger: HanlinAppleNotificationTrigger) throws {
        try validatePolicy()
        var strings = HanlinAppleNotificationStringAdmission(budget: self)
        try admitTrigger(trigger, strings: &strings)
    }

    func validateRegion(_ region: HanlinAppleNotificationRegion) throws {
        try validatePolicy()
        var strings = HanlinAppleNotificationStringAdmission(budget: self)
        try strings.admit(region.identifier)
    }

    private func admitTrigger(
        _ trigger: HanlinAppleNotificationTrigger, strings: inout HanlinAppleNotificationStringAdmission
    ) throws {
        try strings.admit(trigger.timeZoneIdentifier)
        if let components = trigger.components {
            // The original allowed name set already limits successful inputs.
            // Check the count before the original validation creates a Set.
            guard components.count <= HanlinAppleNotificationTrigger.componentNames.count else {
                throw HanlinAppleDeviceServiceError.invalidRequest("notification_input_calendar_components")
            }
            for key in components.keys { try strings.admit(key) }
        }
        if let region = trigger.region { try strings.admit(region.identifier) }
    }
}

/// A local counter, with no persistent request/session state. One logical input
/// string is charged once per validation, including trigger keys and identifiers.
struct HanlinAppleNotificationStringAdmission {
    let budget: HanlinAppleNotificationInputBudget
    private(set) var totalByteCount = 0

    mutating func admit(_ value: String?) throws {
        if let value { try admit(byteCount: value.utf8.count) }
    }

    mutating func admit(byteCount: Int) throws {
        guard byteCount >= 0, byteCount <= budget.maximumStringByteCount else {
            throw HanlinAppleDeviceServiceError.invalidRequest("notification_input_string")
        }
        let (next, overflow) = totalByteCount.addingReportingOverflow(byteCount)
        guard !overflow, next <= budget.maximumTotalStringByteCount else {
            throw HanlinAppleDeviceServiceError.invalidRequest("notification_input_total_strings")
        }
        totalByteCount = next
    }
}
