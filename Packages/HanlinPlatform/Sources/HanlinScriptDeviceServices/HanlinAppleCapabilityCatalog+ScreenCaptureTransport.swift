import Foundation

extension HanlinAppleCapabilityCatalog {
    /// One metadata projection is shared by generated SDK types and the
    /// installed original Host catalog; it never executes a capture.
    public static func screenCaptureTransportDescriptor(_ descriptor: HanlinAppleCapabilityDescriptor) -> HanlinAppleCapabilityDescriptor {
        var entry = descriptor
        guard entry.family == "screen_capture" else { return entry }
        let mayReturnOutput = ["capture_frame", "stop", "stop_recording", "export_clip", "cancel"].contains(String(entry.operationID.dropFirst("screen_capture.".count)))
        guard mayReturnOutput, var schema = (try? JSONSerialization.jsonObject(with: Data(entry.responseSchemaJSON.utf8))) as? [String: Any],
              var properties = schema["properties"] as? [String: Any] else { return entry }
        let file: [String: Any] = ["type": "object", "required": ["virtualPath", "area", "scope", "fileName", "mimeType", "byteCount", "sha256"],
            "description": "Original NativeUIFileReference. Serialized ownership metadata does not issue access.",
            "properties": ["virtualPath": ["type": "string"], "area": ["const": "documents"],
                "scope": ["enum": ["app", "package", "agent", "system", "shared"]], "ownerID": ["type": "string"],
                "agentWorkspace": ["type": "object"], "fileName": ["type": "string"], "mimeType": ["type": "string"],
                "byteCount": ["type": "integer", "minimum": 1], "sha256": ["type": "string", "pattern": "^[0-9a-f]{64}$"]]]
        let receipt = entry.operationID == "screen_capture.capture_frame" ? "HanlinScreenCaptureFrame" : "HanlinScreenCaptureRecording"
        properties["hostOutputs"] = ["type": "array", "items": ["type": "object", "additionalProperties": false,
            "required": ["nativeReceipt", "automaticRetryAllowed"], "properties": [
                "nativeReceipt": ["$ref": "#/$defs/" + receipt], "file": file,
                "artifactReceipt": ["type": "object", "required": ["file"], "properties": ["file": file,
                    "artifact": ["type": "object"], "registrationError": ["type": "string"], "publicationDurable": ["type": "boolean"]]],
                "registrationError": ["type": "string"], "namingError": ["type": "string"], "automaticRetryAllowed": ["const": false]]]]
        schema["properties"] = properties
        // Host output receipts can introduce references absent from the native
        // operation's already-pruned response (notably cancellation). Resolve
        // their complete original family definitions after adding hostOutputs.
        let originalDefinitions = schema["$defs"] as? [String: Any] ?? [:]
        let definitions = screenCaptureDefinitions.merging(originalDefinitions) { _, original in original }
        schema["$defs"] = reachableDefinitions(in: schema, definitions: definitions)
        if let data = try? JSONSerialization.data(withJSONObject: schema, options: [.sortedKeys]) {
            entry.responseSchemaJSON = String(decoding: data, as: UTF8.self)
        }
        let limitation = "Installed Host outputs retain original FileService ownership and actual native receipts. Indexing or later stop failure never authorizes repeating a committed capture. Native UI routes open a separate native application session; they cannot adopt serialized agent ownership."
        if !entry.limitations.contains(limitation) { entry.limitations.append(limitation) }
        return entry
    }
}
