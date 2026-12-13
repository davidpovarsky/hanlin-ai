import AppIntents
import CryptoKit
import Darwin
import HanlinExtensionContracts
import Foundation
import HanlinPlatformContracts
import HanlinScriptExtensions
import HanlinWidgetUI
import Testing
import UniformTypeIdentifiers
@testable import HanlinMiniApps

@MainActor
@Suite("Standalone Shortcuts mode, receipt and localization")
struct MiniAppsShortcutIntentTests {
    @Test(arguments: ["en", "he", "zh-Hans"])
    func newAndLegacyIntentTitlesLoadTheirActualHostTranslations(language: String) throws {
        let newTitles = ["en": "Run MiniApp Action", "he": "הפעלת פעולה של מיני־אפליקציה", "zh-Hans": "运行迷你应用操作"]
        let oldTitles = ["en": "Run Script Action", "he": "הפעלת פעולת סקריפט", "zh-Hans": "运行脚本操作"]
        var current = HanlinRunMiniAppShortcutIntent.title
        var original = HanlinRunScriptActionIntent.title
        current.locale = Locale(identifier: language)
        original.locale = Locale(identifier: language)
        #expect(current.table == "HanlinAppIntents" && original.table == "HanlinAppIntents")
        #expect(String(localized: current) == newTitles[language])
        #expect(String(localized: original) == oldTitles[language])
        let localeURL = try #require(Bundle.main.url(forResource: language, withExtension: "lproj"))
        let bundle = try #require(Bundle(url: localeURL))
        #expect(bundle.localizedString(forKey: "Run MiniApp Action", value: nil, table: "HanlinAppIntents") == newTitles[language])
        let intent = HanlinRunMiniAppShortcutIntent()
        #expect(intent.inputType == .text && intent.input == "" && !intent.allowLongRunning)
        #expect(HanlinRunScriptActionIntent.openAppWhenRun)
    }

    @Test func closedAndCancelledProgressCannotAffectAnotherInvocation() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "shortcut-progress-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = HanlinScriptExtensionStore(root: root)
        let first = try command(), second = try command()
        _ = try #require(try store.enqueueAndClaim(first))
        _ = try #require(try store.enqueueAndClaim(second))
        let firstProgress = Progress(totalUnitCount: 10), secondProgress = Progress(totalUnitCount: 20)
        let old = try MiniAppsShortcutProgressReporter(progress: firstProgress, commandID: first.id, store: store)
        let current = try MiniAppsShortcutProgressReporter(progress: secondProgress, commandID: second.id, store: store)
        _ = try old.receive("miniapps.shortcutProgress", payload: #"{"completedUnitCount":3,"totalUnitCount":10}"#)
        old.close()
        #expect(throws: CancellationError.self) {
            _ = try old.receive("miniapps.shortcutProgress", payload: #"{"completedUnitCount":9,"totalUnitCount":10}"#)
        }
        #expect(firstProgress.completedUnitCount == 3 && secondProgress.completedUnitCount == 0)
        _ = try current.receive("miniapps.shortcutProgress", payload: #"{"completedUnitCount":4,"totalUnitCount":20}"#)
        _ = try store.requestCancellation(second.id)
        #expect(throws: CancellationError.self) {
            _ = try current.receive("miniapps.shortcutProgress", payload: #"{"completedUnitCount":20,"totalUnitCount":20}"#)
        }
        #expect(firstProgress.completedUnitCount == 3 && secondProgress.completedUnitCount == 4)
    }

    @Test func onlyTheMatchingTerminalReceiptSuppliesTheShortcutValue() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "shortcut-result-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = HanlinScriptExtensionStore(root: root), input = try command()
        let claim = try #require(try store.enqueueAndClaim(input))
        let value = HanlinValue.object(["עברית": .array([.bool(true), .integer(7), .null])])
        #expect(throws: HanlinInvocationDispatchError.self) {
            _ = try MiniAppsShortcutExecution.result(store.receipt(for: input.id), for: input.id)
        }
        try store.complete(claim, status: .succeeded, value: value)
        let receipt = try #require(try store.receipt(for: input.id))
        #expect(try MiniAppsShortcutExecution.result(receipt, for: input.id) == value)
        #expect(throws: HanlinInvocationQueueError.missingCommand) {
            _ = try MiniAppsShortcutExecution.result(receipt, for: UUID())
        }
        #expect(try store.receipt(for: input.id) == receipt)
    }

    @Test func successfulForegroundActionWithoutASurfaceSettlesWithoutCancellation() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "shortcut-no-surface-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = HanlinScriptExtensionStore(root: root.appending(path: "Extensions"))
        let initialization = HanlinScriptingPlatform.Initialization(
            registerExpoDefines: {}, makeExtensionStore: { store }, enqueuePublication: { $0() })
        let owner = HanlinScriptingPlatform(rootOverride: root, initialization: initialization,
            registersForegroundContinuation: false)
        let child = HanlinScriptingPlatform(rootOverride: root, initialization: initialization,
            registersForegroundContinuation: false)
        let input = try command(foreground: true)
        defer { owner.dismissShortcutPresentation(input.id, executionFinished: true) }
        let value = HanlinValue.object(["result": .string("NO_SURFACE_SUCCESS")])
        let result = try await HanlinInvocationExecutor(store: store).execute(input) { owned in
            try await owner.admitShortcutPresentation(child, command: owned, store: store)
            let running = try #require(try store.receipt(for: owned.id))
            await owner.settleShortcutPresentation(running)
            #expect(try store.receipt(for: owned.id)?.cancellationRequested == false)
            return value
        }
        let receipt = try #require(result)
        #expect(receipt.status == .succeeded && receipt.value == value && !receipt.cancellationRequested)
        #expect(owner.shortcutPresentation?.id == input.id && !child.presentsForegroundAction)
        owner.settleShortcutPresentation(receipt)
        #expect(owner.shortcutPresentation == nil && child.activeApplicationID == nil)
        #expect(try store.receipt(for: input.id) == receipt)
    }

    @Test func nativeListInputUsesOnlyTheSelectedParameter() throws {
        var intent = HanlinRunMiniAppShortcutIntent()
        intent.input = "not JSON; ignored for native lists"
        intent.textItems = ["שלום", "", "{\"key\":1}"]
        intent.integerItems = [9_007_199_254_740_993, -7]
        intent.numberItems = [1.25, -0.0]
        intent.booleanItems = [false, true]

        intent.inputType = .textList
        #expect(try intent.decodedInputValue() == .array([.string("שלום"), .string(""), .string("{\"key\":1}")]))
        intent.inputType = .integerList
        #expect(try intent.decodedInputValue() == .array([.integer(9_007_199_254_740_993), .integer(-7)]))
        intent.inputType = .booleanList
        #expect(try intent.decodedInputValue() == .array([.bool(false), .bool(true)]))
        intent.inputType = .numberList
        let value = try intent.decodedInputValue()
        guard case .array(let numbers) = value, numbers.count == 2,
              case .number(let first) = numbers[0], case .number(let second) = numbers[1] else {
            Issue.record("Expected the selected native Double list"); return
        }
        #expect(first == 1.25 && second.bitPattern == (-0.0 as Double).bitPattern)
        intent.numberItems = [.infinity]
        #expect(throws: HanlinContractError.self) { try intent.decodedInputValue() }
    }

    @Test func absentAndExplicitlyEmptyNativeListsKeepLegacyDefaults() throws {
        var intent = HanlinRunMiniAppShortcutIntent()
        #expect(intent.inputType == .text && intent.input == "" && !intent.allowLongRunning)
        #expect(intent.jsonFile == nil)
        #expect(intent.textItems == nil && intent.integerItems == nil && intent.numberItems == nil && intent.booleanItems == nil)
        #expect(MiniAppsShortcutInputType(rawValue: "text") == .text)
        #expect(MiniAppsShortcutInputType(rawValue: "json") == .json)
        #expect(MiniAppsShortcutInputType(rawValue: "jsonFile") == .jsonFile)
        for type in [MiniAppsShortcutInputType.textList, .integerList, .numberList, .booleanList] {
            intent.inputType = type
            #expect(try intent.decodedInputValue() == .array([]))
        }
        intent.textItems = []; intent.integerItems = []; intent.numberItems = []; intent.booleanItems = []
        for type in [MiniAppsShortcutInputType.textList, .integerList, .numberList, .booleanList] {
            intent.inputType = type
            #expect(try intent.decodedInputValue() == .array([]))
        }
    }

    @Test func legacyInputBranchesKeepTextJSONAndFileSemantics() throws {
        var intent = HanlinRunMiniAppShortcutIntent()
        intent.input = "{}"
        intent.numberItems = [.infinity] // Unselected native inputs cannot reject legacy text.
        #expect(try intent.decodedInputValue() == .string("{}"))
        intent.inputType = .json
        intent.input = #"{"עברית":[true,7,null,{"nested":[]}]}"#
        let expected = HanlinValue.object(["עברית": .array([.bool(true), .integer(7), .null, .object(["nested": .array([])])])])
        #expect(try intent.decodedInputValue() == expected)
        intent.inputType = .jsonFile
        #expect(throws: MiniAppsShortcutError.self) { try intent.decodedInputValue() }
        intent.jsonFile = IntentFile(data: Data([0xff]), filename: "invalid.json", type: .json)
        #expect(throws: MiniAppsShortcutError.self) { try intent.decodedInputValue() }
        intent.jsonFile = IntentFile(data: Data(intent.input.utf8), filename: "input.json", type: .json)
        #expect(try intent.decodedInputValue() == expected)
    }

    @Test(arguments: ["en", "he", "zh-Hans"])
    func nativeListLabelsLoadActualHostTranslations(language: String) throws {
        let keys = ["Text List", "Integer List", "Number List", "Boolean List"]
        let expected = [
            "en": keys,
            "he": ["רשימת טקסט", "רשימת מספרים שלמים", "רשימת מספרים עשרוניים", "רשימת ערכי אמת ושקר"],
            "zh-Hans": ["文本列表", "整数列表", "数值列表", "布尔值列表"]
        ]
        let localeURL = try #require(Bundle.main.url(forResource: language, withExtension: "lproj"))
        let bundle = try #require(Bundle(url: localeURL))
        let values = try #require(expected[language])
        for (key, value) in zip(keys, values) {
            #expect(bundle.localizedString(forKey: key, value: nil, table: "HanlinAppIntents") == value)
        }
    }


    // This public entry point resolves Bundle.main's real AppGroup. The owner
    // must admit a fresh host after original startup completes and all other
    // namespace consumers are quiescent. The input binds, never redirects, it.
    // Without that admission input this case is visibly skipped, not passed.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["HANLIN_TEST_OWNED_LEGACY_INTENT_STORE_ROOT"] != nil))
    func preCancelledLegacyPublicIntentDoesNotEnqueueInFreshOwnedHost() async throws {
        let expectedRoot = try #require(ProcessInfo.processInfo.environment["HANLIN_TEST_OWNED_LEGACY_INTENT_STORE_ROOT"])
        try #require(expectedRoot.hasPrefix("/") &&
            URL(filePath: expectedRoot).standardizedFileURL.path == expectedRoot,
            "The admitted host input must name its actual absolute store root.")
        let configuration = try HanlinExtensionHostConfiguration.load()
        let originalProduct = HanlinExtensionHostConfiguration.miniapps
        try #require(configuration.appGroupIdentifier == originalProduct.appGroupIdentifier &&
            configuration.storageNamespace == originalProduct.storageNamespace,
            "Use the original configured MiniApps host, not a replacement group or namespace.")
        let publicStore = try HanlinScriptExtensionStore()
        let actualRoot = publicStore.root.resolvingSymlinksInPath().standardizedFileURL.path
        try #require(actualRoot == expectedRoot, "The input is a binding check, not a store override.")
        let namespace = URL(filePath: actualRoot, directoryHint: .isDirectory)
        let identity = try command().invocation.identity
        let entity = HanlinScriptActionEntity(
            id: "\(identity.packageID.rawValue)::\(identity.entrypointID)::probe",
            displayName: "Pre-cancelled original intent", identity: identity)
        let intent = HanlinRunScriptActionIntent(action: entity, input: "pre-cancelled")
        let before = try initializedLegacyNamespaceSnapshot(namespace)
        let observed = try await Task { () async throws -> (wasCancelled: Bool, threwCancellation: Bool) in
            withUnsafeCurrentTask { $0?.cancel() }
            let wasCancelled = Task.isCancelled
            // No throwing cancellation probe occurs here. The public method
            // itself must reject this already-cancelled task.
            do {
                _ = try await intent.perform()
                return (wasCancelled, false)
            } catch is CancellationError {
                return (wasCancelled, true)
            }
        }.value
        let after = try initializedLegacyNamespaceSnapshot(namespace)
        #expect(observed.wasCancelled)
        #expect(observed.threwCancellation, "The public legacy perform() must throw CancellationError.")
        #expect(after == before,
            "A pre-cancelled public invocation must not add, change or remove namespace content.")
        // Snapshots release the original lock before perform(), so a baseline
        // enqueue remains real and visible. No public-store evidence is deleted.
    }

    private struct LegacyNamespaceEntry: Equatable {
        let path: String
        let kind: String
        let mode: mode_t
        let bytes: Int64
        let sha256: String?
    }

    // Read-only fixture custody under the store's original advisory lock.
    // The owner must separately establish completed startup and quiescence.
    private func initializedLegacyNamespaceSnapshot(_ root: URL) throws -> [LegacyNamespaceEntry] {
        let maximumEntries = 128
        let maximumBytes = 1_048_576
        let maximumDepth = 8
        var entries: [LegacyNamespaceEntry] = []
        var observed: [(URL, stat)] = []
        var totalBytes = 0

        func information(_ url: URL) throws -> stat {
            var value = stat()
            guard Darwin.lstat(url.path, &value) == 0 else {
                throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
            }
            return value
        }
        func sameIdentity(_ lhs: stat, _ rhs: stat) -> Bool {
            lhs.st_dev == rhs.st_dev && lhs.st_ino == rhs.st_ino &&
                lhs.st_mode == rhs.st_mode && lhs.st_nlink == rhs.st_nlink &&
                lhs.st_uid == rhs.st_uid && lhs.st_gid == rhs.st_gid &&
                lhs.st_size == rhs.st_size &&
                lhs.st_mtimespec.tv_sec == rhs.st_mtimespec.tv_sec &&
                lhs.st_mtimespec.tv_nsec == rhs.st_mtimespec.tv_nsec &&
                lhs.st_ctimespec.tv_sec == rhs.st_ctimespec.tv_sec &&
                lhs.st_ctimespec.tv_nsec == rhs.st_ctimespec.tv_nsec
        }

        let rootBefore = try information(root)
        try #require((rootBefore.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR),
                     "The admitted initialized public store must be a real directory.")
        let lockURL = root.appending(path: ".transaction.lock", directoryHint: .notDirectory)
        let lockBefore = try information(lockURL)
        try #require((lockBefore.st_mode & mode_t(S_IFMT)) == mode_t(S_IFREG) &&
                     lockBefore.st_nlink == 1, "Use the original existing regular transaction lock.")
        let lockDescriptor = Darwin.open(lockURL.path, O_RDWR | O_NOFOLLOW | O_NONBLOCK)
        guard lockDescriptor >= 0 else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }
        defer { _ = Darwin.close(lockDescriptor) }
        var openedLock = stat()
        try #require(Darwin.fstat(lockDescriptor, &openedLock) == 0 &&
                     sameIdentity(lockBefore, openedLock), "The transaction lock changed.")
        guard Darwin.flock(lockDescriptor, LOCK_EX | LOCK_NB) == 0 else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }
        defer { _ = Darwin.flock(lockDescriptor, LOCK_UN) }
        try #require(sameIdentity(rootBefore, try information(root)),
                     "The admitted root changed before snapshot custody.")

        func visit(_ url: URL, relativePath: String, depth: Int) throws {
            try #require(depth <= maximumDepth && entries.count < maximumEntries,
                         "The isolated namespace exceeds the fixture's entry/depth bounds.")
            let before = try information(url)
            let type = before.st_mode & mode_t(S_IFMT)
            try #require(type == mode_t(S_IFDIR) || type == mode_t(S_IFREG),
                         "Links and other non-regular namespace entries are not admitted.")
            let flags = O_RDONLY | O_NOFOLLOW | O_NONBLOCK |
                (type == mode_t(S_IFDIR) ? O_DIRECTORY : 0)
            let descriptor = Darwin.open(url.path, flags)
            guard descriptor >= 0 else {
                throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
            }
            defer { _ = Darwin.close(descriptor) }
            var opened = stat()
            try #require(Darwin.fstat(descriptor, &opened) == 0 && sameIdentity(before, opened),
                         "The namespace entry changed while opening it.")

            if type == mode_t(S_IFDIR) {
                entries.append(.init(path: relativePath, kind: "directory",
                                     mode: before.st_mode & 0o7777, bytes: 0, sha256: nil))
                let enumerationDescriptor = Darwin.dup(descriptor)
                guard enumerationDescriptor >= 0 else {
                    throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
                }
                guard let directory = Darwin.fdopendir(enumerationDescriptor) else {
                    let failure = errno
                    _ = Darwin.close(enumerationDescriptor)
                    throw NSError(domain: NSPOSIXErrorDomain, code: Int(failure))
                }
                defer { _ = Darwin.closedir(directory) }
                while true {
                    errno = 0
                    guard let item = Darwin.readdir(directory) else {
                        guard errno == 0 else {
                            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
                        }
                        break
                    }
                    let capacity = MemoryLayout.size(ofValue: item.pointee.d_name)
                    let name = withUnsafePointer(to: &item.pointee.d_name) {
                        $0.withMemoryRebound(to: CChar.self, capacity: capacity) {
                            String(validatingCString: $0)
                        }
                    }
                    let component = try #require(name, "A namespace entry is not a valid filename.")
                    if component == "." || component == ".." { continue }
                    try #require(!component.isEmpty && !component.contains("/"),
                                 "A namespace entry is not one path component.")
                    let child = relativePath == "." ? component : relativePath + "/" + component
                    try visit(url.appendingPathComponent(component), relativePath: child, depth: depth + 1)
                }
            } else {
                try #require(before.st_nlink == 1 && before.st_size >= 0 &&
                             before.st_size <= Int64(maximumBytes - totalBytes),
                             "Hard links or excessive regular-file bytes are not admitted.")
                var bytes = Data()
                var buffer = [UInt8](repeating: 0, count: 4096)
                while true {
                    let count = buffer.withUnsafeMutableBytes {
                        Darwin.read(descriptor, $0.baseAddress, $0.count)
                    }
                    guard count >= 0 else {
                        throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
                    }
                    if count == 0 { break }
                    try #require(bytes.count + count <= Int(before.st_size),
                                 "A regular file grew during the bounded read.")
                    bytes.append(contentsOf: buffer.prefix(count))
                }
                try #require(bytes.count == Int(before.st_size), "A regular file became incomplete.")
                totalBytes += bytes.count
                let digest = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
                entries.append(.init(path: relativePath, kind: "file",
                                     mode: before.st_mode & 0o7777,
                                     bytes: Int64(bytes.count), sha256: digest))
            }
            var after = stat()
            try #require(Darwin.fstat(descriptor, &after) == 0 && sameIdentity(before, after) &&
                         sameIdentity(before, try information(url)),
                         "A namespace entry changed during snapshot custody.")
            observed.append((url, before))
        }

        try visit(root, relativePath: ".", depth: 0)
        for (url, original) in observed {
            try #require(sameIdentity(original, try information(url)),
                         "A namespace entry changed before the snapshot completed.")
        }
        try #require(sameIdentity(lockBefore, try information(lockURL)),
                     "The original transaction lock changed.")
        return entries.sorted { $0.path < $1.path }
    }

    private func command(foreground: Bool = false) throws -> HanlinScriptResumeCommand {
        .init(invocation: .init(identity: .init(
            installedPackageID: try .init(validating: "installed.shortcut"), packageID: try .init(validating: "test.shortcut"),
            generation: 1, entrypointID: "app.intent"), entityID: "probe",
            continueInForeground: foreground,
            delivery: .init(appID: try .init(validating: "test.shortcut"), source: .shortcuts,
                            expiresAt: .now.addingTimeInterval(600), canPresentUI: foreground)))
    }
}
