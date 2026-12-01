import Foundation
import SwiftUI
import UniformTypeIdentifiers
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinScriptDeviceServices
import HanlinLocalization

enum ApplePlaygroundText {
    static func value(_ key: String) -> String {
        String(localized: String.LocalizationValue(key), table: "ApplePlayground", bundle: HanlinLocalization.bundle)
    }
    static func localized(_ values: [String: String], locale: Locale = .current) -> String {
        values[locale.language.languageCode?.identifier ?? "en"] ?? values["en"] ?? values.values.first ?? ""
    }
}

enum ApplePlaygroundConsumer: String, CaseIterable, Identifiable {
    case native, typeScript, node, python, javaScriptCore, swift, expo, nativeScript
    var id: String { rawValue }
    var title: String {
        switch self {
        case .native: ApplePlaygroundText.value("playground.nativeAPI")
        case .typeScript: "TypeScript"
        case .node: "Node.js"
        case .python: "Python"
        case .javaScriptCore: "JavaScriptCore"
        case .swift: "Swift MiniApp"
        case .expo: "Expo MiniApp"
        case .nativeScript: "NativeScript MiniApp"
        }
    }
    var runtime: RuntimeKind? {
        switch self {
        case .typeScript: .typeScript
        case .node: .node
        case .python: .localPython
        case .javaScriptCore: .javaScriptCore
        default: nil
        }
    }
    var catalogKey: String {
        switch self {
        case .native: "agent"
        case .typeScript: "typescript"
        case .node: "node"
        case .python: "python"
        case .javaScriptCore: "jsc"
        case .swift: "swift"
        case .expo: "expo"
        case .nativeScript: "nativescript"
        }
    }
    var fileName: String {
        switch self {
        case .native: "parameters.json"
        case .typeScript: "main.ts"
        case .expo: "example-expo.ts"
        case .nativeScript: "example-nativescript.ts"
        case .node: "main-node.js"
        case .javaScriptCore: "main-jsc.js"
        case .python: "main.py"
        case .swift: "main.swift"
        }
    }
}

struct ApplePlaygroundScope: Sendable {
    let profileID: UUID?
    let profileName: String?
    let profileRevision: Int?
    let freeAPI: Bool
    let operationIDs: Set<String>?
    let appSessionID: HanlinAppSessionID

    init(profile: HanlinAgentProfile? = nil) throws {
        profileID = profile?.id
        profileName = profile?.name
        profileRevision = profile?.revision
        freeAPI = profile?.freeAPIAccess ?? true
        operationIDs = profile?.appleOperationIDs.map(Set.init)
        appSessionID = try HanlinAppSessionID(validating: UUID().uuidString.lowercased())
    }

    func context(workspaceIdentifier: String, userGesture: Bool) throws -> HanlinHostCallContext {
        HanlinHostCallContext(
            subject: .provider(try HanlinProviderInstanceID(validating: "hanlin-developer-playground")),
            origin: .nativeModule, appID: nil, installedPackageID: nil,
            appSessionID: appSessionID,
            runtimeSessionID: try HanlinRuntimeSessionID(validating: UUID().uuidString.lowercased()),
            effectiveCapabilities: ["all"], storageScope: .system,
            runtimeWorkspaceIdentifier: workspaceIdentifier,
            userGesturePresent: userGesture, canPresentUI: userGesture,
            allowsAppleAPI: freeAPI, allowsAppleFreeCode: freeAPI,
            appleOperationIDs: operationIDs
        )
    }
}

enum ApplePlaygroundSource {
    static func json<T: Encodable>(_ value: T) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }

    static func parameters(_ source: String) throws -> HanlinJSONValue {
        let value = try HanlinJSONValue.decodeCanonicalJSON(Data(source.utf8), limits: .unbounded)
        guard case .object = value else {
            throw RuntimeCoreError.invalidRequest(ApplePlaygroundText.value("playground.parametersObject"))
        }
        return value
    }

    static func defaultParameters(for descriptor: HanlinAppleCapabilityDescriptor) throws -> String {
        let schema = try JSONSerialization.jsonObject(with: Data(descriptor.requestSchemaJSON.utf8)) as? [String: Any]
        let properties = schema?["properties"] as? [String: [String: Any]] ?? [:]
        let defaults = properties.reduce(into: [String: Any]()) { result, field in
            if let value = field.value["const"] ?? field.value["default"] { result[field.key] = value }
        }
        return String(decoding: try JSONSerialization.data(withJSONObject: defaults,
            options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]), as: UTF8.self)
    }

    static func snippet(for descriptor: HanlinAppleCapabilityDescriptor,
                        consumer: ApplePlaygroundConsumer, parameters: String) throws -> String {
        let value = try self.parameters(parameters)
        let json = try self.json(value)
        let operation = try self.json(descriptor.operationID)
        let revision = descriptor.schemaRevision
        switch consumer {
        case .native: return json
        case .node, .typeScript:
            return """
            import { apple } from 'hanlin:runtime';

            const result = await apple.invoke(\(operation), \(json), { schemaRevision: \(revision) });
            console.log(JSON.stringify(result, null, 2));
            export default result;
            """
        case .javaScriptCore:
            return """
            const result = apple.invoke(\(operation), \(json), \(revision));
            console.log(JSON.stringify(result, null, 2));
            result;
            """
        case .python:
            // Embed JSON as a quoted string, then decode it. JSON true/null are
            // not Python literals, and arbitrary parameter text is never code.
            return """
            import json
            from hanlin import apple

            parameters = json.loads(\(try self.json(json)))
            result = apple.invoke(\(operation), parameters, schema_revision=\(revision))
            print(json.dumps(result, ensure_ascii=False, indent=2))
            """
        case .expo:
            return """
            import { hostServices } from '@hanlin/expo-ui';

            export async function runAppleExample() {
              const result = await hostServices.apple.invoke(\(operation), \(json), { schemaRevision: \(revision) });
              console.log(result);
              return result;
            }
            """
        case .nativeScript:
            return """
            import { createHostServices } from '@hanlin/host-services';

            export async function runAppleExample() {
              const hostServices = createHostServices();
              const result = await hostServices.apple.invoke(\(operation), \(json), { schemaRevision: \(revision) });
              console.log(result);
              return result;
            }
            """
        case .swift:
            if let example = descriptor.examples.first(where: { $0.consumer == "swift" && $0.language == "swift" }) {
                return example.code
            }
            // Use the exact signature supplied by the native catalog. A missing
            // example is documentation, not a fabricated callable Swift stub.
            return "// \(descriptor.swiftSymbol)\n// \(descriptor.sourcePath)"
        }
    }
}

struct ApplePlaygroundDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.plainText, .json, .sourceCode]
    var text: String
    init(text: String) { self.text = text }
    init(configuration: ReadConfiguration) throws {
        text = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self)
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}
