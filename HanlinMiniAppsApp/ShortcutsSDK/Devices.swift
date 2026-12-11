// GENERATED from iTorahShortcutsKit/HostIntegration/Devices.swift.template
import AppIntents
import Foundation
import iTorahShortcutsActions

/// A real AppEntity, so Choose from List and Get Details work after this action.
/// Identifiers are per-scan snapshots and are NOT permanent hardware identifiers.
struct ConnectedDeviceEntity: AppEntity, Sendable {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Connected Device")
    static let defaultQuery = ConnectedDeviceEntityQuery()

    let id: String

    @Property(title: "Name")
    var name: String

    @Property(title: "Device Type")
    var kind: String

    @Property(title: "Connection")
    var connection: String

    @Property(title: "Information Source")
    var source: String

    @Property(title: "Battery Percentage")
    var batteryPercentage: Int?

    @Property(title: "Battery Readings")
    var batteryReadings: String

    @Property(title: "Battery State")
    var batteryState: String?

    @Property(title: "Manufacturer")
    var manufacturer: String?

    @Property(title: "Model")
    var model: String?

    @Property(title: "Serial Number")
    var serialNumber: String?

    @Property(title: "Firmware Version")
    var firmwareVersion: String?

    @Property(title: "Hardware Version")
    var hardwareVersion: String?

    @Property(title: "Bluetooth Identifier")
    var bluetoothIdentifier: String?

    @Property(title: "Audio Port Identifier")
    var audioPortUID: String?

    @Property(title: "Audio Port Type")
    var audioPortType: String?

    @Property(title: "Signal Strength (dBm)")
    var signalStrengthDBm: Int?

    @Property(title: "BLE Services")
    var services: String

    @Property(title: "Accessory Protocols")
    var accessoryProtocols: String

    @Property(title: "Observed At")
    var capturedAt: Date

    init(id: String, record: ConnectedDeviceRecord) {
        self.id = id
        name = record.name
        kind = record.kind
        connection = record.connection
        source = record.source
        batteryPercentage = record.batteryPercentage
        batteryReadings = record.batteryDescription
        batteryState = record.batteryState
        manufacturer = record.manufacturer
        model = record.model
        serialNumber = record.serialNumber
        firmwareVersion = record.firmwareVersion
        hardwareVersion = record.hardwareVersion
        bluetoothIdentifier = record.bluetoothIdentifier
        audioPortUID = record.audioPortUID
        audioPortType = record.audioPortType
        signalStrengthDBm = record.signalStrengthDBm
        services = record.services.joined(separator: ", ")
        accessoryProtocols = record.accessoryProtocols.joined(separator: ", ")
        capturedAt = record.capturedAt
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            subtitle: "\(kind) · Battery: \(batteryReadings)"
        )
    }
}

struct ConnectedDeviceEntityQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [ConnectedDeviceEntity] {
        ActionSessions.resolve(ConnectedDeviceRecord.self,identifiers:identifiers,feature:"device-snapshots",lifetime:600).map { ConnectedDeviceEntity(id:$0.0,record:$0.1) }
    }

    // Snapshots must only be returned by the live action; never present cached
    // items as a suggested list of devices still connected right now.
    func suggestedEntities() async throws -> [ConnectedDeviceEntity] { [] }
}

/// Runs on demand in Shortcuts. Returns actual typed device objects, not JSON.
struct GetConnectedDevicesIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Connected Devices"
    static let description = IntentDescription(
        "List accessible connected audio, Bluetooth LE and external accessories. Reads battery levels only when the device exposes them to public iOS APIs; unavailable values are not estimated."
    )
    static let supportedModes: IntentModes = .background
    static let isDiscoverable = true

    static var parameterSummary: some ParameterSummary {
        Summary("Get connected devices and available battery details")
    }

    init() {}

    func perform() async throws -> some IntentResult & ReturnsValue<[ConnectedDeviceEntity]> {
        try Task.checkCancellation()
        let records = await ConnectedDeviceCollector.collect()
        try Task.checkCancellation()
        let session = UUID().uuidString
        _ = try ActionSessions.save(records,feature:"device-snapshots",id:UUID(uuidString:session)!)
        try? ActionDiagnostics.record(component:"devices",code:"snapshot-created",count:records.count)
        return .result(value: records.enumerated().map { index, record in
            ConnectedDeviceEntity(id: "\(session):\(index)", record: record)
        })
    }
}
