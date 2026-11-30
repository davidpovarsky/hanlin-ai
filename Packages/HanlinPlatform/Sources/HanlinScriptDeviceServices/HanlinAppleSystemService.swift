import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// A value snapshot. Reading this information does not request an OS permission.
public struct HanlinAppleSystemInformation: Codable, Hashable, Sendable {
    public let observedAt: Date
    public let operatingSystemVersion: String
    public let processProcessorCount: Int
    public let activeProcessorCount: Int
    public let physicalMemoryBytes: UInt64
    public let systemUptimeSeconds: Double
    public let lowPowerModeEnabled: Bool
    public let thermalState: String
    public let bundleIdentifier: String?
    public let appVersion: String?
    public let appBuild: String?
    public let storageAvailableBytes: Int64?
    public let storageCapacityBytes: Int64?
    public let deviceModel: String?
    public let deviceName: String?
    public let batteryLevel: Double?
    public let batteryState: String?
}

/// Public Swift service used by the host broker and SDK consumers alike.
public enum HanlinAppleSystemService {
    @MainActor
    public static func information() async -> HanlinAppleSystemInformation {
        let process = ProcessInfo.processInfo
        let volume = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(
            forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]
        )
        let thermal: String
        switch process.thermalState {
        case .nominal: thermal = "nominal"
        case .fair: thermal = "fair"
        case .serious: thermal = "serious"
        case .critical: thermal = "critical"
        @unknown default: thermal = "unknown"
        }
        var deviceModel: String?
        var deviceName: String?
        var batteryLevel: Double?
        var batteryState: String?
        #if canImport(UIKit)
        let device = UIDevice.current
        deviceModel = device.model
        deviceName = device.name
        // Preserve the host's monitoring preference; this is one observation.
        let wasMonitoring = device.isBatteryMonitoringEnabled
        device.isBatteryMonitoringEnabled = true
        defer { device.isBatteryMonitoringEnabled = wasMonitoring }
        if device.batteryLevel >= 0 { batteryLevel = Double(device.batteryLevel) }
        switch device.batteryState {
        case .unknown: batteryState = "unknown"
        case .unplugged: batteryState = "unplugged"
        case .charging: batteryState = "charging"
        case .full: batteryState = "full"
        @unknown default: batteryState = "unknown"
        }
        #endif
        return HanlinAppleSystemInformation(
            observedAt: Date(),
            operatingSystemVersion: process.operatingSystemVersionString,
            processProcessorCount: process.processorCount,
            activeProcessorCount: process.activeProcessorCount,
            physicalMemoryBytes: process.physicalMemory,
            systemUptimeSeconds: process.systemUptime,
            lowPowerModeEnabled: process.isLowPowerModeEnabled,
            thermalState: thermal,
            bundleIdentifier: Bundle.main.bundleIdentifier,
            appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
            appBuild: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
            storageAvailableBytes: volume?.volumeAvailableCapacityForImportantUsage,
            storageCapacityBytes: (volume?.volumeTotalCapacity).map(Int64.init),
            deviceModel: deviceModel,
            deviceName: deviceName,
            batteryLevel: batteryLevel,
            batteryState: batteryState
        )
    }
}
