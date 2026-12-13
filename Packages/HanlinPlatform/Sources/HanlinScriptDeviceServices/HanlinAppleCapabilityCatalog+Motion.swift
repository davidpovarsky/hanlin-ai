import Foundation

extension HanlinAppleCapabilityCatalog {
    static var motionOperations: [HanlinAppleCapabilityDescriptor] {
        let date: [String: Any] = ["type": "string", "format": "date-time"]
        let count: [String: Any] = ["type": "string", "pattern": "^(0|[1-9][0-9]*)$",
            "description": "A native integer count represented as a decimal string, without JavaScript rounding."]
        let sensor: [String: Any] = ["type": "string", "enum": HanlinMotionSensor.allCases.map(\.rawValue)]
        let frame: [String: Any] = ["type": "string", "enum": HanlinMotionReferenceFrame.allCases.map(\.rawValue)]
        let vector = object(["x": number, "y": number, "z": number], required: ["x", "y", "z"])
        let quaternion = object(["x": number, "y": number, "z": number, "w": number], required: ["x", "y", "z", "w"])
        let attitude = object([
            "rollRadians": number, "pitchRadians": number, "yawRadians": number,
            "quaternion": ["$ref": "#/$defs/HanlinMotionQuaternion"],
            "rotationMatrix": ["type": "array", "items": number, "minItems": 9, "maxItems": 9,
                "description": "Native row-major m11,m12,m13,m21,m22,m23,m31,m32,m33."],
            "referenceFrame": frame
        ], required: ["rollRadians", "pitchRadians", "yawRadians", "quaternion", "rotationMatrix", "referenceFrame"])
        let device = object([
            "attitude": ["$ref": "#/$defs/HanlinMotionAttitude"],
            "rotationRateRadiansPerSecond": ["$ref": "#/$defs/HanlinMotionVector3"],
            "gravityG": ["$ref": "#/$defs/HanlinMotionVector3"],
            "userAccelerationG": ["$ref": "#/$defs/HanlinMotionVector3"],
            "magneticFieldMicroteslas": ["$ref": "#/$defs/HanlinMotionVector3"],
            "magneticFieldCalibrationAccuracy": integer,
            "headingDegrees": ["type": "number", "description": "Native negative value means no valid heading for this reference frame."],
            "headingAccuracyDegrees": ["type": "number", "description": "Native negative value means invalid heading accuracy."],
            "sensorLocation": ["type": "string", "description": "The exact decimal raw value of Apple's sensor-location enum."]
        ], required: ["attitude", "rotationRateRadiansPerSecond", "gravityG", "userAccelerationG",
            "magneticFieldMicroteslas", "magneticFieldCalibrationAccuracy", "headingDegrees", "headingAccuracyDegrees", "sensorLocation"])
        let altitude = object([
            "relativeAltitudeMeters": number, "pressureKilopascals": number,
            "absoluteAltitudeMeters": number, "accuracyMeters": number, "precisionMeters": number
        ])
        let pedometer = object([
            "startDate": date, "endDate": date,
            "startTimestampSecondsSince1970": number, "endTimestampSecondsSince1970": number,
            "numberOfSteps": count, "distanceMeters": number,
            "floorsAscended": count, "floorsDescended": count, "currentPaceSecondsPerMeter": number,
            "currentCadenceStepsPerSecond": number, "averageActivePaceSecondsPerMeter": number
        ], required: ["startDate", "endDate", "startTimestampSecondsSince1970", "endTimestampSecondsSince1970", "numberOfSteps"])
        let sample = object([
            "sensor": sensor, "observedAt": date,
            "timestampSecondsSinceBoot": ["type": "number", "description": "Unmodified CMLogItem timestamp. Pedometer uses startDate/endDate and omits this field."],
            "accelerationG": ["$ref": "#/$defs/HanlinMotionVector3"],
            "rotationRateRadiansPerSecond": ["$ref": "#/$defs/HanlinMotionVector3"],
            "magneticFieldMicroteslas": ["$ref": "#/$defs/HanlinMotionVector3"],
            "deviceMotion": ["$ref": "#/$defs/HanlinMotionDeviceValue"],
            "altitude": ["$ref": "#/$defs/HanlinMotionAltitudeValue"],
            "pedometer": ["$ref": "#/$defs/HanlinMotionPedometerValue"]
        ], required: ["sensor", "observedAt"])
        let availability = object([
            "sensor": sensor, "availability": ["type": "string", "enum": ["available", "unavailable", "unsupportedByPlatform"]],
            "authorization": ["type": "string", "enum": ["notDetermined", "restricted", "denied", "authorized", "unknown",
                "notExposedByNativeAPI", "unsupportedByPlatform"]]
        ], required: ["sensor", "availability", "authorization"])
        let pedometerCapabilities = object([
            "stepCounting": boolean, "distance": boolean, "floorCounting": boolean,
            "pace": boolean, "cadence": boolean, "eventTracking": boolean
        ], required: ["stepCounting", "distance", "floorCounting", "pace", "cadence", "eventTracking"])
        let capabilities = object([
            "observedAt": date, "platform": string, "frameworkPresent": boolean, "usageDescriptionPresent": boolean,
            "sensors": ["type": "array", "items": ["$ref": "#/$defs/HanlinMotionSensorAvailability"]],
            "attitudeReferenceFrames": ["type": "array", "items": frame],
            "pedometer": ["$ref": "#/$defs/HanlinMotionPedometerCapabilities"]
        ], required: ["observedAt", "platform", "frameworkPresent", "usageDescriptionPresent", "sensors", "attitudeReferenceFrames"])
        let statistics = object([
            "sensor": sensor, "startedAt": date, "endedAt": date,
            "requestedDurationSeconds": number, "requestedIntervalSeconds": number, "elapsedSeconds": number,
            "cadenceControl": ["type": "string", "enum": ["requestedNativeAndObservation", "observationOnly"]],
            "configuredNativeIntervalAtStartSeconds": number, "configuredNativeIntervalAtEndSeconds": number,
            "observedSampleCount": ["type": "integer", "minimum": 0], "samplesIncluded": boolean,
            "firstMeasurementTime": number, "lastMeasurementTime": number,
            "minimumObservedIntervalSeconds": number, "maximumObservedIntervalSeconds": number, "meanObservedIntervalSeconds": number,
            "replacedCallbackSampleCount": ["type": "integer", "minimum": 0],
            "stopReason": string, "nativeStopRequested": boolean
        ], required: ["sensor", "startedAt", "endedAt", "requestedDurationSeconds", "requestedIntervalSeconds",
            "elapsedSeconds", "cadenceControl", "observedSampleCount", "samplesIncluded", "stopReason", "nativeStopRequested"])
        let failure = object(["domain": string, "code": integer, "description": string], required: ["domain", "code", "description"])
        let definitions: [String: Any] = [
            "HanlinMotionVector3": vector, "HanlinMotionQuaternion": quaternion, "HanlinMotionAttitude": attitude,
            "HanlinMotionDeviceValue": device, "HanlinMotionAltitudeValue": altitude, "HanlinMotionPedometerValue": pedometer,
            "HanlinMotionSample": sample, "HanlinMotionSensorAvailability": availability,
            "HanlinMotionPedometerCapabilities": pedometerCapabilities, "HanlinMotionCapabilities": capabilities,
            "HanlinMotionCaptureStatistics": statistics, "HanlinMotionNativeFailure": failure
        ]
        var response = object([
            "operation": ["type": "string", "enum": HanlinMotionOperation.allCases.map(\.rawValue)],
            "completionStatus": ["type": "string", "enum": ["completed", "noData", "partial", "cancelled", "interrupted"]],
            "capabilities": ["$ref": "#/$defs/HanlinMotionCapabilities"],
            "pedometer": ["$ref": "#/$defs/HanlinMotionPedometerValue"],
            "capture": ["$ref": "#/$defs/HanlinMotionCaptureStatistics"],
            "samples": ["type": "array", "items": ["$ref": "#/$defs/HanlinMotionSample"]],
            "latestSample": ["$ref": "#/$defs/HanlinMotionSample"],
            "failure": ["$ref": "#/$defs/HanlinMotionNativeFailure"]
        ], required: ["operation", "completionStatus", "samples"])
        response["$defs"] = definitions
        let positiveTime: [String: Any] = ["type": "number", "exclusiveMinimum": 0,
            "description": "Finite positive seconds representable by native UInt64 nanoseconds. No product duration quota is imposed."]
        let properties: [String: Any] = [
            "sensor": sensor, "durationSeconds": positiveTime,
            "intervalSeconds": ["type": "number", "exclusiveMinimum": 0,
                "description": "Requested observation interval. Raw sensors also request this native update interval; hardware clamps it. Pedometer/altimeter native delivery remains system-controlled."],
            "maximumSampleCount": ["type": "integer", "minimum": 1, "maximum": 9_007_199_254_740_991,
                "description": "Optional caller-selected observation count; stops this invocation as soon as reached. Upper bound is the exact JavaScript integer representation, not a product quota."],
            "includeSamples": ["type": "boolean", "default": true,
                "description": "False retains only statistics and latestSample in the result; progress still contains actual observations. Native callback buffering is always bounded."],
            "referenceFrame": ["type": "string", "enum": HanlinMotionReferenceFrame.allCases.map(\.rawValue),
                "default": "xArbitraryZVertical", "description": "Only for deviceMotion. Must be natively available; conflicting concurrent reference frames fail explicitly."],
            "startDate": date, "endDate": date, "timeoutSeconds": positiveTime
        ]
        return HanlinMotionOperation.allCases.map { operation in
            let title: (String, String)
            let required: [String]
            switch operation {
            case .capabilities:
                title = ("Inspect actual device motion sensors and supported metrics", "בדיקת חיישני התנועה והמדדים הזמינים במכשיר"); required = []
            case .authorizationStatus:
                title = ("Read native motion authorization without requesting access", "בדיקת הרשאות תנועה ללא בקשת גישה"); required = []
            case .queryPedometer:
                title = ("Read actual pedometer history for a specified interval", "קריאת היסטוריית צעדים לטווח זמן מוגדר")
                required = ["startDate", "endDate", "timeoutSeconds"]
            case .capture:
                title = ("Capture real device motion for a finite caller-selected duration", "דגימת תנועה אמיתית למשך זמן מוגדר")
                required = ["sensor", "durationSeconds", "intervalSeconds"]
            }
            var request = properties.filter { operation.requestKeys.contains($0.key) }
            request["operation"] = ["type": "string", "const": operation.rawValue]
            var requestSchema = object(request, required: ["operation"] + required)
            if operation == .capture {
                requestSchema["if"] = ["required": ["referenceFrame"]]
                requestSchema["then"] = ["properties": ["sensor": ["const": HanlinMotionSensor.deviceMotion.rawValue]]]
            }
            let accessesData = operation == .capture || operation == .queryPedometer
            var entry = descriptor(operationID: "motion." + operation.rawValue, family: "motion", framework: "CoreMotion",
                english: title.0, hebrew: title.1, request: requestSchema, response: response,
                swiftSymbol: "HanlinAppleMotionService.execute(_: HanlinMotionRequest, progress: ProgressHandler?) async throws -> HanlinMotionResult",
                sourceFile: "HanlinAppleMotionService.swift", sideEffect: accessesData ? "readSensitiveData" : "read",
                usageDescriptions: accessesData ? ["NSMotionUsageDescription"] : [], requiresPermission: accessesData,
                limitations: [
                    "Discovery never starts sensors or requests permission. CMMotionManager has no authorization-status getter; pedometer/altimeter authorization is never used as a proxy for raw sensors.",
                    "The installed SDK marks the device manager and altimeter unavailable on macOS. Discovery reports unsupportedByPlatform there; a simulator without sensors returns unavailable, never generated data.",
                    "Explicit history/capture may trigger Apple's first-use Motion & Fitness prompt. A nonempty host NSMotionUsageDescription is checked before native data access; no invented requestAuthorization API or app-level approval is added.",
                    "Capture requires the foreground app, stops on background entry, and has its own finite native deadline. This API does not establish a background monitoring entitlement or resume a previous capture silently.",
                    "One native CMMotionManager serves this service's raw sensor channels. Compatible concurrent invocations have independent leases; the fastest requested interval drives a shared channel. Conflicting attitude frames are rejected because one native channel cannot use two frames.",
                    "Native callbacks copy typed values into bounded latest-sample buffers. The caller controls observation cadence and retained results. Repeated timestamps do not create duplicate samples; this is sampled observation, not a lossless sensor recorder.",
                    "Configured intervals are native property values, not achieved rates. Actual measurement times and observed min/max/mean intervals are reported. Altimeter and cumulative pedometer callbacks use Apple's delivery cadence.",
                    "Raw and altitude times remain unmodified CMLogItem timestamps. Pedometer keeps native startDate/endDate. observedAt is wall-clock receipt time, not a fabricated measurement timestamp.",
                    "Relative altitude is measured from the native invocation's first sample; absolute altitude is a separate supported-hardware API. Missing values remain absent. Counts use exact decimal strings; vector, angle, pressure, pace and cadence units are explicit.",
                    "True-north attitude additionally depends on an available calibrated magnetometer and system location services. Native movement/true-north errors are returned; this service does not start a location session or change settings.",
                    "Apple retains pedometer history for up to seven days. A historical query has a caller timeout but no public native cancellation handle. Its manager stays alive until the native callback, while late results after timeout/cancellation are ignored.",
                    "Progress consumers must return/cooperate with cancellation. The native deadline and cancellation cleanup do not wait for progress rendering, and no callback queue is shared with unrelated work."
                ])
            entry.requiresForeground = operation == .capture
            entry.allowedContexts = operation == .capture ? ["mainApplication"] : ["mainApplication", "appIntent"]
            entry.presentation = [
                "activity": "actual sample count, elapsed time, native error and cancellation through the original tool progress sink",
                "result": "typed native measurements, units, timestamps, availability and completion state; original result storage and copy action",
                "composer": "sensor, finite duration, interval, reference frame and sample retention are explicit tool parameters; dedicated UI is owned by the presentation lane",
                "open": "no public standalone Core Motion app deep link; inspect or copy the original result"
            ]
            entry.documentationURLs = [
                "https://developer.apple.com/documentation/coremotion/cmmotionmanager",
                "https://developer.apple.com/documentation/coremotion/cmpedometer",
                "https://developer.apple.com/documentation/coremotion/cmaltimeter",
                "https://developer.apple.com/documentation/bundleresources/information-property-list/nsmotionusagedescription"
            ]
            entry.errorSemantics = [
                "Invalid/unknown/null parameters, missing finite timing, mismatched sensor/frame and nonrepresentable counts fail before native start.",
                "Unsupported platform, unavailable sensor, missing usage description, denied/restricted native permission and conflicting frame are distinct typed failures.",
                "No observed samples is completionStatus:noData, not zero-valued measurements. A native callback failure before any sample throws; after observations it returns partial with actual NSError details.",
                "Cancellation before observations throws CancellationError. After observations it returns cancelled with only those observations. Background entry returns interrupted. Neither is complete success.",
                "nativeStopRequested means the appropriate native stop API was called (or this shared lease was released). It is not an invented asynchronous OS acknowledgment; late callbacks are discarded."
            ]
            var example = "var request = HanlinMotionRequest(operation: ." + String(describing: operation) + ")\n"
            if operation == .capture {
                example += "request.sensor = .accelerometer\nrequest.durationSeconds = 2\nrequest.intervalSeconds = 0.05\nrequest.includeSamples = false\n"
            } else if operation == .queryPedometer {
                example += "request.startDate = intervalStart\nrequest.endDate = intervalEnd\nrequest.timeoutSeconds = 10\n"
            }
            example += "let result = try await HanlinAppleMotionService().execute(request)"
            entry.examples = [.init(consumer: "swift", language: "swift", code: example,
                verification: "sourceReviewed; nativeExecutionNOT_RUN")]
            return entry
        }
    }
}
