import CoreFoundation
import Foundation

/// A filter over native API documentation. Searching never requests permission.
public struct HanlinAppleCapabilityQuery: Codable, Sendable {
    public var text: String?
    public var family: String?
    public var framework: String?
    public var consumer: String?
    public var implementedOnly: Bool

    public init(text: String? = nil, family: String? = nil, framework: String? = nil,
                consumer: String? = nil, implementedOnly: Bool = true) {
        self.text = text; self.family = family; self.framework = framework
        self.consumer = consumer; self.implementedOnly = implementedOnly
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        text = try values.decodeIfPresent(String.self, forKey: .text)
        family = try values.decodeIfPresent(String.self, forKey: .family)
        framework = try values.decodeIfPresent(String.self, forKey: .framework)
        consumer = try values.decodeIfPresent(String.self, forKey: .consumer)
        implementedOnly = try values.decodeIfPresent(Bool.self, forKey: .implementedOnly) ?? true
    }
}

public struct HanlinAppleCapabilityExample: Codable, Hashable, Sendable {
    public var consumer: String
    public var language: String
    public var code: String
    public var verification: String
}

public struct HanlinAppleCapabilityDescriptor: Codable, Sendable {
    public var operationID: String
    public var schemaRevision: Int
    public var family: String
    public var frameworks: [String]
    public var title: [String: String]
    public var summary: [String: String]
    public var keywords: [String]
    public var requestSchemaJSON: String
    public var responseSchemaJSON: String
    public var swiftSymbol: String
    public var sourcePath: String
    public var documentationURLs: [String]
    public var minimumIOSVersion: String
    public var requiredEntitlements: [String]
    public var usageDescriptions: [String]
    public var allowedContexts: [String]
    public var requiresForeground: Bool
    public var mayRequestSystemPermission: Bool
    public var sideEffect: String
    public var implementationStatus: String
    public var exposure: [String: String]
    public var runtimeAvailability: String
    public var runtimeObservation: HanlinAppleCapabilityRuntimeObservation? = nil
    public var verification: [String: String]
    public var toolIDs: [String]
    public var presentation: [String: String]
    public var limitations: [String]
    public var errorSemantics: [String]
    public var examples: [HanlinAppleCapabilityExample]
}

extension HanlinAppleCapabilityDescriptor {
    /// Rebuild the native tool dictionary without routing decimal schema defaults
    /// through binary64. Darwin JSONSerialization otherwise expands 0.1 and 0.85
    /// on the next write, changing the exact schema presented to the provider.
    public func requestSchemaObject() throws -> [String: Any] {
        try JSONDecoder().decode([String: SchemaValue].self, from: Data(requestSchemaJSON.utf8))
            .mapValues(\.value)
    }

    // Only used for the built-in capability catalog. External schemas keep their
    // original wire bytes and the host checks provider equivalence for every tool.
    fileprivate struct SchemaValue: Codable {
        let value: Any

        init(_ value: Any) {
            self.value = value
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            if value is NSNull {
                try container.encodeNil()
            } else if let text = value as? String {
                try container.encode(text)
            } else if let number = value as? NSNumber {
                // NSNumber's conditional Bool cast also accepts numeric 0 and 1.
                // Inspect the original bridge identity before encoding a number.
                if CFGetTypeID(number) == CFBooleanGetTypeID() {
                    try container.encode(number.boolValue)
                } else if let decimal = number as? NSDecimalNumber {
                    guard !decimal.decimalValue.isNaN else {
                        throw EncodingError.invalidValue(value, .init(
                            codingPath: encoder.codingPath,
                            debugDescription: "A capability schema number must be finite"))
                    }
                    try container.encode(decimal.decimalValue)
                } else {
                    switch String(cString: number.objCType) {
                    case "c", "s", "i", "l", "q":
                        try container.encode(number.int64Value)
                    case "C", "S", "I", "L", "Q":
                        try container.encode(number.uint64Value)
                    case "f":
                        try container.encode(number.floatValue)
                    case "d":
                        try container.encode(number.doubleValue)
                    default:
                        throw EncodingError.invalidValue(value, .init(
                            codingPath: encoder.codingPath,
                            debugDescription: "Unsupported capability schema number"))
                    }
                }
            } else if let array = value as? [Any] {
                try container.encode(array.map(Self.init))
            } else if let object = value as? [String: Any] {
                try container.encode(object.mapValues(Self.init))
            } else {
                throw EncodingError.invalidValue(value, .init(
                    codingPath: encoder.codingPath,
                    debugDescription: "A capability schema field must be a JSON value"))
            }
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if container.decodeNil() {
                value = NSNull()
            } else if let flag = try? container.decode(Bool.self) {
                value = flag
            } else if let text = try? container.decode(String.self) {
                value = text
            } else if let integer = try? container.decode(Int64.self) {
                value = integer
            } else if let decimal = try? container.decode(Decimal.self) {
                value = NSDecimalNumber(decimal: decimal)
            } else if var array = try? decoder.unkeyedContainer() {
                var values: [Any] = []
                while !array.isAtEnd {
                    values.append(try array.decode(Self.self).value)
                }
                value = values
            } else {
                value = try container.decode([String: Self].self).mapValues(\.value)
            }
        }
    }
}

/// Metadata from native operation contracts. This does not register or execute
/// handlers and never replaces the model's existing NativeToolCatalog.
public enum HanlinAppleCapabilityCatalog {
    public static let schemaRevision = 1

    public static let operations: [HanlinAppleCapabilityDescriptor] =
        (calendarOperations + notificationOperations + contactOperations + mapOperations + locationOperations + weatherOperations + alarmOperations + visionOperations + pdfOperations + naturalLanguageOperations + photosOperations + speechOperations + translationOperations + soundAnalysisOperations + mediaOperations + motionOperations + healthOperations + musicOperations + shazamOperations + imageDescriptors + musicUnderstandingOperations + mediaIntelligenceOperations + (cloudOperations + cloudHostOperations).map(cloudTransportDescriptor) + screenCaptureDescriptors.map(screenCaptureTransportDescriptor) + tabularOperations + dataDetectionOperations + messageComposeDescriptors + speechSynthesisOperations.map(speechSynthesisHostDescriptor) + visionTrackingDescriptors + visionKitDescriptors + [systemInformation]).sorted { $0.operationID < $1.operationID }

    public static func descriptor(for operationID: String) -> HanlinAppleCapabilityDescriptor? {
        operations.first { $0.operationID == operationID }
    }

    public static func search(_ query: HanlinAppleCapabilityQuery = .init()) -> [HanlinAppleCapabilityDescriptor] {
        operations.filter { entry in
            if query.implementedOnly && entry.implementationStatus != "implemented" { return false }
            if let family = query.family, entry.family.caseInsensitiveCompare(family) != .orderedSame { return false }
            if let framework = query.framework,
               !entry.frameworks.contains(where: { $0.caseInsensitiveCompare(framework) == .orderedSame }) { return false }
            if let consumer = query.consumer, entry.exposure[consumer] != "exposed" { return false }
            if let text = query.text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
                let haystack = ([entry.operationID, entry.family, entry.swiftSymbol] + entry.frameworks +
                                Array(entry.title.values) + Array(entry.summary.values) + entry.keywords).joined(separator: " ")
                return haystack.range(of: text, options: [.caseInsensitive, .diacriticInsensitive]) != nil
            }
            return true
        }
    }

    public static func json(prettyPrinted: Bool = true) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = prettyPrinted ? [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes] : [.sortedKeys]
        return try encoder.encode(operations)
    }

    public static func markdown() -> String {
        let tick = String(UnicodeScalar(96))
        let fence = String(repeating: tick, count: 3)
        var lines = ["# Hanlin Apple API", "", "Schema revision: \(schemaRevision)", "",
                     "Generated from native contracts. Source implementation, consumer exposure, live availability and verification are separate facts.", ""]
        for entry in operations {
            lines += ["## \(entry.operationID)", "", entry.summary["en"] ?? "", "",
                      "- Native symbol: \(tick)\(entry.swiftSymbol)\(tick)",
                      "- Source: \(tick)\(entry.sourcePath)\(tick)",
                      "- Implementation: \(entry.implementationStatus); live availability: \(entry.runtimeAvailability)",
                      "- Apple documentation: " + entry.documentationURLs.joined(separator: ", "),
                      "", "### Request", "", fence + "json", entry.requestSchemaJSON, fence,
                      "", "### Response", "", fence + "json", entry.responseSchemaJSON, fence, ""]
            for example in entry.examples {
                lines += ["### \(example.consumer) (\(example.verification))", "", fence + example.language, example.code, fence, ""]
            }
            lines += entry.limitations.map { "- " + $0 }
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }

    /// Author built-in schemas from their original Swift numeric types. The
    /// existing decimal-preserving decoder then retains that authored JSON value
    /// through dictionary publication and the catalog's stable text formatting.
    /// External schema bytes and the host's strict projection check are untouched.
    static func schemaData(_ object: [String: Any]) throws -> Data {
        typealias Value = HanlinAppleCapabilityDescriptor.SchemaValue
        let authored = try JSONEncoder().encode(object.mapValues(Value.init))
        let exact = try JSONDecoder().decode([String: Value].self, from: authored)
            .mapValues(\.value)
        return try JSONSerialization.data(withJSONObject: exact, options: [.sortedKeys, .prettyPrinted])
    }

    static func jsonSchema(_ object: [String: Any]) -> String {
        do {
            let bytes = try schemaData(object)
            guard let value = String(data: bytes, encoding: .utf8) else {
                preconditionFailure("Apple capability schema must be UTF-8")
            }
            return value
        } catch { preconditionFailure("Invalid Apple capability schema: \(error)") }
    }

    static func descriptor(
        operationID: String, family: String, framework: String, english: String, hebrew: String,
        request: [String: Any], response: [String: Any], swiftSymbol: String, sourceFile: String,
        sideEffect: String = "read", usageDescriptions: [String] = [],
        requiresPermission: Bool = false, toolIDs: [String] = [], limitations: [String] = [],
        examples: [HanlinAppleCapabilityExample] = []
    ) -> HanlinAppleCapabilityDescriptor {
        .init(
            operationID: operationID, schemaRevision: schemaRevision, family: family, frameworks: [framework],
            title: ["en": english, "he": hebrew], summary: ["en": english, "he": hebrew],
            keywords: [family, framework, operationID],
            requestSchemaJSON: jsonSchema(request), responseSchemaJSON: jsonSchema(response),
            swiftSymbol: swiftSymbol,
            sourcePath: "Packages/HanlinPlatform/Sources/HanlinScriptDeviceServices/" + sourceFile,
            documentationURLs: ["https://developer.apple.com/documentation/" + framework.lowercased()],
            minimumIOSVersion: "27.0", requiredEntitlements: [], usageDescriptions: usageDescriptions,
            allowedContexts: ["mainApplication", "appIntent"], requiresForeground: false,
            mayRequestSystemPermission: requiresPermission, sideEffect: sideEffect,
            implementationStatus: "implemented",
            exposure: ["swift": "exposed", "sdk": "exposed", "agent": "notExposed",
                       "agentFreeCode": "notExposed", "expo": "notExposed", "nativescript": "notExposed",
                       "builtinTool": toolIDs.isEmpty ? "notExposed" : "exposed"],
            runtimeAvailability: "unknown",
            verification: ["source": "reviewed", "build": "NOT_RUN", "simulator": "NOT_RUN",
                           "device": "NOT_RUN", "E2E": "NOT_RUN"],
            toolIDs: toolIDs, presentation: [:], limitations: limitations,
            errorSemantics: ["Unknown operation or invalid payload is rejected before execution.",
                             "OS authorization and availability are evaluated by the native service.",
                             "Cancellation before commit does not imply a write occurred; a committed write must not be retried blindly."],
            examples: examples
        )
    }

    static func object(_ properties: [String: Any] = [:], required: [String] = []) -> [String: Any] {
        ["type": "object", "properties": properties, "required": required, "additionalProperties": false]
    }

    static let string: [String: String] = ["type": "string"]
    static let boolean: [String: String] = ["type": "boolean"]
    static let integer: [String: String] = ["type": "integer"]
    static let number: [String: String] = ["type": "number"]
}
