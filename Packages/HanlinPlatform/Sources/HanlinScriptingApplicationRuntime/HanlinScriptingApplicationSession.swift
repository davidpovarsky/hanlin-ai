@preconcurrency import JavaScriptCore
import CoreFoundation
import CryptoKit
import Foundation
import HanlinPlatformContracts
import HanlinMiniAppCore
import HanlinScriptUI

public enum HanlinScriptingEntrypointContext: Equatable, Sendable {
    case application
    case intent(HanlinScriptingIntentInput = .init())
    case widget(family: String, parameter: String = "")
    case appIntentRegistration
    case embeddedResult(handler: String, payloadJSON: String, resultReference: String?, ownerID: String)
}

public enum HanlinScriptingShortcutParameter: Equatable, Sendable {
    case text(String)
    case json(HanlinValue)
    case fileURL(String)
}

public struct HanlinScriptingIntentInput: Equatable, Sendable {
    public let shortcutParameter: HanlinScriptingShortcutParameter?
    public let texts: [String]?
    public let urls: [String]?
    public let imagePaths: [String]?
    public let fileURLs: [String]?

    public init(
        shortcutParameter: HanlinScriptingShortcutParameter? = nil,
        texts: [String]? = nil,
        urls: [String]? = nil,
        imagePaths: [String]? = nil,
        fileURLs: [String]? = nil
    ) {
        self.shortcutParameter = shortcutParameter
        self.texts = texts
        self.urls = urls
        self.imagePaths = imagePaths
        self.fileURLs = fileURLs
    }

    fileprivate func json() throws -> String {
        var object: [String: Any] = [:]
        switch shortcutParameter {
        case let .text(value):
            object["shortcutParameter"] = ["type": "text", "value": value]
        case let .json(value):
            let data = try value.jsonValue(destination: .javaScriptBinary64).canonicalJSONData()
            object["shortcutParameter"] = [
                "type": "json",
                "value": try JSONSerialization.jsonObject(with: data)
            ]
        case let .fileURL(value):
            object["shortcutParameter"] = ["type": "fileURL", "value": value]
        case nil:
            break
        }
        if let texts { object["textsParameter"] = texts }
        if let urls { object["urlsParameter"] = urls }
        if let imagePaths { object["imagePathsParameter"] = imagePaths }
        if let fileURLs { object["fileURLsParameter"] = fileURLs }
        let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        return String(decoding: data, as: UTF8.self)
    }
}

public struct HanlinScriptingWidgetPresentation: Equatable, Sendable {
    public let root: HanlinScriptUINode
    public let reloadDate: Date?

    public init(root: HanlinScriptUINode, reloadDate: Date?) {
        self.root = root
        self.reloadDate = reloadDate
    }
}

public struct HanlinScriptingAppIntentRegistration: Equatable, Sendable {
    public let name: String
    public let protocolName: String

    public init(name: String, protocolName: String) {
        self.name = name
        self.protocolName = protocolName
    }
}

public enum HanlinScriptingStorageCheckpointError: Error, Equatable, Sendable {
    case busy
}

@MainActor
public final class HanlinScriptingApplicationSession {
    private static var pendingDisposals: [String: Int] = [:]
    private static let liveSessions = NSHashTable<HanlinScriptingApplicationSession>.weakObjects()
    private static var storageCheckpoints: [UUID: String] = [:]
    private let productStoragePath: String

    /// Admission follows the real storage root. Isolated preview/test stores
    /// neither block nor bypass a checkpoint for the production store.
    public static func beginStorageCheckpoint(dataRoot: URL) throws -> UUID {
        let path = dataRoot.resolvingSymlinksInPath().standardizedFileURL.path
        guard !storageCheckpoints.values.contains(where: { overlaps($0, path) }),
              !pendingDisposals.keys.contains(where: { overlaps($0, path) }),
              !liveSessions.allObjects.contains(where: {
                  !$0.disposed && overlaps($0.productStoragePath, path)
              }) else {
            throw HanlinScriptingStorageCheckpointError.busy
        }
        let token = UUID()
        storageCheckpoints[token] = path
        return token
    }

    public static func endStorageCheckpoint(_ token: UUID) {
        storageCheckpoints[token] = nil
    }

    private static func overlaps(_ lhs: String, _ rhs: String) -> Bool {
        lhs == rhs || lhs.hasPrefix(rhs + "/") || rhs.hasPrefix(lhs + "/")
    }

    /// Cancellation is not completed cleanup: native tasks and SQLite owners
    /// must finish before their storage root becomes eligible for a checkpoint.
    public static var hasPendingDisposals: Bool { !pendingDisposals.isEmpty }

    public let model: HanlinScriptUIModel
    public private(set) var widgetPresentation: HanlinScriptingWidgetPresentation?
    public private(set) var appIntentRegistrations: [HanlinScriptingAppIntentRegistration] = []
    public private(set) var requestedWidgetReload = false
    public private(set) var scriptDidExit = false
    public private(set) var scriptResult: HanlinValue?

    public struct EmbeddedInput: Equatable, Sendable {
        public let handler: String
        public let payloadJSON: String
        public let resultReference: String?
        public let ownerID: String

        public init(handler: String, payloadJSON: String, resultReference: String?, ownerID: String) {
            self.handler = handler
            self.payloadJSON = payloadJSON
            self.resultReference = resultReference
            self.ownerID = ownerID
        }
    }

    public var embeddedInput: EmbeddedInput? {
        if case let .embeddedResult(handler, payloadJSON, resultReference, ownerID) = entrypointContext {
            return EmbeddedInput(handler: handler, payloadJSON: payloadJSON, resultReference: resultReference, ownerID: ownerID)
        }
        return nil
    }

    private let context: JSContext
    private let virtualMachine: JSVirtualMachine
    private let storage: HanlinScriptingPackageStorage
    private let fileSystem: HanlinScriptingPackageFileSystem
    private let filesAllowed: Bool
    private let sqliteStore: HanlinScriptingSQLiteStore
    // Weak JavaScript ownership; never add a managed reference that roots the object.
    private var sqliteOwners: [String: JSManagedValue] = [:]
    var openSQLiteDatabaseCount: Int { sqliteStore.openDatabaseCount }
    private let networkAllowed: Bool
    private let networkLoader: HanlinScriptingNetworkLoader
    private let locationAllowed: Bool
    private let locationLoader: HanlinScriptingLocationLoader
    private let healthAllowed: Bool
    private let healthDataAvailable: Bool
    private let healthStatisticsLoader: HanlinScriptingHealthStatisticsLoader
    private let healthActivitySummariesLoader: HanlinScriptingHealthActivitySummariesLoader
    private let healthWorkoutsLoader: HanlinScriptingHealthWorkoutsLoader
    private let notificationsAllowed: Bool
    private let notificationLoader: HanlinScriptingNotificationLoader
    private let remindersAllowed: Bool
    private let reminderLoader: HanlinScriptingReminderLoader
    private let photosAllowed: Bool
    private let pasteboardAllowed: Bool
    private let openURLAllowed: Bool
    private let assistantAllowed: Bool
    private let assistantLoader: HanlinScriptingAssistantLoader
    private let liveActivityAllowed: Bool
    private let liveActivityLoader: HanlinScriptingLiveActivityLoader
    private let deviceSnapshot: HanlinScriptingDeviceSnapshot
    private let systemLoader: HanlinScriptingSystemLoader
    private let systemUILoader: HanlinScriptingSystemUILoader
    private let imageJPEGEncoder: HanlinScriptingImageJPEGEncoder
    private let entrypointContext: HanlinScriptingEntrypointContext
    private var nativeTasks: [String: Task<Void, Never>] = [:]
    private var appIntentResults: [String: Result<HanlinValue?, any Error>] = [:]
    private var disposed = false

    public init(
        installedPackageID: HanlinInstalledPackageID,
        canonicalAppID: HanlinAppID? = nil,
        program: String,
        filename: String,
        entrypointContext: HanlinScriptingEntrypointContext = .application,
        storageAllowed: Bool,
        filesAllowed: Bool = false,
        networkAllowed: Bool = false,
        runtimeRoot: URL? = nil,
        packageSourceDirectory: URL? = nil,
        networkLoader: @escaping HanlinScriptingNetworkLoader = HanlinScriptingURLSessionLoader.load,
        locationAllowed: Bool = false,
        locationLoader: @escaping HanlinScriptingLocationLoader = HanlinScriptingUnavailableLocationLoader.load,
        healthAllowed: Bool = false,
        healthDataAvailable: Bool = false,
        healthStatisticsLoader: @escaping HanlinScriptingHealthStatisticsLoader = HanlinScriptingUnavailableHealthStatisticsLoader.load,
        healthActivitySummariesLoader: @escaping HanlinScriptingHealthActivitySummariesLoader = HanlinScriptingUnavailableHealthActivitySummariesLoader.load,
        healthWorkoutsLoader: @escaping HanlinScriptingHealthWorkoutsLoader = HanlinScriptingUnavailableHealthWorkoutsLoader.load,
        notificationsAllowed: Bool = false,
        notificationLoader: @escaping HanlinScriptingNotificationLoader = HanlinScriptingUnavailableNotificationLoader.load,
        remindersAllowed: Bool = false,
        reminderLoader: @escaping HanlinScriptingReminderLoader = HanlinScriptingUnavailableReminderLoader.load,
        photosAllowed: Bool = false,
        pasteboardAllowed: Bool = false,
        openURLAllowed: Bool = false,
        assistantAllowed: Bool = false,
        assistantLoader: @escaping HanlinScriptingAssistantLoader = HanlinScriptingUnavailableAssistantLoader.load,
        liveActivityAllowed: Bool = false,
        liveActivityLoader: @escaping HanlinScriptingLiveActivityLoader = HanlinScriptingUnavailableLiveActivityLoader.load,
        deviceSnapshot: HanlinScriptingDeviceSnapshot = .unavailable,
        systemLoader: @escaping HanlinScriptingSystemLoader = HanlinScriptingUnavailableSystemLoader.load,
        systemUILoader: @escaping HanlinScriptingSystemUILoader = HanlinScriptingUnavailableSystemUILoader.load,
        imageJPEGEncoder: @escaping HanlinScriptingImageJPEGEncoder = HanlinScriptingUnavailableImageJPEGEncoder.encode
    ) throws {
        let storageRoot = try runtimeRoot.map { $0.appending(path: "MiniApps", directoryHint: .isDirectory) }
            ?? HanlinMiniAppDataStore.applicationSupportRoot()
        let storagePath = storageRoot.resolvingSymlinksInPath().standardizedFileURL.path
        productStoragePath = storagePath
        guard !Self.storageCheckpoints.values.contains(where: { Self.overlaps($0, storagePath) }) else {
            throw HanlinScriptingStorageCheckpointError.busy
        }
        guard let virtualMachine = JSVirtualMachine(),
              let context = JSContext(virtualMachine: virtualMachine) else {
            throw HanlinScriptingApplicationError.runtimeInitializationFailed
        }
        self.virtualMachine = virtualMachine
        self.context = context
        storage = try HanlinScriptingPackageStorage(
            installedPackageID: installedPackageID,
            canonicalAppID: canonicalAppID,
            allowed: storageAllowed,
            runtimeRoot: runtimeRoot
        )
        fileSystem = try HanlinScriptingPackageFileSystem(
            installedPackageID: installedPackageID.rawValue,
            allowed: filesAllowed,
            runtimeRoot: runtimeRoot,
            packageSourceDirectory: packageSourceDirectory
        )
        self.filesAllowed = filesAllowed
        sqliteStore = HanlinScriptingSQLiteStore(fileSystem: fileSystem)
        self.networkAllowed = networkAllowed
        self.networkLoader = networkLoader
        self.locationAllowed = locationAllowed
        self.locationLoader = locationLoader
        self.healthAllowed = healthAllowed
        self.healthDataAvailable = healthDataAvailable
        self.healthStatisticsLoader = healthStatisticsLoader
        self.healthActivitySummariesLoader = healthActivitySummariesLoader
        self.healthWorkoutsLoader = healthWorkoutsLoader
        self.notificationsAllowed = notificationsAllowed
        self.notificationLoader = notificationLoader
        self.remindersAllowed = remindersAllowed
        self.reminderLoader = reminderLoader
        self.photosAllowed = photosAllowed
        self.pasteboardAllowed = pasteboardAllowed
        self.openURLAllowed = openURLAllowed
        self.assistantAllowed = assistantAllowed
        self.assistantLoader = assistantLoader
        self.liveActivityAllowed = liveActivityAllowed
        self.liveActivityLoader = liveActivityLoader
        self.deviceSnapshot = deviceSnapshot
        self.systemLoader = systemLoader
        self.systemUILoader = systemUILoader
        self.imageJPEGEncoder = imageJPEGEncoder
        self.entrypointContext = entrypointContext

        let router = HanlinScriptingUIEventRouter()
        model = HanlinScriptUIModel(root: .init(kind: .fragment)) { handlerID, payload in
            router.dispatch(handlerID: handlerID, payload: payload)
        }
        router.session = self
        Self.liveSessions.add(self)

        do {
            installNativeBridges()
            try evaluate(HanlinScriptingApplicationScript.bootstrap, filename: "hanlin-scripting-ui-runtime.js")
            try evaluate(program, filename: filename)
            switch entrypointContext {
            case .application, .embeddedResult:
                guard context.objectForKeyedSubscript("__hanlinHasPresentedUI")?.toBool() == true else {
                    throw HanlinScriptingApplicationError.missingPresentedUI
                }
            case .intent:
                break
            case .widget:
                guard widgetPresentation != nil else {
                    throw HanlinScriptingApplicationError.missingWidgetPresentation
                }
            case .appIntentRegistration:
                break
            }
        } catch {
            dispose()
            throw error
        }
    }

    public func dispatch(handlerID: String, payload: HanlinValue) {
        guard !disposed,
              let payloadJSON = try? payload.jsonValue(destination: .javaScriptBinary64).canonicalJSONData(),
              let payloadString = String(data: payloadJSON, encoding: .utf8),
              let handlerLiteral = Self.javaScriptLiteral(handlerID),
              let payloadLiteral = Self.javaScriptLiteral(payloadString) else { return }
        do {
            try evaluate(
                "globalThis.__hanlinDispatch(\(handlerLiteral), \(payloadLiteral));",
                filename: "hanlin-event.js"
            )
        } catch {
            // Runtime errors remain contained to this package session. The UI keeps
            // its last valid tree rather than replacing it with an unsafe partial tree.
        }
    }

    public func invokeAppIntent(name: String, parameters: HanlinValue) async throws -> HanlinValue? {
        guard case .appIntentRegistration = entrypointContext,
              appIntentRegistrations.contains(where: { $0.name == name }),
              let parametersData = try? parameters.jsonValue(destination: .javaScriptBinary64).canonicalJSONData(),
              let parametersJSON = String(data: parametersData, encoding: .utf8),
              let nameLiteral = Self.javaScriptLiteral(name),
              let parametersLiteral = Self.javaScriptLiteral(parametersJSON) else {
            throw HanlinScriptingApplicationError.unknownAppIntent
        }
        let requestID = UUID().uuidString.lowercased()
        guard let requestLiteral = Self.javaScriptLiteral(requestID) else {
            throw HanlinScriptingApplicationError.unknownAppIntent
        }
        try evaluate(
            "globalThis.__hanlinInvokeAppIntent(\(requestLiteral), \(nameLiteral), \(parametersLiteral));",
            filename: "hanlin-app-intent.js"
        )
        await waitForNativeQuiescence()
        try evaluate("void 0;", filename: "hanlin-app-intent-quiescence.js")
        guard let result = appIntentResults.removeValue(forKey: requestID) else {
            throw HanlinScriptingApplicationError.appIntentDidNotComplete
        }
        return try result.get()
    }

    func waitForNativeQuiescence() async {
        var consecutiveIdleDrains = 0
        while consecutiveIdleDrains < 3 {
            while let task = nativeTasks.values.first {
                await task.value
            }
            try? evaluate("void 0;", filename: "hanlin-native-quiescence.js")
            if nativeTasks.isEmpty {
                consecutiveIdleDrains += 1
                await Task.yield()
            } else {
                consecutiveIdleDrains = 0
            }
        }
    }

    public func dismiss() {
        guard !disposed else { return }
        context.evaluateScript("globalThis.__hanlinDismiss?.();")
        dispose()
    }

    public func dispose() {
        guard !disposed else { return }
        disposed = true
        sqliteStore.requestStop()
        sqliteOwners.removeAll()
        let closingSQLiteStore = sqliteStore
        // A running C query must not block MainActor during disposal. Retain
        // cancelled task owners until they actually finish, so a checkpoint
        // cannot mistake cancellation for completed filesystem/SQLite cleanup.
        let closingNativeTasks = Array(nativeTasks.values)
        let closingStoragePath = productStoragePath
        Self.pendingDisposals[closingStoragePath, default: 0] += 1
        Task.detached {
            closingSQLiteStore.closeAll()
            for task in closingNativeTasks { await task.value }
            await MainActor.run {
                let remaining = (Self.pendingDisposals[closingStoragePath] ?? 1) - 1
                Self.pendingDisposals[closingStoragePath] = remaining > 0 ? remaining : nil
            }
        }
        context.evaluateScript("globalThis.__hanlinDispose?.();")
        nativeTasks.values.forEach { $0.cancel() }
        nativeTasks.removeAll(keepingCapacity: false)
        appIntentResults.removeAll(keepingCapacity: false)
        fileSystem.stopAccessingExternalURLs()
        context.exceptionHandler = nil
        context.setObject(nil, forKeyedSubscript: "__hanlinNativeRender" as NSString)
        context.setObject(nil, forKeyedSubscript: "__hanlinNativeStorageSync" as NSString)
        context.setObject(nil, forKeyedSubscript: "__hanlinNativeFileInfo" as NSString)
        context.setObject(nil, forKeyedSubscript: "__hanlinNativeFileSync" as NSString)
        context.setObject(nil, forKeyedSubscript: "__hanlinNativeImageJPEG" as NSString)
        context.setObject(nil, forKeyedSubscript: "__hanlinNativeCrypto" as NSString)
        context.setObject(nil, forKeyedSubscript: "__hanlinNativeAsync" as NSString)
        context.setObject(nil, forKeyedSubscript: "__hanlinNativeSQLiteOwner" as NSString)
        context.setObject(nil, forKeyedSubscript: "__hanlinNativeAssistantAvailable" as NSString)
        context.setObject(nil, forKeyedSubscript: "__hanlinNativeAssistantStart" as NSString)
        context.setObject(nil, forKeyedSubscript: "__hanlinCancelNative" as NSString)
        context.setObject(nil, forKeyedSubscript: "__hanlinNativeDeviceSnapshot" as NSString)
        context.setObject(nil, forKeyedSubscript: "__hanlinNativeHealthDataAvailable" as NSString)
        context.setObject(nil, forKeyedSubscript: "__hanlinNativeWidgetPresent" as NSString)
        context.setObject(nil, forKeyedSubscript: "__hanlinNativeWidgetReloadAll" as NSString)
        context.setObject(nil, forKeyedSubscript: "__hanlinNativeAppIntentRegister" as NSString)
        context.setObject(nil, forKeyedSubscript: "__hanlinNativeAppIntentComplete" as NSString)
        context.setObject(nil, forKeyedSubscript: "__hanlinNativeScriptExit" as NSString)
        context.setObject(nil, forKeyedSubscript: "__hanlinNativeIntentInputJSON" as NSString)
        context.setObject(nil, forKeyedSubscript: "__hanlinNativeEntrypointKind" as NSString)
        context.setObject(nil, forKeyedSubscript: "__hanlinNativeWidgetFamily" as NSString)
        context.setObject(nil, forKeyedSubscript: "__hanlinNativeWidgetParameter" as NSString)
        context.setObject(nil, forKeyedSubscript: "__hanlinNativeEmbeddedHandler" as NSString)
        context.setObject(nil, forKeyedSubscript: "__hanlinNativeEmbeddedPayloadJSON" as NSString)
        context.setObject(nil, forKeyedSubscript: "__hanlinNativeEmbeddedResultReference" as NSString)
        context.setObject(nil, forKeyedSubscript: "__hanlinNativeEmbeddedOwnerID" as NSString)
    }

    private func collectUnusedSQLiteOwners() {
        let unused = sqliteOwners.compactMap { $0.value.value == nil ? $0.key : nil }
        guard !unused.isEmpty else { return }
        for handle in unused { sqliteOwners.removeValue(forKey: handle) }
        let store = sqliteStore
        Task.detached { store.release(handles: unused) }
    }

    private func installNativeBridges() {
        let sqliteOwner: @convention(block) (String, JSValue) -> Void = { [weak self] handle, owner in
            guard let self, !self.disposed, owner.isObject else { return }
            self.collectUnusedSQLiteOwners()
            self.sqliteOwners[handle] = JSManagedValue(value: owner)
        }
        context.setObject(sqliteOwner, forKeyedSubscript: "__hanlinNativeSQLiteOwner" as NSString)
        let render: @convention(block) (String) -> Void = { [weak self] json in
            guard let self, !self.disposed,
                  json.utf8.count <= 1_048_576,
                  let data = json.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data),
                  let node = try? Self.decodeNode(object, depth: 0) else { return }
            try? self.model.apply(.render(node))
        }
        let storageSync: @convention(block) (String, String) -> String = { [storage] operation, json in
            do {
                let payload = try HanlinScriptingNativeJSON.decodeObject(json, maximumBytes: nil)
                return HanlinScriptingNativeJSON.success(try storage.perform(operation: operation, payload: payload))
            } catch let error as HanlinScriptingNativeError {
                return HanlinScriptingNativeJSON.failure(error)
            } catch {
                return HanlinScriptingNativeJSON.failure(HanlinScriptingNativeError(
                    name: "Error", code: "storage_failure", message: error.localizedDescription
                ))
            }
        }
        let fileInfo: @convention(block) () -> String = { [fileSystem] in
            HanlinScriptingNativeJSON.success(fileSystem.publicDirectories)
        }
        let fileSync: @convention(block) (String, String) -> String = { [fileSystem] operation, json in
            do {
                let payload = try HanlinScriptingNativeJSON.decodeObject(json)
                return HanlinScriptingNativeJSON.success(
                    try fileSystem.perform(operation: operation, payload: payload)
                )
            } catch {
                return HanlinScriptingNativeJSON.failure(error)
            }
        }
        let nativeAsync: @convention(block) (String, String, String) -> Void = {
            [weak self] requestID, operation, json in
            self?.enqueueNativeRequest(id: requestID, operation: operation, payloadJSON: json)
        }
        let imageJPEG: @convention(block) (String, Double) -> String = {
            [imageJPEGEncoder] base64, quality in
            do {
                guard quality.isFinite, (0 ... 1).contains(quality),
                      let data = Data(base64Encoded: base64), !data.isEmpty,
                      data.count <= 64 * 1_024 * 1_024 else {
                    throw HanlinScriptingNativeError(
                        name: "TypeError", code: "invalid_image",
                        message: "The image or compression quality is invalid."
                    )
                }
                let encoded = try imageJPEGEncoder(data, quality)
                guard !encoded.isEmpty, encoded.count <= 64 * 1_024 * 1_024 else {
                    throw HanlinScriptingNativeError(
                        name: "Error", code: "image_encoding_failed",
                        message: "The image could not be encoded as JPEG."
                    )
                }
                return HanlinScriptingNativeJSON.success(encoded.base64EncodedString())
            } catch {
                return HanlinScriptingNativeJSON.failure(error)
            }
        }
        let crypto: @convention(block) (String, String) -> String = { operation, json in
            do {
                return HanlinScriptingNativeJSON.success(try Self.performCrypto(operation: operation, json: json))
            } catch {
                return HanlinScriptingNativeJSON.failure(error)
            }
        }
        let assistantStart: @convention(block) (String, String) -> Void = {
            [weak self] requestID, json in
            self?.enqueueAssistantRequest(id: requestID, payloadJSON: json)
        }
        let cancelNative: @convention(block) (String) -> Void = { [weak self] requestID in
            self?.nativeTasks[requestID]?.cancel()
        }
        let widgetPresent: @convention(block) (String) -> Bool = { [weak self] json in
            guard let self, !self.disposed, json.utf8.count <= 1_048_576,
                  case .widget = self.entrypointContext,
                  let data = json.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let rootObject = object["root"],
                  let root = try? Self.decodeNode(rootObject, depth: 0) else { return false }
            let milliseconds = (object["reloadDate"] as? NSNumber)?.doubleValue
            self.widgetPresentation = .init(
                root: root,
                reloadDate: milliseconds.map { Date(timeIntervalSince1970: $0 / 1_000) }
            )
            return true
        }
        let widgetReloadAll: @convention(block) () -> Void = { [weak self] in
            self?.requestedWidgetReload = true
        }
        let appIntentRegister: @convention(block) (String) -> Bool = { [weak self] json in
            guard let self, !self.disposed,
                  case .appIntentRegistration = self.entrypointContext,
                  json.utf8.count <= 16_384,
                  let data = json.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let name = object["name"] as? String,
                  let protocolName = object["protocol"] as? String,
                  !name.isEmpty, name.utf8.count <= 256,
                  !protocolName.isEmpty, protocolName.utf8.count <= 128,
                  !self.appIntentRegistrations.contains(where: { $0.name == name }) else { return false }
            self.appIntentRegistrations.append(.init(name: name, protocolName: protocolName))
            return true
        }
        let appIntentComplete: @convention(block) (String, Bool, String) -> Void = {
            [weak self] requestID, succeeded, json in
            guard let self, !self.disposed, requestID.utf8.count <= 128,
                  self.appIntentResults[requestID] == nil else { return }
            if succeeded {
                guard json.utf8.count <= 1_048_576,
                      let data = json.data(using: .utf8),
                      let object = try? JSONSerialization.jsonObject(with: data),
                      let value = try? Self.bridgeValue(object, depth: 0) else {
                    self.appIntentResults[requestID] = .failure(HanlinScriptingApplicationError.invalidAppIntentResult)
                    return
                }
                self.appIntentResults[requestID] = .success(value)
            } else {
                self.appIntentResults[requestID] = .failure(
                    HanlinScriptingApplicationError.appIntentFailed(String(json.prefix(512)))
                )
            }
        }
        let scriptExit: @convention(block) (String) -> Bool = { [weak self] json in
            guard let self, !self.disposed, !self.scriptDidExit,
                  json.utf8.count <= 16 * 1_024 * 1_024,
                  let data = json.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data),
                  let value = try? Self.bridgeValue(object, depth: 0) else { return false }
            self.scriptResult = value
            self.scriptDidExit = true
            return true
        }
        context.setObject(render, forKeyedSubscript: "__hanlinNativeRender" as NSString)
        context.setObject(storageSync, forKeyedSubscript: "__hanlinNativeStorageSync" as NSString)
        context.setObject(fileInfo, forKeyedSubscript: "__hanlinNativeFileInfo" as NSString)
        context.setObject(fileSync, forKeyedSubscript: "__hanlinNativeFileSync" as NSString)
        context.setObject(imageJPEG, forKeyedSubscript: "__hanlinNativeImageJPEG" as NSString)
        context.setObject(crypto, forKeyedSubscript: "__hanlinNativeCrypto" as NSString)
        context.setObject(nativeAsync, forKeyedSubscript: "__hanlinNativeAsync" as NSString)
        context.setObject(
            assistantAllowed,
            forKeyedSubscript: "__hanlinNativeAssistantAvailable" as NSString
        )
        context.setObject(assistantStart, forKeyedSubscript: "__hanlinNativeAssistantStart" as NSString)
        context.setObject(cancelNative, forKeyedSubscript: "__hanlinCancelNative" as NSString)
        context.setObject(
            deviceSnapshot.nativeObject,
            forKeyedSubscript: "__hanlinNativeDeviceSnapshot" as NSString
        )
        context.setObject(
            healthAllowed && healthDataAvailable,
            forKeyedSubscript: "__hanlinNativeHealthDataAvailable" as NSString
        )
        context.setObject(widgetPresent, forKeyedSubscript: "__hanlinNativeWidgetPresent" as NSString)
        context.setObject(widgetReloadAll, forKeyedSubscript: "__hanlinNativeWidgetReloadAll" as NSString)
        context.setObject(appIntentRegister, forKeyedSubscript: "__hanlinNativeAppIntentRegister" as NSString)
        context.setObject(appIntentComplete, forKeyedSubscript: "__hanlinNativeAppIntentComplete" as NSString)
        context.setObject(scriptExit, forKeyedSubscript: "__hanlinNativeScriptExit" as NSString)
        switch entrypointContext {
        case .application:
            context.setObject("application", forKeyedSubscript: "__hanlinNativeEntrypointKind" as NSString)
        case let .intent(input):
            context.setObject("intent", forKeyedSubscript: "__hanlinNativeEntrypointKind" as NSString)
            context.setObject(
                (try? input.json()) ?? "{}",
                forKeyedSubscript: "__hanlinNativeIntentInputJSON" as NSString
            )
        case let .widget(family, parameter):
            context.setObject("widget", forKeyedSubscript: "__hanlinNativeEntrypointKind" as NSString)
            context.setObject(family, forKeyedSubscript: "__hanlinNativeWidgetFamily" as NSString)
            context.setObject(parameter, forKeyedSubscript: "__hanlinNativeWidgetParameter" as NSString)
        case .appIntentRegistration:
            context.setObject("appIntent", forKeyedSubscript: "__hanlinNativeEntrypointKind" as NSString)
        case let .embeddedResult(handler, payloadJSON, resultReference, ownerID):
            context.setObject("embeddedResult", forKeyedSubscript: "__hanlinNativeEntrypointKind" as NSString)
            context.setObject(handler, forKeyedSubscript: "__hanlinNativeEmbeddedHandler" as NSString)
            context.setObject(payloadJSON, forKeyedSubscript: "__hanlinNativeEmbeddedPayloadJSON" as NSString)
            if let resultReference {
                context.setObject(resultReference, forKeyedSubscript: "__hanlinNativeEmbeddedResultReference" as NSString)
            }
            context.setObject(ownerID, forKeyedSubscript: "__hanlinNativeEmbeddedOwnerID" as NSString)
        }
    }

    private func enqueueAssistantRequest(id: String, payloadJSON: String) {
        guard !disposed, assistantAllowed, !id.isEmpty, id.utf8.count <= 128,
              nativeTasks[id] == nil else {
            resolveAssistantRequest(
                id: id,
                resultJSON: HanlinScriptingNativeJSON.failure(HanlinScriptingNativeError(
                    name: "Error",
                    code: assistantAllowed ? "invalid_request" : "permission_denied",
                    message: assistantAllowed
                        ? "The Assistant request could not be started."
                        : "The Assistant capability is not granted."
                ))
            )
            return
        }
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let request = try HanlinScriptingAssistantPayloadDecoder.decode(payloadJSON)
                let stream = try await assistantLoader(request)
                for try await chunk in stream {
                    try Task.checkCancellation()
                    resolveAssistantRequest(
                        id: id,
                        resultJSON: HanlinScriptingNativeJSON.success(try chunk.nativeObject())
                    )
                }
                try Task.checkCancellation()
                resolveAssistantRequest(id: id, resultJSON: HanlinScriptingNativeJSON.success(NSNull()))
            } catch is CancellationError {
                resolveAssistantRequest(
                    id: id,
                    resultJSON: HanlinScriptingNativeJSON.failure(HanlinScriptingNativeError(
                        name: "AbortError",
                        code: "cancelled",
                        message: "The Assistant request was cancelled."
                    ))
                )
            } catch {
                resolveAssistantRequest(id: id, resultJSON: HanlinScriptingNativeJSON.failure(error))
            }
            nativeTasks[id] = nil
        }
        nativeTasks[id] = task
    }

    private func enqueueNativeRequest(id: String, operation: String, payloadJSON: String) {
        guard !disposed, !id.isEmpty, id.utf8.count <= 128, nativeTasks[id] == nil else { return }
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            let result: String
            do {
                let value = try await performNativeRequest(
                    operation: operation,
                    payloadJSON: payloadJSON
                )
                try Task.checkCancellation()
                result = value
            } catch is CancellationError {
                result = HanlinScriptingNativeJSON.failure(HanlinScriptingNativeError(
                    name: "AbortError",
                    code: "cancelled",
                    message: "The operation was cancelled."
                ))
            } catch {
                result = HanlinScriptingNativeJSON.failure(error)
            }
            nativeTasks[id] = nil
            guard !disposed else { return }
            resolveNativeRequest(id: id, resultJSON: result)
        }
        nativeTasks[id] = task
    }

    private func performNativeRequest(operation: String, payloadJSON: String) async throws -> String {
        if operation == "runtime.delay" {
            let payload = try HanlinScriptingNativeJSON.decodeObject(payloadJSON)
            guard let milliseconds = payload["milliseconds"] as? NSNumber,
                  milliseconds.doubleValue.isFinite,
                  milliseconds.doubleValue >= 0,
                  milliseconds.doubleValue <= 300_000 else {
                throw HanlinScriptingNativeError(
                    name: "TypeError",
                    code: "invalid_delay",
                    message: "The delay must be between 0 and 300000 milliseconds."
                )
            }
            let delay = Int64(milliseconds.doubleValue.rounded(.up))
            try await Task.sleep(for: .milliseconds(delay))
            return HanlinScriptingNativeJSON.success(NSNull())
        }
        if operation.hasPrefix("file.") {
            let fileSystem = fileSystem
            return await Task.detached(priority: .userInitiated) {
                do {
                    let payload = try HanlinScriptingNativeJSON.decodeObject(payloadJSON)
                    return HanlinScriptingNativeJSON.success(
                        try fileSystem.perform(operation: operation, payload: payload)
                    )
                } catch {
                    return HanlinScriptingNativeJSON.failure(error)
                }
            }.value
        }
        if operation.hasPrefix("sqlite.") {
            collectUnusedSQLiteOwners()
            let sqliteStore = sqliteStore
            return await Task.detached(priority: .userInitiated) {
                do {
                    return HanlinScriptingNativeJSON.success(
                        try sqliteStore.perform(operation: operation, payloadJSON: payloadJSON)
                    )
                } catch {
                    return HanlinScriptingNativeJSON.failure(error)
                }
            }.value
        }
        if operation == "network.fetch" {
            guard networkAllowed else {
                throw HanlinScriptingNativeError(
                    name: "TypeError",
                    code: "permission_denied",
                    message: "The network capability is not granted."
                )
            }
            guard let data = payloadJSON.data(using: .utf8) else {
                throw HanlinScriptingNativeError(
                    name: "TypeError",
                    code: "invalid_payload",
                    message: "The native request payload is invalid."
                )
            }
            let request = try JSONDecoder().decode(HanlinScriptingFetchRequest.self, from: data)
            let response = try await networkLoader(request)
            return HanlinScriptingNativeJSON.success([
                "url": response.url,
                "status": response.status,
                "headers": response.headers,
                "bodyBase64": response.body.base64EncodedString(),
            ])
        }
        if operation == "safari.present" {
            guard openURLAllowed else {
                throw HanlinScriptingNativeError(
                    name: "Error", code: "permission_denied",
                    message: "The Open URL capability is not granted."
                )
            }
            let payload = try HanlinScriptingNativeJSON.decodeObject(payloadJSON)
            guard let value = payload["url"] as? String, value.utf8.count <= 8_192,
                  let url = URL(string: value), ["http", "https"].contains(url.scheme?.lowercased()) else {
                throw HanlinScriptingNativeError(
                    name: "TypeError", code: "invalid_url",
                    message: "Safari.present requires a bounded HTTP or HTTPS URL."
                )
            }
            let fullscreen = try Self.optionalBoolean(payload["fullscreen"], name: "fullscreen") ?? true
            guard case .completed = try await systemUILoader(.safari(url: url, fullscreen: fullscreen)) else {
                throw Self.invalidSystemUIResult()
            }
            return HanlinScriptingNativeJSON.success(NSNull())
        }
        if operation.hasPrefix("miniapps.") {
            return HanlinScriptingNativeJSON.success(
                try await systemLoader(operation, payloadJSON).nativeObject
            )
        }
        if operation.hasPrefix("pasteboard.") || operation == "safari.openURL" {
            let allowed = operation.hasPrefix("pasteboard.") ? pasteboardAllowed : openURLAllowed
            guard allowed else {
                throw HanlinScriptingNativeError(
                    name: "Error", code: "permission_denied",
                    message: operation.hasPrefix("pasteboard.")
                        ? "The Pasteboard capability is not granted."
                        : "The Open URL capability is not granted."
                )
            }
            return HanlinScriptingNativeJSON.success(
                try await systemLoader(operation, payloadJSON).nativeObject
            )
        }
        if operation.hasPrefix("documentPicker.") || operation.hasPrefix("quickLook.") {
            guard filesAllowed else {
                throw HanlinScriptingNativeError(
                    name: "Error", code: "permission_denied",
                    message: "The files capability is not granted."
                )
            }
            let payload = try HanlinScriptingNativeJSON.decodeObject(payloadJSON)
            switch operation {
            case "documentPicker.pickFiles":
                let multiple = try Self.optionalBoolean(payload["allowsMultipleSelection"], name: "allowsMultipleSelection") ?? false
                let extensions = try Self.optionalBoolean(payload["shouldShowFileExtensions"], name: "shouldShowFileExtensions") ?? true
                let types = try Self.boundedStrings(payload["types"], maximumCount: 64, maximumBytes: 256)
                let initialDirectory = try initialDirectoryURL(payload["initialDirectory"])
                guard case let .urls(urls) = try await systemUILoader(.pickFiles(
                    allowsMultipleSelection: multiple,
                    shouldShowFileExtensions: extensions,
                    contentTypeIdentifiers: types,
                    initialDirectory: initialDirectory
                )) else { throw Self.invalidSystemUIResult() }
                return HanlinScriptingNativeJSON.success(try fileSystem.grantExternalURLs(urls))
            case "documentPicker.pickDirectory":
                let initialDirectory = try initialDirectoryURL(payload["initialDirectory"])
                guard case let .urls(urls) = try await systemUILoader(.pickDirectory(
                    initialDirectory: initialDirectory
                )) else {
                    throw Self.invalidSystemUIResult()
                }
                let paths = try fileSystem.grantExternalURLs(Array(urls.prefix(1)))
                return HanlinScriptingNativeJSON.success(paths.first.map { $0 as Any } ?? NSNull())
            case "documentPicker.pickFileBookmark":
                let extensions = try Self.optionalBoolean(payload["shouldShowFileExtensions"], name: "shouldShowFileExtensions") ?? true
                let types = try Self.boundedStrings(payload["types"], maximumCount: 64, maximumBytes: 256)
                let initialDirectory = try initialDirectoryURL(payload["initialDirectory"])
                guard case let .urls(urls) = try await systemUILoader(.pickFiles(
                    allowsMultipleSelection: false,
                    shouldShowFileExtensions: extensions,
                    contentTypeIdentifiers: types,
                    initialDirectory: initialDirectory
                )) else { throw Self.invalidSystemUIResult() }
                return try await savePickedBookmark(urls: urls, preferredNameValue: payload["preferredName"])
            case "documentPicker.pickDirectoryBookmark":
                let initialDirectory = try initialDirectoryURL(payload["initialDirectory"])
                guard case let .urls(urls) = try await systemUILoader(.pickDirectory(
                    initialDirectory: initialDirectory
                )) else { throw Self.invalidSystemUIResult() }
                return try await savePickedBookmark(urls: urls, preferredNameValue: payload["preferredName"])
            case "documentPicker.exportFiles":
                let files = try Self.exportFiles(payload["files"])
                let staged = try fileSystem.stageExportFiles(files)
                defer { fileSystem.removeStagedExports(at: staged.directory) }
                let initialDirectory = try initialDirectoryURL(payload["initialDirectory"])
                guard case let .urls(urls) = try await systemUILoader(.exportFiles(
                    urls: staged.urls,
                    initialDirectory: initialDirectory
                )) else { throw Self.invalidSystemUIResult() }
                return HanlinScriptingNativeJSON.success(urls.map { $0.path(percentEncoded: false) })
            case "documentPicker.stopAccessingSecurityScopedResources":
                fileSystem.stopAccessingExternalURLs()
                return HanlinScriptingNativeJSON.success(NSNull())
            case "quickLook.previewURLs":
                let paths = try Self.boundedStrings(payload["urls"], maximumCount: 128, maximumBytes: 8_192)
                guard !paths.isEmpty else { throw Self.invalidSystemUIRequest("QuickLook requires at least one URL.") }
                let urls = try paths.map(fileSystem.previewURL(for:))
                guard case .completed = try await systemUILoader(.previewURLs(urls)) else {
                    throw Self.invalidSystemUIResult()
                }
                return HanlinScriptingNativeJSON.success(NSNull())
            case "quickLook.previewText":
                guard let text = payload["text"] as? String,
                      text.utf8.count <= 4 * 1_024 * 1_024 else {
                    throw Self.invalidSystemUIRequest("QuickLook preview text is invalid or too large.")
                }
                guard case .completed = try await systemUILoader(.previewText(text)) else {
                    throw Self.invalidSystemUIResult()
                }
                return HanlinScriptingNativeJSON.success(NSNull())
            case "quickLook.previewImage":
                guard let base64 = payload["base64"] as? String,
                      base64.utf8.count <= 96 * 1_024 * 1_024,
                      let data = Data(base64Encoded: base64), !data.isEmpty,
                      data.count <= 64 * 1_024 * 1_024 else {
                    throw Self.invalidSystemUIRequest("QuickLook preview image is invalid or too large.")
                }
                guard case .completed = try await systemUILoader(.previewImage(data)) else {
                    throw Self.invalidSystemUIResult()
                }
                return HanlinScriptingNativeJSON.success(NSNull())
            default:
                throw Self.invalidSystemUIRequest("The requested system UI operation is unavailable.")
            }
        }
        if operation.hasPrefix("photos.") {
            guard photosAllowed else {
                throw HanlinScriptingNativeError(
                    name: "Error", code: "permission_denied",
                    message: "The Photos capability is not granted."
                )
            }
            let payload = try HanlinScriptingNativeJSON.decodeObject(payloadJSON)
            switch operation {
            case "photos.pickPhotos":
                guard let number = payload["count"] as? NSNumber,
                      CFGetTypeID(number) != CFBooleanGetTypeID(),
                      number.doubleValue.isFinite,
                      number.doubleValue.rounded(.towardZero) == number.doubleValue,
                      (1 ... 100).contains(number.intValue) else {
                    throw Self.invalidPhotosRequest("Photos.pickPhotos count must be an integer from 1 through 100.")
                }
                guard case let .images(images) = try await systemUILoader(.pickPhotos(limit: number.intValue)) else {
                    throw Self.invalidSystemUIResult()
                }
                return HanlinScriptingNativeJSON.success(images.map { $0.base64EncodedString() })
            case "photos.takePhoto":
                guard payload.isEmpty else {
                    throw Self.invalidPhotosRequest("Photos.takePhoto does not accept options.")
                }
                guard case let .image(image) = try await systemUILoader(.takePhoto) else {
                    throw Self.invalidSystemUIResult()
                }
                return HanlinScriptingNativeJSON.success(image?.base64EncodedString() ?? NSNull())
            default:
                throw Self.invalidPhotosRequest("The requested Photos operation is unavailable.")
            }
        }
        if operation.hasPrefix("dialog.") {
            let actionName = String(operation.dropFirst("dialog.".count))
            guard let kind = HanlinScriptingDialogKind(rawValue: actionName) else {
                throw Self.invalidDialogRequest("The requested Dialog operation is unavailable.")
            }
            let payload = try HanlinScriptingNativeJSON.decodeObject(payloadJSON)
            let title = try Self.dialogString(payload["title"], name: "title", maximumBytes: 4_096)
            let message = try Self.dialogString(payload["message"], name: "message", maximumBytes: 64 * 1_024)
            let confirmLabel = try Self.dialogString(
                payload["confirmLabel"] ?? payload["buttonLabel"],
                name: "confirmLabel", maximumBytes: 512
            )
            let cancelLabel = try Self.dialogString(payload["cancelLabel"], name: "cancelLabel", maximumBytes: 512)
            let defaultValue = try Self.dialogString(payload["defaultValue"], name: "defaultValue", maximumBytes: 64 * 1_024)
            let placeholder = try Self.dialogString(payload["placeholder"], name: "placeholder", maximumBytes: 4_096)
            let keyboardType = try Self.dialogString(payload["keyboardType"], name: "keyboardType", maximumBytes: 128)
            let obscureText = try Self.dialogBoolean(payload["obscureText"], name: "obscureText") ?? false
            let selectAll = try Self.dialogBoolean(payload["selectAll"], name: "selectAll") ?? false
            let cancelButton = try Self.dialogBoolean(payload["cancelButton"], name: "cancelButton") ?? true
            var actions: [HanlinScriptingDialogAction] = []
            if let actionValues = payload["actions"] {
                guard let actionValues = actionValues as? [Any], actionValues.count <= 64 else {
                    throw Self.invalidDialogRequest("Dialog actions are invalid or too numerous.")
                }
                actions = try actionValues.map { value in
                    guard let value = value as? [String: Any],
                          let label = try Self.dialogString(value["label"], name: "action label", maximumBytes: 512),
                          !label.isEmpty else {
                        throw Self.invalidDialogRequest("Every Dialog action requires a label.")
                    }
                    return .init(
                        label: label,
                        destructive: try Self.dialogBoolean(value["destructive"], name: "destructive") ?? false
                    )
                }
            }
            switch kind {
            case .alert:
                guard message != nil else { throw Self.invalidDialogRequest("Dialog.alert requires a message.") }
            case .confirm:
                guard message != nil else { throw Self.invalidDialogRequest("Dialog.confirm requires a message.") }
            case .prompt:
                guard title != nil else { throw Self.invalidDialogRequest("Dialog.prompt requires a title.") }
            case .actionSheet:
                guard title != nil, !actions.isEmpty else {
                    throw Self.invalidDialogRequest("Dialog.actionSheet requires a title and at least one action.")
                }
            }
            let result = try await systemUILoader(.dialog(.init(
                kind: kind,
                title: title,
                message: message,
                confirmLabel: confirmLabel,
                cancelLabel: cancelLabel,
                defaultValue: defaultValue,
                placeholder: placeholder,
                obscureText: obscureText,
                selectAll: selectAll,
                keyboardType: keyboardType,
                cancelButton: cancelButton,
                actions: actions
            )))
            switch (kind, result) {
            case (.alert, .completed):
                return HanlinScriptingNativeJSON.success(NSNull())
            case let (.confirm, .boolean(value)):
                return HanlinScriptingNativeJSON.success(value)
            case let (.prompt, .text(value)):
                return HanlinScriptingNativeJSON.success(value ?? NSNull())
            case let (.actionSheet, .index(value)):
                return HanlinScriptingNativeJSON.success(value.map { $0 as Any } ?? NSNull())
            default:
                throw Self.invalidSystemUIResult()
            }
        }
        if operation == "editor.present" {
            let payload = try HanlinScriptingNativeJSON.decodeObject(payloadJSON)
            guard let content = payload["content"] as? String,
                  content.utf8.count <= 4 * 1_024 * 1_024,
                  let fileExtension = payload["ext"] as? String,
                  Self.editorExtensions.contains(fileExtension) else {
                throw Self.invalidEditorRequest("Editor content or extension is invalid.")
            }
            let readOnly = try Self.editorBoolean(payload["readOnly"], name: "readOnly") ?? false
            let fullscreen = try Self.editorBoolean(payload["fullscreen"], name: "fullscreen") ?? false
            let navigationTitle = try Self.dialogString(
                payload["navigationTitle"], name: "navigationTitle", maximumBytes: 4_096
            )
            guard case let .text(result) = try await systemUILoader(.editor(.init(
                content: content,
                fileExtension: fileExtension,
                readOnly: readOnly,
                navigationTitle: navigationTitle,
                fullscreen: fullscreen
            ))), let result else {
                throw Self.invalidSystemUIResult()
            }
            guard result.utf8.count <= 4 * 1_024 * 1_024 else {
                throw Self.invalidEditorRequest("The edited content is too large.")
            }
            return HanlinScriptingNativeJSON.success(result)
        }
        if operation.hasPrefix("location.") {
            guard locationAllowed else {
                throw HanlinScriptingNativeError(
                    name: "Error",
                    code: "permission_denied",
                    message: "The Location capability is not granted."
                )
            }
            let request = try HanlinScriptingLocationPayloadDecoder.decode(
                operation: operation,
                json: payloadJSON
            )
            let result = try await locationLoader(request)
            return HanlinScriptingNativeJSON.success(result.nativeObject)
        }
        if operation == "health.queryStatistics" {
            guard healthAllowed else {
                throw HanlinScriptingNativeError(
                    name: "Error",
                    code: "permission_denied",
                    message: "The Health capability is not granted."
                )
            }
            guard healthDataAvailable else {
                throw HanlinScriptingNativeError(
                    name: "Error",
                    code: "health_unavailable",
                    message: "Health data is unavailable on this device."
                )
            }
            let request = try HanlinScriptingHealthPayloadDecoder.decodeStatistics(payloadJSON)
            let result = try await healthStatisticsLoader(request)
            return HanlinScriptingNativeJSON.success(result?.nativeObject ?? NSNull())
        }
        if operation == "health.queryActivitySummaries" {
            try ensureHealthAvailable()
            let request = try HanlinScriptingHealthPayloadDecoder.decodeActivitySummaries(payloadJSON)
            let results = try await healthActivitySummariesLoader(request)
            return HanlinScriptingNativeJSON.success(results.map(\.nativeObject))
        }
        if operation == "health.queryWorkouts" {
            try ensureHealthAvailable()
            let request = try HanlinScriptingHealthPayloadDecoder.decodeWorkouts(payloadJSON)
            let results = try await healthWorkoutsLoader(request)
            return HanlinScriptingNativeJSON.success(results.map(\.nativeObject))
        }
        if operation.hasPrefix("notification.") {
            guard notificationsAllowed else {
                throw HanlinScriptingNativeError(
                    name: "Error",
                    code: "permission_denied",
                    message: "The Notifications capability is not granted."
                )
            }
            let request = try HanlinScriptingNotificationPayloadDecoder.decode(
                operation: operation,
                json: payloadJSON
            )
            return HanlinScriptingNativeJSON.success(try await notificationLoader(request))
        }
        if operation.hasPrefix("reminder.") {
            guard remindersAllowed else {
                throw HanlinScriptingNativeError(
                    name: "Error",
                    code: "permission_denied",
                    message: "The Reminders capability is not granted."
                )
            }
            let request = try HanlinScriptingReminderPayloadDecoder.decode(
                operation: operation,
                json: payloadJSON
            )
            return HanlinScriptingNativeJSON.success(try await reminderLoader(request).nativeObject)
        }
        if operation.hasPrefix("liveActivity.") {
            guard liveActivityAllowed else {
                throw HanlinScriptingNativeError(
                    name: "Error",
                    code: "permission_denied",
                    message: "Live Activities are not available for this package."
                )
            }
            let payload = try HanlinScriptingNativeJSON.decodeObject(payloadJSON)
            let actionName = String(operation.dropFirst("liveActivity.".count))
                .replacingOccurrences(of: "areActivitiesEnabled", with: "are_activities_enabled")
            guard let action = HanlinScriptingLiveActivityAction(rawValue: actionName) else {
                throw HanlinScriptingNativeError(
                    name: "Error", code: "unsupported_operation",
                    message: "The Live Activity operation is unavailable."
                )
            }
            let name = payload["name"] as? String
            let activityID = payload["activityId"] as? String
            guard name?.utf8.count ?? 0 <= 256, activityID?.utf8.count ?? 0 <= 256 else {
                throw HanlinScriptingNativeError(
                    name: "TypeError", code: "invalid_payload",
                    message: "The Live Activity identifier is too large."
                )
            }
            let stateJSON: Data? = try payload["state"].map { state in
                guard JSONSerialization.isValidJSONObject(state) else {
                    throw HanlinScriptingNativeError(
                        name: "TypeError", code: "invalid_payload",
                        message: "The Live Activity state must be a JSON object or array."
                    )
                }
                let data = try JSONSerialization.data(withJSONObject: state, options: [.sortedKeys])
                guard data.count <= 1_048_576 else {
                    throw HanlinScriptingNativeError(
                        name: "TypeError", code: "invalid_payload",
                        message: "The Live Activity state is too large."
                    )
                }
                return data
            }
            let root = try payload["root"].map { try Self.decodeNode($0, depth: 0) }
            let options = payload["options"] as? [String: Any] ?? [:]
            let staleMilliseconds = (options["staleDate"] as? NSNumber)?.doubleValue
            let relevanceScore = (options["relevanceScore"] as? NSNumber)?.doubleValue
            let dismissTimeInterval = (options["dismissTimeInterval"] as? NSNumber)?.doubleValue
            for value in [staleMilliseconds, relevanceScore, dismissTimeInterval].compactMap({ $0 }) {
                guard value.isFinite else {
                    throw HanlinScriptingNativeError(
                        name: "TypeError", code: "invalid_payload",
                        message: "Live Activity options must be finite numbers."
                    )
                }
            }
            let result = try await liveActivityLoader(.init(
                action: action,
                name: name,
                activityID: activityID,
                stateJSON: stateJSON,
                root: root,
                staleDate: staleMilliseconds.map { Date(timeIntervalSince1970: $0 / 1_000) },
                relevanceScore: relevanceScore,
                dismissTimeInterval: dismissTimeInterval
            ))
            return HanlinScriptingNativeJSON.success(result.nativeObject())
        }
        throw HanlinScriptingNativeError(
            name: "Error",
            code: "unsupported_operation",
            message: "The requested native operation is unavailable."
        )
    }

    private func ensureHealthAvailable() throws {
        guard healthAllowed else {
            throw HanlinScriptingNativeError(
                name: "Error", code: "permission_denied",
                message: "The Health capability is not granted."
            )
        }
        guard healthDataAvailable else {
            throw HanlinScriptingNativeError(
                name: "Error", code: "health_unavailable",
                message: "Health data is unavailable on this device."
            )
        }
    }

    private static func optionalBoolean(_ value: Any?, name: String) throws -> Bool? {
        guard let value, !(value is NSNull) else { return nil }
        guard let number = value as? NSNumber,
              CFGetTypeID(number) == CFBooleanGetTypeID() else {
            throw invalidSystemUIRequest("DocumentPicker \(name) must be a Boolean.")
        }
        return number.boolValue
    }

    private static func performCrypto(operation: String, json: String) throws -> Any {
        let payload = try HanlinScriptingNativeJSON.decodeObject(json)
        if operation == "uuid" { return Foundation.UUID().uuidString }
        if operation == "generateKey" {
            guard let size = payload["size"] as? NSNumber else { throw invalidCryptoRequest() }
            let keySize: SymmetricKeySize = switch size.intValue {
            case 128: .bits128
            case 192: .bits192
            case 256: .bits256
            default: throw invalidCryptoRequest()
            }
            return SymmetricKey(size: keySize).withUnsafeBytes { Data($0).base64EncodedString() }
        }
        let data = try cryptoData(payload["data"], maximumBytes: 4 * 1_024 * 1_024)
        switch operation {
        case "md5": return Data(Insecure.MD5.hash(data: data)).base64EncodedString()
        case "sha1": return Data(Insecure.SHA1.hash(data: data)).base64EncodedString()
        case "sha256": return Data(SHA256.hash(data: data)).base64EncodedString()
        case "sha384": return Data(SHA384.hash(data: data)).base64EncodedString()
        case "sha512": return Data(SHA512.hash(data: data)).base64EncodedString()
        case "hmacMD5", "hmacSHA1", "hmacSHA256", "hmacSHA384", "hmacSHA512":
            let key = SymmetricKey(data: try cryptoData(payload["key"], maximumBytes: 1_024))
            let authenticationCode: Data = switch operation {
            case "hmacMD5": Data(HMAC<Insecure.MD5>.authenticationCode(for: data, using: key))
            case "hmacSHA1": Data(HMAC<Insecure.SHA1>.authenticationCode(for: data, using: key))
            case "hmacSHA256": Data(HMAC<SHA256>.authenticationCode(for: data, using: key))
            case "hmacSHA384": Data(HMAC<SHA384>.authenticationCode(for: data, using: key))
            default: Data(HMAC<SHA512>.authenticationCode(for: data, using: key))
            }
            return authenticationCode.base64EncodedString()
        case "encryptAESGCM", "decryptAESGCM":
            let keyData = try cryptoData(payload["key"], maximumBytes: 32)
            guard [16, 24, 32].contains(keyData.count) else { throw invalidCryptoRequest() }
            let key = SymmetricKey(data: keyData)
            let aad = try optionalCryptoData(payload["aad"], maximumBytes: 1_048_576) ?? Data()
            if operation == "encryptAESGCM" {
                let nonce: AES.GCM.Nonce?
                if let data = try optionalCryptoData(payload["iv"], maximumBytes: 32) {
                    nonce = try .init(data: data)
                } else {
                    nonce = nil
                }
                let box = try AES.GCM.seal(data, using: key, nonce: nonce, authenticating: aad)
                guard let combined = box.combined else { throw invalidCryptoRequest() }
                return combined.base64EncodedString()
            }
            let box = try AES.GCM.SealedBox(combined: data)
            return try AES.GCM.open(box, using: key, authenticating: aad).base64EncodedString()
        default: throw invalidCryptoRequest()
        }
    }

    private static func cryptoData(_ value: Any?, maximumBytes: Int) throws -> Data {
        guard let value = value as? String, value.utf8.count <= maximumBytes * 2,
              let data = Data(base64Encoded: value), data.count <= maximumBytes else {
            throw invalidCryptoRequest()
        }
        return data
    }

    private static func optionalCryptoData(_ value: Any?, maximumBytes: Int) throws -> Data? {
        guard let value, !(value is NSNull) else { return nil }
        return try cryptoData(value, maximumBytes: maximumBytes)
    }

    private static func invalidCryptoRequest() -> HanlinScriptingNativeError {
        .init(name: "TypeError", code: "invalid_crypto_request", message: "The Crypto request is invalid.")
    }

    private func initialDirectoryURL(_ value: Any?) throws -> URL? {
        guard let value, !(value is NSNull) else { return nil }
        guard let path = value as? String, !path.isEmpty, path.utf8.count <= 8_192 else {
            throw Self.invalidSystemUIRequest("DocumentPicker initialDirectory must be a valid file path.")
        }
        let url = try fileSystem.previewURL(for: path)
        let values = try url.resourceValues(forKeys: [.isDirectoryKey])
        guard values.isDirectory == true else {
            throw Self.invalidSystemUIRequest("DocumentPicker initialDirectory must refer to a directory.")
        }
        return url
    }

    private func savePickedBookmark(urls: [URL], preferredNameValue: Any?) async throws -> String {
        guard let selectedURL = urls.first else { return HanlinScriptingNativeJSON.success(NSNull()) }
        let paths = try fileSystem.grantExternalURLs([selectedURL], readOnly: false)
        guard let path = paths.first else { return HanlinScriptingNativeJSON.success(NSNull()) }
        let preferredName = try Self.optionalBookmarkName(preferredNameValue)
        var candidate = preferredName ?? selectedURL.lastPathComponent
        for _ in 0 ..< 8 {
            guard Self.isValidBookmarkName(candidate) else {
                throw Self.invalidSystemUIRequest("The file bookmark name is invalid.")
            }
            if !fileSystem.containsBookmark(named: candidate) {
                guard let savedName = try fileSystem.addBookmark(path: path, name: candidate) else {
                    throw Self.invalidSystemUIRequest("The file bookmark could not be saved.")
                }
                return HanlinScriptingNativeJSON.success([
                    "path": path,
                    "bookmarkName": savedName,
                ])
            }
            guard case let .text(replacement) = try await systemUILoader(.dialog(.init(
                kind: .prompt,
                title: "Rename Bookmark",
                message: "A file bookmark named ‘\(candidate)’ already exists.",
                confirmLabel: "Save",
                cancelLabel: "Cancel",
                defaultValue: candidate,
                placeholder: "Bookmark Name",
                selectAll: true
            ))) else { throw Self.invalidSystemUIResult() }
            guard let replacement else { return HanlinScriptingNativeJSON.success(NSNull()) }
            candidate = replacement
        }
        throw Self.invalidSystemUIRequest("A unique file bookmark name was not provided.")
    }

    private static func optionalBookmarkName(_ value: Any?) throws -> String? {
        guard let value, !(value is NSNull) else { return nil }
        guard let name = value as? String, isValidBookmarkName(name) else {
            throw invalidSystemUIRequest("The preferred file bookmark name is invalid.")
        }
        return name
    }

    private static func isValidBookmarkName(_ name: String) -> Bool {
        !name.isEmpty && name.utf8.count <= 512
            && !name.contains("/") && !name.contains("\\") && !name.contains("\0")
            && name != "." && name != ".."
    }

    private static func exportFiles(_ value: Any?) throws -> [(name: String, data: Data)] {
        guard let values = value as? [Any], !values.isEmpty, values.count <= 64 else {
            throw invalidSystemUIRequest("DocumentPicker export requires from one through 64 files.")
        }
        var totalBytes = 0
        return try values.map { value in
            guard let file = value as? [String: Any],
                  let name = file["name"] as? String, isValidBookmarkName(name),
                  let base64 = file["base64"] as? String,
                  base64.utf8.count <= 24 * 1_024 * 1_024,
                  let data = Data(base64Encoded: base64) else {
                throw invalidSystemUIRequest("An exported file is invalid.")
            }
            totalBytes += data.count
            guard totalBytes <= 16 * 1_024 * 1_024 else {
                throw invalidSystemUIRequest("The exported files exceed the 16 MiB limit.")
            }
            return (name, data)
        }
    }

    private static func boundedStrings(
        _ value: Any?,
        maximumCount: Int,
        maximumBytes: Int
    ) throws -> [String] {
        guard let value, !(value is NSNull) else { return [] }
        guard let values = value as? [Any], values.count <= maximumCount else {
            throw invalidSystemUIRequest("The system UI string list is invalid.")
        }
        return try values.map { value in
            guard let string = value as? String,
                  !string.isEmpty, string.utf8.count <= maximumBytes else {
                throw invalidSystemUIRequest("A system UI string value is invalid.")
            }
            return string
        }
    }

    private static func invalidSystemUIRequest(_ message: String) -> HanlinScriptingNativeError {
        .init(name: "TypeError", code: "invalid_system_ui_request", message: message)
    }

    private static func invalidPhotosRequest(_ message: String) -> HanlinScriptingNativeError {
        .init(name: "TypeError", code: "invalid_photos_request", message: message)
    }

    private static func dialogString(
        _ value: Any?, name: String, maximumBytes: Int
    ) throws -> String? {
        guard let value, !(value is NSNull) else { return nil }
        guard let string = value as? String, string.utf8.count <= maximumBytes,
              !string.contains("\0") else {
            throw invalidDialogRequest("Dialog \(name) is invalid or too large.")
        }
        return string
    }

    private static func dialogBoolean(_ value: Any?, name: String) throws -> Bool? {
        guard let value, !(value is NSNull) else { return nil }
        guard let number = value as? NSNumber,
              CFGetTypeID(number) == CFBooleanGetTypeID() else {
            throw invalidDialogRequest("Dialog \(name) must be a Boolean.")
        }
        return number.boolValue
    }

    private static func invalidDialogRequest(_ message: String) -> HanlinScriptingNativeError {
        .init(name: "TypeError", code: "invalid_dialog_request", message: message)
    }

    private static let editorExtensions: Set<String> = [
        "tsx", "ts", "js", "jsx", "txt", "md", "css", "html", "json",
    ]

    private static func editorBoolean(_ value: Any?, name: String) throws -> Bool? {
        guard let value, !(value is NSNull) else { return nil }
        guard let number = value as? NSNumber,
              CFGetTypeID(number) == CFBooleanGetTypeID() else {
            throw invalidEditorRequest("Editor \(name) must be a Boolean.")
        }
        return number.boolValue
    }

    private static func invalidEditorRequest(_ message: String) -> HanlinScriptingNativeError {
        .init(name: "TypeError", code: "invalid_editor_request", message: message)
    }

    private static func invalidSystemUIResult() -> HanlinScriptingNativeError {
        .init(name: "Error", code: "invalid_system_ui_result", message: "The system UI returned an invalid result.")
    }

    private func resolveNativeRequest(id: String, resultJSON: String) {
        guard let function = context.objectForKeyedSubscript("__hanlinResolveNative"),
              !function.isUndefined else { return }
        var exception: JSValue?
        context.exceptionHandler = { _, value in exception = value }
        function.call(withArguments: [id, resultJSON])
        context.exceptionHandler = nil
        if exception != nil {
            nativeTasks[id]?.cancel()
        }
    }

    private func resolveAssistantRequest(id: String, resultJSON: String) {
        guard !disposed,
              let function = context.objectForKeyedSubscript("__hanlinAssistantReceive"),
              !function.isUndefined else { return }
        var exception: JSValue?
        context.exceptionHandler = { _, value in exception = value }
        function.call(withArguments: [id, resultJSON])
        context.exceptionHandler = nil
        if exception != nil { nativeTasks[id]?.cancel() }
    }

    private func evaluate(_ source: String, filename: String) throws {
        var exception: JSValue?
        context.exceptionHandler = { _, value in exception = value }
        context.evaluateScript(
            source,
            withSourceURL: URL(string: "hanlin-package:///\(filename)")
        )
        context.exceptionHandler = nil
        if let exception {
            let message = exception.toString() ?? "script_failure"
            throw HanlinScriptingApplicationError.evaluationFailed(String(message.prefix(512)))
        }
    }

    private static func decodeNode(_ value: Any, depth: Int) throws -> HanlinScriptUINode {
        guard depth <= 128,
              let object = value as? [String: Any],
              let kindName = object["kind"] as? String,
              let kind = HanlinScriptUIPrimitive(rawValue: kindName) else {
            throw HanlinScriptingApplicationError.invalidUITree
        }
        let properties = try (object["properties"] as? [String: Any] ?? [:]).mapValues {
            try bridgeValue($0, depth: depth + 1)
        }
        let children = try (object["children"] as? [Any] ?? []).map {
            try decodeNode($0, depth: depth + 1)
        }
        return .init(
            kind: kind,
            key: object["key"] as? String,
            properties: properties,
            children: children
        )
    }

    private static func bridgeValue(_ value: Any, depth: Int) throws -> HanlinValue {
        guard depth <= 128 else { throw HanlinScriptingApplicationError.invalidUITree }
        switch value {
        case is NSNull:
            return .null
        case let value as String:
            return .string(value)
        case let value as NSNumber:
            if CFGetTypeID(value) == CFBooleanGetTypeID() { return .bool(value.boolValue) }
            let double = value.doubleValue
            if double.rounded(.towardZero) == double,
               double >= Double(Int64.min), double <= Double(Int64.max) {
                return .integer(value.int64Value)
            }
            return try .finiteNumber(double)
        case let value as [Any]:
            return .array(try value.map { try bridgeValue($0, depth: depth + 1) })
        case let value as [String: Any]:
            return .object(try HanlinObject(uniqueMembers: value.map {
                (key: $0.key, value: try bridgeValue($0.value, depth: depth + 1))
            }))
        default:
            throw HanlinScriptingApplicationError.invalidUITree
        }
    }

    private static func javaScriptLiteral(_ value: String) -> String? {
        guard let data = try? JSONEncoder().encode(value) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

@MainActor
private final class HanlinScriptingUIEventRouter {
    weak var session: HanlinScriptingApplicationSession?

    func dispatch(handlerID: String, payload: HanlinValue) {
        session?.dispatch(handlerID: handlerID, payload: payload)
    }
}

private enum HanlinScriptingApplicationError: Error, LocalizedError {
    case runtimeInitializationFailed
    case storageInitializationFailed
    case evaluationFailed(String)
    case invalidUITree
    case missingPresentedUI
    case missingWidgetPresentation
    case unknownAppIntent
    case appIntentDidNotComplete
    case invalidAppIntentResult
    case appIntentFailed(String)

    var errorDescription: String? {
        switch self {
        case .runtimeInitializationFailed: "The Scripting JavaScript runtime could not be created."
        case .storageInitializationFailed: "Package-scoped storage could not be created."
        case let .evaluationFailed(message): "The script failed during launch: \(message)"
        case .invalidUITree: "The script produced an invalid or unsupported UI tree."
        case .missingPresentedUI: "The app entrypoint did not call Navigation.present."
        case .missingWidgetPresentation: "The widget entrypoint did not call Widget.present."
        case .unknownAppIntent: "The requested App Intent is not registered."
        case .appIntentDidNotComplete: "The App Intent did not complete."
        case .invalidAppIntentResult: "The App Intent returned an unsupported value."
        case let .appIntentFailed(message): "The App Intent failed: \(message)"
        }
    }
}
