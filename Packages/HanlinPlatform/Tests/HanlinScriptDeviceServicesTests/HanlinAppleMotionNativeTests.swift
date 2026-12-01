import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(CoreMotion) && os(iOS)
import CoreMotion
#endif

@Suite("Apple motion actual native availability", .serialized)
@MainActor
struct HanlinAppleMotionNativeTests {
    @Test func discoveryReadsActualNativeStateWithoutStartingUpdates() async throws {
        #if canImport(CoreMotion) && os(iOS)
        let activeBefore = HanlinMotionSensor.allCases.filter(\.usesMotionManager).map { HanlinMotionSensorOwner.shared.isActive($0) }
        let pedometerAuthorization = CMPedometer.authorizationStatus()
        let altitudeAuthorization = CMAltimeter.authorizationStatus()
        #endif
        let before = Date()
        let result = try await HanlinAppleMotionService().execute(.init(operation: .capabilities))
        let capabilities = try #require(result.capabilities)
        #expect(capabilities.observedAt >= before && capabilities.observedAt <= Date())
        #expect(result.samples.isEmpty && result.latestSample == nil)
        #expect(Set(capabilities.sensors.map(\.sensor)) == Set(HanlinMotionSensor.allCases))
        #if canImport(CoreMotion) && os(iOS)
        #expect(capabilities.pedometer?.stepCounting == CMPedometer.isStepCountingAvailable())
        #expect(capabilities.pedometer?.distance == CMPedometer.isDistanceAvailable())
        #expect(capabilities.pedometer?.floorCounting == CMPedometer.isFloorCountingAvailable())
        #expect(capabilities.availability(for: .relativeAltitude)?.availability == (CMAltimeter.isRelativeAltitudeAvailable() ? "available" : "unavailable"))
        #expect(capabilities.availability(for: .absoluteAltitude)?.availability == (CMAltimeter.isAbsoluteAltitudeAvailable() ? "available" : "unavailable"))
        #expect(capabilities.availability(for: .accelerometer)?.authorization == .notExposedByNativeAPI)
        #expect(CMPedometer.authorizationStatus() == pedometerAuthorization && CMAltimeter.authorizationStatus() == altitudeAuthorization)
        #expect(HanlinMotionSensor.allCases.filter(\.usesMotionManager).map { HanlinMotionSensorOwner.shared.isActive($0) } == activeBefore)
        #else
        #expect(capabilities.sensors.allSatisfy { $0.availability == "unsupportedByPlatform" && $0.authorization == .unsupportedByPlatform })
        #expect(capabilities.pedometer == nil && capabilities.attitudeReferenceFrames.isEmpty)
        #endif
    }

    @Test func actualUnavailableSensorsReturnErrorsWithoutInventedMeasurements() async throws {
        let capabilities = HanlinAppleMotionService.capabilities()
        let unavailable = capabilities.sensors.filter { $0.availability != "available" }
        for sensor in unavailable {
            var request = HanlinMotionRequest(operation: .capture)
            request.sensor = sensor.sensor; request.durationSeconds = 0.05; request.intervalSeconds = 0.01
            do {
                _ = try await HanlinAppleMotionService().execute(request)
                Issue.record("Native unavailable/unsupported hardware must not produce a successful capture")
            } catch let error as HanlinAppleMotionError {
                #if canImport(CoreMotion) && os(iOS)
                #expect(error == .sensorUnavailable(sensor.sensor))
                #else
                #expect(error == .unsupportedByPlatform)
                #endif
            }
        }
        // On a fully equipped device this loop may have no unavailable sensor.
        // That is not positive sensor evidence; the separately gated suite is required.
    }

    @Test func cancelledCallsDoNotStartNativeWork() async throws {
        for operation in [HanlinMotionOperation.capabilities, .capture] {
            let task = Task { @MainActor in
                withUnsafeCurrentTask { $0?.cancel() }
                var request = HanlinMotionRequest(operation: operation)
                if operation == .capture {
                    request.sensor = .accelerometer; request.durationSeconds = 1; request.intervalSeconds = 0.05
                }
                return try await HanlinAppleMotionService().execute(request)
            }
            do { _ = try await task.value; Issue.record("Cancellation must be observed before any native probe or start") }
            catch is CancellationError {}
        }
    }

    @Test func invalidCaptureIsRejectedBeforePlatformOrPermissionAccess() async throws {
        var request = HanlinMotionRequest(operation: .capture)
        request.sensor = .accelerometer
        do {
            _ = try await HanlinAppleMotionService().execute(request)
            Issue.record("An unbounded capture must never start")
        } catch let error as HanlinAppleMotionError {
            guard case .invalidRequest = error else { Issue.record("Validation must precede native availability/authorization"); return }
        }
    }

    @Test func liveCatalogSeparatesDiscoveryFromNativeSensorAvailability() async throws {
        let before = HanlinAppleMotionService.capabilities()
        let entries = try await HanlinAppleCapabilityCatalog.liveSnapshot(.init(family: "motion"))
        #expect(entries.count == HanlinMotionOperation.allCases.count)
        for entry in entries {
            let observation = try #require(entry.runtimeObservation)
            #expect(observation.requirements["platform"] == before.platform)
            for sensor in before.sensors {
                #expect(observation.requirements[sensor.sensor.rawValue + "Hardware"] == sensor.availability)
                #expect(observation.authorization[sensor.sensor.rawValue] == sensor.authorization.rawValue)
            }
            #expect(entry.verification["device"] == "NOT_RUN")
            if ["motion.capabilities", "motion.authorization_status"].contains(entry.operationID) {
                #expect(entry.runtimeAvailability == "available")
            } else if before.sensors.allSatisfy({ $0.availability == "unsupportedByPlatform" }) {
                #expect(entry.runtimeAvailability == "unsupported")
            }
        }
    }
}

#if canImport(CoreMotion) && os(iOS)
/// Requires an explicitly admitted physical device, real motion hardware and
/// the real host usage description. Disabled is an OPEN gate, never a device pass.
@Suite("Apple motion physical device acceptance", .serialized,
       .enabled(if: ProcessInfo.processInfo.environment["HANLIN_MOTION_DEVICE_ACCEPTANCE"] == "1"))
@MainActor
struct HanlinAppleMotionDeviceAcceptanceTests {
    private func requireDevice(_ sensor: HanlinMotionSensor) throws {
        #if targetEnvironment(simulator)
        throw HanlinAppleMotionError.invalidRequest("physical_device_acceptance_cannot_run_on_simulator")
        #else
        let capabilities = HanlinAppleMotionService.capabilities()
        #expect(capabilities.platform == "iOS")
        try #require(capabilities.usageDescriptionPresent, "The real signed host must provide NSMotionUsageDescription")
        try #require(capabilities.availability(for: sensor)?.availability == "available", "This case needs the actual selected hardware")
        #endif
    }

    private func capture(_ sensor: HanlinMotionSensor, duration: Double = 3,
                         count: Int? = 3) -> HanlinMotionRequest {
        var request = HanlinMotionRequest(operation: .capture)
        request.sensor = sensor; request.durationSeconds = duration; request.intervalSeconds = 0.05
        request.maximumSampleCount = count
        return request
    }

    @Test func realAccelerometerGyroscopeAndAttitudeHaveNativeTimestamps() async throws {
        for sensor in [HanlinMotionSensor.accelerometer, .gyroscope, .deviceMotion] {
            try requireDevice(sensor)
            let result = try await HanlinAppleMotionService().execute(capture(sensor))
            let statistics = try #require(result.capture)
            #expect(result.completionStatus == "completed")
            try #require(statistics.observedSampleCount > 0)
            #expect(statistics.observedSampleCount <= 3 && result.samples.count == statistics.observedSampleCount)
            let times = result.samples.compactMap(\.timestampSecondsSinceBoot)
            #expect(times.count == result.samples.count && times.allSatisfy { $0.isFinite && $0 > 0 })
            #expect(zip(times, times.dropFirst()).allSatisfy { first, second in first < second })
            #expect(!HanlinMotionSensorOwner.shared.isActive(sensor))
            #expect(statistics.nativeStopRequested)
            if sensor == .deviceMotion {
                let motion = try #require(result.latestSample?.deviceMotion)
                #expect(motion.attitude.rotationMatrix.count == 9)
                #expect(motion.attitude.referenceFrame == .xArbitraryZVertical)
            }
        }
    }

    @Test func realRelativeAltitudeAndPressureUseNativeUnits() async throws {
        try requireDevice(.relativeAltitude)
        let result = try await HanlinAppleMotionService().execute(capture(.relativeAltitude, duration: 12, count: 2))
        let altitude = try #require(result.latestSample?.altitude)
        #expect(altitude.relativeAltitudeMeters?.isFinite == true)
        #expect(try #require(altitude.pressureKilopascals) > 0)
        #expect(altitude.absoluteAltitudeMeters == nil)
        #expect(result.capture?.cadenceControl == "observationOnly")
    }

    @Test func realAbsoluteAltitudeIsSeparateAndPreservesAccuracy() async throws {
        try requireDevice(.absoluteAltitude)
        let result = try await HanlinAppleMotionService().execute(capture(.absoluteAltitude, duration: 12, count: 1))
        let altitude = try #require(result.latestSample?.altitude)
        #expect(altitude.absoluteAltitudeMeters?.isFinite == true)
        #expect(altitude.accuracyMeters != nil && altitude.precisionMeters != nil)
        #expect(altitude.relativeAltitudeMeters == nil && altitude.pressureKilopascals == nil)
    }

    @Test func nativePedometerHistoryReturnsItsActualIntervalAndCounts() async throws {
        try requireDevice(.pedometer)
        var request = HanlinMotionRequest(operation: .queryPedometer)
        request.endDate = Date(); request.startDate = request.endDate!.addingTimeInterval(-300)
        request.timeoutSeconds = 30
        let result = try await HanlinAppleMotionService().execute(request)
        let value = try #require(result.pedometer)
        #expect(result.completionStatus == "completed")
        #expect(Int64(value.numberOfSteps) != nil)
        #expect(value.startTimestampSecondsSince1970 == value.startDate.timeIntervalSince1970)
        #expect(value.endTimestampSecondsSince1970 == value.endDate.timeIntervalSince1970)
        #expect(value.startDate == request.startDate && value.endDate == request.endDate)
        // Zero native steps is valid; no arbitrary walking activity is fabricated.
    }

    @Test func livePedometerCaptureReturnsRealCumulativeActivity() async throws {
        try requireDevice(.pedometer)
        let result = try await HanlinAppleMotionService().execute(capture(.pedometer, duration: 30, count: 1))
        let sample = try #require(result.latestSample,
            "The physical operator must perform actual pedestrian activity during this admitted case")
        let value = try #require(sample.pedometer)
        #expect(sample.timestampSecondsSinceBoot == nil && Int64(value.numberOfSteps) != nil)
        #expect(value.startDate <= value.endDate && result.capture?.cadenceControl == "observationOnly")
    }

    @Test func realMagnetometerValuesRetainNativeMeasurementTime() async throws {
        try requireDevice(.magnetometer)
        let result = try await HanlinAppleMotionService().execute(capture(.magnetometer))
        let sample = try #require(result.latestSample)
        let value = try #require(sample.magneticFieldMicroteslas)
        #expect(value.x.isFinite && value.y.isFinite && value.z.isFinite)
        #expect(try #require(sample.timestampSecondsSinceBoot) > 0)
    }

    @Test func cancellingOneRealLeaseDoesNotStopTheOther() async throws {
        try requireDevice(.accelerometer)
        let firstReady = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let secondReady = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let releaseSecond = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let first = Task { @MainActor in
            defer { firstReady.continuation.finish() }
            return try await HanlinAppleMotionService().execute(capture(.accelerometer, duration: 8, count: nil)) { event in
                if event.stage == "sample" { firstReady.continuation.yield(()) }
            }
        }
        let second = Task { @MainActor in
            defer { secondReady.continuation.finish() }
            return try await HanlinAppleMotionService().execute(capture(.accelerometer, duration: 8, count: 3)) { event in
                if event.stage == "sample" && event.observedSampleCount == 1 {
                    secondReady.continuation.yield(())
                    var gate = releaseSecond.stream.makeAsyncIterator()
                    _ = await gate.next()
                }
            }
        }
        defer { first.cancel(); second.cancel(); releaseSecond.continuation.finish() }
        var firstIterator = firstReady.stream.makeAsyncIterator()
        var secondIterator = secondReady.stream.makeAsyncIterator()
        try #require(await firstIterator.next() != nil)
        try #require(await secondIterator.next() != nil)
        first.cancel()
        let cancelled = try await first.value
        #expect(cancelled.completionStatus == "cancelled")
        #expect(HanlinMotionSensorOwner.shared.isActive(.accelerometer))
        releaseSecond.continuation.yield(())
        releaseSecond.continuation.finish()
        let completed = try await second.value
        #expect(completed.completionStatus == "completed" && completed.capture?.observedSampleCount == 3)
        #expect(!HanlinMotionSensorOwner.shared.isActive(.accelerometer))
    }

    @Test func nativeDeadlineStopsCaptureWhileProgressIsSlow() async throws {
        try requireDevice(.accelerometer)
        let result = try await HanlinAppleMotionService().execute(capture(.accelerometer, duration: 0.25, count: nil)) { event in
            if event.stage == "started" { try? await Task.sleep(nanoseconds: 750_000_000) }
        }
        let statistics = try #require(result.capture)
        #expect(statistics.stopReason == "durationReached" && statistics.nativeStopRequested)
        #expect(statistics.elapsedSeconds < 0.75)
        #expect(!HanlinMotionSensorOwner.shared.isActive(.accelerometer))
    }
}
#endif
