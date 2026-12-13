import Foundation

extension HanlinAppleCapabilityCatalog {
    /// Additive original CoreBluetooth family. The host owns registration,
    /// capability admission, usage descriptions and visible authorization UI.
    public static var bluetoothDescriptors: [HanlinAppleCapabilityDescriptor] {
        let uuid: [String: Any] = [
            "type": "string",
            "pattern": #"^(?:[0-9A-Fa-f]{4}|[0-9A-Fa-f]{8}|[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12})$"#
        ]
        let peripheralID: [String: Any] = [
            "type": "string",
            "pattern": #"^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}$"#
        ]
        let bytes: [String: Any] = [
            "type": "string", "contentEncoding": "base64", "maxLength": 87_384,
            "pattern": #"^(?:[A-Za-z0-9+/]{4})*(?:[A-Za-z0-9+/][AQgw]==|[A-Za-z0-9+/]{2}[AEIMQUYcgkosw048]=)?$"#,
            "description": "Canonical Base64; the native request also checks decoded bytes <= 65536."
        ]
        let authorization: [String: Any] = [
            "type": "string", "enum": HanlinAppleBluetoothAuthorization.allCases.map(\.rawValue)
        ]
        let error = object([
            "domain": string,
            "code": ["type": "string", "pattern": #"^(?:0|-?[1-9][0-9]*)$"#,
                     "description": "Exact native NSError Int code as a canonical decimal string."]
        ], required: ["domain", "code"])
        let capability = object([
            "frameworkAvailable": boolean, "authorization": authorization,
            "nativeAuthorizationRawValue": integer, "usageDescriptionPresent": boolean,
            "managerCreated": ["type": "boolean", "const": false],
            "hardwareStateObserved": ["type": "boolean", "const": false],
            "requiresExplicitAuthorizationRequest": ["type": "boolean", "const": true],
            "supportedWriteMode": ["type": "string", "const": "with_response"],
            "maximumOperationSeconds": ["type": "number", "const": 60]
        ], required: ["frameworkAvailable", "authorization", "usageDescriptionPresent", "managerCreated",
                      "hardwareStateObserved", "requiresExplicitAuthorizationRequest",
                      "supportedWriteMode", "maximumOperationSeconds"])
        let peripheral = object([
            "identifier": peripheralID,
            "name": ["type": "string", "maxLength": 1_024],
            "advertisedLocalName": ["type": "string", "maxLength": 1_024],
            "advertisedServiceUUIDs": ["type": "array", "maxItems": 16, "items": uuid],
            "rssiDBm": ["type": "integer", "minimum": -128, "maximum": 126],
            "isConnectableAdvertisement": boolean
        ], required: ["identifier", "advertisedServiceUUIDs"])
        let characteristic = object([
            "uuid": uuid,
            "nativePropertiesRawValue": ["type": "string", "pattern": #"^(?:0|[1-9][0-9]*)$"#],
            "properties": ["type": "array", "uniqueItems": true, "items": [
                "type": "string", "enum": ["broadcast", "read", "write_without_response", "write_with_response",
                    "notify", "indicate", "authenticated_signed_writes", "extended_properties",
                    "notify_encryption_required", "indicate_encryption_required"]]],
            "isNotifying": boolean
        ], required: ["uuid", "nativePropertiesRawValue", "properties", "isNotifying"])
        let service = object([
            "uuid": uuid, "isPrimary": boolean,
            "characteristics": ["type": "array", "maxItems": 256, "items": characteristic]
        ], required: ["uuid", "isPrimary", "characteristics"])
        let value = object([
            "sequence": ["type": "integer", "minimum": 0, "maximum": 63],
            "receivedAt": ["type": "string", "format": "date-time"],
            "valueBase64": bytes, "byteCount": ["type": "integer", "minimum": 0, "maximum": 65_536]
        ], required: ["sequence", "receivedAt", "valueBase64", "byteCount"])
        let required = [
            "operation", "termination", "startedAt", "finishedAt", "managerCreated", "authorization",
            "connectionRequested", "connectionEstablished", "disconnectRequested", "disconnectObserved",
            "scanStarted", "scanStopped", "notificationEnableRequested", "notificationEnabled",
            "notificationDisableRequested", "notificationDisableObserved", "cleanupDeadlineExpired",
            "peripherals", "services", "values", "writeState", "writeCallbackObserved", "automaticRetryAllowed"
        ]
        var receipt = object([
            "operation": ["type": "string", "enum": HanlinAppleBluetoothOperation.allCases
                .filter { $0 != .capabilities }.map(\.rawValue)],
            "termination": ["type": "string", "enum": HanlinAppleBluetoothTermination.allCases.map(\.rawValue)],
            "startedAt": ["type": "string", "format": "date-time"],
            "finishedAt": ["type": "string", "format": "date-time"],
            "managerCreated": boolean, "authorization": authorization,
            "managerState": ["type": "string", "enum": HanlinAppleBluetoothManagerState.allCases.map(\.rawValue)],
            "peripheralID": peripheralID,
            "connectionRequested": boolean, "connectionEstablished": boolean,
            "disconnectRequested": boolean, "disconnectObserved": boolean,
            "scanStarted": boolean, "scanStopped": boolean,
            "notificationEnableRequested": boolean, "notificationEnabled": boolean,
            "notificationDisableRequested": boolean, "notificationDisableObserved": boolean,
            "cleanupDeadlineExpired": boolean,
            "peripherals": ["type": "array", "maxItems": 64, "items": peripheral],
            "services": ["type": "array", "maxItems": 16, "items": service],
            "values": ["type": "array", "maxItems": 64, "items": value],
            "writeState": ["type": "string", "enum": HanlinAppleBluetoothWriteState.allCases.map(\.rawValue)],
            "writeCallbackObserved": boolean,
            "writeByteCount": ["type": "integer", "minimum": 0, "maximum": 65_536],
            "nativeMaximumWriteBytes": ["type": "integer", "minimum": 0],
            "nativeError": error, "disconnectError": error, "contextError": error,
            "automaticRetryAllowed": ["type": "boolean", "const": false]
        ], required: required)
        receipt["allOf"] = [
            ["if": ["properties": ["writeState": ["enum": ["acknowledged", "failed_outcome_unknown"]]],
                    "required": ["writeState"]],
             "then": ["properties": ["writeCallbackObserved": ["const": true]], "required": ["writeByteCount"]],
             "else": ["properties": ["writeCallbackObserved": ["const": false]]]],
            ["if": ["properties": ["writeState": ["const": "failed_outcome_unknown"]], "required": ["writeState"]],
             "then": ["required": ["nativeError"]]],
            ["if": ["properties": ["writeState": ["const": "submitted_outcome_unknown"]], "required": ["writeState"]],
             "then": ["required": ["writeByteCount"]]],
            ["if": ["properties": ["operation": ["const": "write_characteristic"]], "required": ["operation"]],
             "then": [:],
             "else": ["properties": ["writeState": ["const": "not_submitted"],
                                     "writeCallbackObserved": ["const": false]],
                      "not": ["anyOf": [["required": ["writeByteCount"]], ["required": ["nativeMaximumWriteBytes"]]]]]],
            ["if": ["properties": ["operation": ["const": "write_characteristic"],
                                   "termination": ["const": "completed"]], "required": ["operation", "termination"]],
             "then": ["properties": ["writeState": ["const": "acknowledged"],
                                     "writeCallbackObserved": ["const": true]],
                      "required": ["writeByteCount"]]],
            ["if": ["required": ["contextError"]],
             "then": ["properties": ["peripherals": ["maxItems": 0], "services": ["maxItems": 0],
                                     "values": ["maxItems": 0]], "not": ["required": ["peripheralID"]]]]
        ]
        let names: [HanlinAppleBluetoothOperation: (String, String)] = [
            .capabilities: ("Read passive Bluetooth authorization facts", "בדיקת מצב הרשאת Bluetooth"),
            .requestAuthorization: ("Request Bluetooth authorization explicitly", "בקשת הרשאת Bluetooth מפורשת"),
            .scan: ("Scan for peripherals advertising explicit services", "סריקת אביזרים לפי שירותים מפורשים"),
            .discover: ("Discover an exact peripheral's services", "גילוי שירותים באביזר מזוהה"),
            .readCharacteristic: ("Read an exact Bluetooth characteristic", "קריאת מאפיין Bluetooth מזוהה"),
            .writeCharacteristic: ("Write with a native Bluetooth acknowledgement", "כתיבה עם אישור מקורי של Bluetooth"),
            .observeCharacteristic: ("Observe bounded native characteristic updates", "קבלת עדכוני מאפיין בכמות מוגבלת")
        ]
        return HanlinAppleBluetoothOperation.allCases.map { operation in
            let passive = operation == .capabilities
            var fields: [String: Any] = ["operation": ["type": "string", "const": operation.rawValue]]
            var requestRequired = ["operation"]
            if !passive {
                fields["timeoutSeconds"] = ["type": "number", "exclusiveMinimum": 0, "maximum": 60,
                                            "default": operation == .requestAuthorization ? 30 : 10]
            }
            if operation == .scan || operation == .discover {
                fields["serviceUUIDs"] = ["type": "array", "minItems": 1, "maxItems": 16,
                                         "uniqueItems": true, "items": uuid]
                requestRequired.append("serviceUUIDs")
            }
            if operation != .scan && operation != .requestAuthorization && !passive {
                fields["peripheralID"] = peripheralID
                requestRequired.append("peripheralID")
            }
            if [.readCharacteristic, .writeCharacteristic, .observeCharacteristic].contains(operation) {
                fields["serviceUUID"] = uuid; fields["characteristicUUID"] = uuid
                requestRequired += ["serviceUUID", "characteristicUUID"]
            }
            if operation == .writeCharacteristic {
                fields["valueBase64"] = bytes; requestRequired.append("valueBase64")
            }
            if operation == .scan {
                fields["maximumResults"] = ["type": "integer", "minimum": 1, "maximum": 64, "default": 16]
            }
            if operation == .observeCharacteristic {
                fields["maximumValues"] = ["type": "integer", "minimum": 1, "maximum": 64, "default": 16]
            }
            var response = passive ? capability : receipt
            if !passive {
                var properties = response["properties"] as! [String: Any]
                properties["operation"] = ["type": "string", "const": operation.rawValue]
                if operation != .requestAuthorization {
                    properties["managerCreated"] = ["type": "boolean", "const": true]
                }
                if operation != .scan {
                    properties["peripherals"] = ["type": "array", "maxItems": 0, "items": peripheral]
                }
                if ![.discover, .readCharacteristic, .writeCharacteristic, .observeCharacteristic].contains(operation) {
                    properties["services"] = ["type": "array", "maxItems": 0, "items": service]
                }
                if operation == .readCharacteristic {
                    properties["values"] = ["type": "array", "maxItems": 1, "items": value]
                } else if operation != .observeCharacteristic {
                    properties["values"] = ["type": "array", "maxItems": 0, "items": value]
                }
                response["properties"] = properties
                if [.readCharacteristic, .observeCharacteristic, .discover, .scan].contains(operation) {
                    let field = operation == .scan ? "peripherals" : operation == .discover ? "services" : "values"
                    var clauses = response["allOf"] as! [[String: Any]]
                    clauses.append([
                        "if": ["properties": ["termination": ["const": "completed"]], "required": ["termination"],
                               "not": ["required": ["contextError"]]],
                        "then": ["properties": [field: ["minItems": 1]]]
                    ])
                    response["allOf"] = clauses
                }
            }
            let title = names[operation]!
            var entry = descriptor(
                operationID: operation.operationID, family: "bluetooth", framework: "CoreBluetooth",
                english: title.0, hebrew: title.1,
                request: object(fields, required: requestRequired), response: response,
                swiftSymbol: passive ? "HanlinAppleBluetoothService.capabilities()" :
                    "HanlinAppleBluetoothService.execute(_:context:budget:) async throws -> HanlinAppleBluetoothResult",
                sourceFile: "HanlinAppleBluetoothService.swift",
                sideEffect: passive ? "read" : operation == .requestAuthorization ? "presentUI" :
                    operation == .writeCharacteristic ? "write" : "read",
                limitations: [
                    "Passive capabilities read static CBManager.authorization and bundle facts. They never construct a Bluetooth manager, observe radio state, scan or prompt.",
                    "Every active call requires the original live Swift-only host context, foreground application and NSBluetoothAlwaysUsageDescription. JSON conveys no authority.",
                    "Only explicit request_authorization may construct a central manager while authorization is notDetermined. ShowPowerAlert=false suppresses a power warning, not system permission.",
                    "The native central/peripheral handles are call-scoped. No restoration, connection registry, implicit scan, automatic reconnect, restart or retry.",
                    "Scan requires explicit service UUIDs. Discovery/read/write/observe require an exact retrieved peripheral UUID; missing, duplicate and ambiguous native service/characteristic identities fail closed.",
                    "Apple CBUUID resolves 16/32/128-bit service aliases. UUID text passes strict ASCII validation before native construction; equivalent duplicate filters are rejected.",
                    "Native properties, advertised UUIDs, optional false, unavailable RSSI and raw integer codes remain distinguishable. No SSID, IP, password, pairing secret or inferred support is extracted.",
                    "Writes use only .withResponse and the actual native maximum write length. Acknowledged means Apple's callback succeeded, not accessory application processing. Error or missing callback cannot prove no remote effect.",
                    "The first termination cause and write observation are separate. Late acknowledgement survives cancellation/context revocation; revoked read payloads are redacted.",
                    "Timeout is finite and at most 60 seconds; cleanup waits at most two additional seconds for native disconnect. Submitted disconnect/notification-disable requests are distinct from observed callbacks.",
                    "Values are at most 64 KiB each, 256 KiB aggregate and 64 updates; JSON is at most 256 KiB. A trusted non-Codable budget only tightens limits.",
                    "CoreBluetooth can require native pairing for secured characteristics. This family does not implement general pairing/setup, AccessorySetupKit, Bluetooth Classic, descriptor writes or reliable delivery beyond native acknowledgements.",
                    "Native value constructors, schema and compiler tests do not exercise radio authorization, scanning, connection, real accessory writes, physical devices, App or MiniApp acceptance."
                ],
                examples: [.init(consumer: "swift", language: "swift",
                    code: passive ? "import HanlinScriptDeviceServices\nlet facts = await HanlinAppleBluetoothService.capabilities()" :
                        "import HanlinScriptDeviceServices\n// The original foreground host supplies admittedContext.\nlet request = try HanlinAppleBluetoothRequest.decode(requestJSON)\nlet receipt = try await HanlinAppleBluetoothService.execute(request, context: admittedContext)",
                    verification: "NOT_RUN")]
            )
            entry.frameworks = ["CoreBluetooth", "Foundation"]
            entry.allowedContexts = ["mainApplication"]
            entry.requiresForeground = !passive
            entry.mayRequestSystemPermission = operation == .requestAuthorization
            entry.usageDescriptions = passive ? [] : ["NSBluetoothAlwaysUsageDescription"]
            entry.presentation = ["activity": "bluetooth", "result": passive ? "passive authorization facts" : "native bounded peripheral receipt",
                                  "composer": operation == .requestAuthorization ? "original visible authorization continuation" : "original current host",
                                  "open": "No fabricated accessory URL or automatic action."]
            entry.verification["source"] = "authored"
            entry.exposure["sdk"] = "nativeSurfaceOnly"
            entry.documentationURLs = [
                "https://developer.apple.com/documentation/corebluetooth",
                "https://developer.apple.com/documentation/corebluetooth/cbmanager/authorization-swift.type.property",
                "https://developer.apple.com/documentation/corebluetooth/cbcentralmanager",
                "https://developer.apple.com/documentation/corebluetooth/cbperipheraldelegate"
            ]
            return entry
        }
    }
}
