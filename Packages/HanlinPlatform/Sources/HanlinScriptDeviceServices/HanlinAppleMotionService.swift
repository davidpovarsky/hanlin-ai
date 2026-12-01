import Foundation
import Synchronization
#if canImport(CoreMotion) && os(iOS)
import CoreMotion
import UIKit
#endif

/// Native Core Motion operations shared by SDK hosts, tools and the original
/// Swift/Expo/NativeScript broker adapters. No app-owned recording is started.
public struct HanlinAppleMotionService: Sendable {
    public typealias ProgressHandler = @Sendable (HanlinMotionProgress) async -> Void
    public init() {}

    @MainActor
    public func execute(_ request: HanlinMotionRequest,
                        progress: ProgressHandler? = nil) async throws -> HanlinMotionResult {
        try Task.checkCancellation()
        try request.validate()
        let capabilities = Self.capabilities()
        if request.operation == .capabilities || request.operation == .authorizationStatus {
            var result = HanlinMotionResult(operation: request.operation)
            result.capabilities = capabilities
            return result
        }
        #if canImport(CoreMotion) && os(iOS)
        let sensor = request.operation == .queryPedometer ? .pedometer : request.sensor!
        guard let availability = capabilities.availability(for: sensor), availability.availability == "available" else {
            throw HanlinAppleMotionError.sensorUnavailable(sensor)
        }
        guard capabilities.usageDescriptionPresent else { throw HanlinAppleMotionError.missingUsageDescription }
        if availability.authorization == .denied || availability.authorization == .restricted {
            throw HanlinAppleMotionError.permissionDenied(availability.authorization)
        }
        if request.operation == .capture || availability.authorization == .notDetermined {
            guard UIApplication.shared.applicationState == .active else { throw HanlinAppleMotionError.requiresForeground }
        }
        // A caller explicitly requested history/capture. Apple owns any first-use
        // permission prompt; Core Motion has no separate requestAuthorization API.
        try Task.checkCancellation()
        if request.operation == .queryPedometer {
            return try await queryPedometer(request)
        }
        return try await capture(request, progress: progress)
        #else
        throw HanlinAppleMotionError.unsupportedByPlatform
        #endif
    }

    /// Only native availability/authorization queries. Never starts an update,
    /// requests permission, or infers authorization from an empty result.
    @MainActor
    public static func capabilities() -> HanlinMotionCapabilities {
        let usageDescription = (Bundle.main.object(forInfoDictionaryKey: "NSMotionUsageDescription") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
        #if canImport(CoreMotion) && os(iOS)
        let owner = HanlinMotionSensorOwner.shared
        let pedometerAuthorization = authorization(CMPedometer.authorizationStatus())
        let altitudeAuthorization = authorization(CMAltimeter.authorizationStatus())
        let sensors = HanlinMotionSensor.allCases.map { sensor in
            let available: Bool
            let permission: HanlinMotionAuthorization
            switch sensor {
            case .accelerometer, .gyroscope, .magnetometer, .deviceMotion:
                available = owner.isAvailable(sensor); permission = .notExposedByNativeAPI
            case .relativeAltitude:
                available = CMAltimeter.isRelativeAltitudeAvailable(); permission = altitudeAuthorization
            case .absoluteAltitude:
                available = CMAltimeter.isAbsoluteAltitudeAvailable(); permission = altitudeAuthorization
            case .pedometer:
                available = CMPedometer.isStepCountingAvailable(); permission = pedometerAuthorization
            }
            return HanlinMotionSensorAvailability(sensor: sensor,
                availability: available ? "available" : "unavailable", authorization: permission)
        }
        #if targetEnvironment(simulator)
        let platform = "iOSSimulator"
        #elseif targetEnvironment(macCatalyst)
        let platform = "macCatalyst"
        #else
        let platform = "iOS"
        #endif
        return .init(observedAt: Date(), platform: platform, frameworkPresent: true,
            usageDescriptionPresent: usageDescription, sensors: sensors,
            attitudeReferenceFrames: owner.availableReferenceFrames,
            pedometer: .init(stepCounting: CMPedometer.isStepCountingAvailable(),
                distance: CMPedometer.isDistanceAvailable(), floorCounting: CMPedometer.isFloorCountingAvailable(),
                pace: CMPedometer.isPaceAvailable(), cadence: CMPedometer.isCadenceAvailable(),
                eventTracking: CMPedometer.isPedometerEventTrackingAvailable()))
        #else
        #if canImport(CoreMotion)
        let frameworkPresent = true
        #else
        let frameworkPresent = false
        #endif
        #if os(macOS)
        let platform = "macOS"
        #else
        let platform = "unsupported"
        #endif
        return .init(observedAt: Date(), platform: platform, frameworkPresent: frameworkPresent,
            usageDescriptionPresent: usageDescription,
            sensors: HanlinMotionSensor.allCases.map {
                .init(sensor: $0, availability: "unsupportedByPlatform", authorization: .unsupportedByPlatform)
            }, attitudeReferenceFrames: [], pedometer: nil)
        #endif
    }

    #if canImport(CoreMotion) && os(iOS)
    static func authorization(_ value: CMAuthorizationStatus) -> HanlinMotionAuthorization {
        switch value {
        case .notDetermined: .notDetermined
        case .restricted: .restricted
        case .denied: .denied
        case .authorized: .authorized
        @unknown default: .unknown
        }
    }

    @MainActor
    private func capture(_ request: HanlinMotionRequest,
                         progress: ProgressHandler?) async throws -> HanlinMotionResult {
        let sensor = request.sensor!
        let startedAt = Date()
        let clock = ContinuousClock()
        let began = clock.now
        let duration = request.durationSeconds!
        let interval = request.intervalSeconds!
        let native = sensor.usesMotionManager
            ? try HanlinMotionSensorOwner.shared.begin(sensor: sensor, interval: interval,
                referenceFrame: request.referenceFrame)
            : HanlinMotionCallbackCapture.begin(sensor: sensor, startDate: startedAt)
        var result = HanlinMotionResult(operation: .capture)
        var statistics = HanlinMotionCaptureStatistics(sensor: sensor, startedAt: startedAt,
            endedAt: startedAt, requestedDurationSeconds: duration, requestedIntervalSeconds: interval,
            elapsedSeconds: 0,
            cadenceControl: sensor.usesMotionManager ? "requestedNativeAndObservation" : "observationOnly",
            configuredNativeIntervalAtStartSeconds: native.configuredInterval(),
            samplesIncluded: request.includeSamples ?? true, stopReason: "durationReached")
        // The native lifetime is independent of a slow progress consumer. The
        // callback must still return for its own caller task to finish.
        let deadline = Task { @MainActor in
            do {
                try await Task.sleep(nanoseconds: HanlinMotionRequest.nanoseconds(duration))
                native.stop(reason: "durationReached")
            } catch { /* A completed/cancelled call owns cleanup below. */ }
        }
        defer { deadline.cancel(); native.stop(reason: "callerFinished") }

        return try await withTaskCancellationHandler {
            do {
                if let progress {
                    await progress(.init(stage: "started", observedSampleCount: 0, elapsedSeconds: 0,
                        requestedDurationSeconds: duration, latestSample: nil))
                }
                var previousTime = native.initialMeasurementTime
                while true {
                    try Task.checkCancellation()
                    if let sample = native.takeLatest(), let time = sample.measurementTime,
                       previousTime.map({ time > $0 }) ?? true {
                        // Preserve actual measurement times. Polling the same
                        // latest sample twice never creates two observations.
                        if let previous = statistics.lastMeasurementTime {
                            let delta = time - previous
                            statistics.minimumObservedIntervalSeconds = min(statistics.minimumObservedIntervalSeconds ?? delta, delta)
                            statistics.maximumObservedIntervalSeconds = max(statistics.maximumObservedIntervalSeconds ?? delta, delta)
                        }
                        previousTime = time
                        statistics.firstMeasurementTime = statistics.firstMeasurementTime ?? time
                        statistics.lastMeasurementTime = time
                        statistics.observedSampleCount += 1
                        result.latestSample = sample
                        if statistics.samplesIncluded { result.samples.append(sample) }
                        // Stop before delivering the final observation: an
                        // uncooperative sink cannot extend the native session.
                        if let maximum = request.maximumSampleCount, statistics.observedSampleCount >= maximum {
                            native.stop(reason: "maximumSampleCountReached")
                        }
                        if let progress {
                            await progress(.init(stage: "sample", observedSampleCount: statistics.observedSampleCount,
                                elapsedSeconds: Self.seconds(began.duration(to: clock.now)),
                                requestedDurationSeconds: duration, latestSample: sample))
                        }
                    }
                    if let failure = native.failure() {
                        native.stop(reason: "nativeFailure")
                        if statistics.observedSampleCount == 0 { throw HanlinAppleMotionError.nativeFailure(failure) }
                        result.completionStatus = "partial"; result.failure = failure
                        break
                    }
                    if native.isStopped { break }
                    let remaining = duration - Self.seconds(began.duration(to: clock.now))
                    if remaining <= 0 {
                        native.stop(reason: "durationReached")
                        break
                    }
                    try await Task.sleep(nanoseconds: HanlinMotionRequest.nanoseconds(min(interval, remaining)))
                }
            } catch is CancellationError {
                native.stop(reason: "cancelled")
                guard statistics.observedSampleCount > 0 else { throw CancellationError() }
                result.completionStatus = "cancelled"
            } catch {
                native.stop(reason: "failed")
                throw error
            }
            if Task.isCancelled {
                native.stop(reason: "cancelled")
                guard statistics.observedSampleCount > 0 else { throw CancellationError() }
                result.completionStatus = "cancelled"
            }
            native.stop(reason: "durationReached")
            statistics.endedAt = native.stoppedAt ?? Date()
            statistics.elapsedSeconds = Self.seconds(began.duration(to: native.stoppedInstant ?? clock.now))
            statistics.stopReason = native.stopReason ?? "durationReached"
            statistics.nativeStopRequested = true
            statistics.configuredNativeIntervalAtEndSeconds = native.configuredInterval()
            statistics.replacedCallbackSampleCount = native.replacedSampleCount()
            if statistics.observedSampleCount > 1, let first = statistics.firstMeasurementTime,
               let last = statistics.lastMeasurementTime {
                statistics.meanObservedIntervalSeconds = (last - first) / Double(statistics.observedSampleCount - 1)
            }
            if result.completionStatus == "completed" && statistics.observedSampleCount == 0 {
                result.completionStatus = "noData"
            }
            if statistics.stopReason == "applicationBackgrounded" { result.completionStatus = "interrupted" }
            result.capture = statistics
            if let progress, !Task.isCancelled {
                await progress(.init(stage: result.completionStatus,
                    observedSampleCount: statistics.observedSampleCount, elapsedSeconds: statistics.elapsedSeconds,
                    requestedDurationSeconds: duration, latestSample: result.latestSample))
            }
            return result
        } onCancel: {
            // No Core Motion object crosses actor isolation. Cancellation stops
            // only this lease; other users of the native channel remain active.
            Task { @MainActor in native.stop(reason: "cancelled") }
        }
    }
    #endif

    static func seconds(_ duration: Duration) -> Double {
        let value = duration.components
        return Double(value.seconds) + Double(value.attoseconds) / 1_000_000_000_000_000_000
    }
}

/// A bounded handoff from Apple's serial callback queues. No callback creates a
/// task or waits for UI. Values are copied before the native object expires.
final class HanlinMotionCallbackBuffer: Sendable {
    private struct State: Sendable {
        var active = true
        var latest: HanlinMotionSample?
        var failure: HanlinMotionNativeFailure?
        var replaced = 0
    }
    private let state = Mutex(State())

    func offer(sample: HanlinMotionSample?, failure: HanlinMotionNativeFailure?) {
        state.withLock { value in
            guard value.active else { return }
            if let sample {
                if value.latest != nil { value.replaced += 1 }
                value.latest = sample
            }
            if let failure { value.failure = failure }
        }
    }

    func takeLatest() -> HanlinMotionSample? {
        state.withLock { value in
            let result = value.latest; value.latest = nil; return result
        }
    }
    func latest() -> HanlinMotionSample? { state.withLock { $0.latest } }
    func failure() -> HanlinMotionNativeFailure? { state.withLock { $0.failure } }
    func replacedSampleCount() -> Int { state.withLock { $0.replaced } }
    func close() { state.withLock { $0.active = false } }
}

/// A single invocation's native lifetime. A stop snapshots pending values before
/// releasing its actual native resources. Late callbacks cannot mutate results.
@MainActor
final class HanlinMotionNativeCapture {
    let initialMeasurementTime: Double?
    private let readSample: () -> HanlinMotionSample?
    private let readFailure: () -> HanlinMotionNativeFailure?
    private let readInterval: () -> Double?
    private let readReplacedCount: () -> Int?
    private let stopNative: () -> Void
    private var finalSample: HanlinMotionSample?
    private var finalFailure: HanlinMotionNativeFailure?
    private var finalInterval: Double?
    private var finalReplacedCount: Int?
    #if canImport(CoreMotion) && os(iOS)
    private var backgroundObserver: (any NSObjectProtocol)?
    #endif
    private(set) var isStopped = false
    private(set) var stopReason: String?
    private(set) var stoppedAt: Date?
    private(set) var stoppedInstant: ContinuousClock.Instant?

    init(initialMeasurementTime: Double? = nil, readSample: @escaping () -> HanlinMotionSample?,
         readFailure: @escaping () -> HanlinMotionNativeFailure? = { nil },
         readInterval: @escaping () -> Double? = { nil }, readReplacedCount: @escaping () -> Int? = { nil },
         stopNative: @escaping () -> Void) {
        self.initialMeasurementTime = initialMeasurementTime; self.readSample = readSample
        self.readFailure = readFailure; self.readInterval = readInterval
        self.readReplacedCount = readReplacedCount; self.stopNative = stopNative
        #if canImport(CoreMotion) && os(iOS)
        backgroundObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.stop(reason: "applicationBackgrounded") }
        }
        #endif
    }

    func takeLatest() -> HanlinMotionSample? {
        if !isStopped { return readSample() }
        let result = finalSample; finalSample = nil; return result
    }
    func failure() -> HanlinMotionNativeFailure? { isStopped ? finalFailure : readFailure() }
    func configuredInterval() -> Double? { isStopped ? finalInterval : readInterval() }
    func replacedSampleCount() -> Int? { isStopped ? finalReplacedCount : readReplacedCount() }

    func stop(reason: String) {
        guard !isStopped else { return }
        finalSample = readSample(); finalFailure = readFailure()
        finalInterval = readInterval(); finalReplacedCount = readReplacedCount()
        isStopped = true; stopReason = reason; stoppedAt = Date(); stoppedInstant = ContinuousClock().now
        stopNative()
        #if canImport(CoreMotion) && os(iOS)
        if let backgroundObserver { NotificationCenter.default.removeObserver(backgroundObserver) }
        backgroundObserver = nil
        #endif
    }
}
