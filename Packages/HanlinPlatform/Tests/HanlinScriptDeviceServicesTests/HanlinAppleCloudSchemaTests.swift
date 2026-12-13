import Foundation
import Testing
import HanlinPlatformContracts
@testable import HanlinScriptDeviceServices

@Suite("Original CloudKit DTO and installed Host transport schemas")
struct HanlinAppleCloudSchemaTests {
    static let operationIDs = ["collections", "status", "fetch", "query", "modify", "changes",
                               "ensure_zone", "ensure_subscription", "remove_subscription", "export_asset", "prepare_share"]
        .map { "cloudkit." + $0 }

    @Test(arguments: operationIDs)
    func installedCatalogUsesTheSameIdempotentHostProjection(_ operationID: String) throws {
        let raw = try #require((HanlinAppleCapabilityCatalog.cloudOperations + HanlinAppleCapabilityCatalog.cloudHostOperations)
            .first { $0.operationID == operationID })
        let projected = HanlinAppleCapabilityCatalog.cloudTransportDescriptor(raw)
        let twice = HanlinAppleCapabilityCatalog.cloudTransportDescriptor(projected)
        let installed = try #require(HanlinAppleCapabilityCatalog.descriptor(for: operationID))
        #expect(projected.requestSchemaJSON == twice.requestSchemaJSON)
        #expect(projected.responseSchemaJSON == twice.responseSchemaJSON)
        #expect(projected.limitations == twice.limitations)
        #expect(installed.requestSchemaJSON == projected.requestSchemaJSON)
        #expect(installed.responseSchemaJSON == projected.responseSchemaJSON)
        let schema = try Self.object(projected.responseSchemaJSON)
        let ordinary = (schema["oneOf"] as? [[String: Any]])?.first ?? schema
        let properties = try #require(ordinary["properties"] as? [String: Any])
        let required = try #require(ordinary["required"] as? [String])
        #expect(required.contains("payloadWithheldAfterRevocation"))
        #expect(required.contains("nativeResult"))
        #expect((properties["nativeResult"] as? [String: Any])?["$defs"] == nil)
        let nestedProperties = (properties["nativeResult"] as? [String: Any])?["properties"] as? [String: Any]
        #expect(nestedProperties?["nativeResult"] == nil)
        let request = try projected.requestSchemaObject()
        if operationID == "cloudkit.export_asset" {
            #expect((request["properties"] as? [String: Any])?["outputResourceID"] == nil)
            #expect((request["required"] as? [String])?.contains("outputResourceID") == false)
        }
        try Self.requireResolvedReferences(schema)
        try Self.requireResolvedReferences(request)
    }

    @Test func nonCloudDescriptorsArePreserved() throws {
        let other = try #require(HanlinAppleCapabilityCatalog.operations.first { $0.family != "cloudkit" })
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        #expect(try encoder.encode(other) == encoder.encode(HanlinAppleCapabilityCatalog.cloudTransportDescriptor(other)))
    }

    @Test func nativeCodableFixturesRetainTypedValuesAndPartialAcknowledgments() throws {
        let record = Self.record
        let encoded = try Self.json(record)
        let fields = try #require(encoded["fields"] as? [String: [String: Any]])
        #expect(fields["largest"]?["value"] as? String == String(Int64.max))
        #expect(fields["smallest"]?["value"] as? String == String(Int64.min))
        #expect(fields["bytes"]?["value"] as? String == "AAH/")
        #expect(fields["date"]?["value"] as? String == "2026-12-04T00:00:00Z")
        let acknowledged = HanlinAppleCloudItemResult(recordName: "saved", outcome: .saved,
            failure: .init(code: "saved_readback_unavailable"))
        let receipt = try Self.json(acknowledged)
        #expect(receipt["record"] == nil)
        #expect(receipt["outcome"] as? String == "saved")
        let replay = try HanlinAppleJSONValueTransport.decodedDTOData(HanlinAppleCloudRecord.self, from: Self.data(record))
        #expect(replay.fields == record.fields)
        let definitions = HanlinAppleCapabilityCatalog.cloudResultDefinitions
        for name in ["HanlinAppleCloudResult", "HanlinAppleCloudRecord", "HanlinAppleCloudCollectionInfo",
                     "HanlinAppleCloudChangesPage", "HanlinAppleCloudControlReceipt", "HanlinAppleCloudItemResult"] {
            let shape = try #require(definitions[name] as? [String: Any])
            #expect(shape["additionalProperties"] as? Bool == false)
        }
    }

    @Test func originalGeneratorProducesNamedDiscriminatedResults() throws {
        let generated = try HanlinAppleCapabilityCatalog.typeScriptDeclarations()
        for name in ["HanlinAppleCloudValue", "HanlinAppleCloudRecord", "HanlinAppleCloudItemResult",
                     "HanlinAppleCloudCollectionInfo", "HanlinAppleCloudChangesPage", "HanlinAppleCloudControlReceipt",
                     "HanlinAppleCloudAssetExportReceipt", "HanlinAppleCloudShareReceipt", "HanlinAppleCloudArtifactFileReceipt"] {
            #expect(generated.contains("export type " + name + " = "))
        }
        let cloudLines = generated.split(separator: "\n").filter { $0.contains("HanlinAppleCloud") || $0.contains("\"cloudkit.") }
        #expect(!cloudLines.contains { $0.contains("Array<unknown>") || $0.contains("Record<string, unknown>") })
        #expect(generated.contains("\"nativeResult\":"))
    }

    @Test func productionAdapterUsesOriginalCodecsWithoutChangingTheirStorage() throws {
        let native: HanlinJSONValue = .object([
            "record": try HanlinJSONValue.decodeCanonicalJSON(Self.data(Self.record), limits: .unbounded),
            "exactCounter": .integer(.max),
            "userObject": .object(["type": .string("object"), "value": .string("ordinary user content")])
        ])
        let original: [String: HanlinJSONValue] = ["nativeResult": native, "untouched": .string("stored metadata")]
        let paths: [[HanlinAppleJSONValueTransport.PathComponent]] = [[.key("nativeResult")]]
        let before = try Self.data(original)
        let wire = try HanlinAppleJSONValueTransport.encode(original, valuePaths: paths)
        let decoded = try HanlinAppleJSONValueTransport.decode([String: HanlinJSONValue].self, from: wire, valuePaths: paths)
        #expect(decoded == original)
        #expect(try Self.data(original) == before)
        let value = try HanlinJSONValue.decodeCanonicalJSON(wire, limits: .unbounded)
        guard case .object(let fields) = value else { Issue.record("Expected original object"); return }
        #expect(fields["nativeResult"] == native)
        #expect(fields["untouched"] == .object(["type": .string("string"), "value": .string("stored metadata")]))
        #expect(String(decoding: wire, as: UTF8.self).contains("9223372036854775807"))
    }

    @Test func productionAdapterHandlesOriginalArrayReceiptsAndExplicitOptionalPaths() throws {
        let receipt: HanlinJSONValue = .object(["committed": .bool(true), "byteCount": .integer(12)])
        let original: [[String: HanlinJSONValue]] = [["nativeReceipt": receipt]]
        let paths: [[HanlinAppleJSONValueTransport.PathComponent]] = [[.elements, .key("nativeReceipt")]]
        let wire = try HanlinAppleJSONValueTransport.encode(original, valuePaths: paths)
        #expect(try HanlinAppleJSONValueTransport.decode([[String: HanlinJSONValue]].self, from: wire, valuePaths: paths) == original)
        #expect(try HanlinJSONValue.decodeCanonicalJSON(wire, limits: .unbounded) == .array([.object(["nativeReceipt": receipt])]))
        let optional: [[HanlinAppleJSONValueTransport.PathComponent]] = [[.key("hostOutputs"), .elements, .key("nativeReceipt")]]
        let raw = try Self.data(HanlinAppleCloudResult(operation: .collections))
        #expect(try HanlinAppleJSONValueTransport.decode(HanlinAppleCloudResult.self, from: raw, valuePaths: optional).operation == .collections)
        #expect(throws: (any Error).self) {
            _ = try HanlinAppleJSONValueTransport.decode(HanlinAppleCloudResult.self, from: Data("{}".utf8), valuePaths: optional)
        }
    }

    @Test func productionAdapterRejectsWrongContainersAndOverlappingDeclarations() throws {
        let paths: [[HanlinAppleJSONValueTransport.PathComponent]] = [[.key("hostOutputs"), .elements, .key("nativeReceipt")]]
        for json in [#"{"hostOutputs":null}"#, #"{"hostOutputs":{}}"#, #"{"hostOutputs":[false]}"#] {
            #expect(throws: (any Error).self) {
                _ = try HanlinAppleJSONValueTransport.codableData(fromCanonicalJSON: Data(json.utf8), valuePaths: paths)
            }
        }
        let declarations: [[[HanlinAppleJSONValueTransport.PathComponent]]] = [
            [[]], [[.key("a")], [.key("a")]], [[.key("a")], [.key("a"), .key("b")]]
        ]
        for overlap in declarations {
            #expect(throws: HanlinAppleJSONValueTransport.Error.self) {
                _ = try HanlinAppleJSONValueTransport.codableData(fromCanonicalJSON: Data("{}".utf8), valuePaths: overlap)
            }
        }
    }

    @Test(arguments: [0.0, 0.125, 0.123456, 0.000001])
    func actualHostNativeFormatterRetainsFractionalCloudDatesAlongsideInt64(_ fraction: Double) throws {
        let expected = Self.date.addingTimeInterval(fraction)
        let values: [String: HanlinAppleCloudValue] = ["date": .date(expected), "max": .integer(.max), "min": .integer(.min)]
        let data = try HanlinAppleJSONValueTransport.encodedDTOData(values)
        let fields = try #require(JSONSerialization.jsonObject(with: data) as? [String: [String: Any]])
        #expect(fields["max"]?["value"] as? String == String(Int64.max))
        #expect(fields["min"]?["value"] as? String == String(Int64.min))
        let text = try #require(fields["date"]?["value"] as? String)
        let actual = try #require(HanlinComposerTemporalValue.dateTime(text))
        #expect(actual == expected)
        let replay = try HanlinAppleJSONValueTransport.decodedDTOData([String: HanlinAppleCloudValue].self, from: data)
        #expect(replay == values)
        let request = HanlinAppleCloudRequest(operation: .modify, collectionID: "notes", mutations: [
            .init(kind: .create, recordName: "fractional", fields: values)
        ])
        let requestJSON = String(decoding: try Self.data(request), as: UTF8.self)
        #expect(try HanlinAppleCloudRequest.decode(requestJSON).mutations[0].fields == values)
        let routed = try HanlinAppleCloudHostRequest.decode(operationID: "cloudkit.modify", parametersJSON: requestJSON)
        guard case .core(let prepared) = routed else { Issue.record("Original Cloud route was not used"); return }
        #expect(prepared.mutations[0].fields == values)
        let original = HanlinAppleCloudRecord(collectionID: "notes", recordName: "fractional", changeTag: nil,
            createdAt: expected, modifiedAt: expected, fields: values, assets: [:])
        let record = try HanlinAppleJSONValueTransport.decode(HanlinAppleCloudRecord.self,
            from: HanlinAppleJSONValueTransport.encode(original, valuePaths: []), valuePaths: [])
        #expect(record.createdAt == expected && record.modifiedAt == expected && record.fields == values)
        if let path = ProcessInfo.processInfo.environment["HANLIN_CLOUD_SCHEMA_OUTPUT"] {
            let directory = URL(fileURLWithPath: path, isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: directory.appendingPathComponent("cloud-fractional-date-\(fraction).json"), options: .atomic)
        }
    }

    @Test func originalWholeSecondAndOffsetDateRequestsRemainAccepted() throws {
        for text in ["2026-12-04T00:00:00Z", "2026-12-04T02:00:00+02:00"] {
            let legacy = JSONDecoder(); legacy.dateDecodingStrategy = .iso8601
            let expected = try legacy.decode(Date.self, from: JSONEncoder().encode(text))
            let json = #"{"operation":"modify","collectionID":"notes","mutations":[{"kind":"create","recordName":"legacy","fields":{"date":{"kind":"date","value":"\#(text)"}}}]}"#
            let request = try HanlinAppleCloudRequest.decode(json)
            #expect(request.mutations[0].fields["date"] == .date(expected))
        }
    }

    /// These are real native Codable fixtures and expected transport JSON,
    /// never replacement App types or a claim of live CloudKit account access.
    /// A standards validator and the installed TypeScript compiler consume the
    /// exported fixtures separately; the original Host App gate stays separate.
    @Test func exportNativeFixturesSchemasAndOriginalGeneratedTypeScript() throws {
        var valid = try Self.nativeFixtures()
        let nativeCount = valid.count
        for fixture in valid {
            let operationID = try #require(fixture["operationID"] as? String)
            let payload = try #require(fixture["payload"] as? [String: Any])
            valid.append(Self.fixture(operationID, kind: "transport", payload: Self.envelope(operationID, payload)))
        }
        let exportReceipt = try Self.canonicalObject(HanlinJSONValue.object([
            "collectionID": .string("notes"), "recordName": .string("record-1"), "field": .string("attachment"),
            "byteCount": .integer(12), "committed": .bool(true)
        ]))
        valid.append(Self.fixture("cloudkit.export_asset", kind: "native", payload: exportReceipt))
        var exported = Self.envelope("cloudkit.export_asset", exportReceipt)
        exported["hostOutputs"] = [["nativeReceipt": exportReceipt, "file": Self.file,
                                    "artifactReceipt": ["file": Self.file, "artifact": Self.artifact]]]
        valid.append(Self.fixture("cloudkit.export_asset", kind: "transport", payload: exported))
        var metadataFailure = exported
        metadataFailure["completionStatus"] = "partial"
        metadataFailure["hostOutputs"] = [["nativeReceipt": exportReceipt, "metadataError": "fingerprint unavailable"]]
        valid.append(Self.fixture("cloudkit.export_asset", kind: "transport", payload: metadataFailure))
        let share: [String: Any] = ["collectionID": "notes", "recordName": "record-1",
            "receipts": try Self.jsonArray(Self.items), "cancellationRequested": false, "accountChanged": false]
        valid.append(Self.fixture("cloudkit.prepare_share", kind: "native", payload: share))
        for presentation in ["presented", "notPresented", "presentationFailed"] {
            var shared = Self.envelope("cloudkit.prepare_share", share)
            shared["sharingPresentation"] = presentation
            shared["completionStatus"] = presentation == "presented" ? "completed" : "partial"
            if presentation == "presentationFailed" { shared["presentationError"] = "original presenter unavailable" }
            valid.append(Self.fixture("cloudkit.prepare_share", kind: "transport", payload: shared))
        }
        for request in Self.requests {
            valid.append(Self.fixture("cloudkit." + request.operation.rawValue, kind: "request", payload: try Self.json(request)))
        }
        valid.append(Self.fixture("cloudkit.export_asset", kind: "request", payload: [
            "collectionID": "notes", "recordName": "record-1", "field": "attachment"
        ]))
        var unconfigured = Self.envelope("cloudkit.collections", try Self.json(HanlinAppleCloudResult(operation: .collections)))
        unconfigured["hostConfiguration"] = "notConfigured"; unconfigured["completionStatus"] = "completed"
        valid.append(Self.fixture("cloudkit.collections", kind: "transport", payload: unconfigured))
        valid += try Self.revokedFixtures(exportReceipt: exportReceipt)
        for index in valid.indices where valid[index]["kind"] as? String == "transport" {
            let plain = try #require(valid[index]["payload"] as? [String: Any])
            valid[index]["payload"] = try Self.productionWire(plain)
        }
        let invalid = try Self.invalidFixtures(valid)
        #expect(nativeCount == 24)
        #expect(invalid.count >= 10)
        var schemas: [String: Any] = [:]
        for operationID in Self.operationIDs {
            let installed = try #require(HanlinAppleCapabilityCatalog.descriptor(for: operationID))
            schemas[operationID] = ["native": HanlinAppleCapabilityCatalog.cloudNativeResponseSchema(operationID: operationID),
                "transport": try Self.object(installed.responseSchemaJSON), "request": try installed.requestSchemaObject()]
        }
        if let path = ProcessInfo.processInfo.environment["HANLIN_CLOUD_SCHEMA_OUTPUT"] {
            let directory = URL(fileURLWithPath: path, isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let bytes = try JSONSerialization.data(withJSONObject: ["schemas": schemas, "valid": valid, "invalid": invalid],
                options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            try bytes.write(to: directory.appendingPathComponent("cloud-schema-fixtures.json"), options: .atomic)
            try HanlinAppleCapabilityCatalog.typeScriptDeclarations().write(
                to: directory.appendingPathComponent("HanlinAppleCapabilities.d.ts"), atomically: true, encoding: .utf8)
            try Self.typeScriptFixture(valid).write(to: directory.appendingPathComponent("cloud-schema-acceptance.ts"),
                atomically: true, encoding: .utf8)
        }
    }

    private static var record: HanlinAppleCloudRecord {
        .init(collectionID: "notes", recordName: "record-1", changeTag: "observed-tag",
              createdAt: date, modifiedAt: date, fields: [
                "title": .string("שלום"), "largest": .integer(.max), "smallest": .integer(.min),
                "ratio": .number(0.5), "enabled": .boolean(true), "date": .date(date),
                "fractionalDate": .date(date.addingTimeInterval(0.123456)),
                "fineDate": .date(date.addingTimeInterval(0.000001)),
                "bytes": .bytes(Data([0, 1, 255])), "tags": .strings(["native", "cloud"]), "parent": .reference("record-parent")
              ], assets: ["attachment": .init(byteCount: 12, available: true), "unavailable": .init(byteCount: nil, available: false)])
    }
    private static let date = Date(timeIntervalSince1970: 1_796_342_400)
    private static var items: [HanlinAppleCloudItemResult] {
        [.init(recordName: "record-1", outcome: .fetched, record: record),
         .init(recordName: "saved", outcome: .saved, failure: .init(code: "saved_readback_unavailable")),
         .init(recordName: "deleted", outcome: .deleted),
         .init(recordName: "failed", outcome: .failed, failure: .init(code: "change_tag_conflict")),
         .init(recordName: "unknown", outcome: .unknown, failure: .init(code: "write_outcome_unknown_reconcile"))]
    }
    private static var requests: [HanlinAppleCloudRequest] {
        [.init(operation: .collections), .init(operation: .status, collectionID: "notes"),
         .init(operation: .fetch, collectionID: "notes", recordNames: ["record-1"]),
         .init(operation: .query, collectionID: "notes", filters: [.init(field: "largest", comparison: .equal, value: .integer(.max))]),
         .init(operation: .modify, collectionID: "notes", mutations: [.init(kind: .create, recordName: "new", fields: record.fields)])]
    }
    private static func nativeFixtures() throws -> [[String: Any]] {
        var fixtures: [[String: Any]] = []
        for operation in HanlinAppleCloudOperation.allCases {
            var result = HanlinAppleCloudResult(operation: operation)
            result.collections = [.init(id: "notes", title: "Notes", scopes: [.privateDatabase, .sharedDatabase, .publicDatabase],
                allowsWrites: true, fields: ["title": .string, "largest": .integer, "ratio": .number, "enabled": .boolean,
                    "date": .date, "bytes": .bytes, "tags": .strings, "parent": .reference, "attachment": .asset])]
            result.items = items; result.accountStatus = "available"; result.cursor = "opaque-query-token"
            result.terminalFailure = .init(code: "network_unavailable", retryAfterSeconds: 2.5, mayRetryRead: true)
            result.cancellationRequested = true; result.accountChanged = true
            fixtures.append(fixture("cloudkit." + operation.rawValue, kind: "native", payload: try json(result)))
        }
        var changes = HanlinAppleCloudChangesPage(collectionID: "notes")
        changes.items = items; changes.deletedRecordNames = ["gone"]; changes.changeToken = "opaque-change-token"
        changes.moreComing = true; changes.terminalFailure = .init(code: "change_token_expired"); changes.needsReconciliation = true
        fixtures.append(fixture("cloudkit.changes", kind: "native", payload: try json(changes)))
        let outcomes: [HanlinAppleCloudControlReceipt.Outcome] = [.observedPresent, .observedAbsent, .saved, .deleted, .failed, .unknown]
        for operationID in ["cloudkit.ensure_zone", "cloudkit.ensure_subscription", "cloudkit.remove_subscription"] {
            for outcome in outcomes {
                let control = HanlinAppleCloudControlReceipt(operationID: operationID, identifier: "approved-zone-or-subscription",
                    outcome: outcome, failure: outcome == .unknown ? .init(code: "control_outcome_unknown_reconcile") : nil,
                    cancellationRequested: outcome == .unknown, accountChanged: outcome == .saved)
                fixtures.append(fixture(operationID, kind: "native", payload: try json(control)))
            }
        }
        return fixtures
    }
    private static func envelope(_ operationID: String, _ native: [String: Any]) -> [String: Any] {
        ["operationID": operationID, "nativeResult": native, "completionStatus": "partial", "hostConfiguration": "configured",
         "hostOutputs": [[String: Any]](), "payloadWithheldAfterRevocation": false, "automaticRetryAllowed": false]
    }
    private static func fixture(_ operationID: String, kind: String, payload: [String: Any]) -> [String: Any] {
        ["operationID": operationID, "kind": kind, "payload": payload]
    }
    private static func invalidFixtures(_ valid: [[String: Any]]) throws -> [[String: Any]] {
        func source(_ operationID: String, _ kind: String) throws -> [String: Any] {
            try #require(valid.first { $0["operationID"] as? String == operationID && $0["kind"] as? String == kind }?["payload"] as? [String: Any])
        }
        var invalid: [[String: Any]] = []
        var query = try source("cloudkit.query", "native")
        var rows = try #require(query["items"] as? [[String: Any]])
        var record = try #require(rows[0]["record"] as? [String: Any])
        var fields = try #require(record["fields"] as? [String: Any])
        for bad in [9_007_199_254_740_993 as Any, "-0" as Any] {
            fields["largest"] = ["kind": "integer", "value": bad]; record["fields"] = fields; rows[0]["record"] = record
            query["items"] = rows; invalid.append(fixture("cloudkit.query", kind: "native", payload: query))
        }
        query = try source("cloudkit.query", "native"); query.removeValue(forKey: "items")
        invalid.append(fixture("cloudkit.query", kind: "native", payload: query))
        query = try source("cloudkit.query", "native"); query["operation"] = "modify"
        invalid.append(fixture("cloudkit.query", kind: "native", payload: query))
        query = try source("cloudkit.query", "native"); query["items"] = [["recordName": "x", "outcome": "completed"]]
        invalid.append(fixture("cloudkit.query", kind: "native", payload: query))
        var control = try source("cloudkit.ensure_zone", "native"); control["operationID"] = "cloudkit.remove_subscription"
        invalid.append(fixture("cloudkit.ensure_zone", kind: "native", payload: control))
        var exported = try source("cloudkit.export_asset", "native"); exported["fileURL"] = "file:///private/not-a-transport-field"
        invalid.append(fixture("cloudkit.export_asset", kind: "native", payload: exported))
        var shared = try source("cloudkit.prepare_share", "native"); shared["context"] = ["container": "not-serialized"]
        invalid.append(fixture("cloudkit.prepare_share", kind: "native", payload: shared))
        var host = try source("cloudkit.query", "transport"); host.removeValue(forKey: "payloadWithheldAfterRevocation")
        invalid.append(fixture("cloudkit.query", kind: "transport", payload: host))
        host = try source("cloudkit.query", "transport"); host["automaticRetryAllowed"] = true
        invalid.append(fixture("cloudkit.query", kind: "transport", payload: host))
        var request = try source("cloudkit.export_asset", "request"); request["outputResourceID"] = "model-cannot-choose-this"
        invalid.append(fixture("cloudkit.export_asset", kind: "request", payload: request))
        let revoked = try #require(valid.first {
            $0["operationID"] as? String == "cloudkit.modify" && $0["kind"] as? String == "transport" &&
            ($0["payload"] as? [String: Any])?["payloadWithheldAfterRevocation"] as? Bool == true
        }?["payload"] as? [String: Any])
        var leaked = revoked
        var leakedResult = try #require(leaked["nativeResult"] as? [String: Any])
        leakedResult["collections"] = [["id": "read-payload-must-be-withheld"]]
        leaked["nativeResult"] = leakedResult
        invalid.append(fixture("cloudkit.modify", kind: "transport", payload: leaked))
        return invalid
    }

    private static func revokedFixtures(exportReceipt: [String: Any]) throws -> [[String: Any]] {
        let effects: [[String: Any]] = [
            ["recordName": "saved", "outcome": "saved"],
            ["recordName": "unknown", "outcome": "unknown", "failure": ["code": "write_outcome_unknown_reconcile", "mayRetryRead": false]],
            ["recordName": "failed", "outcome": "failed"]
        ]
        var receipts: [(String, [String: Any])] = [
            ("cloudkit.modify", ["operation": "modify", "items": effects, "cancellationRequested": true,
                                 "accountChanged": false, "synchronizationOwner": "host"]),
            ("cloudkit.export_asset", exportReceipt),
            ("cloudkit.prepare_share", ["collectionID": "notes", "recordName": "record-1", "receipts": effects,
                                       "cancellationRequested": true, "accountChanged": false])
        ]
        for operationID in ["cloudkit.ensure_zone", "cloudkit.ensure_subscription", "cloudkit.remove_subscription"] {
            receipts.append((operationID, try json(HanlinAppleCloudControlReceipt(operationID: operationID,
                identifier: "approved-zone-or-subscription", outcome: .unknown, failure: nil,
                cancellationRequested: true, accountChanged: false))))
        }
        return receipts.map { operationID, native in
            var response = envelope(operationID, native)
            response["payloadWithheldAfterRevocation"] = true
            return fixture(operationID, kind: "transport", payload: response)
        }
    }

    /// Construct storage bytes using the real existing value codec, then invoke
    /// the exact formatter used by the production Host. No substitute App DTO is
    /// defined. Actual App DTO/caller coverage remains in its original test target.
    private static func productionWire(_ plain: [String: Any]) throws -> [String: Any] {
        func storedValue(_ value: Any) throws -> [String: Any] {
            let data = try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .fragmentsAllowed])
            return try json(HanlinJSONValue.decodeCanonicalJSON(data, limits: .unbounded))
        }
        var stored = plain
        stored["nativeResult"] = try storedValue(try #require(plain["nativeResult"]))
        let outputs = try #require(plain["hostOutputs"] as? [[String: Any]])
        stored["hostOutputs"] = try outputs.map { output in
            var value = output
            value["nativeReceipt"] = try storedValue(try #require(output["nativeReceipt"]))
            return value
        }
        let bytes = try JSONSerialization.data(withJSONObject: stored, options: [.sortedKeys])
        let wire = try HanlinAppleJSONValueTransport.canonicalData(fromCodableJSON: bytes,
            valuePaths: HanlinAppleCapabilityCatalog.cloudTransportValuePaths)
        return try #require(JSONSerialization.jsonObject(with: wire) as? [String: Any])
    }

    private static func canonicalObject(_ value: HanlinJSONValue) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: value.canonicalJSONData(limits: .unbounded)) as? [String: Any])
    }
    private static func requireResolvedReferences(_ schema: [String: Any]) throws {
        let definitions = schema["$defs"] as? [String: Any] ?? [:]
        func visit(_ value: Any, root: Bool = false) throws {
            if let object = value as? [String: Any] {
                if !root { #expect(object["$defs"] == nil) }
                if let reference = object["$ref"] as? String {
                    #expect(reference.hasPrefix("#/$defs/"))
                    #expect(definitions[String(reference.dropFirst("#/$defs/".count))] != nil)
                }
                for child in object.values { try visit(child) }
            } else if let array = value as? [Any] { for child in array { try visit(child) } }
        }
        try visit(schema, root: true)
    }
    private static func object(_ text: String) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
    }
    private static func data<T: Encodable>(_ value: T) throws -> Data {
        try HanlinAppleJSONValueTransport.encodedDTOData(value)
    }
    private static func json<T: Encodable>(_ value: T) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: data(value)) as? [String: Any])
    }
    private static func jsonArray<T: Encodable>(_ value: T) throws -> [[String: Any]] {
        try #require(JSONSerialization.jsonObject(with: data(value)) as? [[String: Any]])
    }
    private static var owner: [String: Any] {
        ["app": "hanlin", "account": "account", "workspace": "workspace", "space": "מרחב",
         "conversationID": "00000000-0000-4000-8000-000000000001", "isTemporary": false]
    }
    private static var file: [String: Any] {
        ["virtualPath": "AppleOutputs/output/cloud-asset", "area": "documents", "scope": "agent", "agentWorkspace": owner,
         "fileName": "cloud-asset", "mimeType": "application/octet-stream", "byteCount": 12, "sha256": String(repeating: "a", count: 64)]
    }
    private static var artifact: [String: Any] {
        ["id": "00000000-0000-4000-8000-000000000002", "version": 1, "metadataRevision": 1,
         "referenceID": "ref_00000000000000000000000000000002", "owner": owner, "title": "cloud-asset",
         "mimeType": "application/octet-stream", "byteCount": 12, "sha256": String(repeating: "a", count: 64),
         "createdAt": "2026-12-04T00:00:00Z", "updatedAt": "2026-12-04T00:00:00Z",
         "source": ["kind": "hostFile", "file": file], "provenance": [String: Any](),
         "dependencies": [[String: Any]](), "retention": ["kind": "durable"]]
    }
    private static func typeScriptFixture(_ fixtures: [[String: Any]]) throws -> String {
        var lines = ["import type { HanlinAppleResult, HanlinAppleParameters, HanlinAppleCloudValue, HanlinAppleCloudItemResult, HanlinAppleCloudAssetExportReceipt, HanlinAppleCloudShareReceipt, HanlinScreenCaptureFrame, HanlinScreenCaptureRecording } from './HanlinAppleCapabilities';"]
        for (index, fixture) in fixtures.enumerated() {
            let kind = try #require(fixture["kind"] as? String)
            guard kind == "transport" || kind == "request" else { continue }
            let id = try #require(fixture["operationID"] as? String)
            let data = try JSONSerialization.data(withJSONObject: try #require(fixture["payload"]), options: [.sortedKeys])
            let type = kind == "transport" ? "HanlinAppleResult" : "HanlinAppleParameters"
            lines.append("const fixture\(index) = \(String(decoding: data, as: UTF8.self)) satisfies \(type)<'\(id)'>;")
        }
        for (index, operation) in ["capture_frame", "stop", "stop_recording", "export_clip", "cancel"].enumerated() {
            let receipt = operation == "capture_frame" ? "HanlinScreenCaptureFrame" : "HanlinScreenCaptureRecording"
            lines += [
                "declare const screen\(index): HanlinAppleResult<'screen_capture.\(operation)'>;",
                "const screenReceipt\(index): \(receipt) | undefined = screen\(index).hostOutputs?.[0]?.nativeReceipt;",
                "const screenHash\(index): string | undefined = screen\(index).hostOutputs?.[0]?.file?.sha256;",
                "const screenRetry\(index): false | undefined = screen\(index).hostOutputs?.[0]?.automaticRetryAllowed;"
            ]
        }
        lines += [
            "declare const query: HanlinAppleResult<'cloudkit.query'>;",
            "const item: HanlinAppleCloudItemResult | undefined = query.nativeResult.items[0];",
            "if (item?.record) { const value = item.record.fields['largest']; if (value?.kind === 'integer') { const exactDecimal: string = value.value; } }",
            "// @ts-expect-error Cloud Int64 transport is a decimal string",
            "const numericInteger: HanlinAppleCloudValue = {kind:'integer',value:9007199254740993};",
            "// @ts-expect-error A native DTO is not the installed Host result envelope",
            "const unwrapped: HanlinAppleResult<'cloudkit.query'> = query.nativeResult;",
            "// @ts-expect-error Per-item outcomes retain native acknowledgement semantics",
            "const inventedOutcome: HanlinAppleCloudItemResult = {recordName:'x',outcome:'completed'};",
            "// @ts-expect-error Original scoped export never serializes a physical URL",
            "const rawURL = {collectionID:'notes',recordName:'x',field:'asset',byteCount:12,committed:true,fileURL:'file:///private/x'} satisfies HanlinAppleCloudAssetExportReceipt;",
            "// @ts-expect-error CKShare and CKContainer never enter JSON",
            "const nativeShare = {collectionID:'notes',recordName:'x',receipts:[],cancellationRequested:false,accountChanged:false,context:{}} satisfies HanlinAppleCloudShareReceipt;",
            "// @ts-expect-error A model cannot select the original Host export destination",
            "const outputGrant = {collectionID:'notes',recordName:'x',field:'asset',outputResourceID:'forged'} satisfies HanlinAppleParameters<'cloudkit.export_asset'>;",
            "// @ts-expect-error Field discriminator must match its payload type",
            "const wrongStrings: HanlinAppleCloudValue = {kind:'strings',value:[42]};",
            "declare const modified: HanlinAppleResult<'cloudkit.modify'>;",
            "if (modified.payloadWithheldAfterRevocation) {",
            "  // @ts-expect-error A revoked effect receipt cannot expose native record payloads",
            "  const privateRecord = modified.nativeResult.items[0]?.record;",
            "}",
            "// @ts-expect-error Native capture receipts cannot authorize an automatic retry",
            "const retryCapture: true = screen0.hostOutputs![0]!.automaticRetryAllowed;",
            "export {};", ""
        ]
        return lines.joined(separator: "\n")
    }
}
