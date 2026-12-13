import Foundation

extension HanlinAppleCapabilityCatalog {
    /// Native-only descriptor; registration and Host authority stay with the
    /// original global catalog and broker.
    public static var networkInformation: HanlinAppleCapabilityDescriptor {
        let status: [String: Any] = ["type": "string", "enum": HanlinAppleNetworkStatus.allCases.map(\.rawValue)]
        let reason: [String: Any] = ["type": "string", "enum": HanlinAppleNetworkUnsatisfiedReason.allCases.map(\.rawValue)]
        let interfaceType: [String: Any] = ["type": "string", "enum": HanlinAppleNetworkInterfaceType.allCases.map(\.rawValue)]
        let linkQuality: [String: Any] = ["type": "string", "enum": HanlinAppleNetworkLinkQuality.allCases.map(\.rawValue)]
        let nativeInterface = object([
            "name": string,
            "index": ["type": "integer", "minimum": 0],
            "type": interfaceType
        ], required: ["name", "index", "type"])
        var response = object([
            "observedAt": ["type": "string", "format": "date-time"],
            "status": status, "unsatisfiedReason": reason,
            "isExpensive": boolean, "isConstrained": boolean,
            "isUltraConstrained": boolean, "linkQuality": linkQuality,
            "supportsIPv4": boolean, "supportsIPv6": boolean, "supportsDNS": boolean,
            "availableInterfaces": ["type": "array", "items": nativeInterface],
            "usedInterfaceTypes": ["type": "array", "uniqueItems": true,
                "items": ["type": "string", "enum": HanlinAppleNetworkInterfaceType.allCases
                    .filter { $0 != .unknown }.map(\.rawValue)]]
        ], required: ["observedAt", "status", "isExpensive", "isConstrained",
            "supportsIPv4", "supportsIPv6", "supportsDNS", "availableInterfaces", "usedInterfaceTypes"])
        response["allOf"] = [[
            "if": ["properties": ["status": ["const": "unsatisfied"]], "required": ["status"]],
            "then": ["required": ["unsatisfiedReason"]],
            "else": ["not": ["required": ["unsatisfiedReason"]]]
        ]]
        var entry = descriptor(
            operationID: "system.network_information", family: "system", framework: "Network",
            english: "Read one current native network-path observation",
            hebrew: "קריאת מצב נתיב הרשת הנוכחי",
            request: object([
                "timeoutSeconds": ["type": "number", "exclusiveMinimum": 0,
                    "maximum": HanlinAppleNetworkInformationRequest.maximumTimeoutSeconds,
                    "default": HanlinAppleNetworkInformationRequest.defaultTimeoutSeconds]
            ]),
            response: response,
            swiftSymbol: "HanlinAppleSystemService.networkInformation(_: HanlinAppleNetworkInformationRequest) async throws -> HanlinAppleNetworkInformation",
            sourceFile: "HanlinAppleSystemService+Network.swift", sideEffect: "read",
            limitations: [
                "Waits for one actual NWPathMonitor update created for this call. No pre-start currentPath, cached response, guessed offline state or default readiness is returned.",
                "A satisfied path is not proof of Internet access or successful access to a particular server. No network connection or reachability probe is opened.",
                "Native cost, constraints, DNS/IP-family support and interface identities are copied. Interface names are system interface identifiers, not Wi-Fi SSIDs. No IP address, endpoint, gateway, password or network credential is returned.",
                "The native unsatisfied reason is included only for an unsatisfied path. Ultra-constrained and link-quality values are included only where the public SDK API is available; native unknown remains unknown.",
                "Available interfaces retain native order. Used interface types come from usesInterfaceType checks and do not assert that each available interface is connected.",
                "The timeout is caller-selected, finite, greater than zero and at most 30 seconds (default 5). The UTF-8 JSON request is bounded to 65536 bytes before allocation. Unknown/null fields and serialized authority are rejected.",
                "One native monitor and callback queue belong to one call. First value, timeout and cancellation share one completion; cleanup removes the handler and cancels the native monitor before returning. The deadline task is cancelled and joined. No ongoing monitoring or new registry is created.",
                "Original global registration, Host/tool dispatch and App/runtime acceptance are integrated and verified separately."
            ],
            examples: [.init(consumer: "swift", language: "swift",
                code: "let observation = try await HanlinAppleSystemService.networkInformation(.init(timeoutSeconds: 5))",
                verification: "sourceReviewed;nativeAcceptanceRecordedSeparately;hostConsumersPending")]
        )
        entry.allowedContexts = ["mainApplication", "backgroundTask", "appIntent"]
        entry.presentation = ["activity": "system", "result": "Current native network path",
            "composer": "Optional bounded timeout", "open": "notApplicable"]
        entry.errorSemantics = [
            "Invalid request, timeout, unsupported platform and cancellation remain errors; they are not encoded as offline observations.",
            "Unknown native enum cases map to unknown, never to permission granted or path satisfied."
        ]
        entry.documentationURLs = [
            "https://developer.apple.com/documentation/network/nwpathmonitor",
            "https://developer.apple.com/documentation/network/nwpathmonitor/pathupdatehandler",
            "https://developer.apple.com/documentation/network/nwpath",
            "https://developer.apple.com/documentation/network/nwinterface"
        ]
        return entry
    }
}
