import Foundation

extension HanlinAppleCapabilityCatalog {
    /// Describes the original Host's additive publication receipts. The native
    /// response and request remain authoritative; metadata grants no file access.
    public static func speechSynthesisHostDescriptor(
        _ descriptor: HanlinAppleCapabilityDescriptor
    ) -> HanlinAppleCapabilityDescriptor {
        guard descriptor.family == "speechSynthesis",
              descriptor.operationID == "speechSynthesis.synthesize",
              var response = (try? JSONSerialization.jsonObject(
                with: Data(descriptor.responseSchemaJSON.utf8))) as? [String: Any],
              var properties = response["properties"] as? [String: Any],
              let nativeReceipt = properties["output"] as? [String: Any] else {
            return descriptor
        }

        let file: [String: Any] = [
            "type": "object",
            "description": "Original NativeUIFileReference. Serialized ownership metadata does not issue access.",
            "required": ["virtualPath", "area", "scope", "fileName", "mimeType", "byteCount", "sha256"],
            "properties": [
                "virtualPath": ["type": "string"],
                "area": ["const": "documents"],
                "scope": ["enum": ["app", "package", "agent", "system", "shared"]],
                "ownerID": ["type": "string"],
                "agentWorkspace": ["type": "object"],
                "fileName": ["type": "string"],
                "mimeType": ["type": "string"],
                "byteCount": ["type": "integer", "minimum": 1,
                    "maximum": HanlinSpeechSynthesisRequest.outputByteLimit],
                "sha256": ["type": "string", "pattern": "^[0-9a-f]{64}$"]
            ]
        ]
        properties["hostOutputs"] = [
            "type": "array", "minItems": 1, "maxItems": 1,
            "description": "The original Host adds one receipt for a committed file output. Absent for native-only or inline results. Publication failure does not permit automatic synthesis replay.",
            "items": [
                "type": "object", "additionalProperties": false,
                "required": ["nativeReceipt", "automaticRetryAllowed"],
                "properties": [
                    "nativeReceipt": nativeReceipt,
                    "file": file,
                    "artifactReceipt": [
                        "type": "object", "required": ["file"],
                        "properties": [
                            "file": file,
                            "artifact": ["type": "object"],
                            "registrationError": ["type": "string"],
                            "publicationDurable": ["type": "boolean"]
                        ]
                    ],
                    "registrationError": ["type": "string"],
                    "automaticRetryAllowed": ["const": false]
                ]
            ]
        ]
        response["properties"] = properties
        guard let data = try? JSONSerialization.data(withJSONObject: response, options: [.sortedKeys]) else {
            return descriptor
        }
        var entry = descriptor
        entry.responseSchemaJSON = String(decoding: data, as: UTF8.self)
        let limitation = "Original Host file and artifact publication metadata supplements the unchanged native speech receipt. A serialized locator is not a file grant. The Host checks receipt identity, scope and current access; missing or failed publication never permits automatic synthesis replay."
        if !entry.limitations.contains(limitation) { entry.limitations.append(limitation) }
        return entry
    }
}
