import Foundation
import HanlinScriptDeviceServices

extension AppleNativeTool {
    static var motionToolDescription: String {
        "Inspect actual device motion hardware and native authorization; read real pedometer history; capture accelerometer, gyroscope, magnetometer, device attitude, relative/absolute altitude or cumulative steps for an explicit finite duration. Provide durationSeconds and intervalSeconds for capture, and dates plus timeoutSeconds for history. Hardware availability and OS permission are distinct. Capture requires the foreground app and stops on background entry, cancellation, deadline or the caller's sample count. Actual timestamps, units, missing metrics, observed cadence and partial errors are retained. Permission discovery never starts a sensor; an explicit data operation may show Apple's first-use Motion & Fitness prompt. No fake sensor values, background monitoring, automatic restart or lossless-recording claim."
    }

    static func motionResultIsIncomplete(_ json: String) -> Bool {
        guard let result = try? decodeMotionResult(json) else { return true }
        return motionCompletionIsIncomplete(result.completionStatus)
    }

    private static func motionCompletionIsIncomplete(_ status: String) -> Bool {
        ["partial", "cancelled", "interrupted"].contains(status)
    }

    private static func decodeMotionResult(_ json: String) throws -> HanlinMotionResult {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(HanlinMotionResult.self, from: Data(json.utf8))
    }

    /// Uses only the original result contracts. Dedicated motion views/composer
    /// are owned by the presentation lane; no renderer or navigation is added.
    static func motionResultBlocks(json: String) throws -> [NativeUIBlock] {
        let result = try decodeMotionResult(json)
        let isIncomplete = motionCompletionIsIncomplete(result.completionStatus)
        var fields: [NativeUIKeyValue] = [
            .init(key: RuntimeL10n.string("Status"), value: result.completionStatus)
        ]
        if let capabilities = result.capabilities {
            fields.append(.init(key: RuntimeL10n.string("Platform"), value: capabilities.platform))
            for value in capabilities.sensors {
                fields.append(.init(key: RuntimeL10n.string(motionSensorTitle(value.sensor)),
                    value: value.availability + " · " + value.authorization.rawValue))
            }
        }
        if let capture = result.capture {
            fields += [
                .init(key: RuntimeL10n.string("Sensor"), value: RuntimeL10n.string(motionSensorTitle(capture.sensor))),
                .init(key: RuntimeL10n.string("Observed samples"), value: String(capture.observedSampleCount)),
                .init(key: RuntimeL10n.string("Elapsed time"), value: capture.elapsedSeconds.formatted() + " s"),
                .init(key: RuntimeL10n.string("Requested interval"), value: capture.requestedIntervalSeconds.formatted() + " s"),
                .init(key: RuntimeL10n.string("Stopped because"), value: capture.stopReason)
            ]
            if let interval = capture.meanObservedIntervalSeconds {
                fields.append(.init(key: RuntimeL10n.string("Mean observed interval"), value: interval.formatted() + " s"))
            }
        }
        if let pedometer = result.pedometer ?? result.latestSample?.pedometer {
            fields.append(.init(key: RuntimeL10n.string("Steps"), value: pedometer.numberOfSteps))
            if let meters = pedometer.distanceMeters {
                fields.append(.init(key: RuntimeL10n.string("Distance"), value: meters.formatted() + " m"))
            }
        }
        if let sample = result.latestSample {
            if let vector = sample.accelerationG {
                fields.append(.init(key: RuntimeL10n.string("Acceleration"), value: motionVector(vector) + " g"))
            }
            if let vector = sample.rotationRateRadiansPerSecond {
                fields.append(.init(key: RuntimeL10n.string("Rotation rate"), value: motionVector(vector) + " rad/s"))
            }
            if let altitude = sample.altitude?.relativeAltitudeMeters ?? sample.altitude?.absoluteAltitudeMeters {
                fields.append(.init(key: RuntimeL10n.string("Altitude"), value: altitude.formatted() + " m"))
            }
        }
        let body: String
        if let failure = result.failure { body = failure.description }
        else if result.completionStatus == "noData" { body = RuntimeL10n.string("No motion measurements were received.") }
        else if isIncomplete { body = RuntimeL10n.string("Motion capture ended before completion. Actual observations are retained.") }
        else { body = RuntimeL10n.string("Native motion response received.") }
        return [.init(type: isIncomplete ? .error : .keyValueList,
            title: RuntimeL10n.string("Motion and fitness"), body: body, systemImage: "sensor.fill", keyValues: fields,
            actions: [.init(type: .copyText, title: RuntimeL10n.string("Copy response"),
                systemImage: "doc.on.doc", text: json)], allowsExpansion: true)]
    }

    static func deliverMotionProgress(_ encoded: String, sink: @MainActor @Sendable (String) -> Void) {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let progress = try? decoder.decode(HanlinMotionProgress.self, from: Data(encoded.utf8)) else { return }
        sink(RuntimeL10n.format("Observed %lld motion samples in %.2f seconds", Int64(progress.observedSampleCount), progress.elapsedSeconds))
    }

    private static func motionVector(_ value: HanlinMotionVector3) -> String {
        "x: " + value.x.formatted() + ", y: " + value.y.formatted() + ", z: " + value.z.formatted()
    }
    private static func motionSensorTitle(_ sensor: HanlinMotionSensor) -> String {
        switch sensor {
        case .accelerometer: "Accelerometer"
        case .gyroscope: "Gyroscope"
        case .magnetometer: "Magnetometer"
        case .deviceMotion: "Device attitude"
        case .relativeAltitude: "Relative altitude"
        case .absoluteAltitude: "Absolute altitude"
        case .pedometer: "Pedometer"
        }
    }
}
