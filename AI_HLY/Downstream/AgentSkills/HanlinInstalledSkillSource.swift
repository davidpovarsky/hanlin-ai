import Foundation
import HanlinPlatformContracts

/// Original installed packages project their current skills into the one
/// catalog. Execution closures retain enabled-state checks; optional management
/// inspection reads the selected installed source without granting execution.
@MainActor
public struct HanlinInstalledSkillSource {
    public let descriptor: HanlinSkillDescriptor
    public let packageID: String
    let sourceEnabled: Bool
    public let instructionLoader: @MainActor @Sendable () async -> String
    public let resourceResolver: @MainActor @Sendable (String) -> URL?
    public let instructionInspector: (@MainActor @Sendable () async -> String?)?

    public init(descriptor: HanlinSkillDescriptor, packageID: String,
                instructionLoader: @escaping @MainActor @Sendable () async -> String,
                resourceResolver: @escaping @MainActor @Sendable (String) -> URL?) {
        self.init(descriptor: descriptor, packageID: packageID, sourceEnabled: true,
            instructionLoader: instructionLoader, resourceResolver: resourceResolver)
    }

    /// Opt-in read-only management surface for hosts whose execution loader
    /// deliberately refuses disabled packages. Existing initializers stay intact.
    public init(descriptor: HanlinSkillDescriptor, packageID: String,
                instructionLoader: @escaping @MainActor @Sendable () async -> String,
                resourceResolver: @escaping @MainActor @Sendable (String) -> URL?,
                instructionInspector: @escaping @MainActor @Sendable () async -> String?) {
        self.init(descriptor: descriptor, packageID: packageID, sourceEnabled: true,
            instructionLoader: instructionLoader, resourceResolver: resourceResolver,
            instructionInspector: instructionInspector)
    }

    init(descriptor: HanlinSkillDescriptor, packageID: String, sourceEnabled: Bool,
         instructionLoader: @escaping @MainActor @Sendable () async -> String,
         resourceResolver: @escaping @MainActor @Sendable (String) -> URL?,
         instructionInspector: (@MainActor @Sendable () async -> String?)? = nil) {
        self.sourceEnabled = sourceEnabled
        self.descriptor = descriptor
        self.packageID = packageID
        self.instructionLoader = instructionLoader
        self.resourceResolver = resourceResolver
        self.instructionInspector = instructionInspector
    }
}

@MainActor
enum HanlinProductionSkillSources {
    static func current() -> [HanlinInstalledSkillSource] {
        #if HANLIN_ASSISTANT_CAPABILITIES_SDK
        // A component host registers its actual installed-package owner with
        // useInstalledSkillProvider. No Expo runtime is implicitly constructed.
        return []
        #else
        return current(scriptingPlatform: .shared)
        #endif
    }

    /// Read only within the original installed generation. A missing resource
    /// never falls through to another source, a bundle, or an executable resolver.
    static func inspectInstructions(in generationRoot: URL, relativePath: String) -> String? {
        guard let clean = SkillStore.normalizeRelativePath(relativePath) else { return nil }
        let root = generationRoot.standardizedFileURL.resolvingSymlinksInPath()
        let prefix = root.path.hasSuffix("/") ? root.path : root.path + "/"
        for relative in [clean, "source/\(clean)"] {
            let candidate = root.appending(path: relative).standardizedFileURL.resolvingSymlinksInPath()
            guard candidate.path.hasPrefix(prefix) else { return nil }
            guard FileManager.default.fileExists(atPath: candidate.path) else { continue }
            guard let attributes = try? candidate.resourceValues(forKeys: [.isRegularFileKey]),
                  attributes.isRegularFile == true else { return nil }
            return try? String(contentsOf: candidate, encoding: .utf8)
        }
        return nil
    }

    #if !HANLIN_ASSISTANT_CAPABILITIES_SDK
    static func current(scriptingPlatform resolvedPlatform: HanlinScriptingPlatform) -> [HanlinInstalledSkillSource] {
        var sources: [HanlinInstalledSkillSource] = []
        for package in resolvedPlatform.installedPackages {
            guard let desc = try? package.appDescriptor() else { continue }
            let packageID = package.record.packageID
            let installedID = package.record.installedPackageID
            let generation = package.record.activeGeneration
            for skill in desc.skills {
                sources.append(HanlinInstalledSkillSource(
                    descriptor: skill,
                    packageID: packageID.rawValue,
                    sourceEnabled: package.enabled,
                    instructionLoader: { [weak resolvedPlatform] in
                        guard let currentPlatform = resolvedPlatform else {
                            return ""
                        }
                        guard let currentPackage = currentPlatform.installedPackages.first(where: { $0.record.packageID == packageID && $0.enabled }) else {
                            return ""
                        }
                        switch skill.instructions {
                        case .inline(let text):
                            return text
                        case .resource(let path):
                            if let artifactURL = currentPlatform.activeArtifactURL(for: currentPackage) {
                                let candidateURL = artifactURL.appending(path: path)
                                if let content = try? String(contentsOf: candidateURL, encoding: .utf8) {
                                    return content
                                }
                                let sourceCandidate = artifactURL.appending(path: "source/\(path)")
                                if let content = try? String(contentsOf: sourceCandidate, encoding: .utf8) {
                                    return content
                                }
                            }
                            if let resURL = currentPlatform.resolveResourceURL(packageID: packageID, relativePath: path),
                               let content = try? String(contentsOf: resURL, encoding: .utf8) {
                                return content
                            }
                            if let url = HanlinApplicationResources.bundle.url(forResource: path, withExtension: nil),
                               let content = try? String(contentsOf: url, encoding: .utf8) {
                                return content
                            }
                        }
                        return "# \(skill.title.preferredValue())\n\n\(skill.summary.preferredValue())"
                    },
                    resourceResolver: { [weak resolvedPlatform] relPath in
                        guard let currentPlatform = resolvedPlatform else {
                            return nil
                        }
                        guard let currentPackage = currentPlatform.installedPackages.first(where: { $0.record.packageID == packageID && $0.enabled }) else {
                            return nil
                        }
                        let rawTrimmed = relPath.replacingOccurrences(of: "\\", with: "/").trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !rawTrimmed.isEmpty, !rawTrimmed.contains("\0"), !rawTrimmed.hasPrefix("/"),
                              let clean = SkillStore.normalizeRelativePath(rawTrimmed) else {
                            return nil
                        }
                        return currentPlatform.resolveResourceURL(packageID: currentPackage.record.packageID, relativePath: clean)
                    },
                    instructionInspector: { [weak resolvedPlatform] in
                        guard let currentPlatform = resolvedPlatform,
                              let currentPackage = currentPlatform.installedPackages.first(where: {
                                  $0.record.installedPackageID == installedID
                                      && $0.record.packageID == packageID
                                      && $0.record.activeGeneration == generation
                              }),
                              let currentDescriptor = try? currentPackage.appDescriptor(),
                              currentDescriptor.skills.contains(skill) else { return nil }
                        switch skill.instructions {
                        case .inline(let text):
                            return text
                        case .resource(let path):
                            guard let root = currentPlatform.activeArtifactURL(for: currentPackage) else { return nil }
                            return inspectInstructions(in: root, relativePath: path)
                        }
                    }
                ))
            }
        }

        return sources
    }
    #endif
}
