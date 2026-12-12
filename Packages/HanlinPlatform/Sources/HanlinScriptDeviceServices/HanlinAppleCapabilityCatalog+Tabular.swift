import Foundation

extension HanlinAppleCapabilityCatalog {
    static var tabularOperations: [HanlinAppleCapabilityDescriptor] {
        let type: [String: Any] = ["type": "string", "enum": HanlinTabularType.allCases.map(\.rawValue)]
        let names: [String: Any] = ["type": "array", "minItems": 1, "maxItems": HanlinTabularLimits.maximumColumns,
                                   "uniqueItems": true, "items": string]
        let scalarColumn = object(["name": string, "type": type,
            "values": ["type": "array", "maxItems": HanlinTabularLimits.maximumRows,
                       "items": ["type": ["string", "null"]]]], required: ["name", "type", "values"])
        let table = object(["columns": ["type": "array", "minItems": 1,
            "maxItems": HanlinTabularLimits.maximumColumns, "items": scalarColumn]], required: ["columns"])
        let dateEncoding: [String: Any] = ["type": "string", "enum": ["iso8601", "unix_seconds"]]
        let readOptions = object(["columnTypes": ["type": "object", "additionalProperties": type],
            "hasHeaderRow": boolean, "nilEncodings": ["type": "array", "uniqueItems": true, "maxItems": 32, "items": string],
            "delimiter": string, "dateEncoding": dateEncoding])
        let input: [String: Any] = ["oneOf": [
            object(["table": table], required: ["table"]),
            object(["csvBase64": ["type": "string", "contentEncoding": "base64"], "csvOptions": readOptions], required: ["csvBase64"]),
            object(["csvOptions": readOptions])
        ]]
        var filter = object(["column": string, "comparison": ["type": "string", "enum": ["equal", "not_equal", "less", "less_or_equal", "greater", "greater_or_equal", "contains", "is_missing", "is_present"]], "value": string], required: ["column", "comparison"])
        // Presence follows the original decoder; an empty string is still a supplied value.
        filter["if"] = ["properties": ["comparison": ["enum": ["is_missing", "is_present"]]],
                        "required": ["comparison"]]
        filter["then"] = ["not": ["required": ["value"]]]
        filter["else"] = ["required": ["value"]]
        let join = object(["leftColumn": string, "rightColumn": string,
            "kind": ["type": "string", "enum": HanlinTabularJoinKind.allCases.map(\.rawValue)]], required: ["leftColumn", "rightColumn", "kind"])
        let writeOptions = object(["includesHeader": boolean, "nilEncoding": string, "delimiter": string,
            "newline": ["type": "string", "enum": ["\n", "\r\n"]], "dateEncoding": dateEncoding])
        let capability = object(["apiAvailable": boolean, "minimumIOSVersion": string, "minimumMacOSVersion": string,
            "maximumInputBytes": integer, "maximumRows": integer, "maximumColumns": integer, "maximumCells": integer,
            "operations": ["type": "array", "items": string], "scalarEncoding": string, "unavailableReason": string],
            required: ["apiAvailable", "minimumIOSVersion", "minimumMacOSVersion", "maximumInputBytes", "maximumRows", "maximumColumns", "maximumCells", "operations", "scalarEncoding"])
        let statistic = object(["column": string, "type": type, "presentCount": integer, "missingCount": integer,
            "values": ["type": "object", "additionalProperties": string], "nativePrecision": string],
            required: ["column", "type", "presentCount", "missingCount", "values", "nativePrecision"])
        let artifact = object(["dataBase64": ["type": "string", "contentEncoding": "base64"], "byteCount": integer,
            "mediaType": ["type": "string", "const": "text/csv"], "filenameExtension": ["type": "string", "const": "csv"], "rowCount": integer],
            required: ["dataBase64", "byteCount", "mediaType", "filenameExtension", "rowCount"])
        let titles: [HanlinTabularOperation: (String, String)] = [
            .capabilities: ("Inspect original Apple table capabilities and bounds", "בדיקת יכולות הטבלאות המקוריות ומגבלות הגודל"),
            .inspect: ("Read an authorized CSV or typed table", "קריאת CSV מורשה או טבלה עם טיפוסים"),
            .select: ("Select native table columns", "בחירת עמודות בטבלה המקורית"),
            .filter: ("Filter native table rows", "סינון שורות בטבלה המקורית"),
            .sort: ("Sort native table rows", "מיון שורות בטבלה המקורית"),
            .dropMissing: ("Select rows without missing values", "בחירת שורות ללא ערכים חסרים"),
            .fillMissing: ("Fill missing values in a native column", "מילוי ערכים חסרים בעמודה מקורית"),
            .groupCounts: ("Count rows by native groups", "ספירת שורות לפי קבוצות מקוריות"),
            .join: ("Join two native tables", "חיבור שתי טבלאות מקוריות"),
            .statistics: ("Compute original native numeric summaries", "חישוב סטטיסטיקה מספרית מקורית"),
            .exportCSV: ("Export complete native table data as CSV", "ייצוא מלוא נתוני הטבלה המקורית ל־CSV")
        ]
        return HanlinTabularOperation.allCases.map { operation in
            var properties: [String: Any] = ["operation": ["type": "string", "const": operation.rawValue]]
            var required = ["operation"]
            if operation != .capabilities {
                properties["input"] = input; required.append("input")
                properties["rowLimit"] = ["type": "integer", "minimum": 1, "maximum": HanlinTabularLimits.maximumPreviewRows, "default": 200]
            }
            switch operation {
            case .select: properties["columns"] = names; required.append("columns")
            case .dropMissing, .statistics: properties["columns"] = names
            case .filter: properties["filter"] = filter; required.append("filter")
            case .sort: properties["column"] = string; properties["ascending"] = boolean; required.append("column")
            case .fillMissing: properties["column"] = string; properties["value"] = string; required += ["column", "value"]
            case .groupCounts: properties["column"] = string; required.append("column")
            case .join: properties["right"] = input; properties["join"] = join; required += ["right", "join"]
            case .exportCSV: properties["exportOptions"] = writeOptions
            default: break
            }
            var responseProperties: [String: Any] = ["operation": ["type": "string", "const": operation.rawValue]]
            var responseRequired = ["operation"]
            if operation == .capabilities {
                responseProperties["capabilities"] = capability; responseRequired.append("capabilities")
            } else {
                responseProperties.merge(["table": table, "rowCount": integer, "returnedRowCount": integer,
                    "truncated": boolean, "warnings": ["type": "array", "items": string]]) { _, new in new }
                responseRequired += ["table", "rowCount", "returnedRowCount", "truncated"]
            }
            if operation == .statistics { responseProperties["statistics"] = ["type": "array", "items": statistic]; responseRequired.append("statistics") }
            if operation == .exportCSV { responseProperties["csv"] = artifact; responseRequired.append("csv") }
            let title = titles[operation]!
            var entry = descriptor(operationID: "tabular." + operation.rawValue, family: "tabular", framework: "TabularData",
                english: title.0, hebrew: title.1, request: object(properties, required: required),
                response: object(responseProperties, required: responseRequired),
                swiftSymbol: "HanlinAppleTabularService.execute(_: HanlinTabularRequest, input: HanlinAppleResourceInput?, rightInput: HanlinAppleResourceInput?) async throws -> HanlinTabularResult",
                sourceFile: "HanlinAppleTabularService.swift", sideEffect: "read", limitations: [
                    "Apple DataFrame performs CSV decoding/encoding, typed columns, filtering, sorting, grouping/counts, joining and numeric summaries. No parallel CSV parser or table engine is implemented. The complete adapter requires iOS15.4/macOS12.3 for native CSV date formatting.",
                    "Each input has exactly one typed table, inline CSV bytes or an original Host-authorized resource. An empty input object is valid only when that corresponding typed resource was supplied by the Host. JSON URLs, filesystem paths and permission tokens are not accepted. File snapshots reuse original coordinated ResourceAccess; the Host retains staging/disk-quota responsibility.",
                    "Every non-null cell is a scalar string interpreted by its explicit column type. JSON null alone is missing. Integers use exact canonical Int64 strings; dates use finite Unix seconds in years0001...9999; data uses canonical base64; floating values preserve native nan,+infinity,-infinity. An empty string is a real string value unless native CSV nilEncodings classify it as missing.",
                    "Native CSV defaults include missing-value encodings; callers may set nilEncodings to an empty set to preserve literal empty strings. Declared integer columns compose native CSV string decoding with native DataFrame.transformColumn and Swift Int64 scalar conversion, because the installed native CSVType.integer decoder rejects Int64.min. Native inference is unchanged. CSV date parsing uses original Foundation ISO8601 or explicit Unix seconds. Native parse failures and declared scalar conversion errors propagate.",
                    "Inputs are bounded to8MiB,10000rows,128columns,250000cells and1MiB per supplied typed scalar. Native CSV reads at most the maximum plus one row and rejects overflow. Preview defaults to200rows, admits at most1000rows/100000cells, and reports total/returned rows plus truncation. Export encodes the full admitted result, never only the preview.",
                    "Missing values never satisfy ordinary comparisons, including not_equal; use is_missing/is_present explicitly. Binary data supports equality but not sorting. Native order of equal keys, missing values and groups is not replaced by a custom ordering engine.",
                    "group_counts uses Apple's count column; a group key named count is refused before native construction. Joins require equal key types and disjoint non-key names, and return Apple's actual suffixed column names. Conservative cross-product, unmatched-row and serialized-byte expansion budgets are checked before the native join; some large sparse joins are intentionally refused rather than risking expansion.",
                    "Numeric statistics are Apple's NumericSummary. Integer summary arithmetic uses native Double precision and can round large integers; exact integer minima/maxima are additionally returned from original native columns. All-missing and nonfinite summaries retain native special-value strings.",
                    "CSV is returned as actual native bytes for the original Host artifact registry. This adapter never overwrites the caller's input or invents an Open URL. Unix-seconds date export preserves native Date scalars; optional Foundation ISO8601 formatting has its own precision limit. Cancellation is checked before/after synchronous native work and during predicates, not claimed as native in-flight interruption.",
                    "The original global catalog makes this family discoverable. Runtime exposure is projected by the original Host from the actual caller context; discovery does not grant access. Native source, platform compilation, Host/broker/SDK bindings, rich tool/UI, full-app and physical-device acceptance remain distinct."
                ])
            entry.frameworks = ["TabularData", "Foundation"]
            entry.allowedContexts = ["mainApplication", "appIntent", "backgroundTask"]
            entry.presentation = ["activity": "Original native table operation; no invented progress percentage",
                "result": "Typed columns, explicit missing cells, genuine native statistics and preview/full-row counts",
                "composer": "Original authorized CSV artifact or typed column data; a second scoped input for joins",
                "open": "Only an actual CSV artifact reference issued by the original Host may offer preview/share. No inferred source URL."]
            entry.errorSemantics = ["Unknown, null or irrelevant request keys, invalid scalar types, mismatched column lengths and duplicate columns fail admission.",
                "Missing native columns, mismatched join key types, unsafe result-name overlaps and cardinality bounds are rejected before native operations with preconditions.",
                "Original native CSV errors propagate; malformed bytes never become a fabricated empty successful table."]
            entry.documentationURLs = ["https://developer.apple.com/documentation/tabulardata/dataframe",
                "https://developer.apple.com/documentation/tabulardata/csvreadingoptions",
                "https://developer.apple.com/documentation/tabulardata/rowgrouping",
                "https://developer.apple.com/documentation/tabulardata/numericsummary"]
            entry.examples = [.init(consumer: "swift", language: "swift",
                code: operation == .capabilities ? "let result = try await HanlinAppleTabularService().execute(.init(operation: .capabilities))" :
                    "let result = try await HanlinAppleTabularService().execute(validatedRequest, input: authorizedCSVInput, rightInput: authorizedRightCSVInput)",
                verification: "sourceReviewed;nativeGateRecordedSeparately;consumerBindingNOT_RUN")]
            return entry
        }
    }
}
