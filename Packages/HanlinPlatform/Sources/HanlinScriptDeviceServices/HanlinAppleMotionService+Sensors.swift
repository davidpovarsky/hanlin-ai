import Foundation
#if canImport(CoreMotion) && os(iOS)
import CoreMotion

/// Apple requires one CMMotionManager per app. Each native channel is shared,
/// while invocation leases retain independent duration, sampling and results.
@MainActor
final class HanlinMotionSensorOwner {
    static let shared = HanlinMotionSensorOwner()
    private let manager = CMMotionManager()
    private var channels: [HanlinMotionSensor: Channel] = [:]
    private init() {}

    private final class Channel {
        let buffer = HanlinMotionCallbackBuffer()
        let queue: OperationQueue
        let referenceFrame: HanlinMotionReferenceFrame?
        var leases: [UUID: Double] = [:]
        init(sensor: HanlinMotionSensor, referenceFrame: HanlinMotionReferenceFrame?) {
            self.referenceFrame = referenceFrame
            queue = OperationQueue()
            queue.name = "Hanlin.CoreMotion." + sensor.rawValue
            queue.maxConcurrentOperationCount = 1
        }
    }

    var availableReferenceFrames: [HanlinMotionReferenceFrame] {
        let frames = CMMotionManager.availableAttitudeReferenceFrames()
        return HanlinMotionReferenceFrame.allCases.filter { frames.contains($0.native) }
    }

    func isAvailable(_ sensor: HanlinMotionSensor) -> Bool {
        switch sensor {
        case .accelerometer: manager.isAccelerometerAvailable
        case .gyroscope: manager.isGyroAvailable
        case .magnetometer: manager.isMagnetometerAvailable
        case .deviceMotion: manager.isDeviceMotionAvailable
        default: false
        }
    }

    func isActive(_ sensor: HanlinMotionSensor) -> Bool {
        switch sensor {
        case .accelerometer: manager.isAccelerometerActive
        case .gyroscope: manager.isGyroActive
        case .magnetometer: manager.isMagnetometerActive
        case .deviceMotion: manager.isDeviceMotionActive
        default: false
        }
    }

    func begin(sensor: HanlinMotionSensor, interval: Double,
               referenceFrame: HanlinMotionReferenceFrame?) throws -> HanlinMotionNativeCapture {
        guard sensor.usesMotionManager, isAvailable(sensor) else {
            throw HanlinAppleMotionError.sensorUnavailable(sensor)
        }
        let frame = sensor == .deviceMotion ? (referenceFrame ?? .xArbitraryZVertical) : nil
        if let frame, !availableReferenceFrames.contains(frame) {
            throw HanlinAppleMotionError.referenceFrameUnavailable(frame)
        }
        let channel: Channel
        let newChannel: Bool
        if let existing = channels[sensor] {
            if let active = existing.referenceFrame, let frame, active != frame {
                throw HanlinAppleMotionError.conflictingReferenceFrame(active: active, requested: frame)
            }
            channel = existing; newChannel = false
        } else {
            channel = Channel(sensor: sensor, referenceFrame: frame)
            channels[sensor] = channel; newChannel = true
        }
        let baseline = channel.buffer.latest()?.measurementTime
        let lease = UUID()
        channel.leases[lease] = interval
        setInterval(channel.leases.values.min()!, sensor: sensor)
        if newChannel { start(sensor: sensor, channel: channel) }
        // The closures retain the native owner and this channel until exactly
        // this lease stops. A faster/older caller cannot own a newer caller.
        return .init(initialMeasurementTime: baseline,
            readSample: { channel.buffer.latest() },
            readFailure: { channel.buffer.failure() },
            readInterval: { self.interval(sensor) },
            stopNative: { self.release(lease, sensor: sensor) })
    }

    private func start(sensor: HanlinMotionSensor, channel: Channel) {
        let buffer = channel.buffer
        switch sensor {
        case .accelerometer:
            manager.startAccelerometerUpdates(to: channel.queue) { value, error in
                buffer.offer(sample: value.map(HanlinMotionNativeValues.accelerometer),
                    failure: error.map(HanlinMotionNativeFailure.init))
            }
        case .gyroscope:
            manager.startGyroUpdates(to: channel.queue) { value, error in
                buffer.offer(sample: value.map(HanlinMotionNativeValues.gyroscope),
                    failure: error.map(HanlinMotionNativeFailure.init))
            }
        case .magnetometer:
            manager.startMagnetometerUpdates(to: channel.queue) { value, error in
                buffer.offer(sample: value.map(HanlinMotionNativeValues.magnetometer),
                    failure: error.map(HanlinMotionNativeFailure.init))
            }
        case .deviceMotion:
            let frame = channel.referenceFrame!
            manager.startDeviceMotionUpdates(using: frame.native, to: channel.queue) { value, error in
                buffer.offer(sample: value.map { HanlinMotionNativeValues.deviceMotion($0, referenceFrame: frame) },
                    failure: error.map(HanlinMotionNativeFailure.init))
            }
        default: break
        }
    }

    private func release(_ lease: UUID, sensor: HanlinMotionSensor) {
        guard let channel = channels[sensor], channel.leases.removeValue(forKey: lease) != nil else { return }
        if let interval = channel.leases.values.min() {
            setInterval(interval, sensor: sensor)
            return
        }
        // CMMotionManager cancels operations on the channel's own queue when
        // stopping. Closing first makes already-running late callbacks harmless.
        channel.buffer.close()
        switch sensor {
        case .accelerometer: manager.stopAccelerometerUpdates()
        case .gyroscope: manager.stopGyroUpdates()
        case .magnetometer: manager.stopMagnetometerUpdates()
        case .deviceMotion: manager.stopDeviceMotionUpdates()
        default: break
        }
        channel.queue.cancelAllOperations()
        channels.removeValue(forKey: sensor)
    }

    private func setInterval(_ value: Double, sensor: HanlinMotionSensor) {
        switch sensor {
        case .accelerometer: manager.accelerometerUpdateInterval = value
        case .gyroscope: manager.gyroUpdateInterval = value
        case .magnetometer: manager.magnetometerUpdateInterval = value
        case .deviceMotion: manager.deviceMotionUpdateInterval = value
        default: break
        }
    }

    private func interval(_ sensor: HanlinMotionSensor) -> Double? {
        switch sensor {
        case .accelerometer: manager.accelerometerUpdateInterval
        case .gyroscope: manager.gyroUpdateInterval
        case .magnetometer: manager.magnetometerUpdateInterval
        case .deviceMotion: manager.deviceMotionUpdateInterval
        default: nil
        }
    }
}

extension HanlinMotionReferenceFrame {
    var native: CMAttitudeReferenceFrame {
        switch self {
        case .xArbitraryZVertical: .xArbitraryZVertical
        case .xArbitraryCorrectedZVertical: .xArbitraryCorrectedZVertical
        case .xMagneticNorthZVertical: .xMagneticNorthZVertical
        case .xTrueNorthZVertical: .xTrueNorthZVertical
        }
    }
}

@MainActor
enum HanlinMotionCallbackCapture {
    static func begin(sensor: HanlinMotionSensor, startDate: Date) -> HanlinMotionNativeCapture {
        let buffer = HanlinMotionCallbackBuffer()
        if sensor == .pedometer {
            let pedometer = CMPedometer()
            pedometer.startUpdates(from: startDate) { value, error in
                buffer.offer(sample: value.map(HanlinMotionNativeValues.pedometerSample),
                    failure: error.map(HanlinMotionNativeFailure.init))
            }
            return .init(readSample: { buffer.takeLatest() }, readFailure: { buffer.failure() },
                readReplacedCount: { buffer.replacedSampleCount() },
                stopNative: { buffer.close(); pedometer.stopUpdates() })
        }
        let altimeter = CMAltimeter()
        let queue = OperationQueue()
        queue.name = "Hanlin.CoreMotion." + sensor.rawValue
        queue.maxConcurrentOperationCount = 1
        if sensor == .relativeAltitude {
            altimeter.startRelativeAltitudeUpdates(to: queue) { value, error in
                buffer.offer(sample: value.map(HanlinMotionNativeValues.relativeAltitude),
                    failure: error.map(HanlinMotionNativeFailure.init))
            }
        } else {
            altimeter.startAbsoluteAltitudeUpdates(to: queue) { value, error in
                buffer.offer(sample: value.map(HanlinMotionNativeValues.absoluteAltitude),
                    failure: error.map(HanlinMotionNativeFailure.init))
            }
        }
        return .init(readSample: { buffer.takeLatest() }, readFailure: { buffer.failure() },
            readReplacedCount: { buffer.replacedSampleCount() }, stopNative: {
                buffer.close()
                if sensor == .relativeAltitude { altimeter.stopRelativeAltitudeUpdates() }
                else { altimeter.stopAbsoluteAltitudeUpdates() }
                queue.cancelAllOperations()
            })
    }
}

/// Value conversion happens on Apple's callback queue. No native NSObject,
/// mutable attitude, queue or manager crosses into progress/JSON consumers.
enum HanlinMotionNativeValues {
    static func accelerometer(_ value: CMAccelerometerData) -> HanlinMotionSample {
        var sample = HanlinMotionSample(sensor: .accelerometer, observedAt: Date(), timestampSecondsSinceBoot: value.timestamp)
        sample.accelerationG = acceleration(value.acceleration)
        return sample
    }
    static func gyroscope(_ value: CMGyroData) -> HanlinMotionSample {
        var sample = HanlinMotionSample(sensor: .gyroscope, observedAt: Date(), timestampSecondsSinceBoot: value.timestamp)
        sample.rotationRateRadiansPerSecond = rotation(value.rotationRate)
        return sample
    }
    static func magnetometer(_ value: CMMagnetometerData) -> HanlinMotionSample {
        var sample = HanlinMotionSample(sensor: .magnetometer, observedAt: Date(), timestampSecondsSinceBoot: value.timestamp)
        sample.magneticFieldMicroteslas = magnetic(value.magneticField)
        return sample
    }
    static func deviceMotion(_ value: CMDeviceMotion, referenceFrame: HanlinMotionReferenceFrame) -> HanlinMotionSample {
        let attitude = value.attitude
        let q = attitude.quaternion
        let r = attitude.rotationMatrix
        var sample = HanlinMotionSample(sensor: .deviceMotion, observedAt: Date(), timestampSecondsSinceBoot: value.timestamp)
        sample.deviceMotion = .init(
            attitude: .init(rollRadians: attitude.roll, pitchRadians: attitude.pitch, yawRadians: attitude.yaw,
                quaternion: .init(x: q.x, y: q.y, z: q.z, w: q.w),
                rotationMatrix: [r.m11, r.m12, r.m13, r.m21, r.m22, r.m23, r.m31, r.m32, r.m33], referenceFrame: referenceFrame),
            rotationRateRadiansPerSecond: rotation(value.rotationRate), gravityG: acceleration(value.gravity),
            userAccelerationG: acceleration(value.userAcceleration), magneticFieldMicroteslas: magnetic(value.magneticField.field),
            magneticFieldCalibrationAccuracy: Int(value.magneticField.accuracy.rawValue),
            headingDegrees: value.heading, headingAccuracyDegrees: value.headingAccuracy,
            sensorLocation: String(value.sensorLocation.rawValue))
        return sample
    }
    static func relativeAltitude(_ value: CMAltitudeData) -> HanlinMotionSample {
        var sample = HanlinMotionSample(sensor: .relativeAltitude, observedAt: Date(), timestampSecondsSinceBoot: value.timestamp)
        sample.altitude = .init(relativeAltitudeMeters: value.relativeAltitude.doubleValue,
            pressureKilopascals: value.pressure.doubleValue, absoluteAltitudeMeters: nil, accuracyMeters: nil, precisionMeters: nil)
        return sample
    }
    static func absoluteAltitude(_ value: CMAbsoluteAltitudeData) -> HanlinMotionSample {
        var sample = HanlinMotionSample(sensor: .absoluteAltitude, observedAt: Date(), timestampSecondsSinceBoot: value.timestamp)
        sample.altitude = .init(relativeAltitudeMeters: nil, pressureKilopascals: nil,
            absoluteAltitudeMeters: value.altitude, accuracyMeters: value.accuracy, precisionMeters: value.precision)
        return sample
    }
    static func pedometer(_ value: CMPedometerData) -> HanlinMotionPedometerValue {
        .init(startDate: value.startDate, endDate: value.endDate,
            startTimestampSecondsSince1970: value.startDate.timeIntervalSince1970,
            endTimestampSecondsSince1970: value.endDate.timeIntervalSince1970, numberOfSteps: value.numberOfSteps.stringValue,
            distanceMeters: value.distance?.doubleValue, floorsAscended: value.floorsAscended?.stringValue,
            floorsDescended: value.floorsDescended?.stringValue, currentPaceSecondsPerMeter: value.currentPace?.doubleValue,
            currentCadenceStepsPerSecond: value.currentCadence?.doubleValue,
            averageActivePaceSecondsPerMeter: value.averageActivePace?.doubleValue)
    }
    static func pedometerSample(_ value: CMPedometerData) -> HanlinMotionSample {
        var sample = HanlinMotionSample(sensor: .pedometer, observedAt: Date(), timestampSecondsSinceBoot: nil)
        sample.pedometer = pedometer(value)
        return sample
    }
    private static func acceleration(_ value: CMAcceleration) -> HanlinMotionVector3 { .init(x: value.x, y: value.y, z: value.z) }
    private static func rotation(_ value: CMRotationRate) -> HanlinMotionVector3 { .init(x: value.x, y: value.y, z: value.z) }
    private static func magnetic(_ value: CMMagneticField) -> HanlinMotionVector3 { .init(x: value.x, y: value.y, z: value.z) }
}
#endif
