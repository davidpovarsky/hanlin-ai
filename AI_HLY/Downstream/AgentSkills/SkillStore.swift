import Foundation
import CryptoKit
#if canImport(Darwin)
import Darwin
#endif
import Observation
import HanlinSkillFormat
import HanlinPlatformContracts

/// Persistent store managing user-created, imported, and overridden Agent Skills.
/// Storage root: `Application Support/AgentSkills/`
/// Structure:
///   `skills/<id>/SKILL.md`
///   `skills/<id>/hanlin.json`
///   `skills/<id>/references/...`
///   `skills/<id>/scripts/...`
///   `skills/<id>/assets/...`
///   `overrides/<id>/SKILL.md`
///   `overrides/<id>/hanlin.json`
///   `state.json` (enabled toggles and metadata)
@MainActor
@Observable
public final class SkillStore {
    public static let shared = SkillStore()

    public let rootDirectoryURL: URL
    private let skillsDirectoryURL: URL
    private let overridesDirectoryURL: URL
    private let stateFileURL: URL
    private let fileManager = FileManager.default

    public struct StoreState: Codable, Sendable {
        public var disabledSkillIDs: Set<String>
        public var metadataBySkillID: [String: HanlinSkillMetadata]

        public init(
            disabledSkillIDs: Set<String> = [],
            metadataBySkillID: [String: HanlinSkillMetadata] = [:]
        ) {
            self.disabledSkillIDs = disabledSkillIDs
            self.metadataBySkillID = metadataBySkillID
        }
    }

    public enum PersistenceFailureKind: String, Sendable {
        case unavailableState, staleState, changedSource, recovery, write
    }

    public struct PersistenceFailure: Error, LocalizedError, Equatable, Sendable {
        public let kind: PersistenceFailureKind
        public let detail: String

        public var messageKey: String {
            switch kind {
            case .staleState, .changedSource:
                "Saved Skill settings changed in another window. Reload before trying again."
            case .unavailableState:
                "Saved Skill settings could not be read. Skills remain unavailable until the original settings can be read."
            case .recovery:
                "Skill changes could not be recovered. Original files have been preserved. Restore access and reload."
            case .write:
                detail
            }
        }

        public var errorDescription: String? { messageKey }
    }

    public private(set) var revision: UInt64 = 0
    public private(set) var isStateAvailable = false
    public private(set) var persistenceFailure: PersistenceFailure?
    private let onCatalogChange: @MainActor () -> Void
    private var cachedState: StoreState
    private var lastStateBytes: Data?
    private var hasObservedStateFile = false
    private let writeState: (Data, URL) throws -> Void

    public convenience init(
        rootDirectoryURL: URL? = nil,
        onCatalogChange: @escaping @MainActor () -> Void = { HanlinSkillCatalog.shared.refreshFromStore() }
    ) {
        self.init(rootDirectoryURL: rootDirectoryURL, onCatalogChange: onCatalogChange,
            writeState: { bytes, url in try bytes.write(to: url, options: .atomic) })
    }

    /// Internal I/O seam permits genuine filesystem-failure tests without
    /// substituting the store, source transaction, catalog or recovery algorithm.
    init(rootDirectoryURL: URL?, onCatalogChange: @escaping @MainActor () -> Void,
         writeState: @escaping (Data, URL) throws -> Void) {
        self.onCatalogChange = onCatalogChange
        self.writeState = writeState
        let base: URL
        if let rootDirectoryURL {
            base = rootDirectoryURL
        } else {
            let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            base = appSupport.appendingPathComponent("AgentSkills", isDirectory: true)
        }
        self.rootDirectoryURL = base
        self.skillsDirectoryURL = base.appendingPathComponent("skills", isDirectory: true)
        self.overridesDirectoryURL = base.appendingPathComponent("overrides", isDirectory: true)
        self.stateFileURL = base.appendingPathComponent("state.json", isDirectory: false)
        self.cachedState = StoreState()
        self.lastStateBytes = nil

        do {
            try withExclusiveStoreAccess {
                try recoverPendingMutations()
                let bytes = try readStateForLoading()
                let state = try bytes.map { try HanlinSkillMetadata.decoder().decode(StoreState.self, from: $0) }
                cachedState = state ?? StoreState()
                lastStateBytes = bytes
                isStateAvailable = true
            }
        } catch {
            persistenceFailure = failure(error, defaultKind: .unavailableState)
        }
    }

    // MARK: - State Persistence

    /// Reloads durable original state or resolves an exact recorded transaction.
    /// It never repeats the requested mutation or defaults a damaged state file.
    public func retryStateRecovery() throws {
        do {
            try withExclusiveStoreAccess {
                try recoverPendingMutations()
                let bytes = try readStateForLoading()
                let state = try bytes.map { try HanlinSkillMetadata.decoder().decode(StoreState.self, from: $0) }
                let changed = bytes != lastStateBytes || !isStateAvailable
                cachedState = state ?? StoreState()
                lastStateBytes = bytes
                isStateAvailable = true
                persistenceFailure = nil
                if changed { notifyCatalogChanged() }
            }
        } catch {
            recordFailure(error, defaultKind: .unavailableState, unavailable: true)
            throw persistenceFailure ?? failure(error, defaultKind: .unavailableState)
        }
    }

    private func notifyCatalogChanged() {
        revision &+= 1
        onCatalogChange()
    }

    // MARK: - Enable / Disable

    public func isSkillEnabled(id: HanlinSkillID) -> Bool {
        isStateAvailable && !cachedState.disabledSkillIDs.contains(id.rawValue)
    }

    /// Source-compatible legacy entry point. Failure stays observable and never
    /// publishes a successful cache/revision change.
    public func setSkillEnabled(id: HanlinSkillID, enabled: Bool) {
        do { try setSkillEnabledPersisting(id: id, enabled: enabled) } catch {}
    }

    public func setSkillEnabledPersisting(id: HanlinSkillID, enabled: Bool) throws {
        try performMutation {
            var proposed = cachedState
            if enabled { proposed.disabledSkillIDs.remove(id.rawValue) }
            else { proposed.disabledSkillIDs.insert(id.rawValue) }
            try commitState(proposed)
        }
    }

    // MARK: - Query

    public func hasOverride(for skillID: HanlinSkillID) -> Bool {
        _ = revision
        let dir = overridesDirectoryURL.appendingPathComponent(skillID.rawValue, isDirectory: true)
        let skillFile = dir.appendingPathComponent("SKILL.md", isDirectory: false)
        return fileManager.fileExists(atPath: skillFile.path)
    }

    public func overrideDescriptor(for skillID: HanlinSkillID) -> HanlinSkillDescriptor? {
        guard hasOverride(for: skillID) else { return nil }
        let dir = overridesDirectoryURL.appendingPathComponent(skillID.rawValue, isDirectory: true)
        return loadDescriptor(from: dir, skillID: skillID, isOverride: true)
    }

    public func allCustomSkillDescriptors() -> [HanlinSkillDescriptor] {
        _ = revision
        guard let subdirs = try? fileManager.contentsOfDirectory(at: skillsDirectoryURL, includingPropertiesForKeys: nil) else {
            return []
        }
        var descriptors: [HanlinSkillDescriptor] = []
        for dir in subdirs {
            guard let skillID = try? HanlinSkillID(validating: dir.lastPathComponent) else { continue }
            if let desc = loadDescriptor(from: dir, skillID: skillID, isOverride: false) {
                descriptors.append(desc)
            }
        }
        return descriptors.sorted(by: { $0.id.rawValue < $1.id.rawValue })
    }

    public func allOverrideDescriptors() -> [(HanlinSkillID, HanlinSkillDescriptor)] {
        _ = revision
        guard let subdirs = try? fileManager.contentsOfDirectory(at: overridesDirectoryURL, includingPropertiesForKeys: nil) else {
            return []
        }
        var overrides: [(HanlinSkillID, HanlinSkillDescriptor)] = []
        for dir in subdirs {
            guard let skillID = try? HanlinSkillID(validating: dir.lastPathComponent) else { continue }
            if let desc = loadDescriptor(from: dir, skillID: skillID, isOverride: true) {
                overrides.append((skillID, desc))
            }
        }
        return overrides
    }

    public func disabledSkillIDs() -> Set<HanlinSkillID> {
        var result = Set<HanlinSkillID>()
        for raw in cachedState.disabledSkillIDs {
            if let id = try? HanlinSkillID(validating: raw) {
                result.insert(id)
            }
        }
        return result
    }

    public func allStoredRecords() -> [StoredSkillRecord] {
        var records: [StoredSkillRecord] = []
        let customDescriptors = allCustomSkillDescriptors()
        for desc in customDescriptors {
            let dir = skillsDirectoryURL.appendingPathComponent(desc.id.rawValue, isDirectory: true)
            let meta = cachedState.metadataBySkillID[desc.id.rawValue]
            let resources = listResources(for: desc.id)
            let isEnabled = isSkillEnabled(id: desc.id)
            let sourceKind: SkillSourceKind = (meta?.originURL != nil) ? .imported : .custom
            records.append(StoredSkillRecord(
                descriptor: desc,
                sourceKind: sourceKind,
                isEnabled: isEnabled,
                isOverride: false,
                baseSkillID: meta?.baseSkillID,
                originURL: meta?.originURL,
                sha256: meta?.sha256,
                directoryURL: dir,
                resources: resources,
                installedAt: meta?.installedAt ?? Date(),
                updatedAt: meta?.updatedAt ?? Date(),
                markdownDocument: try? existingDocument(at: dir.appendingPathComponent("SKILL.md"))
            ))
        }
        return records
    }

    // MARK: - Resource Paths & Progress Loading

    public func directoryURL(for skillID: HanlinSkillID) -> URL? {
        _ = revision
        let overrideDir = overridesDirectoryURL.appendingPathComponent(skillID.rawValue, isDirectory: true)
        if fileManager.fileExists(atPath: overrideDir.path) {
            return overrideDir
        }
        let customDir = skillsDirectoryURL.appendingPathComponent(skillID.rawValue, isDirectory: true)
        if fileManager.fileExists(atPath: customDir.path) {
            return customDir
        }
        return nil
    }

    public static func normalizeRelativePath(_ relativePath: String) -> String? {
        var clean = relativePath.replacingOccurrences(of: "\\", with: "/").trimmingCharacters(in: CharacterSet(charactersIn: " "))
        while clean.hasPrefix("./") {
            clean.removeFirst(2)
        }
        guard !clean.isEmpty, !clean.hasPrefix("/"), !clean.contains("\0") else { return nil }
        let rawParts = clean.split(separator: "/", omittingEmptySubsequences: true)
        var stack: [String] = []
        for part in rawParts {
            if part == "." {
                continue
            } else if part == ".." {
                guard !stack.isEmpty else { return nil }
                stack.removeLast()
            } else {
                stack.append(String(part))
            }
        }
        guard !stack.isEmpty else { return nil }
        return stack.joined(separator: "/")
    }

    public func safeResourceURL(for skillID: HanlinSkillID, relativePath: String) -> URL? {
        guard let base = directoryURL(for: skillID) else { return nil }
        guard let normalizedRelative = Self.normalizeRelativePath(relativePath) else { return nil }
        let candidate = base.appendingPathComponent(normalizedRelative)
        let resolvedCandidate = candidate.standardizedFileURL.resolvingSymlinksInPath()
        let resolvedBase = base.standardizedFileURL.resolvingSymlinksInPath()

        let basePath = resolvedBase.path
        let candidatePath = resolvedCandidate.path
        let basePathWithSlash = basePath.hasSuffix("/") ? basePath : basePath + "/"

        guard candidatePath == basePath || candidatePath.hasPrefix(basePathWithSlash) else {
            return nil
        }
        guard fileManager.fileExists(atPath: candidate.path) else {
            return nil
        }
        return candidate
    }

    public func listResources(for skillID: HanlinSkillID) -> [SkillResourceFile] {
        guard let base = directoryURL(for: skillID) else { return [] }
        var result: [SkillResourceFile] = []
        let enumerator = fileManager.enumerator(at: base, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey], options: [.skipsHiddenFiles])
        while let fileURL = enumerator?.nextObject() as? URL {
            guard let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  values.isRegularFile == true else {
                continue
            }
            let name = fileURL.lastPathComponent
            if name == "SKILL.md" || name == "hanlin.json" { continue }

            let basePath = base.standardizedFileURL.path
            let filePath = fileURL.standardizedFileURL.path
            guard filePath.hasPrefix(basePath) else { continue }
            var relative = String(filePath.dropFirst(basePath.count))
            if relative.hasPrefix("/") { relative.removeFirst() }

            let bytes = Int64(values.fileSize ?? 0)
            let isBin = Self.isBinaryFile(path: relative)
            let mime = Self.mimeType(for: relative)
            result.append(SkillResourceFile(relativePath: relative, byteCount: bytes, isBinary: isBin, mimeType: mime))
        }
        return result.sorted(by: { $0.relativePath < $1.relativePath })
    }

    /// Integrity inventory for execution receipts. Includes hidden and metadata files;
    /// the visible resource list intentionally has different presentation filtering.
    func sourceResourceURLs(for skillID: HanlinSkillID) throws -> [(String, URL)] {
        guard let base = directoryURL(for: skillID) else { return [] }
        return try Self.sourceResourceURLs(in: base)
    }

    static func sourceResourceURLs(in base: URL) throws -> [(String, URL)] {
        let fileManager = FileManager.default
        let rootValues = try base.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard rootValues.isDirectory == true, rootValues.isSymbolicLink != true else {
            throw SkillImportError.stagingFailed("Skill source root must be an original directory.")
        }
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey]
        guard let files = fileManager.enumerator(at: base, includingPropertiesForKeys: Array(keys)) else {
            throw SkillImportError.stagingFailed("Unable to inspect Skill sources.")
        }
        var result: [(String, URL)] = []
        for case let url as URL in files {
            let values = try url.resourceValues(forKeys: keys)
            guard values.isSymbolicLink != true else { throw SkillImportError.stagingFailed("Symbolic Skill sources are not executable.") }
            if values.isDirectory == true { continue }
            guard values.isRegularFile == true, result.count < 512 else {
                throw SkillImportError.stagingFailed("Unsupported Skill source or source file budget exceeded.")
            }
            let prefix = base.standardizedFileURL.path + "/"
            guard url.standardizedFileURL.path.hasPrefix(prefix) else { throw SkillImportError.stagingFailed("Invalid Skill source path.") }
            result.append((String(url.standardizedFileURL.path.dropFirst(prefix.count)), url))
        }
        return result.sorted { $0.0 < $1.0 }
    }

    // MARK: - Mutations

    public func saveCustomSkill(
        id: HanlinSkillID,
        title: String,
        description: String,
        instructions: String,
        preferredToolIDs: [String] = [],
        triggerHints: [String] = [],
        keywords: [String] = [],
        originURL: String? = nil,
        sha256: String? = nil
    ) throws {
        try performMutation {
            let dir = skillsDirectoryURL.appendingPathComponent(id.rawValue, isDirectory: true)
            let originalDigest = try sourceDigest(at: dir)
            let existing = try existingDocument(at: dir.appendingPathComponent("SKILL.md"))
            let document = try editedDocument(existing, name: id.rawValue, title: title,
                description: description.isEmpty ? title : description, body: instructions)
            let existingMeta = cachedState.metadataBySkillID[id.rawValue]
            let meta = HanlinSkillMetadata(preferredToolIDs: preferredToolIDs, triggerHints: triggerHints,
                keywords: keywords, baseSkillID: nil, originURL: originURL ?? existingMeta?.originURL,
                sha256: sha256 ?? existingMeta?.sha256, isEnabled: isSkillEnabled(id: id),
                installedAt: existingMeta?.installedAt ?? Date(), updatedAt: Date())
            var proposed = cachedState
            proposed.metadataBySkillID[id.rawValue] = meta
            try mutateSource(id: id, isOverride: false, originalDigest: originalDigest, proposed: proposed) { replacement in
                try self.prepareSourceCopy(from: originalDigest == nil ? nil : dir, to: replacement)
                try document.originalSource.write(to: replacement.appendingPathComponent("SKILL.md"), options: .atomic)
                try HanlinSkillMetadata.encoder().encode(meta).write(
                    to: replacement.appendingPathComponent("hanlin.json"), options: .atomic)
            }
        }
    }

    public func install(stagedPackage: StagedSkillPackage) throws -> StoredSkillRecord {
        try performMutation {
            let id = stagedPackage.skillID
            let target = skillsDirectoryURL.appendingPathComponent(id.rawValue, isDirectory: true)
            let originalDigest = try sourceDigest(at: target)
            var meta = stagedPackage.metadata
            meta.originURL = stagedPackage.originURL ?? meta.originURL
            meta.sha256 = stagedPackage.sha256 ?? meta.sha256
            meta.updatedAt = Date()
            var proposed = cachedState
            proposed.metadataBySkillID[id.rawValue] = meta
            var installedDescriptor: HanlinSkillDescriptor?
            try mutateSource(id: id, isOverride: false, originalDigest: originalDigest, proposed: proposed) { replacement in
                // Retain the original importer staging for a truthful retry on failure.
                try self.prepareSourceCopy(from: stagedPackage.skillRootDirectoryURL, to: replacement)
                guard let descriptor = self.loadDescriptor(from: replacement, skillID: id, isOverride: false) else {
                    throw SkillImportError.invalidFrontmatter("Could not load installed skill descriptor.")
                }
                installedDescriptor = descriptor
            }
            guard let descriptor = installedDescriptor else {
                throw SkillImportError.invalidFrontmatter("Could not load installed skill descriptor.")
            }
            return StoredSkillRecord(descriptor: descriptor,
                sourceKind: stagedPackage.originURL != nil ? .imported : .custom,
                isEnabled: isSkillEnabled(id: id), isOverride: false, baseSkillID: nil,
                originURL: meta.originURL, sha256: meta.sha256, directoryURL: target,
                resources: listResources(for: id), installedAt: meta.installedAt, updatedAt: meta.updatedAt,
                markdownDocument: try? existingDocument(at: target.appendingPathComponent("SKILL.md")))
        }
    }

    public func addOrUpdateTextResource(for skillID: HanlinSkillID, relativePath: String, content: String) throws {
        try mutateResource(for: skillID, relativePath: relativePath) { destination, _ in
            try fileManager.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(content.utf8).write(to: destination, options: .atomic)
        }
    }

    public func addResourceFile(for skillID: HanlinSkillID, relativePath: String, sourceFileURL: URL) throws {
        try mutateResource(for: skillID, relativePath: relativePath) { destination, original in
            // The original source is still present until the complete replacement
            // and state are committed, including source == destination imports.
            if sourceFileURL.standardizedFileURL.resolvingSymlinksInPath()
                == original.standardizedFileURL.resolvingSymlinksInPath() {
                guard fileManager.fileExists(atPath: destination.path) else { throw CocoaError(.fileReadNoSuchFile) }
                return
            }
            try fileManager.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            if fileManager.fileExists(atPath: destination.path) { try fileManager.removeItem(at: destination) }
            try fileManager.copyItem(at: sourceFileURL, to: destination)
        }
    }

    public func deleteResource(for skillID: HanlinSkillID, relativePath: String) throws {
        try mutateResource(for: skillID, relativePath: relativePath) { destination, _ in
            try fileManager.removeItem(at: destination)
        }
    }

    private func mutateResource(for skillID: HanlinSkillID, relativePath: String,
                                update: (URL, URL) throws -> Void) throws {
        try performMutation {
            guard let base = directoryURL(for: skillID), let clean = Self.normalizeRelativePath(relativePath) else {
                throw SkillImportError.stagingFailed("Invalid Skill resource path.")
            }
            let originalDigest = try sourceDigest(at: base)
            let override = overridesDirectoryURL.appendingPathComponent(skillID.rawValue, isDirectory: true)
            // The optional source builder is invoked synchronously inside this
            // transaction. The resource update must not outlive that call.
            try withoutActuallyEscaping(update) { update in
                try mutateSource(id: skillID, isOverride: base.standardizedFileURL == override.standardizedFileURL,
                    originalDigest: originalDigest, proposed: cachedState) { replacement in
                    try self.prepareSourceCopy(from: base, to: replacement)
                    let destination = replacement.appendingPathComponent(clean).standardizedFileURL.resolvingSymlinksInPath()
                    guard destination.path.hasPrefix(replacement.standardizedFileURL.resolvingSymlinksInPath().path + "/") else {
                        throw SkillImportError.stagingFailed("Invalid Skill resource path.")
                    }
                    try update(destination, base.appendingPathComponent(clean))
                }
            }
        }
    }

    public func createOrUpdateOverride(
        for baseSkill: HanlinSkillDescriptor,
        newTitle: String? = nil,
        newDescription: String? = nil,
        newInstructions: String,
        preferredToolIDs: [String]? = nil,
        triggerHints: [String]? = nil,
        keywords: [String]? = nil
    ) throws {
        try performMutation {
            let dir = overridesDirectoryURL.appendingPathComponent(baseSkill.id.rawValue, isDirectory: true)
            let originalDigest = try sourceDigest(at: dir)
            let existing = try existingDocument(at: dir.appendingPathComponent("SKILL.md"))
            let catalog = HanlinSkillCatalog.shared
            let source = existing ?? catalog.markdownDocument(for: baseSkill.id)
                ?? (catalog.resolve(id: baseSkill.id) == nil ? markdownDocument(for: baseSkill.id, isOverride: false) : nil)
            let document = try editedDocument(source, name: baseSkill.id.rawValue,
                title: newTitle ?? baseSkill.title.preferredValue(),
                description: newDescription ?? baseSkill.summary.preferredValue(), body: newInstructions)
            let meta = HanlinSkillMetadata(preferredToolIDs: preferredToolIDs ?? baseSkill.preferredToolIDs,
                triggerHints: triggerHints ?? baseSkill.triggerHints, keywords: keywords ?? baseSkill.keywords,
                baseSkillID: baseSkill.id.rawValue, originURL: nil, sha256: nil,
                isEnabled: isSkillEnabled(id: baseSkill.id),
                installedAt: cachedState.metadataBySkillID[baseSkill.id.rawValue]?.installedAt ?? Date(), updatedAt: Date())
            var proposed = cachedState
            proposed.metadataBySkillID[baseSkill.id.rawValue] = meta
            try mutateSource(id: baseSkill.id, isOverride: true, originalDigest: originalDigest, proposed: proposed) { replacement in
                try self.prepareSourceCopy(from: originalDigest == nil ? nil : dir, to: replacement)
                try document.originalSource.write(to: replacement.appendingPathComponent("SKILL.md"), options: .atomic)
                try HanlinSkillMetadata.encoder().encode(meta).write(
                    to: replacement.appendingPathComponent("hanlin.json"), options: .atomic)
            }
        }
    }

    public func resetOverride(skillID: HanlinSkillID) {
        do { try resetOverridePersisting(skillID: skillID) } catch {}
    }

    public func resetOverridePersisting(skillID: HanlinSkillID) throws {
        try performMutation {
            let target = overridesDirectoryURL.appendingPathComponent(skillID.rawValue, isDirectory: true)
            var proposed = cachedState
            proposed.metadataBySkillID.removeValue(forKey: skillID.rawValue)
            try mutateSource(id: skillID, isOverride: true, originalDigest: sourceDigest(at: target),
                proposed: proposed, replacement: nil)
        }
    }

    public func deleteCustomSkill(skillID: HanlinSkillID) {
        do { try deleteCustomSkillPersisting(skillID: skillID) } catch {}
    }

    public func deleteCustomSkillPersisting(skillID: HanlinSkillID) throws {
        try performMutation {
            let target = skillsDirectoryURL.appendingPathComponent(skillID.rawValue, isDirectory: true)
            var proposed = cachedState
            proposed.metadataBySkillID.removeValue(forKey: skillID.rawValue)
            proposed.disabledSkillIDs.remove(skillID.rawValue)
            try mutateSource(id: skillID, isOverride: false, originalDigest: sourceDigest(at: target),
                proposed: proposed, replacement: nil)
        }
    }

    // MARK: - Original Store Transactions

    private struct PendingMutation: Codable {
        let schema: Int
        let token: UUID
        let skillID: String
        let isOverride: Bool
        let originalState: String?
        let replacementState: String
        let originalSource: String?
        let replacementSource: String?
        var stateCommitted: Bool
    }

    private var transactionsURL: URL { rootDirectoryURL.appendingPathComponent(".transactions", isDirectory: true) }

    private func failure(_ error: Error, defaultKind: PersistenceFailureKind) -> PersistenceFailure {
        (error as? PersistenceFailure) ?? PersistenceFailure(kind: defaultKind, detail: error.localizedDescription)
    }

    private func recordFailure(_ error: Error, defaultKind: PersistenceFailureKind, unavailable: Bool = false) {
        let problem = failure(error, defaultKind: defaultKind)
        persistenceFailure = problem
        if unavailable || [.unavailableState, .staleState, .recovery].contains(problem.kind) {
            let wasAvailable = isStateAvailable
            isStateAvailable = false
            // Eligibility can be withdrawn without announcing a successful data mutation.
            if wasAvailable { onCatalogChange() }
        }
    }

    private func performMutation<T>(_ operation: () throws -> T) throws -> T {
        do {
            return try withExclusiveStoreAccess {
                guard isStateAvailable else {
                    throw persistenceFailure ?? PersistenceFailure(kind: .unavailableState, detail: "")
                }
                do { try recoverPendingMutations() }
                catch { throw failure(error, defaultKind: .recovery) }
                try assertCurrentState()
                let result = try operation()
                persistenceFailure = nil
                return result
            }
        } catch {
            recordFailure(error, defaultKind: .write)
            throw error
        }
    }

    private func withExclusiveStoreAccess<T>(_ operation: () throws -> T) throws -> T {
        try fileManager.createDirectory(at: rootDirectoryURL, withIntermediateDirectories: true)
        #if canImport(Darwin)
        let lock = rootDirectoryURL.appendingPathComponent(".state.lock")
        let descriptor = Darwin.open(lock.path, O_RDWR | O_CREAT | O_CLOEXEC | O_NOFOLLOW, mode_t(0o600))
        guard descriptor >= 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
        defer { Darwin.close(descriptor) }
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_nlink == 1,
              flock(descriptor, LOCK_EX | LOCK_NB) == 0 else { throw CocoaError(.fileLocking) }
        defer { _ = flock(descriptor, LOCK_UN) }
        for directory in [skillsDirectoryURL, overridesDirectoryURL, transactionsURL] {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            let values = try directory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard values.isDirectory == true, values.isSymbolicLink != true else { throw CocoaError(.fileReadCorruptFile) }
        }
        return try operation()
        #else
        throw CocoaError(.fileLocking)
        #endif
    }

    private static func missing(_ error: Error) -> Bool {
        let error = error as NSError
        return error.domain == NSCocoaErrorDomain
            && [NSFileNoSuchFileError, NSFileReadNoSuchFileError].contains(error.code)
    }

    private func readStateBytes() throws -> Data? {
        do {
            let attributes = try stateFileURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            hasObservedStateFile = true
            guard attributes.isRegularFile == true, attributes.isSymbolicLink != true else {
                throw CocoaError(.fileReadCorruptFile)
            }
            return try Data(contentsOf: stateFileURL)
        } catch {
            if Self.missing(error) { return nil }
            hasObservedStateFile = true
            throw error
        }
    }

    private func readStateForLoading() throws -> Data? {
        let bytes = try readStateBytes()
        if bytes == nil {
            // Missing settings describe a new store only when both original source
            // directories are verifiably empty. Source metadata cannot infer toggles.
            guard !hasObservedStateFile else {
                throw PersistenceFailure(kind: .unavailableState, detail: "")
            }
            for directory in [skillsDirectoryURL, overridesDirectoryURL] {
                guard try fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil).isEmpty else {
                    throw PersistenceFailure(kind: .unavailableState, detail: "")
                }
            }
        }
        return bytes
    }

    private func assertCurrentState() throws {
        let bytes: Data?
        do { bytes = try readStateBytes() }
        catch { throw failure(error, defaultKind: .unavailableState) }
        guard bytes == lastStateBytes else {
            throw PersistenceFailure(kind: .staleState, detail: "")
        }
    }

    private static func digest(_ bytes: Data?) -> String? {
        bytes.map { SHA256.hash(data: $0).map { String(format: "%02x", $0) }.joined() }
    }

    /// Includes hidden files, empty directories and complete original bytes.
    /// Streaming avoids loading an entire media resource into memory.
    private func sourceDigest(at root: URL) throws -> String? {
        // A transaction can move this directory before the same run loop returns.
        // Reusing cached URL values would describe the pre-move directory.
        var root = root
        root.removeAllCachedResourceValues()
        let rootValues: URLResourceValues
        do { rootValues = try root.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]) }
        catch { if Self.missing(error) { return nil }; throw error }
        guard rootValues.isDirectory == true, rootValues.isSymbolicLink != true else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let base = root.standardizedFileURL.resolvingSymlinksInPath().path + "/"
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey]
        var pending = [root], entries: [(String, URL, Bool)] = []
        while let directory = pending.popLast() {
            for url in try fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys)) {
                let values = try url.resourceValues(forKeys: keys)
                let canonical = url.standardizedFileURL.resolvingSymlinksInPath().path
                guard values.isSymbolicLink != true, canonical.hasPrefix(base),
                      values.isDirectory == true || values.isRegularFile == true else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                let relative = String(canonical.dropFirst(base.count))
                entries.append((relative, url, values.isDirectory == true))
                if values.isDirectory == true { pending.append(url) }
            }
        }
        var digest = SHA256()
        for (relative, url, directory) in entries.sorted(by: { $0.0 < $1.0 }) {
            digest.update(data: Data("\(directory ? "D" : "F"):\(relative.utf8.count):\(relative)\n".utf8))
            if !directory {
                let handle = try FileHandle(forReadingFrom: url)
                defer { try? handle.close() }
                var fileDigest = SHA256()
                while let bytes = try handle.read(upToCount: 1_048_576), !bytes.isEmpty {
                    fileDigest.update(data: bytes)
                }
                digest.update(data: Data(fileDigest.finalize()))
            }
        }
        return digest.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private func prepareSourceCopy(from source: URL?, to target: URL) throws {
        guard let source else {
            try fileManager.createDirectory(at: target, withIntermediateDirectories: false)
            return
        }
        guard let original = try sourceDigest(at: source) else { throw CocoaError(.fileReadNoSuchFile) }
        try fileManager.copyItem(at: source, to: target)
        guard try sourceDigest(at: source) == original, try sourceDigest(at: target) == original else {
            throw PersistenceFailure(kind: .changedSource, detail: "")
        }
    }

    private func publishState(_ proposed: StoreState, bytes: Data) {
        cachedState = proposed
        lastStateBytes = bytes
        isStateAvailable = true
        notifyCatalogChanged()
    }

    private func commitState(_ proposed: StoreState) throws {
        let bytes = try HanlinSkillMetadata.encoder().encode(proposed)
        try assertCurrentState()
        do {
            try writeState(bytes, stateFileURL)
            guard try readStateBytes() == bytes else { throw PersistenceFailure(kind: .recovery, detail: "") }
        } catch {
            let current: Data?
            do { current = try readStateBytes() }
            catch { throw failure(error, defaultKind: .recovery) }
            guard current == lastStateBytes else { throw PersistenceFailure(kind: .recovery, detail: "") }
            throw error
        }
        publishState(proposed, bytes: bytes)
    }

    private func mutateSource(id: HanlinSkillID, isOverride: Bool, originalDigest: String?,
                              proposed: StoreState, replacement: ((URL) throws -> Void)?) throws {
        let target = (isOverride ? overridesDirectoryURL : skillsDirectoryURL)
            .appendingPathComponent(id.rawValue, isDirectory: true)
        guard try sourceDigest(at: target) == originalDigest else {
            throw PersistenceFailure(kind: .changedSource, detail: "")
        }
        let token = UUID()
        let transaction = transactionsURL.appendingPathComponent(token.uuidString.lowercased(), isDirectory: true)
        let incoming = transaction.appendingPathComponent("replacement", isDirectory: true)
        let original = transaction.appendingPathComponent("original", isDirectory: true)
        let receiptURL = transaction.appendingPathComponent("receipt.json")
        try fileManager.createDirectory(at: transaction, withIntermediateDirectories: false)
        var recorded = false, stateCommitted = false
        do {
            try replacement?(incoming)
            let bytes = try HanlinSkillMetadata.encoder().encode(proposed)
            let receipt = PendingMutation(schema: 1, token: token, skillID: id.rawValue, isOverride: isOverride,
                originalState: Self.digest(lastStateBytes), replacementState: Self.digest(bytes)!,
                originalSource: originalDigest, replacementSource: try sourceDigest(at: incoming), stateCommitted: false)
            try assertCurrentState()
            guard try sourceDigest(at: target) == originalDigest else {
                throw PersistenceFailure(kind: .changedSource, detail: "")
            }
            try JSONEncoder().encode(receipt).write(to: receiptURL, options: .atomic)
            recorded = true
            if originalDigest != nil { try fileManager.moveItem(at: target, to: original) }
            if replacement != nil { try fileManager.moveItem(at: incoming, to: target) }
            try assertCurrentState()
            guard try sourceDigest(at: target) == receipt.replacementSource else {
                throw PersistenceFailure(kind: .recovery, detail: "")
            }
            try writeState(bytes, stateFileURL)
            guard try readStateBytes() == bytes else { throw PersistenceFailure(kind: .recovery, detail: "") }
            stateCommitted = true
            var acknowledged = receipt
            acknowledged.stateCommitted = true
            try JSONEncoder().encode(acknowledged).write(to: receiptURL, options: .atomic)
            try finishTransaction(at: transaction)
            publishState(proposed, bytes: bytes)
        } catch {
            if recorded {
                do {
                    // Only an unchanged original state permits rollback. A committed
                    // or ambiguous write is retained for explicit recovery, never replayed.
                    guard !stateCommitted, try readStateBytes() == lastStateBytes else {
                        throw PersistenceFailure(kind: .recovery, detail: "")
                    }
                    try recoverTransaction(at: transaction, rollbackOnly: true)
                } catch {
                    throw failure(error, defaultKind: .recovery)
                }
            } else {
                try? fileManager.removeItem(at: transaction)
            }
            throw error
        }
    }

    private func finishTransaction(at transaction: URL) throws {
        // Remove the recovery record only after exact state/source validation.
        // Any remaining backup is an orphaned duplicate, never an authority.
        try fileManager.removeItem(at: transaction.appendingPathComponent("receipt.json"))
        try? fileManager.removeItem(at: transaction)
    }

    private func recoverPendingMutations() throws {
        let values: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey]
        for transaction in try fileManager.contentsOfDirectory(at: transactionsURL, includingPropertiesForKeys: Array(values)) {
            let attributes = try transaction.resourceValues(forKeys: values)
            guard attributes.isDirectory == true, attributes.isSymbolicLink != true,
                  UUID(uuidString: transaction.lastPathComponent) != nil else {
                throw PersistenceFailure(kind: .recovery, detail: "")
            }
            let receipt = transaction.appendingPathComponent("receipt.json")
            do {
                _ = try receipt.resourceValues(forKeys: [.isRegularFileKey])
            } catch {
                // Before a receipt is committed no source can be moved. Likewise,
                // completed cleanup can leave duplicate files without a receipt.
                // Preserve such directories without claiming a committed mutation.
                if Self.missing(error) { continue }
                throw error
            }
            try recoverTransaction(at: transaction)
        }
    }

    private func recoverTransaction(at transaction: URL, rollbackOnly: Bool = false) throws {
        let recordURL = transaction.appendingPathComponent("receipt.json")
        let attributes = try recordURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard attributes.isRegularFile == true, attributes.isSymbolicLink != true else {
            throw PersistenceFailure(kind: .recovery, detail: "")
        }
        let receipt = try JSONDecoder().decode(PendingMutation.self, from: Data(contentsOf: recordURL))
        guard receipt.schema == 1, receipt.token.uuidString.lowercased() == transaction.lastPathComponent,
              let id = try? HanlinSkillID(validating: receipt.skillID) else {
            throw PersistenceFailure(kind: .recovery, detail: "")
        }
        let target = (receipt.isOverride ? overridesDirectoryURL : skillsDirectoryURL)
            .appendingPathComponent(id.rawValue, isDirectory: true)
        let original = transaction.appendingPathComponent("original", isDirectory: true)
        let incoming = transaction.appendingPathComponent("replacement", isDirectory: true)
        let state = Self.digest(try readStateBytes())
        let targetDigest = try sourceDigest(at: target)
        let backupDigest = try sourceDigest(at: original)
        let incomingDigest = try sourceDigest(at: incoming)
        guard backupDigest == nil || backupDigest == receipt.originalSource,
              incomingDigest == nil || incomingDigest == receipt.replacementSource else {
            throw PersistenceFailure(kind: .recovery, detail: "")
        }
        if !rollbackOnly, state == receipt.replacementState, targetDigest == receipt.replacementSource,
           receipt.stateCommitted || receipt.originalState != receipt.replacementState
                || receipt.originalSource == receipt.replacementSource {
            try finishTransaction(at: transaction)
            return
        }
        guard !receipt.stateCommitted, state == receipt.originalState else {
            throw PersistenceFailure(kind: .recovery, detail: "")
        }
        if !rollbackOnly, receipt.originalState == receipt.replacementState,
           targetDigest != receipt.originalSource {
            // Identical state bytes cannot distinguish a pre-commit source move
            // from a completed write whose acknowledgement was lost.
            throw PersistenceFailure(kind: .recovery, detail: "")
        }
        if targetDigest == receipt.originalSource, backupDigest == nil {
            try finishTransaction(at: transaction)
            return
        }
        guard backupDigest == receipt.originalSource,
              targetDigest == nil || targetDigest == receipt.replacementSource else {
            throw PersistenceFailure(kind: .recovery, detail: "")
        }
        if targetDigest != nil {
            guard incomingDigest == nil else { throw PersistenceFailure(kind: .recovery, detail: "") }
            try fileManager.moveItem(at: target, to: incoming)
        }
        if backupDigest != nil { try fileManager.moveItem(at: original, to: target) }
        guard try sourceDigest(at: target) == receipt.originalSource else {
            throw PersistenceFailure(kind: .recovery, detail: "")
        }
        try finishTransaction(at: transaction)
    }

    // MARK: - Private Helpers

    /// Fresh read only; no migration/rewrite or additional authoritative store.
    public func markdownDocument(for skillID: HanlinSkillID, isOverride: Bool? = nil) -> SkillMarkdownDocument? {
        let directory: URL?
        if let isOverride {
            directory = (isOverride ? overridesDirectoryURL : skillsDirectoryURL).appendingPathComponent(skillID.rawValue, isDirectory: true)
        } else { directory = directoryURL(for: skillID) }
        guard let directory else { return nil }
        return try? existingDocument(at: directory.appendingPathComponent("SKILL.md"))
    }

    private func existingDocument(at url: URL) throws -> SkillMarkdownDocument? {
        guard fileManager.fileExists(atPath: url.path) else { return nil }
        return try SkillDocumentParser.parse(Data(contentsOf: url))
    }

    private func editedDocument(_ existing: SkillMarkdownDocument?, name: String, title: String,
                                description: String, body: String) throws -> SkillMarkdownDocument {
        guard let existing else {
            return try .create(name: name, title: title, description: description, body: body)
        }
        // UI title fallback must not insert a title into an otherwise unchanged original header.
        let effectiveTitle = Data(title.utf8) == Data(existing.displayTitle.utf8) ? existing.title : title
        return try existing.updating(name: name, title: effectiveTitle, description: description, instructionBody: body)
    }

    private func loadDescriptor(from dir: URL, skillID: HanlinSkillID, isOverride: Bool) -> HanlinSkillDescriptor? {
        let skillFile = dir.appendingPathComponent("SKILL.md", isDirectory: false)
        guard let data = try? Data(contentsOf: skillFile),
              let parsed = try? SkillMarkdownParser.parse(data) else {
            return nil
        }
        let metaFile = dir.appendingPathComponent("hanlin.json", isDirectory: false)
        let meta: HanlinSkillMetadata?
        if let metaData = try? Data(contentsOf: metaFile) {
            meta = try? HanlinSkillMetadata.decoder().decode(HanlinSkillMetadata.self, from: metaData)
        } else {
            meta = cachedState.metadataBySkillID[skillID.rawValue]
        }

        let tools = meta?.preferredToolIDs ?? []
        let hints = meta?.triggerHints ?? []
        let keywords = meta?.keywords ?? []

        return try? HanlinSkillDescriptor(
            id: skillID,
            title: parsed.displayTitle,
            summary: parsed.description,
            instructions: .inline(parsed.body),
            keywords: keywords,
            triggerHints: hints,
            preferredToolIDs: tools
        )
    }

    private static func isBinaryFile(path: String) -> Bool {
        let ext = (path as NSString).pathExtension.lowercased()
        let textExtensions: Set<String> = [
            "md", "txt", "json", "js", "mjs", "cjs", "ts", "py", "sh", "yaml", "yml", "csv", "xml", "html", "css"
        ]
        return !textExtensions.contains(ext)
    }

    private static func mimeType(for path: String) -> String {
        let ext = (path as NSString).pathExtension.lowercased()
        switch ext {
        case "md": return "text/markdown"
        case "txt": return "text/plain"
        case "json": return "application/json"
        case "js", "mjs", "cjs": return "application/javascript"
        case "ts": return "application/typescript"
        case "py": return "text/x-python"
        case "sh": return "text/x-shellscript"
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "pdf": return "application/pdf"
        default: return "application/octet-stream"
        }
    }
}
