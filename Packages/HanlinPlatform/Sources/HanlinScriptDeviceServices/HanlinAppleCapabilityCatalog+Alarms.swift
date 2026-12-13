import Foundation

extension HanlinAppleCapabilityCatalog {
    static var alarmOperations: [HanlinAppleCapabilityDescriptor] {
        let positive: [String: Any] = ["type": "number", "exclusiveMinimum": 0]
        let nonempty: [String: Any] = ["type": "string", "minLength": 1]
        let schedule = alarmScheduleSchema
        let tint = object([
            "red": ["type": "number", "minimum": 0, "maximum": 1],
            "green": ["type": "number", "minimum": 0, "maximum": 1],
            "blue": ["type": "number", "minimum": 0, "maximum": 1],
            "opacity": ["type": "number", "minimum": 0, "maximum": 1]
        ], required: ["red", "green", "blue", "opacity"])
        let presentation = object([
            "countdownTitle": nonempty, "pausedTitle": nonempty,
            "pauseButtonTitle": nonempty, "resumeButtonTitle": nonempty,
            "snoozeButtonTitle": nonempty, "tint": tint
        ])
        let alarm = object([
            "id": ["type": "string", "format": "uuid"],
            "state": ["type": "string", "enum": HanlinAppleAlarmState.allCases.map(\.rawValue)],
            "schedule": schedule, "preAlertSeconds": number, "snoozeSeconds": number
        ], required: ["id", "state"])
        let receipt = object([
            "operationID": string, "ids": ["type": "array", "items": string],
            "committed": ["type": "boolean", "const": true],
            "meaning": ["type": "string", "const": "acceptedBySystem"]
        ], required: ["operationID", "ids", "committed", "meaning"])
        let response = object([
            "operation": string,
            "authorizationStatus": ["type": "string", "enum": ["notDetermined", "denied", "authorized", "unknown"]],
            "alarms": ["type": "array", "items": alarm], "totalCount": integer,
            "truncated": boolean, "receipt": receipt, "verificationWarning": string
        ], required: ["operation", "authorizationStatus", "alarms"])
        let properties: [String: Any] = [
            "id": ["type": "string", "format": "uuid",
                   "description": "Stable caller UUID. Scheduling never silently replaces an existing alarm."],
            "title": nonempty, "schedule": schedule, "durationSeconds": positive,
            "preAlertSeconds": positive, "snoozeSeconds": positive,
            "presentation": presentation, "localeIdentifier": nonempty,
            "soundName": ["type": "string", "minLength": 1,
                          "description": "Sound filename in the host app bundle or its Library/Sounds. Omit for the system default."],
            "state": ["type": "string", "enum": HanlinAppleAlarmState.allCases.map(\.rawValue)],
            "limit": ["type": "integer", "minimum": 1], "offset": ["type": "integer", "minimum": 0]
        ]
        let specifications: [(HanlinAlarmOperation, String, String, [String])] = [
            (.authorizationStatus, "Read native alarm authorization", "בדיקת הרשאת שעונים", []),
            (.requestAuthorization, "Request native alarm authorization", "בקשת הרשאת שעונים", []),
            (.list, "List alarms owned by this application", "רשימת שעוני האפליקציה", []),
            (.get, "Read an application alarm by UUID", "קריאת שעון לפי מזהה", ["id"]),
            (.scheduleAlarm, "Schedule a fixed or weekly native alarm", "יצירת שעון חד־פעמי או שבועי", ["id", "title", "schedule"]),
            (.startTimer, "Start a native countdown timer", "הפעלת טיימר מקורי", ["id", "title", "durationSeconds"]),
            (.pause, "Pause a native countdown", "השהיית ספירה לאחור", ["id"]),
            (.resume, "Resume a paused native countdown", "המשך ספירה לאחור", ["id"]),
            (.stop, "Stop the current alarm alert", "עצירת צלצול השעון", ["id"]),
            (.cancel, "Cancel an application alarm", "ביטול שעון של האפליקציה", ["id"]),
            (.snooze, "Restart the configured post-alert countdown", "הפעלת נודניק שהוגדר מראש", ["id"])
        ]
        return specifications.map { operation, english, hebrew, required in
            var request = properties.filter { operation.requestKeys.contains($0.key) }
            request["operation"] = ["type": "string", "const": operation.rawValue]
            var requestSchema = object(request, required: ["operation"] + required)
            if operation == .scheduleAlarm || operation == .startTimer {
                let snoozeCondition: [String: Any] = [
                    "required": ["presentation"],
                    "properties": ["presentation": ["required": ["snoozeButtonTitle"]]]
                ]
                requestSchema["if"] = snoozeCondition
                requestSchema["then"] = ["required": ["snoozeSeconds"]]
            }
            let requestsPermission = [.requestAuthorization, .scheduleAlarm, .startTimer].contains(operation)
            var record = descriptor(
                operationID: "alarms." + operation.rawValue, family: "alarms", framework: "AlarmKit",
                english: english, hebrew: hebrew, request: requestSchema,
                response: response,
                swiftSymbol: "HanlinAppleAlarmService.execute(_: HanlinAlarmOperationRequest) async throws -> HanlinAlarmOperationResult",
                sourceFile: "HanlinAppleAlarmService.swift",
                sideEffect: operation.isMutation ? "write" : operation == .requestAuthorization ? "requestPermission" : "read",
                usageDescriptions: requestsPermission ? ["NSAlarmKitUsageDescription"] : [],
                requiresPermission: requestsPermission,
                limitations: [
                    "AlarmKit lists and controls this application's alarms only; Apple's Clock alarms are not accessible.",
                    "Countdowns and snooze require the host Widget Extension's ActivityConfiguration<AlarmAttributes<HanlinAppleAlarmMetadata>>. A missing countdown widget can prevent alerting.",
                    "Relative hours and weekdays follow the device's civil time zone. Fixed dates require an explicit-zone timestamp.",
                    "No arbitrary alarm-count, duration or date-horizon cap is imposed. The operating system can reject a real maximumLimitReached condition.",
                    "Existing IDs are never silently replaced. Editing a schedule uses explicit cancel and schedule; cancellation followed by creation is not atomic.",
                    "Native Alarm values do not include titles or presentation metadata; the existing host receipt history retains submitted configuration.",
                    "Successful mutation receipts mean the system accepted the operation, not that an alert was visibly delivered. Later readback failure is a verificationWarning.",
                    "The native updates() Swift stream reports current snapshots, not a lossless write history.",
                    "Snooze uses the configured post-alert duration; native AlarmKit validates whether pause, resume, stop or countdown is valid for the current state.",
                    "Custom secondary AppIntent actions require a real host integration; this contract exposes native snooze and supported native controls."
                ])
            record.frameworks = ["AlarmKit", "ActivityKit", "SwiftUI"]
            record.requiresForeground = operation == .requestAuthorization
            record.presentation = [
                "activity": "alarm; countdown", "result": "alarm state; native controls; mutation receipt",
                "composer": operation == .startTimer ? "duration; title; snooze; presentation" :
                    operation == .scheduleAlarm ? "dateTime; time; weekdays; duration; title; presentation" : "alarm UUID; state",
                "open": "Host alarm detail keyed by UUID; no unsupported Clock deep link."
            ]
            record.documentationURLs = [
                "https://developer.apple.com/documentation/alarmkit/alarmmanager",
                "https://developer.apple.com/documentation/alarmkit/scheduling-an-alarm-with-alarmkit",
                "https://developer.apple.com/documentation/alarmkit/alarmpresentation"
            ]
            if operation == .startTimer {
                record.examples = [.init(consumer: "swift", language: "swift", code:
                    "let result = try await HanlinAppleAlarmService.shared.execute(.init(operation: .startTimer, id: UUID(), title: \"Tea\", durationSeconds: 180, snoozeSeconds: 60))",
                    verification: "sourceReviewed; nativeExecutionNOT_RUN")]
            }
            if operation == .scheduleAlarm {
                record.examples = [.init(consumer: "swift", language: "swift", code:
                    "let result = try await HanlinAppleAlarmService.shared.execute(.init(operation: .scheduleAlarm, id: UUID(), title: \"Morning\", schedule: .init(hour: 7, minute: 30, weekdays: [.monday, .wednesday]), localeIdentifier: \"en\"))",
                    verification: "sourceReviewed; nativeExecutionNOT_RUN")]
            }
            return record
        }
    }

    private static var alarmScheduleSchema: [String: Any] {
        ["oneOf": [
            object([
                "kind": ["type": "string", "const": "fixed"],
                "fixedDate": ["type": "string", "format": "date-time"]
            ], required: ["kind", "fixedDate"]),
            object([
                "kind": ["type": "string", "const": "relative"],
                "hour": ["type": "integer", "minimum": 0, "maximum": 23],
                "minute": ["type": "integer", "minimum": 0, "maximum": 59],
                "weekdays": ["type": "array", "uniqueItems": true,
                             "items": ["type": "string", "enum": HanlinAppleAlarmWeekday.allCases.map(\.rawValue)]]
            ], required: ["kind", "hour", "minute"])
        ]]
    }
}
