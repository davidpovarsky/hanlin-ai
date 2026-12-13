import Foundation
import HanlinChatCore

public enum HanlinCoreAIProviderError: LocalizedError, Sendable {
    case frameworkUnavailable
    case invalidConfiguration
    case missingResources(String)
    case resourceOutsideBundle(String)
    case missingEmbeddedTokenizer
    case unsupportedCapability(String)

    public var errorDescription: String? {
        switch self {
        case .frameworkUnavailable:
            return "Core AI execution requires the optional HanlinCoreAI package and iOS or macOS 27."
        case .invalidConfiguration:
            return "Select a local Core AI model bundle with its own model identifier."
        case .missingResources(let detail):
            return "The Core AI language model bundle is incomplete: \(detail)"
        case .resourceOutsideBundle(let path):
            return "A Core AI resource is outside the selected model bundle: \(path)"
        case .missingEmbeddedTokenizer:
            return "The local Core AI bundle must include its exported tokenizer directory."
        case .unsupportedCapability(let capability):
            return "This Core AI model does not support the requested capability: \(capability)"
        }
    }
}

/// Portable configuration and resource boundaries for local Core AI exports.
/// Import the optional HanlinCoreAI product on iOS/macOS 27 to use makeEngine.
/// The ordinary Hanlin engine/session remains the sole tool and conversation loop.
public enum HanlinCoreAIProvider {
    public static let apiType = "coreai-local"

    public static func configuration(
        modelID: String,
        resourcesURL: URL,
        displayName: String? = nil,
        temperature: Double = HanlinChatGenerationDefaults.temperature,
        maxTokens: Int = HanlinChatGenerationDefaults.maxTokens,
        supportsToolUse: Bool = false
    ) -> HanlinChatModelConfiguration {
        .init(modelID: modelID, baseModelID: modelID, displayName: displayName,
              company: "COREAI", apiType: apiType, endpoint: resourcesURL, apiKey: "",
              temperature: temperature, maxTokens: maxTokens,
              supportsToolUse: supportsToolUse)
    }

    public static func isCoreAI(_ configuration: HanlinChatModelConfiguration) -> Bool {
        configuration.apiType?.lowercased() == apiType
    }

    /// Accept the exported resource folder, or its main .aimodel/.aimodelc asset.
    /// A nonempty asset alone is not a usable language model: metadata and the
    /// tokenizer belong to the same original export.
    public static func resourcesDirectory(for selection: URL) throws -> URL {
        guard selection.isFileURL else { throw HanlinCoreAIProviderError.invalidConfiguration }
        let selected = selection.standardizedFileURL.resolvingSymlinksInPath()
        var directory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: selected.path, isDirectory: &directory) else {
            throw HanlinCoreAIProviderError.missingResources(selected.lastPathComponent)
        }
        let root: URL
        if directory.boolValue,
           FileManager.default.fileExists(atPath: selected.appending(path: "metadata.json").path) {
            root = selected
        } else if ["aimodel", "aimodelc"].contains(selected.pathExtension.lowercased()) {
            root = selected.deletingLastPathComponent()
        } else {
            throw HanlinCoreAIProviderError.missingResources("Select the exported language model folder.")
        }
        let metadata = try resourceURL(for: "metadata.json", in: root)
        guard FileManager.default.fileExists(atPath: metadata.path) else {
            throw HanlinCoreAIProviderError.missingResources("metadata.json")
        }
        try validateContainedResources(in: root)
        return root
    }

    // Check nested tokenizer/asset resources as well as metadata paths. A directory
    // that is inside the export must not hide a symbolic link to an outside file.
    static func validateContainedResources(in directory: URL) throws {
        let root = directory.standardizedFileURL.resolvingSymlinksInPath()
        var pending = [root]
        let prefix = root.path.hasSuffix("/") ? root.path : root.path + "/"
        while let parent = pending.popLast() {
            try Task.checkCancellation()
            // Foundation may enumerate /private/var URLs for a normalized /var
            // parent. Anchor each child name to the selected directory instead
            // of treating those equivalent URL spellings as a scope escape.
            for name in try FileManager.default.contentsOfDirectory(atPath: parent.path) {
                let entry = parent.appending(path: name)
                guard entry.path.hasPrefix(prefix) else {
                    throw HanlinCoreAIProviderError.resourceOutsideBundle(entry.lastPathComponent)
                }
                _ = try resourceURL(for: String(entry.path.dropFirst(prefix.count)), in: root)
                let values = try entry.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                if values.isDirectory == true, values.isSymbolicLink != true { pending.append(entry) }
            }
        }
    }

    /// Metadata must not extend a selected folder's file-access grant. This checks
    /// containment only; the original Apple loader validates every asset's format.
    public static func resourceURL(for path: String, in directory: URL) throws -> URL {
        guard directory.isFileURL else { throw HanlinCoreAIProviderError.invalidConfiguration }
        guard !path.isEmpty, !(path as NSString).isAbsolutePath,
              URL(string: path)?.scheme == nil else {
            throw HanlinCoreAIProviderError.resourceOutsideBundle(path)
        }
        let root = directory.standardizedFileURL.resolvingSymlinksInPath()
        let target = root.appending(path: path).standardizedFileURL.resolvingSymlinksInPath()
        let prefix = root.path.hasSuffix("/") ? root.path : root.path + "/"
        guard target.path.hasPrefix(prefix), target != root else {
            throw HanlinCoreAIProviderError.resourceOutsideBundle(path)
        }
        return target
    }
}
