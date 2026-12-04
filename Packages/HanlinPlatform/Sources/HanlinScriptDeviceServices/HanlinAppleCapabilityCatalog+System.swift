import Foundation

extension HanlinAppleCapabilityCatalog {
    static var systemInformation: HanlinAppleCapabilityDescriptor {
        var properties: [String: Any] = [
            "observedAt": ["type": "string", "format": "date-time"],
            "operatingSystemVersion": string, "processProcessorCount": integer,
            "activeProcessorCount": integer, "physicalMemoryBytes": integer,
            "systemUptimeSeconds": number, "lowPowerModeEnabled": boolean, "thermalState": string
        ]
        for field in ["bundleIdentifier", "appVersion", "appBuild", "deviceModel", "deviceName", "batteryState"] {
            properties[field] = string
        }
        for field in ["storageAvailableBytes", "storageCapacityBytes"] { properties[field] = integer }
        properties["batteryLevel"] = ["type": "number", "minimum": 0, "maximum": 1]
        var result = descriptor(
            operationID: "system.information", family: "system", framework: "Foundation",
            english: "Read current device, power, thermal, storage and application information",
            hebrew: "מידע עדכני על המכשיר, החשמל, הטמפרטורה, האחסון והאפליקציה",
            request: object(),
            response: object(properties, required: [
                "observedAt", "operatingSystemVersion", "processProcessorCount", "activeProcessorCount",
                "physicalMemoryBytes", "systemUptimeSeconds", "lowPowerModeEnabled", "thermalState"
            ]),
            swiftSymbol: "HanlinAppleSystemService.information() async",
            sourceFile: "HanlinAppleSystemService.swift",
            limitations: ["Optional battery and storage values are absent when unavailable; unknown is never zero.",
                          "No access to device passwords, private network credentials or other apps' data."],
            examples: [.init(consumer: "swift", language: "swift",
                             code: "import HanlinScriptDeviceServices\nlet information = await HanlinAppleSystemService.information()",
                             verification: "NOT_RUN")]
        )
        result.frameworks = ["Foundation", "UIKit"]
        result.documentationURLs = [
            "https://developer.apple.com/documentation/foundation/processinfo",
            "https://developer.apple.com/documentation/uikit/uidevice",
            "https://developer.apple.com/documentation/foundation/urlresourcevalues"
        ]
        result.presentation = ["activity": "system", "result": "information", "composer": "notRequired", "open": "notApplicable"]
        return result
    }

    static var notificationOperations: [HanlinAppleCapabilityDescriptor] {
        let status = object([
            "authorizationStatus": string, "alertSetting": string, "badgeSetting": string,
            "soundSetting": string, "notificationCenterSetting": string,
            "lockScreenSetting": string, "timeSensitiveSetting": string
        ], required: ["authorizationStatus", "alertSetting", "badgeSetting", "soundSetting",
                      "notificationCenterSetting", "lockScreenSetting", "timeSensitiveSetting"])
        let region = object([
            "identifier": ["type": "string", "minLength": 1],
            "latitude": ["type": "number", "minimum": -90, "maximum": 90],
            "longitude": ["type": "number", "minimum": -180, "maximum": 180],
            "radiusMeters": ["type": "number", "exclusiveMinimum": 0],
            "notifyOnEntry": ["type": "boolean", "default": true],
            "notifyOnExit": ["type": "boolean", "default": false]
        ], required: ["identifier", "latitude", "longitude", "radiusMeters"])
        let trigger = object([
            "kind": ["type": "string", "enum": HanlinAppleNotificationTrigger.Kind.allCases.map(\.rawValue)],
            "seconds": ["type": "number", "exclusiveMinimum": 0,
                        "description": "Repeating intervals must be at least 60 seconds, as required by iOS."],
            "repeats": ["type": "boolean", "default": false],
            "components": object(Dictionary(uniqueKeysWithValues: HanlinAppleNotificationTrigger.componentNames.map { ($0, integer as Any) })),
            "timeZoneIdentifier": ["type": "string", "description": "IANA timezone for calendar triggers."],
            "region": region
        ], required: ["kind"])
        let schedule = object([
            "id": ["type": "string", "minLength": 1, "description": "Stable app-owned identifier; scheduling this ID replaces its pending request."],
            "title": ["type": "string", "minLength": 1], "subtitle": string, "body": string,
            "badge": ["type": "integer", "minimum": 0], "silent": ["type": "boolean", "default": false],
            "interruptionLevel": ["type": "string", "enum": ["passive", "active", "timeSensitive"]],
            "threadIdentifier": string, "userInfo": ["type": "object"], "trigger": trigger,
            "categoryIdentifier": ["type": "string", "minLength": 1,
                                   "description": "Identifier of a notification category already registered by the host app; its existing actions are used."],
            "soundName": ["type": "string", "minLength": 1,
                          "description": "Existing aiff/wav/caf filename in the host main bundle or app Library/Sounds; supported encoding and duration under 30 seconds are verified. Incompatible with silent=true."]
        ], required: ["id", "title"])
        let snapshot = object([
            "id": string, "title": string, "subtitle": string, "body": string, "badge": integer,
            "categoryIdentifier": string, "threadIdentifier": string, "trigger": trigger,
            "triggerType": ["type": "string", "enum": ["immediate", "timeInterval", "calendar", "location", "other"]],
            "nextTriggerDate": ["type": "string", "format": "date-time"],
            "deliveredDate": ["type": "string", "format": "date-time"]
        ], required: ["id", "title", "subtitle", "body", "categoryIdentifier", "threadIdentifier", "triggerType"])
        let ids = object(["ids": ["type": "array", "items": string]], required: ["ids"])
        let receipt = object([
            "operationID": string, "ids": ["type": "array", "items": string],
            "committed": boolean,
            "meaning": ["type": "string", "enum": HanlinAppleMutationReceipt.Meaning.allCases.map(\.rawValue)]
        ], required: ["operationID", "ids", "committed", "meaning"])
        let specs: [(String, String, String, String, [String: Any], [String: Any], String)] = [
            ("authorization_status", "Read notification authorization", "בדיקת הרשאות התראות", "read",
             object(), status, "authorizationStatus() async"),
            ("request_authorization", "Request notification permission", "בקשת הרשאה להתראות", "requestPermission",
             object(), boolean, "requestAuthorization() async throws"),
            ("pending", "List pending app notifications", "רשימת התראות ממתינות של האפליקציה", "read",
             object(), ["type": "array", "items": snapshot], "pending() async"),
            ("delivered", "List delivered app notifications", "רשימת התראות שנמסרו על ידי האפליקציה", "read",
             object(), ["type": "array", "items": snapshot], "delivered() async"),
            ("schedule", "Schedule or replace an app notification", "תזמון או עדכון התראה של האפליקציה", "write",
             schedule, receipt, "scheduleWithReceipt(_: HanlinScriptLocalNotification) async throws -> HanlinAppleMutationReceipt"),
            ("remove_pending", "Cancel pending app notifications", "ביטול התראות ממתינות", "delete",
             ids, receipt, "removePendingWithReceipt(ids: [String]) throws -> HanlinAppleMutationReceipt"),
            ("remove_delivered", "Remove delivered app notifications", "הסרת התראות שנמסרו", "delete",
             ids, receipt, "removeDeliveredWithReceipt(ids: [String]) throws -> HanlinAppleMutationReceipt")
        ]
        return specs.map { action, english, hebrew, effect, request, response, method in
            var result = descriptor(
                operationID: "notifications." + action, family: "notifications", framework: "UserNotifications",
                english: english, hebrew: hebrew, request: request, response: response,
                swiftSymbol: "HanlinAppleNotificationService." + method,
                sourceFile: "HanlinAppleNotificationService.swift", sideEffect: effect,
                requiresPermission: action == "schedule" || action == "request_authorization",
                limitations: [
                    "Only notifications belonging to this host application are visible.",
                    "A successful schedule confirms UNUserNotificationCenter accepted the request, not future delivery.",
                    "Removal returns committed=false, meaning=requested: the system has no completion callback; reconcile with pending/delivered reads.",
                    "Time-sensitive delivery requires the host entitlement and the user's system setting.",
                    "Location triggers use UNLocationNotificationTrigger on iOS/iPadOS and require real when-in-use location authorization, enabled location services and supported region monitoring. Only this trigger may request location permission; the host needs NSLocationWhenInUseUsageDescription and foreground context when permission has not been granted.",
                    "Location monitoring and delivery are controlled by iOS; no continuous screen or background location stream is created, and radius/entry/exit precision follows system policy.",
                    "Categories and action buttons must already be registered by the host. An unknown category is rejected before requesting permission.",
                    "Custom sounds must exist in the main bundle or app Library/Sounds, use supported PCM/IMA4/µLaw/aLaw audio and be shorter than 30 seconds. No fallback sound is silently substituted for invalid resources.",
                    "Swift and decoded requests reject malformed trigger fields, invalid dates and non-object userInfo before requesting permission."
                ]
            )
            result.schemaRevision = 2
            result.frameworks = ["UserNotifications", "CoreLocation", "AVFoundation"]
            result.documentationURLs = [
                "https://developer.apple.com/documentation/usernotifications/unusernotificationcenter",
                "https://developer.apple.com/documentation/usernotifications/unlocationnotificationtrigger",
                "https://developer.apple.com/documentation/usernotifications/unmutablenotificationcontent/categoryidentifier",
                "https://developer.apple.com/documentation/usernotifications/unnotificationsound"
            ]
            result.allowedContexts = ["mainApplication", "appIntent", "backgroundTask"]
            result.presentation = ["activity": "notifications", "result": "notification status/list",
                                   "composer": action == "schedule" ? "schedule parameters" : "notRequired",
                                   "open": "public host notification settings action"]
            return result
        }
    }
}
