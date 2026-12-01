import Foundation
import JavaScriptCore
import HanlinScriptDeviceServices

struct ScriptWidgetAlarmOptions {
    let key: String
    let title: String
    let date: Date?
    let seconds: Double?

    init(_ options: [String: Any], now: Date = Date()) throws {
        guard Set(options.keys).isSubset(of: ["requestID", "key", "title", "date", "seconds"]),
              JSONSerialization.isValidJSONObject(options),
              let key = options["key"] as? String, ScriptWidgetSystemOptions.validKey(key),
              (options["date"] == nil) != (options["seconds"] == nil) else {
            throw ScriptWidgetSystemServiceError.invalidOptions
        }
        self.key = key
        var payload: [String: Any] = [
            "operation": options["date"] == nil ? "start_timer" : "schedule_alarm",
            "id": "00000000-0000-0000-0000-000000000000",
            "title": options["title"] ?? NSNull()
        ]
        if let date = options["date"] { payload["schedule"] = ["kind": "fixed", "fixedDate": date] }
        if let seconds = options["seconds"] { payload["durationSeconds"] = seconds }
        let encoded = try JSONSerialization.data(withJSONObject: payload)
        let request = try HanlinAlarmOperationRequest.decode(String(decoding: encoded, as: UTF8.self), now: now)
        try request.validate(now: now)
        title = request.title!
        date = request.schedule?.fixedDate
        seconds = request.durationSeconds
    }

    static func id(owner: String, key: String) throws -> UUID {
        guard ScriptWidgetSystemOptions.validKey(key), UUID(uuidString: owner) != nil else { throw ScriptWidgetSystemServiceError.invalidOptions }
        let hex = Array(ScriptWidgetCloudJSONStore.hash(Data((owner + ":alarm:" + key).utf8)).prefix(32))
        return UUID(uuidString: String(hex[0..<8]) + "-" + String(hex[8..<12]) + "-" + String(hex[12..<16]) + "-" + String(hex[16..<20]) + "-" + String(hex[20..<32]))!
    }

    func request(id: UUID) -> HanlinAlarmOperationRequest {
        .init(operation: seconds == nil ? .scheduleAlarm : .startTimer, id: id, title: title,
              schedule: date.map { .init(fixedDate: $0) }, durationSeconds: seconds)
    }
}

@objc protocol ScriptWidgetRuntimeAlarmsExports: JSExport {
    static func status() -> ScriptWidgetRuntimePromise
    static func pending() -> ScriptWidgetRuntimePromise
    static func schedule(_ options: [String: Any]?) -> ScriptWidgetRuntimePromise
    static func cancel(_ key: String) -> ScriptWidgetRuntimePromise
    static func stop(_ key: String) -> ScriptWidgetRuntimePromise
    static func pause(_ key: String) -> ScriptWidgetRuntimePromise
    static func resume(_ key: String) -> ScriptWidgetRuntimePromise
}

@objc final class ScriptWidgetRuntimeAlarms: NSObject, ScriptWidgetRuntimeAlarmsExports {
    static func status() -> ScriptWidgetRuntimePromise { run("status") }
    static func pending() -> ScriptWidgetRuntimePromise { run("pending") }
    static func schedule(_ options: [String: Any]?) -> ScriptWidgetRuntimePromise { run("schedule", options ?? [:]) }
    static func cancel(_ key: String) -> ScriptWidgetRuntimePromise { run("cancel", ["key": key]) }
    static func stop(_ key: String) -> ScriptWidgetRuntimePromise { run("stop", ["key": key]) }
    static func pause(_ key: String) -> ScriptWidgetRuntimePromise { run("pause", ["key": key]) }
    static func resume(_ key: String) -> ScriptWidgetRuntimePromise { run("resume", ["key": key]) }

    static func retire(owner: String, backend: any ScriptWidgetStorageBackend) {
        #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(AlarmKit)
        guard let keys = try? ScriptWidgetSystemAccessStore.readNativeValue([String].self,
            key: "ScriptWidget.SystemServices.alarmKeys.v1." + owner, backend: backend) else { return }
        let ids = keys.compactMap { try? ScriptWidgetAlarmOptions.id(owner: owner, key: $0) }
        Task { @MainActor in
            for id in ids {
                _ = try? await HanlinAppleAlarmService.shared.execute(.init(operation: .cancel, id: id))
            }
        }
        #endif
    }

    private static func run(_ method: String, _ options: [String: Any] = [:]) -> ScriptWidgetRuntimePromise {
        ScriptWidgetSystemServices.perform(.alarms, writing: !["status", "pending"].contains(method)) { context, finish in
            #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(AlarmKit)
            let status = try native(.init(operation: .authorizationStatus), validate: context.validate)
            if method == "status" {
                finish(.success(["authorization": status.authorizationStatus])); return
            }
            // The existing widget grant permits execution, not a permission prompt
            // from a timeline/background context. The host requests OS access.
            guard status.authorizationStatus == "authorized" else { throw ScriptWidgetSystemServiceError.permissionDenied }
            let backend = context.state.executionSnapshot!.context.defaults
            let indexKey = context.access.privateKey("alarmKeys")
            guard let operationResult = ScriptWidgetStorageLock.withExclusiveAccess(
                container: context.access.container, namespace: indexKey, operation: { Result<Any, Error> {
                guard backend.synchronize() else { throw ScriptWidgetSystemServiceError.unavailable }
                let keys = try ScriptWidgetSystemAccessStore.readNativeValue([String].self, key: indexKey, backend: backend) ?? []
                guard keys.allSatisfy(ScriptWidgetSystemOptions.validKey), Set(keys).count == keys.count else {
                    throw ScriptWidgetSystemServiceError.unavailable
                }
                if method == "pending" {
                    let alarms = try native(.init(operation: .list), validate: context.validate).alarms
                    return try keys.compactMap { key -> [String: Any]? in
                        let id = try ScriptWidgetAlarmOptions.id(owner: context.owner, key: key)
                        guard let alarm = alarms.first(where: { $0.id == id }) else { return nil }
                        return ["key": key, "state": alarm.state.rawValue]
                    }
                }
                guard let key = options["key"] as? String else { throw ScriptWidgetSystemServiceError.invalidOptions }
                let id = try ScriptWidgetAlarmOptions.id(owner: context.owner, key: key)
                if method != "schedule" {
                    let operation: HanlinAlarmOperation
                    switch method {
                    case "cancel": operation = .cancel
                    case "stop": operation = .stop
                    case "pause": operation = .pause
                    case "resume": operation = .resume
                    default: throw ScriptWidgetSystemServiceError.invalidOptions
                    }
                    _ = try native(.init(operation: operation, id: id), validate: context.validate)
                    return ["key": key, "status": "requested"]
                }
                let value = try ScriptWidgetAlarmOptions(options)
                let request = try ScriptWidgetNativeMutation(options, scope: "alarms", operation: "schedule")
                let ledgerKey = context.access.privateKey("alarmReceipts")
                let result = try ScriptWidgetReminderMutationLedger.perform(request,
                    container: context.access.container, backend: backend, key: ledgerKey,
                    validate: context.validate) { beforeCommit in
                    let current = try native(.init(operation: .list), validate: context.validate)
                    guard !current.alarms.contains(where: { $0.id == id }) else {
                        throw ScriptWidgetSystemServiceError.staleRequest
                    }
                    try ScriptWidgetSystemAccessStore.writeNativeValue(Array(Set(keys + [key])).sorted(), key: indexKey, backend: backend)
                    guard backend.synchronize() else { throw ScriptWidgetSystemServiceError.unavailable }
                    try beforeCommit()
                    let applied = try native(value.request(id: id), validate: context.validate)
                    guard applied.receipt?.committed == true else { throw ScriptWidgetSystemServiceError.outcomeUnknown }
                    return id.uuidString.lowercased()
                }
                return ["key": key, "status": "scheduled", "replayed": result["replayed"] ?? false]
            } }) else { throw ScriptWidgetSystemServiceError.unavailable }
            finish(.success(try operationResult.get()))
            #else
            _ = context; throw ScriptWidgetSystemServiceError.unavailable
            #endif
        }
    }

    #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(AlarmKit)
    /// The existing worker/receipt protocol is synchronous. Its completion box
    /// keeps an uncertain prepared write durable if native acknowledgment times out.
    /// Every native action still runs through the one shared Swift service.
    private static func native(_ request: HanlinAlarmOperationRequest,
                               validate: @escaping () throws -> Void) throws -> HanlinAlarmOperationResult {
        precondition(!Thread.isMainThread, "Widget system-service bridge is worker-only")
        let box = ScriptWidgetSystemCompletionBox()
        Task { @MainActor in
            do {
                try validate()
                let result = try await HanlinAppleAlarmService.shared.execute(request)
                let bytes = try JSONEncoder().encode(result)
                box.finish(.success(String(decoding: bytes, as: UTF8.self)))
            } catch { box.finish(.failure(error)) }
        }
        return try JSONDecoder().decode(HanlinAlarmOperationResult.self, from: Data(box.wait().utf8))
    }
    #endif
}
