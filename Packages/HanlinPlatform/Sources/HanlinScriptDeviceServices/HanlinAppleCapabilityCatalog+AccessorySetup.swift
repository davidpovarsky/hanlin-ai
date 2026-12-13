import Foundation

extension HanlinAppleCapabilityCatalog {
    /// Additive family only. The original global owner must register these
    /// descriptors; this property never bypasses original Host membership.
    public static var accessorySetupOperations: [HanlinAppleCapabilityDescriptor] {
        let logicalID: [String: Any] = ["type": "string", "pattern": #"^[A-Za-z0-9._-]+$"#]
        let accessoryID: [String: Any] = [
            "type": "string",
            "pattern": #"^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}$"#
        ]
        let decimal: [String: Any] = ["type": "string", "pattern": #"^(?:0|-?[1-9][0-9]*)$"#,
                                    "description": "Exact native integer represented as a decimal string."]
        let error = object(["domain": string, "code": decimal], required: ["domain", "code"])
        let profile = object(["id": logicalID, "displayName": string], required: ["id", "displayName"])
        let capability = object([
            "platformSupported": boolean, "minimumIOSVersion": ["type": "string", "const": "18.0"],
            "configurationProvided": boolean, "configuredProfileCount": ["type": "integer", "minimum": 0],
            "configuredProfiles": ["type": "array", "items": profile],
            "configurationValid": boolean, "configurationIssues": ["type": "array", "items": string],
            "configuredOperations": ["type": "array", "uniqueItems": true, "items": [
                "type": "string", "enum": HanlinAppleAccessorySetupOperation.allCases.map(\.rawValue)]],
            "nativeSessionCreated": ["type": "boolean", "const": false],
            "hardwareSupportObserved": ["type": "boolean", "const": false],
            "requiresPhysicalDevice": ["type": "boolean", "const": true],
            "requiresCurrentUISession": ["type": "boolean", "const": true]
        ], required: ["platformSupported", "minimumIOSVersion", "configurationProvided", "configuredProfileCount",
                      "configuredProfiles", "configurationValid", "configurationIssues", "configuredOperations",
                      "nativeSessionCreated", "hardwareSupportObserved", "requiresPhysicalDevice", "requiresCurrentUISession"])
        let accessory = object([
            "bluetoothIdentifier": accessoryID, "displayName": string,
            "authorization": ["type": "string", "enum": HanlinAppleAccessorySetupAuthorizationState.allCases.map(\.rawValue)],
            "nativeStateRawValue": decimal
        ], required: ["bluetoothIdentifier", "displayName", "authorization", "nativeStateRawValue"])
        let event = object([
            "kind": ["type": "string", "enum": HanlinAppleAccessorySetupEventKind.allCases.map(\.rawValue)],
            "nativeTypeRawValue": decimal, "receivedAt": ["type": "string", "format": "date-time"],
            "accessory": accessory, "nativeError": error
        ], required: ["kind", "nativeTypeRawValue", "receivedAt"])
        let flags = [
            "sessionCreated", "activationObserved", "actionSubmitted", "completionObserved",
            "pickerPresented", "pickerDismissed", "invalidationRequested", "invalidationObserved",
            "cleanupDeadlineExpired", "responseLimitExceeded", "accessoryAddedObserved",
            "accessoryChangedObserved", "accessoryRemovedObserved"
        ]
        var properties: [String: Any] = [
            "operation": ["type": "string", "enum": HanlinAppleAccessorySetupOperation.allCases
                .filter { $0 != .capabilities }.map(\.rawValue)],
            "termination": ["type": "string", "enum": HanlinAppleAccessorySetupTermination.allCases.map(\.rawValue)],
            "startedAt": ["type": "string", "format": "date-time"],
            "finishedAt": ["type": "string", "format": "date-time"],
            "completionSucceeded": boolean,
            "effectState": ["type": "string", "enum": HanlinAppleAccessorySetupEffectState.allCases.map(\.rawValue)],
            "targetAccessoryID": accessoryID,
            "accessories": ["type": "array", "items": accessory],
            "events": ["type": "array", "items": event],
            "nativeError": error, "completionError": error, "contextError": error,
            "automaticRetryAllowed": ["type": "boolean", "const": false]
        ]
        for flag in flags { properties[flag] = boolean }
        var receipt = object(properties, required: flags + [
            "operation", "termination", "startedAt", "finishedAt", "effectState",
            "accessories", "events", "automaticRetryAllowed"
        ])
        receipt["allOf"] = [
            ["if": ["properties": ["actionSubmitted": ["const": false]], "required": ["actionSubmitted"]],
             "then": ["properties": ["effectState": ["const": "not_submitted"],
                                     "completionObserved": ["const": false]]],
             "else": ["properties": ["effectState": ["enum": [
                "submitted_outcome_unknown", "native_acknowledged", "failed_outcome_unknown"]]]]],
            ["if": ["properties": ["completionObserved": ["const": true]], "required": ["completionObserved"]],
             "then": ["required": ["completionSucceeded"],
                      "properties": ["actionSubmitted": ["const": true]]],
             "else": ["not": ["anyOf": [["required": ["completionSucceeded"]], ["required": ["completionError"]]]]]],
            ["if": ["required": ["completionError"]],
             "then": ["properties": ["completionObserved": ["const": true],
                                     "completionSucceeded": ["const": false],
                                     "effectState": ["const": "failed_outcome_unknown"]]],
             "else": ["if": ["properties": ["completionObserved": ["const": true]], "required": ["completionObserved"]],
                      "then": ["properties": ["completionSucceeded": ["const": true],
                                              "effectState": ["const": "native_acknowledged"]]],
                      "else": ["if": ["properties": ["actionSubmitted": ["const": true]], "required": ["actionSubmitted"]],
                               "then": ["properties": ["effectState": ["const": "submitted_outcome_unknown"]]]]]],
            ["if": ["required": ["contextError"]],
             "then": ["properties": ["accessories": ["maxItems": 0], "events": ["maxItems": 0]],
                      "not": ["required": ["targetAccessoryID"]]]]
        ]
        let titles: [HanlinAppleAccessorySetupOperation: (String, String)] = [
            .capabilities: ("Read accessory setup configuration", "בדיקת תצורת הגדרת אביזרים"),
            .accessories: ("Read accessories selected for this app", "קריאת אביזרים שנבחרו עבור האפליקציה"),
            .showPicker: ("Open the original accessory setup picker", "פתיחת מסך הגדרת האביזרים המקורי"),
            .renameAccessory: ("Rename an exact app accessory", "שינוי שם של אביזר מזוהה באפליקציה"),
            .removeAccessory: ("Remove an exact app accessory", "הסרת אביזר מזוהה מהאפליקציה")
        ]
        return HanlinAppleAccessorySetupOperation.allCases.map { operation in
            let passive = operation == .capabilities
            var fields: [String: Any] = ["operation": ["type": "string", "const": operation.rawValue]]
            var required = ["operation"]
            if !passive {
                fields["timeoutSeconds"] = ["type": "number", "exclusiveMinimum": 0,
                    "description": "Finite timeout admitted by the trusted host's configurable work policy."]
            }
            if operation == .showPicker {
                fields["profileIDs"] = ["type": "array", "minItems": 1, "uniqueItems": true, "items": logicalID,
                    "description": "Logical IDs from the actual trusted host profile list. No discovery identities or images in JSON."]
                required.append("profileIDs")
            }
            if operation == .renameAccessory || operation == .removeAccessory {
                fields["accessoryID"] = accessoryID
                required.append("accessoryID")
            }
            var response = passive ? capability : receipt
            if !passive {
                var output = response["properties"] as! [String: Any]
                output["operation"] = ["type": "string", "const": operation.rawValue]
                if operation == .accessories {
                    output["actionSubmitted"] = ["type": "boolean", "const": false]
                    output["completionObserved"] = ["type": "boolean", "const": false]
                    output["effectState"] = ["type": "string", "const": "not_submitted"]
                    output["pickerPresented"] = ["type": "boolean", "const": false]
                    output["pickerDismissed"] = ["type": "boolean", "const": false]
                }
                response["properties"] = output
                var clauses = response["allOf"] as! [[String: Any]]
                if operation == .showPicker || operation == .accessories {
                    clauses.append(["not": ["required": ["targetAccessoryID"]]])
                } else {
                    clauses.append([
                        "if": ["properties": ["actionSubmitted": ["const": true]], "required": ["actionSubmitted"],
                               "not": ["required": ["contextError"]]],
                        "then": ["required": ["targetAccessoryID"]]
                    ])
                }
                if operation != .accessories {
                    clauses.append([
                        "if": ["properties": ["termination": ["const": "completed"]], "required": ["termination"]],
                        "then": ["properties": ["completionObserved": ["const": true],
                                                "completionSucceeded": ["const": true],
                                                "effectState": ["const": "native_acknowledged"]]]
                    ])
                }
                response["allOf"] = clauses
            }
            let title = titles[operation]!
            var entry = descriptor(
                operationID: operation.operationID, family: "accessory_setup", framework: "AccessorySetupKit",
                english: title.0, hebrew: title.1, request: object(fields, required: required), response: response,
                swiftSymbol: passive ? "HanlinAppleBluetoothService.accessorySetupCapabilities(configuration:budget:)" :
                    "HanlinAppleBluetoothService.executeAccessorySetup(_:configuration:context:budget:) async throws -> HanlinAppleAccessorySetupResult",
                sourceFile: "HanlinAppleBluetoothService+AccessorySetup.swift",
                sideEffect: passive || operation == .accessories ? "read" :
                    operation == .removeAccessory || operation == .renameAccessory ? "write" : "presentUI",
                limitations: [
                    "The original global catalog owner must register this additive family. Native SDK source alone is NOT_EXPOSED through Host, AI, MiniApps or the current NativeApp.",
                    "Passive capabilities inspect actual trusted configuration and Bundle declarations, never construct ASAccessorySession/CBCentralManager or claim observed radio/hardware availability.",
                    "No default products exist. The original host supplies non-Codable immutable profile identities and genuine native UIImage assets. JSON contains only logical profile IDs or an exact accessory UUID.",
                    "The actual app Bundle must declare Bluetooth support, services, names and company identifiers. Every used profile filter must match; absent/mismatched configuration fails before any native session or picker.",
                    "Active calls require a physical iOS/iPadOS18+ main application and original current visible Swift host context. Simulator constructors/compile tests do not exercise discovery, pairing, authorization or hardware.",
                    "A single call-scoped ASAccessorySession activates on the original main queue. The native session owns picker, rename and remove UI; no central manager, discovery registry, alternate pairing engine or automatic GATT action.",
                    "AccessorySetupKit provides per-accessory consent. Broad CoreBluetooth authorization is neither requested nor treated as an implicit grant. Original Host operation membership/capability/confirmation remain mandatory.",
                    "The native picker accepts only explicitly selected configured profiles. Rename/remove refetch exactly one native accessory by its app-scoped Bluetooth UUID; missing or ambiguous identities fail before effects.",
                    "API completion is separate from picker presentation/dismissal, native accessory selection and current native authorization. No callback proves GATT connection, remote processing or delivery.",
                    "The first termination survives late native acknowledgements, cancellation and host revocation. Revocation redacts identity payloads while retaining effect, callback, error and cleanup facts. Automatic retry is always false.",
                    "Every call invalidates exactly once and joins observed invalidation or the trusted bounded cleanup deadline. Native callbacks after that boundary cannot be claimed; missing acknowledgement leaves the effect unknown.",
                    "Trusted non-Codable budgets bound UTF8 wire/text, profile/accessory/event processing, timeout and cleanup before corresponding copies/loops. They are configurable work admission, not product/result quotas.",
                    "The narrow Bluetooth profile supports declared service UUID and name substring, optional company identifier and explicit LE pairing support. Wi-Fi/SSID, bridging, HID, migration, multi-interface authorization and custom-discovery updates are not implemented by this leaf.",
                    "Host configuration, actual Bundle declarations, original global registration, signed physical interaction and App/MiniApp acceptance remain separate gates; no placeholder profile or entitlement is installed."
                ],
                examples: [.init(consumer: "swift", language: "swift",
                    code: passive ?
                        "import HanlinScriptDeviceServices\n// trustedConfiguration comes from the original app host, or is nil.\nlet facts = await HanlinAppleBluetoothService.accessorySetupCapabilities(configuration: trustedConfiguration)" :
                        "import HanlinScriptDeviceServices\nlet request = try HanlinAppleAccessorySetupRequest.decode(requestJSON)\n// Explicit visible user action, real profiles, native images and current original host context.\nlet receipt = try await HanlinAppleBluetoothService.executeAccessorySetup(request, configuration: trustedConfiguration, context: originalNativeContext)",
                    verification: "NOT_RUN")]
            )
            entry.frameworks = ["AccessorySetupKit", "CoreBluetooth", "UIKit", "Foundation"]
            entry.allowedContexts = ["mainApplication"]
            entry.requiresForeground = !passive
            entry.mayRequestSystemPermission = operation == .showPicker
            entry.usageDescriptions = passive ? [] : ["NSAccessorySetupKitSupports", "NSAccessorySetupBluetoothServices",
                "NSAccessorySetupBluetoothNames", "NSAccessorySetupBluetoothCompanyIdentifiers"]
            entry.presentation = ["activity": "accessory_setup", "result": passive ? "actual host configuration facts" : "native setup receipt",
                                  "composer": "original visible Bluetooth NativeApp continuation",
                                  "open": "No accessory URL, implicit picker or automatic action."]
            entry.verification["source"] = "authored"
            entry.exposure["sdk"] = "nativeSurfaceOnly"
            entry.documentationURLs = [
                "https://developer.apple.com/documentation/accessorysetupkit",
                "https://developer.apple.com/documentation/accessorysetupkit/discovering-and-configuring-accessories",
                "https://developer.apple.com/documentation/accessorysetupkit/asaccessorysession",
                "https://developer.apple.com/documentation/accessorysetupkit/aserror/code"
            ]
            return entry
        }
    }
}
