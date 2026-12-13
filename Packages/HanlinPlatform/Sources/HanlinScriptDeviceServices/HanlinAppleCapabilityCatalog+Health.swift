import Foundation

extension HanlinAppleCapabilityCatalog {
    static var healthOperations: [HanlinAppleCapabilityDescriptor] {
        let definitions = healthDefinitions
        let identifier: [String: Any] = ["type": "string", "minLength": 1,
            "description": "Exact public native identifier returned by health.types. Unknown identifiers fail before native construction."]
        let identifiers: [String: Any] = ["type": "array", "items": identifier, "minItems": 1, "uniqueItems": true]
        let properties: [String: Any] = [
            "typeIdentifier": identifier, "typeIdentifiers": identifiers, "writeTypeIdentifiers": identifiers,
            "requestID": ["type": "string", "minLength": 1, "description": "Optional correlation value, never an idempotency key or permission grant."],
            "samples": ["type": "array", "items": ["$ref": "#/$defs/HanlinHealthWriteSample"], "minItems": 1],
            "sampleIDs": ["type": "array", "items": ["type": "string", "format": "uuid"], "minItems": 1, "uniqueItems": true],
            "kind": ["type": "string", "enum": HanlinHealthTypeKind.allCases.map(\.rawValue)],
            "unitID": ["type": "string", "enum": HanlinHealthUnitID.allCases.map(\.rawValue)],
            "statistics": ["type": "array", "items": ["type": "string", "enum": HanlinHealthStatistic.allCases.map(\.rawValue)],
                "minItems": 1, "uniqueItems": true],
            "separateBySource": boolean,
            "collection": ["$ref": "#/$defs/HanlinHealthCollectionInterval"],
            "calendar": ["$ref": "#/$defs/HanlinHealthCalendar"],
            "anchor": ["type": "string", "minLength": 1, "maxLength": HanlinHealthRequest.maximumEncodedAnchorBytes,
                "description": "Opaque secure native anchor from this exact query scope. A consistency digest is not a signature or grant. No expiry is added."]
        ]
        return HanlinHealthOperation.allCases.map { operation in
            let title: (String, String)
            var required = ["operation"]
            let query: String?
            switch operation {
            case .capabilities:
                title = ("Inspect actual HealthKit availability without prompting", "בדיקת זמינות HealthKit ללא בקשת הרשאה"); query = nil
            case .types:
                title = ("Discover supported native Health types and operations", "גילוי סוגי נתוני הבריאות והפעולות הנתמכים"); query = nil
            case .authorizationStatus:
                title = ("Inspect authorization review and actual sharing state for exact types", "בדיקת מצב בקשת ההרשאות לסוגים מוגדרים"); query = nil
            case .requestAuthorization:
                title = ("Request explicit native read and/or write authorization for exact Health types", "בקשת הרשאות קריאה או כתיבה לסוגי בריאות מוגדרים"); query = nil
            case .writeSamples:
                title = ("Save supported caller-supplied native Health quantity or category samples", "שמירת דגימות בריאות נתמכות שנמסרו במפורש"); query = nil; required += ["samples"]
            case .deleteOwnSamples:
                title = ("Delete exact verified app-owned Health sample identifiers", "מחיקת דגימות בריאות מוגדרות השייכות לאפליקציה"); query = nil; required += ["typeIdentifier", "sampleIDs"]
            case .sources:
                title = ("Read actual Health sources matching a type and date range", "קריאת מקורות בריאות לפי סוג וטווח תאריכים"); query = "HanlinHealthRangeQuery"; required += ["typeIdentifier", "query"]
            case .units:
                title = ("Read compatible native units and preferred or default unit", "קריאת יחידות תואמות ויחידת התצוגה המקורית"); query = nil; required += ["typeIdentifier"]
            case .querySamples:
                title = ("Read native Health samples with exact dates, sources and units", "קריאת דגימות בריאות לפי תאריכים, מקורות ויחידות"); query = "HanlinHealthSampleQuery"; required += ["typeIdentifier", "query"]
            case .queryChanges:
                title = ("Read native Health additions and deletions from a scoped anchor", "קריאת שינויים בדגימות הבריאות באמצעות עוגן מוגדר"); query = "HanlinHealthChangeQuery"; required += ["typeIdentifier", "query"]
            case .queryStatistics:
                title = ("Read native Health statistics with valid aggregation", "קריאת סטטיסטיקת בריאות באמצעות צבירה תואמת"); query = "HanlinHealthRangeQuery"; required += ["typeIdentifier", "query", "statistics"]
            case .queryStatisticsCollection:
                title = ("Read bounded native Health statistics by calendar interval", "קריאת סטטיסטיקת בריאות לפי מרווחי זמן מוגדרים"); query = "HanlinHealthRangeQuery"; required += ["typeIdentifier", "query", "statistics", "collection"]
            case .readCharacteristics:
                title = ("Read supported Health characteristics without invented sample dates", "קריאת מאפייני הבריאות הנתמכים"); query = nil; required += ["typeIdentifiers"]
            case .activitySummaries:
                title = ("Read actual activity summaries for inclusive calendar days", "קריאת סיכומי פעילות לטווח ימים כולל"); query = "HanlinHealthActivityQuery"; required += ["query", "calendar"]
            case .workouts:
                title = ("Read native workout records and their available statistics", "קריאת אימונים ונתוני הסטטיסטיקה הזמינים בהם"); query = "HanlinHealthSampleQuery"; required += ["query"]
            }
            var fields = properties.filter { operation.requestKeys.contains($0.key) }
            fields["operation"] = ["type": "string", "const": operation.rawValue]
            if let query { fields["query"] = ["$ref": "#/$defs/" + query] }
            var request = object(fields, required: required)
            if operation == .authorizationStatus || operation == .requestAuthorization {
                // Full branches keep the original TypeScript generator's union
                // precise while requiring at least one explicit type set.
                request["anyOf"] = [object(fields, required: ["operation", "typeIdentifiers"]),
                    object(fields, required: ["operation", "writeTypeIdentifiers"])]
            }
            request["$defs"] = reachableDefinitions(in: request, definitions: definitions)
            var response: [String: Any] = ["$ref": "#/$defs/HanlinHealthResult"]
            response["$defs"] = reachableDefinitions(in: response, definitions: definitions)
            let discovery = operation == .capabilities || operation == .types
            let effect = operation == .writeSamples ? "write" : operation == .deleteOwnSamples ? "delete"
                : operation == .requestAuthorization ? "requestPermission" : discovery ? "read" : "readSensitiveData"
            let usageDescriptions = discovery ? [] : operation.isMutation ? ["NSHealthUpdateUsageDescription"]
                : operation == .requestAuthorization ? ["NSHealthShareUsageDescription", "NSHealthUpdateUsageDescription"]
                : ["NSHealthShareUsageDescription"]
            var entry = descriptor(operationID: "health." + operation.rawValue, family: "health", framework: "HealthKit",
                english: title.0, hebrew: title.1, request: request, response: response,
                swiftSymbol: "HanlinAppleHealthService.execute(_:input:outputURL:progress:) async throws -> HanlinHealthResult",
                sourceFile: operation.isMutation ? "HanlinAppleHealthService+Mutations.swift" : "HanlinAppleHealthService+Operations.swift", sideEffect: effect,
                usageDescriptions: usageDescriptions,
                requiresPermission: operation == .requestAuthorization,
                limitations: [
                    "Read authorization is notDisclosed. A completed request, unnecessary review, preferred unit, empty source list, or no samples never proves a read grant.",
                    "The shared native Health service currently targets iOS. Static catalog/type documentation is not device availability or actual store access.",
                    "New reads never request authorization implicitly. Only request_authorization may open Apple's flow and it requires the original foreground application; extensions must use their existing no-prompt policy.",
                    "Only exact known quantity/category/characteristic types, workouts and activity summaries are implemented. Structured clinical, correlation, series detail, ECG, medication and live workout session workflows are not scalar substitutes.",
                    "Writes support only the explicitly advertised ordinary quantity types (including nutrition) and sleep/mindfulness categories. Current native sharing authorization is required separately for every type. WorkoutKit scheduling is not exposed.",
                    "Sample writes have explicit caller values/dates/units and a closed metadata set; source/device/sync identity cannot be supplied. Native save completion is all-or-none. Request IDs are correlation only, never idempotency.",
                    "Deletion resolves exact requested UUIDs AND the actual current-app source before entry, rejects every unresolved ID without broadening, then submits the same exact native predicate. Only a native aggregate deletion count is returned; races can reduce it.",
                    "After mutation submission, actual native completion is retained even if cancellation arrives. Committed, notCommitted and unconfirmed outcomes remain distinct; automaticRetryAllowed is always false.",
                    "Native units are built by typed factories or supplied by preferredUnits. Arbitrary HKUnit parser strings are rejected. Native zero is retained; absent statistics remain absent.",
                    "A source filter resolves actual native HKSource objects. An unreadable exact identifier fails; the filter never broadens or implies a permission state.",
                    "Sample queries require an explicit positive limit. Statistics collections require a caller-selected maximumBucketCount. Native bucket boundaries and truncation are returned; no product date/record quota is imposed.",
                    "Changes use a class-restricted secure native anchor, a bounded envelope and exact query-scope consistency. Every call revalidates current authority and builds its predicate independently. This is not a sorted snapshot offset or an unforgeable token.",
                    "Each query uses native structured async lifetime. Cancellation requests do not claim physical drain; real store, device, permission and JavaScript engine evidence remain separate gates.",
                    "No diagnostic medical conclusion, exact Health metric deep link or Apple Watch synchronization is inferred from these records."
                ], examples: healthExamples(operation))
            entry.requiredEntitlements = discovery ? [] : ["com.apple.developer.healthkit"]
            entry.allowedContexts = operation == .requestAuthorization ? ["mainApplication"]
                : operation.isMutation ? ["mainApplication", "appIntent"] : ["mainApplication", "appIntent", "widgetExtension"]
            entry.requiresForeground = operation == .requestAuthorization
            entry.presentation = ["activity": "originalProgress", "result": "originalNativeUIBlocks", "composer": "none", "appleOpen": "noPublicExactMetricRoute"]
            return entry
        }
    }

    private static func healthExamples(_ operation: HanlinHealthOperation) -> [HanlinAppleCapabilityExample] {
        if operation == .deleteOwnSamples { return healthDeletionExamples() }
        var parameters: [String: Any] = [:]
        var query: [String: Any] = ["startDate": "2026-12-01T00:00:00Z", "endDate": "2026-12-02T00:00:00Z"]
        let calendar: [String: Any] = ["identifier": "gregorian", "timeZoneIdentifier": "UTC"]
        switch operation {
        case .capabilities, .types: break
        case .authorizationStatus, .requestAuthorization:
            parameters["typeIdentifiers"] = ["HKQuantityTypeIdentifierStepCount"]
        case .writeSamples:
            parameters["samples"] = [["typeIdentifier": "HKQuantityTypeIdentifierDietaryWater",
                "startDate": "2026-12-01T10:00:00Z", "endDate": "2026-12-01T10:01:00Z",
                "value": 250, "unitID": "milliliter", "metadata": ["wasUserEntered": true]]]
        case .deleteOwnSamples: break // A real selected native UUID is supplied by the caller below.
        case .readCharacteristics:
            parameters["typeIdentifiers"] = ["HKCharacteristicTypeIdentifierDateOfBirth"]
        case .units:
            parameters["typeIdentifier"] = "HKQuantityTypeIdentifierStepCount"
        default:
            if [.querySamples, .queryChanges, .workouts].contains(operation) { query["limit"] = 50 }
            parameters["query"] = query
            if operation != .activitySummaries && operation != .workouts {
                parameters["typeIdentifier"] = "HKQuantityTypeIdentifierStepCount"
            }
            if [.querySamples, .queryChanges, .queryStatistics, .queryStatisticsCollection].contains(operation) {
                parameters["unitID"] = "count"
            }
            if [.queryStatistics, .queryStatisticsCollection].contains(operation) { parameters["statistics"] = ["sum"] }
            if operation == .queryStatisticsCollection {
                parameters["collection"] = ["anchorDate": "2026-12-01T00:00:00Z", "calendar": calendar,
                    "unit": "day", "count": 1, "maximumBucketCount": 3]
            }
            if operation == .activitySummaries { parameters["calendar"] = calendar }
        }
        let json = jsonSchema(parameters)
        var swiftParameters = parameters; swiftParameters["operation"] = operation.rawValue
        let swiftLiteral = jsonSchema(swiftParameters).replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"").replacingOccurrences(of: "\n", with: "\\n")
        let invocation = "await hostServices.apple.invoke('health." + operation.rawValue + "', " + json + ", { schemaRevision: 1 })"
        return [
            .init(consumer: "swift", language: "swift",
                code: "let request = try HanlinHealthRequest.decode(\"" + swiftLiteral + "\")\nlet result = try await HanlinAppleHealthService.shared.execute(request)", verification: "sourceExample_NOT_RUN"),
            .init(consumer: "expo", language: "typescript",
                code: "import { hostServices } from '@hanlin/expo-ui';\nconst result = " + invocation + ";", verification: "sourceExample_NOT_RUN"),
            .init(consumer: "nativescript", language: "typescript",
                code: "import { createHostServices } from '@hanlin/host-services';\nconst hostServices = createHostServices();\nconst result = " + invocation + ";", verification: "sourceExample_NOT_RUN"),
            .init(consumer: "agentFreeCode", language: "typescript",
                code: "import { apple } from 'hanlin:runtime';\nconst result = await apple.invoke('health." + operation.rawValue + "', " + json + ", { schemaRevision: 1 });", verification: "sourceExample_NOT_RUN")
        ]
    }

    private static func healthDeletionExamples() -> [HanlinAppleCapabilityExample] {
        let body = "async function deleteSelectedOwnedSample(sampleID: string) {\n  return await hostServices.apple.invoke('health.delete_own_samples', { typeIdentifier: 'HKQuantityTypeIdentifierDietaryWater', sampleIDs: [sampleID] }, { schemaRevision: 1 });\n}"
        return [
            .init(consumer: "swift", language: "swift", code: "func deleteSelectedOwnedSample(_ sampleID: UUID) async throws -> HanlinHealthResult {\n    var request = HanlinHealthRequest(operation: .deleteOwnSamples)\n    request.typeIdentifier = \"HKQuantityTypeIdentifierDietaryWater\"\n    request.sampleIDs = [sampleID.uuidString]\n    return try await HanlinAppleHealthService.shared.execute(request)\n}", verification: "sourceExample_NOT_RUN"),
            .init(consumer: "expo", language: "typescript", code: "import { hostServices } from '@hanlin/expo-ui';\n" + body, verification: "sourceExample_NOT_RUN"),
            .init(consumer: "nativescript", language: "typescript", code: "import { createHostServices } from '@hanlin/host-services';\nconst hostServices = createHostServices();\n" + body, verification: "sourceExample_NOT_RUN"),
            .init(consumer: "agentFreeCode", language: "typescript", code: "import { apple } from 'hanlin:runtime';\n" + body.replacingOccurrences(of: "hostServices.apple.invoke", with: "apple.invoke"), verification: "sourceExample_NOT_RUN")
        ]
    }

    private static var healthDefinitions: [String: Any] {
        func ref(_ name: String) -> [String: Any] { ["$ref": "#/$defs/" + name] }
        func array(_ value: [String: Any]) -> [String: Any] { ["type": "array", "items": value] }
        func record(_ value: [String: Any]) -> [String: Any] { ["type": "object", "additionalProperties": value] }
        let date: [String: Any] = ["type": "string", "format": "date-time"]
        let count: [String: Any] = ["type": "integer", "minimum": 1, "maximum": 9_007_199_254_740_991]
        let decimal: [String: Any] = ["type": "string", "pattern": "^-?(0|[1-9][0-9]*)$"]
        let instant = object(["iso8601": date, "timestampSecondsSince1970": number], required: ["iso8601", "timestampSecondsSince1970"])
        let calendar = object(["identifier": ["type": "string", "enum": HanlinHealthCalendarIdentifier.allCases.map(\.rawValue)],
            "timeZoneIdentifier": string], required: ["timeZoneIdentifier"])
        let range: [String: Any] = ["startDate": date, "endDate": date, "strictStartDate": boolean, "strictEndDate": boolean,
            "sourceBundleIdentifiers": ["type": "array", "items": string, "minItems": 1, "uniqueItems": true], "onlyCurrentAppSource": boolean]
        var sample = range; sample["limit"] = count
        sample["sort"] = ["type": "string", "enum": HanlinHealthSampleSort.allCases.map(\.rawValue)]
        var changes = sample; changes.removeValue(forKey: "sort")
        let activity: [String: Any] = ["startDate": date, "endDate": date,
            "strictStartDate": ["type": "boolean", "const": false], "strictEndDate": ["type": "boolean", "const": false],
            "onlyCurrentAppSource": ["type": "boolean", "const": false]]
        let unit = ["type": "string", "enum": HanlinHealthUnitID.allCases.map(\.rawValue)] as [String: Any]
        let writeUnit = ["type": "string", "enum": HanlinHealthUnitID.allCases.filter { $0 != .preferred }.map(\.rawValue)] as [String: Any]
        let writeMetadata = object(["wasUserEntered": boolean, "foodType": ["type": "string", "minLength": 1],
            "timeZoneIdentifier": ["type": "string", "minLength": 1]])
        let writeCommon: [String: Any] = ["typeIdentifier": ["type": "string", "minLength": 1],
            "startDate": date, "endDate": date, "metadata": ref("HanlinHealthWriteMetadata")]
        var writeQuantity = writeCommon; writeQuantity["value"] = number; writeQuantity["unitID"] = writeUnit
        var writeCategory = writeCommon; writeCategory["categoryValue"] = integer
        let writeSample: [String: Any] = ["oneOf": [
            object(writeQuantity, required: ["typeIdentifier", "startDate", "endDate", "value", "unitID"]),
            object(writeCategory, required: ["typeIdentifier", "startDate", "endDate", "categoryValue"])
        ]]
        let intervalUnit = ["type": "string", "enum": HanlinHealthIntervalUnit.allCases.map(\.rawValue)] as [String: Any]
        let source = object(["name": string, "bundleIdentifier": string], required: ["name", "bundleIdentifier"])
        let quantity = object(["value": number, "unit": string], required: ["value", "unit"])
        let statisticValues = object(["sum": ref("HanlinHealthQuantity"), "average": ref("HanlinHealthQuantity"),
            "minimum": ref("HanlinHealthQuantity"), "maximum": ref("HanlinHealthQuantity")])
        let metadata = object(["kind": ["type": "string", "enum": ["string", "number", "integer", "boolean", "date"]],
            "string": string, "number": number, "integer": decimal, "boolean": boolean, "date": ref("HanlinHealthInstant")], required: ["kind"])
        let statistics = object(["typeIdentifier": string, "startDate": ref("HanlinHealthInstant"), "endDate": ref("HanlinHealthInstant"),
            "values": ref("HanlinHealthStatisticsValues"), "hasSamples": boolean,
            "sources": array(ref("HanlinHealthSourceStatistics"))], required: ["typeIdentifier", "startDate", "endDate", "values", "hasSamples", "sources"])
        let activityQuantityFields = ["activeEnergyBurned", "activeEnergyBurnedGoal", "appleMoveTime", "appleMoveTimeGoal",
            "appleExerciseTime", "exerciseTimeGoal", "appleStandHours", "standHoursGoal"]
        var activitySummary = Dictionary(uniqueKeysWithValues: activityQuantityFields.map { ($0, ref("HanlinHealthQuantity") as Any) })
        activitySummary["dateComponents"] = record(integer); activitySummary["activityMoveMode"] = integer; activitySummary["isPaused"] = boolean
        var definitions: [String: Any] = [
            "HanlinHealthInstant": instant, "HanlinHealthCalendar": calendar,
            "HanlinHealthWriteMetadata": writeMetadata, "HanlinHealthWriteSample": writeSample,
            "HanlinHealthNativeFailure": object(["domain": string, "code": integer, "message": string], required: ["domain", "code", "message"]),
            "HanlinHealthMutationReceipt": object([
                "operation": ["type": "string", "enum": ["write_samples", "delete_own_samples"]],
                "attemptID": ["type": "string", "format": "uuid"], "requestID": string,
                "submittedAt": ref("HanlinHealthInstant"), "completedAt": ref("HanlinHealthInstant"),
                "submittedSampleIDs": array(string), "requestedDeletionIDs": array(string), "typeIdentifiers": array(string),
                "nativeCompletionSucceeded": boolean, "nativeReportedDeletionCount": decimal,
                "outcome": ["type": "string", "enum": ["committed", "notCommitted", "unconfirmed"]],
                "confirmedSavedSampleIDs": array(string), "confirmedDeletedCount": decimal,
                "nativeError": ref("HanlinHealthNativeFailure"), "cancellationRequestedAfterSubmission": boolean,
                "automaticRetryAllowed": ["type": "boolean", "const": false]],
                required: ["operation", "attemptID", "submittedAt", "completedAt", "submittedSampleIDs", "requestedDeletionIDs",
                    "typeIdentifiers", "nativeCompletionSucceeded", "outcome", "confirmedSavedSampleIDs",
                    "cancellationRequestedAfterSubmission", "automaticRetryAllowed"]),
            "HanlinHealthSampleQuery": object(sample, required: ["startDate", "endDate", "limit"]),
            "HanlinHealthChangeQuery": object(changes, required: ["startDate", "endDate", "limit"]),
            "HanlinHealthRangeQuery": object(range, required: ["startDate", "endDate"]),
            "HanlinHealthActivityQuery": object(activity, required: ["startDate", "endDate"]),
            "HanlinHealthCollectionInterval": object(["anchorDate": date, "calendar": ref("HanlinHealthCalendar"), "unit": intervalUnit,
                "count": count, "maximumBucketCount": count], required: ["anchorDate", "calendar", "unit", "maximumBucketCount"]),
            "HanlinHealthCollectionResult": object(["anchorDate": ref("HanlinHealthInstant"), "calendar": ref("HanlinHealthCalendar"), "unit": intervalUnit,
                "count": count, "maximumBucketCount": count], required: ["anchorDate", "calendar", "unit", "count", "maximumBucketCount"]),
            "HanlinHealthCapabilities": object(["healthDataAvailable": boolean, "platform": string, "applicationContext": string,
                "readUsageDescriptionPresent": boolean, "writeUsageDescriptionPresent": boolean,
                "readAuthorization": ["type": "string", "const": "notDisclosed"],
                "implementedOperations": array(string), "observedAt": ref("HanlinHealthInstant")],
                required: ["healthDataAvailable", "platform", "applicationContext", "readUsageDescriptionPresent", "readAuthorization", "implementedOperations", "observedAt"]),
            "HanlinHealthTypeDescriptor": object(["identifier": string, "kind": ["type": "string", "enum": HanlinHealthTypeKind.allCases.map(\.rawValue)],
                "aggregationStyle": string, "compatibleUnitIDs": array(unit), "categoryValues": array(ref("HanlinHealthCategoryValue")),
                "supportedOperations": array(string), "writesImplemented": boolean, "deletionsImplemented": boolean,
                "minimumDurationSeconds": number, "maximumDurationSeconds": number],
                required: ["identifier", "kind", "compatibleUnitIDs", "categoryValues", "supportedOperations", "writesImplemented", "deletionsImplemented"]),
            "HanlinHealthCategoryValue": object(["value": integer, "nativeName": string], required: ["value", "nativeName"]),
            "HanlinHealthAuthorizationItem": object(["typeIdentifier": string, "readAuthorization": ["type": "string", "const": "notDisclosed"],
                "sharingAuthorization": string], required: ["typeIdentifier", "readAuthorization", "sharingAuthorization"]),
            "HanlinHealthAuthorizationResult": object(["requestedReadTypeIdentifiers": array(string), "requestedSharingTypeIdentifiers": array(string),
                "requestStatus": string, "requestStatusObservedPhase": string, "requestCompleted": boolean,
                "cancelledAfterRequestCompleted": boolean, "types": array(ref("HanlinHealthAuthorizationItem"))],
                required: ["requestedReadTypeIdentifiers", "requestedSharingTypeIdentifiers", "requestStatus", "requestStatusObservedPhase", "requestCompleted", "cancelledAfterRequestCompleted", "types"]),
            "HanlinHealthSource": source,
            "HanlinHealthSourceRevision": object(["source": ref("HanlinHealthSource"), "version": string, "productType": string, "operatingSystemVersion": string],
                required: ["source", "operatingSystemVersion"]),
            "HanlinHealthDevice": object(Dictionary(uniqueKeysWithValues: ["name", "manufacturer", "model", "hardwareVersion", "firmwareVersion", "softwareVersion", "localIdentifier", "udiDeviceIdentifier"].map { ($0, string as Any) })),
            "HanlinHealthQuantity": quantity, "HanlinHealthMetadataValue": metadata,
            "HanlinHealthUnitDescriptor": object(["id": unit, "nativeUnit": string], required: ["id", "nativeUnit"]),
            "HanlinHealthUnits": object(["typeIdentifier": string, "compatible": array(ref("HanlinHealthUnitDescriptor")),
                "preferredOrDefaultUnit": string, "preferenceOrigin": string], required: ["typeIdentifier", "compatible", "preferredOrDefaultUnit", "preferenceOrigin"]),
            "HanlinHealthStatisticsValues": statisticValues,
            "HanlinHealthSourceStatistics": object(["source": ref("HanlinHealthSource"), "values": ref("HanlinHealthStatisticsValues")], required: ["source", "values"]),
            "HanlinHealthStatistics": statistics,
            "HanlinHealthCharacteristic": object(["typeIdentifier": string, "nativeEnum": string, "rawValue": integer,
                "dateComponents": record(integer), "calendar": string], required: ["typeIdentifier"]),
            "HanlinHealthActivitySummary": object(activitySummary, required: ["dateComponents", "activityMoveMode", "isPaused", "activeEnergyBurned", "activeEnergyBurnedGoal", "appleMoveTime", "appleMoveTimeGoal", "appleExerciseTime", "appleStandHours"]),
            "HanlinHealthWorkoutStatistic": object(["typeIdentifier": string, "sum": ref("HanlinHealthQuantity"), "average": ref("HanlinHealthQuantity"),
                "minimum": ref("HanlinHealthQuantity"), "maximum": ref("HanlinHealthQuantity")], required: ["typeIdentifier"]),
            "HanlinHealthWorkoutEvent": object(["type": decimal, "startDate": ref("HanlinHealthInstant"), "endDate": ref("HanlinHealthInstant"),
                "metadata": record(ref("HanlinHealthMetadataValue")), "omittedMetadataKeys": array(string)], required: ["type", "startDate", "endDate", "metadata", "omittedMetadataKeys"]),
            "HanlinHealthWorkoutValue": object(["activityType": decimal, "durationSeconds": number,
                "statistics": array(ref("HanlinHealthWorkoutStatistic")), "events": array(ref("HanlinHealthWorkoutEvent")), "activityCount": decimal],
                required: ["activityType", "durationSeconds", "statistics", "events", "activityCount"]),
            "HanlinHealthSample": object(["id": string, "typeIdentifier": string, "kind": ["type": "string", "enum": ["quantity", "category", "workout"]],
                "startDate": ref("HanlinHealthInstant"), "endDate": ref("HanlinHealthInstant"), "sourceRevision": ref("HanlinHealthSourceRevision"),
                "device": ref("HanlinHealthDevice"), "metadata": record(ref("HanlinHealthMetadataValue")), "omittedMetadataKeys": array(string),
                "quantity": ref("HanlinHealthQuantity"), "quantitySeriesObservationCount": decimal,
                "categoryValue": integer, "categoryValueName": string, "workout": ref("HanlinHealthWorkoutValue")],
                required: ["id", "typeIdentifier", "kind", "startDate", "endDate", "sourceRevision", "metadata", "omittedMetadataKeys"])
        ]
        definitions["HanlinHealthResult"] = object([
            "operation": ["type": "string", "enum": HanlinHealthOperation.allCases.map(\.rawValue)],
            "completionStatus": string, "readAuthorization": ["type": "string", "const": "notDisclosed"],
            "capabilities": ref("HanlinHealthCapabilities"), "types": array(ref("HanlinHealthTypeDescriptor")),
            "authorization": ref("HanlinHealthAuthorizationResult"), "mutationReceipt": ref("HanlinHealthMutationReceipt"),
            "sources": array(ref("HanlinHealthSource")), "units": ref("HanlinHealthUnits"),
            "samples": array(ref("HanlinHealthSample")), "deletedSampleIDs": array(string), "anchor": string, "continuation": string,
            "statistics": ref("HanlinHealthStatistics"), "buckets": array(ref("HanlinHealthStatistics")), "collection": ref("HanlinHealthCollectionResult"),
            "characteristics": array(ref("HanlinHealthCharacteristic")), "activitySummaries": array(ref("HanlinHealthActivitySummary")),
            "calendar": ref("HanlinHealthCalendar"), "notes": array(string)],
            required: ["operation", "completionStatus", "readAuthorization", "types", "sources", "samples", "deletedSampleIDs", "buckets", "characteristics", "activitySummaries", "notes"])
        return definitions
    }
}
