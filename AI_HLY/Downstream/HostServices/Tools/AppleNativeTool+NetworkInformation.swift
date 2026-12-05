import Foundation
import HanlinLocalization
import HanlinPlatformContracts
import HanlinScriptDeviceServices

extension AppleNativeTool {
    /// The existing tool keeps its empty legacy system-information invocation.
    /// Each additional operation uses its original native request contract.
    static func systemToolSchema() -> [String: Any] {
        let nativeParameters = (try? HanlinAppleCapabilityCatalog.networkInformation.requestSchemaObject())
            ?? NativeToolSchema.object(properties: [:])
        let hapticsParameters = HanlinAppleCapabilityCatalog.hapticsDescriptors.map {
            (try? $0.requestSchemaObject()) ?? NativeToolSchema.object(properties: [:])
        }
        return NativeToolSchema.object(properties: [
            "operationID": NativeToolSchema.string(
                description: "Optional native operation. Omit for the original system.information request. Haptic playback is explicit, finite and foreground only.",
                enumValues: ["system.information", "system.network_information"] + hapticsOperationIDs),
            "parameters": ["anyOf": [nativeParameters] + hapticsParameters]
        ])
    }

    static func systemToolInvocation(_ argumentsJSON: String) throws
        -> (operationID: String, parametersJSON: String) {
        // The fixed system tool is known before any Data/JSON allocation.
        let nativeLimit = max(HanlinAppleNetworkInformationRequest.maximumWireBytes,
                              HanlinAppleHapticsBudget.standard.maximumRequestBytes)
        guard argumentsJSON.utf8.count <= nativeLimit + 4_096 else {
            throw HanlinHostServiceError.invalidRequest("The system request exceeds its native wire allowance.")
        }
        guard case let .object(arguments) = try HanlinJSONValue.decodeCanonicalJSON(
            Data(argumentsJSON.utf8), limits: .unbounded),
              Set(arguments.keys).isSubset(of: ["operationID", "parameters"]),
              case let .object(parameters) = arguments["parameters"] ?? .object([:]) else {
            throw HanlinHostServiceError.invalidRequest("Provide only an optional system operationID and parameters object.")
        }
        let operationID: String
        if let selected = arguments["operationID"] {
            guard case let .string(value) = selected,
                  (["system.information", "system.network_information"] + hapticsOperationIDs).contains(value) else {
                throw HanlinHostServiceError.invalidRequest("Select an implemented native system operation.")
            }
            operationID = value
        } else {
            operationID = "system.information"
        }
        let parametersJSON = String(decoding:
            try HanlinJSONValue.object(parameters).canonicalJSONData(limits: .unbounded), as: UTF8.self)
        if operationID == "system.information" {
            guard parameters.isEmpty else {
                throw HanlinHostServiceError.invalidRequest("system.information takes no parameters.")
            }
        } else if operationID == "system.network_information" {
            // The original strict request owns timeout, unknown-key and wire validation.
            // No operation, endpoint, interface or authority is injected into it.
            _ = try HanlinAppleNetworkInformationRequest.decode(parametersJSON)
        } else if operationID == "system.haptics_capabilities" {
            try HanlinAppleHapticPatternRequest.validateCapabilitiesJSON(parametersJSON)
        } else {
            _ = try HanlinAppleHapticPatternRequest.decode(parametersJSON)
        }
        return (operationID, parametersJSON)
    }

    /// Projection only. The response comes from the original authorized Host call.
    /// Available interfaces and used interface types retain their distinct meanings.
    static func networkInformationResultBlocks(json: String) throws -> [NativeUIBlock] {
        let result = try HanlinAppleJSONValueTransport.decodedDTOData(
            HanlinAppleNetworkInformation.self, from: Data(json.utf8))
        var values: [NativeUIKeyValue] = [
            .init(key: RuntimeL10n.appleNative("networkNative.observedAt"),
                  value: try JSONDecoder().decode(String.self,
                    from: HanlinAppleJSONValueTransport.encodedDTOData(result.observedAt))),
            networkInformationBoolean("networkNative.expensive", result.isExpensive),
            networkInformationBoolean("networkNative.constrained", result.isConstrained),
            networkInformationBoolean("networkNative.supportsIPv4", result.supportsIPv4),
            networkInformationBoolean("networkNative.supportsIPv6", result.supportsIPv6),
            networkInformationBoolean("networkNative.supportsDNS", result.supportsDNS)
        ]
        if result.status == .unsatisfied, let reason = result.unsatisfiedReason {
            values.append(.init(key: RuntimeL10n.appleNative("networkNative.unsatisfiedReason"),
                value: RuntimeL10n.appleNative("networkNative.reason." + reason.rawValue)))
        }
        if let ultraConstrained = result.isUltraConstrained {
            values.append(networkInformationBoolean("networkNative.ultraConstrained", ultraConstrained))
        }
        if let quality = result.linkQuality {
            values.append(.init(key: RuntimeL10n.appleNative("networkNative.linkQuality"),
                value: RuntimeL10n.appleNative("networkNative.quality." + quality.rawValue)))
        }
        let available = NativeUIBlock(type: .card,
            title: RuntimeL10n.appleNative("networkNative.availableInterfaces"),
            body: result.availableInterfaces.isEmpty ? RuntimeL10n.appleNative("networkNative.noAvailableInterfaces") : nil,
            items: result.availableInterfaces.enumerated().map { offset, item in
                // Occurrence identity is display-only; native name/index/type stay intact.
                NativeUIListItem(id: "network.available.\(offset)", title: item.name,
                    subtitle: RuntimeL10n.appleNative("networkNative.interface." + item.type.rawValue),
                    body: RuntimeL10n.appleNative("networkNative.interfaceIndex") + ": " + String(item.index))
            }, compactItemLimit: 4, allowsExpansion: true)
        let used = NativeUIBlock(type: .card,
            title: RuntimeL10n.appleNative("networkNative.usedInterfaceTypes"),
            body: result.usedInterfaceTypes.isEmpty ? RuntimeL10n.appleNative("networkNative.noUsedInterfaceTypes") : nil,
            items: result.usedInterfaceTypes.enumerated().map { offset, type in
                NativeUIListItem(id: "network.used.\(offset)",
                    title: RuntimeL10n.appleNative("networkNative.interface." + type.rawValue))
            }, compactItemLimit: 4, allowsExpansion: true)
        return [.init(type: .card, title: RuntimeL10n.appleNative("networkNative.title"),
            body: RuntimeL10n.appleNative("networkNative.status." + result.status.rawValue),
            footnote: RuntimeL10n.appleNative("networkNative.pathMeaning"),
            systemImage: "network", keyValues: values,
            actions: [.init(type: .copyText, title: RuntimeL10n.string("Copy response"),
                systemImage: "doc.on.doc", text: json)],
            children: [available, used], allowsExpansion: true)]
    }

    private static func networkInformationBoolean(_ key: String, _ value: Bool) -> NativeUIKeyValue {
        .init(key: RuntimeL10n.appleNative(key), value: RuntimeL10n.string(value ? "Yes" : "No"))
    }
}
