import Foundation
import HanlinNativeScriptRuntime
import HanlinPlatformContracts
import HanlinScriptCompiler
import HanlinScriptExtensions
import HanlinScriptStore
import Testing
import UniformTypeIdentifiers
@testable import AI_Hanlin

extension HanlinUnifiedHostServicesE2ETests {
    @MainActor
    @Test func actualOwnedShareDispatchWaitsForTheVMAndPreservesResultsAcrossTwoSessions() async throws {
        let suffix = UUID().uuidString.lowercased()
        let callbackPhaseKey = "HanlinShareCallbackPhase_" + suffix
        UserDefaults.standard.removeObject(forKey: callbackPhaseKey)
        defer { UserDefaults.standard.removeObject(forKey: callbackPhaseKey) }
        let appID = "hanlin.share-test-\(suffix)"
        let directory = FileManager.default.temporaryDirectory.appending(path: "share-action-\(suffix)")
        let source = directory.appending(path: "Package")
        let app = source.appending(path: "nativescript/app")
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let manifest: [String: Any] = ["name": "Share Delivery \(suffix)", "version": "1.0.0",
            "entry": "nativescript/app/bundle.mjs", "runInApp": true, "hanlinRuntime": "hanlin-nativescript",
            "hanlinAppID": appID, "capabilities": ["inter-app.share", "node", "python", "javascript"],
            "actions": [["id": "share.capture", "capability": "inter-app.share",
                "handler": "nativescript/app/bundle.mjs", "title": "Capture shared items"]]]
        try JSONSerialization.data(withJSONObject: manifest).write(to: source.appending(path: "script.json"))
        try Data(#"{"name":"share-delivery-test","type":"module","main":"bundle.mjs","hanlinRuntime":"hanlin-nativescript","dependencies":{"@nativescript/core":"9.1.0"}}"#.utf8)
            .write(to: app.appending(path: "package.json"))
        try Data(#"""
        import { createHostServices } from '@hanlin/host-services';
        const recordPhase = phase => {
          try {
            NSUserDefaults.standardUserDefaults.setObjectForKey(phase, '__HANLIN_SHARE_CALLBACK_PHASE_KEY__');
          } catch (_) {}
        };
        recordPhase('fixture-entry');
        const host = createHostServices();
        recordPhase('host-facade-returned');
        const bridge = HanlinNativeServicesBridge.activeSessionBridge();
        bridge.registerRequestHandlerCapabilityHandler('share.capture', 'inter-app.share', (caller, json, reply) => {
          let callbackPhase = 'callback-entered';
          recordPhase(callbackPhase);
          (async () => {
            const input = JSON.parse(json);
            const results = [];
            for (const [kind, source] of [['node', "console.log('SHARE_NODE')"],
              ['typeScript', "const n: number = 42; console.log('SHARE_TS_' + n)"],
              ['localPython', "print('SHARE_PY')"], ['javaScriptCore', '21 * 2'], ['shell', 'pwd']]) {
              callbackPhase = 'before-runtime:' + kind;
              recordPhase(callbackPhase);
              results.push(await host.executeRuntime(kind, source));
            }
            callbackPhase = 'before-reply';
            recordPhase(callbackPhase);
            reply(JSON.stringify({caller, input, results}), null);
          })().catch(error => {
            const rejectedPhase = callbackPhase;
            recordPhase('callback-rejected:' + rejectedPhase);
            reply(null, String(error));
          });
        });
        recordPhase('registration-call-returned');
        """#.replacingOccurrences(of: "__HANLIN_SHARE_CALLBACK_PHASE_KEY__", with: callbackPhaseKey).utf8)
            .write(to: app.appending(path: "bundle.mjs"))
        let archive = directory.appending(path: "share-action.scripting")
        try HanlinScriptingPackageExporter().exportPackage(at: source, to: archive)
        let platform = HanlinScriptingPlatform.shared
        await platform.importPackage(from: archive)
        let preview = try #require(platform.preview)
        #expect(preview.canInstall)
        await platform.installPreview()
        let installed = try #require(platform.installedPackages.first(where: { $0.appID.rawValue == appID }))
        let installedID = installed.record.installedPackageID
        do {
            let target = try #require(platform.shareActionTargets.first(where: { $0.appID.rawValue == appID }))
            let group = try #require(FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.itorah.chavrusachat"))
            let inbox = try HanlinShareInboxStore(container: group)
            let queue = try HanlinScriptExtensionStore()
            // A last-observed, per-test scalar. It is not event history or an
            // atomic assertion that a VM or callback belongs to this batch.
            func observedCallbackPhase() -> String {
                let allowed: Set<String> = [
                    "awaiting-owned-callback", "fixture-entry", "host-facade-returned",
                    "registration-call-returned", "callback-entered", "before-reply",
                    "before-runtime:node", "before-runtime:typeScript", "before-runtime:localPython",
                    "before-runtime:javaScriptCore", "before-runtime:shell",
                    "callback-rejected:callback-entered", "callback-rejected:before-reply",
                    "callback-rejected:before-runtime:node", "callback-rejected:before-runtime:typeScript",
                    "callback-rejected:before-runtime:localPython",
                    "callback-rejected:before-runtime:javaScriptCore", "callback-rejected:before-runtime:shell"
                ]
                guard let value = UserDefaults.standard.string(forKey: callbackPhaseKey) else { return "not-observed" }
                return allowed.contains(value) ? value : "unrecognized-observation"
            }
            // Failure-only scalar observation. Do not retain a native session,
            // serialize shared text/results, or replace the original thrown error.
            @MainActor
            func recordShareWaitFailure(_ originalError: any Error, iteration: Int, batchID: UUID) {
                func bounded(_ value: String) -> String {
                    String(decoding: value.utf8.prefix(256), as: UTF8.self)
                }
                let current = platform.installedPackages.first {
                    $0.record.installedPackageID == installedID
                }?.record
                let activeApp = platform.activeApplicationID
                let nativeSession = HanlinNativeScriptSession.activeSessionIdentifier
                let windowRuntime = HanlinNativeScriptWindowSession.activeRuntimeSessionIdentifier
                var fields: [String: Any] = [
                    "schemaVersion": 1,
                    "test": "actualOwnedShareDispatchWaitsForTheVMAndPreservesResultsAcrossTwoSessions",
                    "sourceFile": #fileID, "phase": "terminal-receipt-wait",
                    "callbackPhase": observedCallbackPhase(),
                    "processID": ProcessInfo.processInfo.processIdentifier,
                    "observedAt": Date().timeIntervalSince1970,
                    "processUptime": ProcessInfo.processInfo.systemUptime,
                    "iteration": iteration, "batchID": batchID.uuidString.lowercased(),
                    "appID": bounded(appID), "installedID": bounded(installedID.rawValue),
                    "installedGeneration": String(installed.record.activeGeneration),
                    "installedSourceDigest": bounded(installed.record.sourceDigest),
                    "installedArtifactDigest": bounded(installed.record.artifactDigest),
                    "currentInstallationPresent": current != nil,
                    "activeApplicationPresent": activeApp != nil,
                    "activeApplicationID": bounded(activeApp?.rawValue ?? ""),
                    "activeNativeControllerPresent": platform.activeNativeScriptController != nil,
                    "nativeSessionPresent": nativeSession != nil,
                    "nativeSessionID": bounded(nativeSession ?? ""),
                    "windowRuntimePresent": windowRuntime != nil,
                    "windowRuntimeID": bounded(windowRuntime ?? ""),
                    "pendingInPlatform": platform.pendingResumeCommands.contains { $0.id == batchID },
                    "originalErrorType": bounded(String(reflecting: type(of: originalError)))
                ]
                if let current {
                    fields["currentGeneration"] = String(current.activeGeneration)
                    fields["currentSourceDigest"] = bounded(current.sourceDigest)
                    fields["currentArtifactDigest"] = bounded(current.artifactDigest)
                }
                // One existing per-ID API read; its existing store-lock policy
                // is unchanged. This is a sequential snapshot, not an atomic
                // claim that a process-global VM belongs to this invocation.
                do {
                    let observed = try queue.receipt(for: batchID)
                    fields["receiptPresent"] = observed != nil
                    if let observed {
                        fields["receiptInvocationID"] = observed.invocationID.uuidString.lowercased()
                        fields["receiptStatus"] = observed.status.rawValue
                        fields["receiptAttempt"] = observed.attempt
                        fields["receiptUpdatedAt"] = observed.updatedAt.timeIntervalSince1970
                        fields["receiptFailure"] = observed.failure?.rawValue ?? ""
                        fields["receiptCancellationRequested"] = observed.cancellationRequested
                        fields["receiptLeaseID"] = observed.leaseID?.uuidString.lowercased() ?? ""
                        if let expiry = observed.leaseExpiresAt { fields["receiptLeaseExpiresAt"] = expiry.timeIntervalSince1970 }
                        fields["receiptHasResult"] = observed.value != nil
                    }
                } catch {
                    fields["receiptReadErrorType"] = bounded(String(reflecting: type(of: error)))
                }
                guard let data = try? JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys]),
                      data.count <= 16_384 else {
                    print("HANLIN_SHARE_WAIT_FAILURE encoding_unavailable iteration=\(iteration) batch=\(batchID.uuidString.lowercased())")
                    return
                }
                print("HANLIN_SHARE_WAIT_FAILURE " + String(decoding: data, as: UTF8.self))
            }

            var batchIDs: [UUID] = []
            defer {
                for id in batchIDs {
                    try? FileManager.default.removeItem(at: inbox.directory.appending(path: "Batches/\(id.uuidString.lowercased())"))
                }
            }
            await platform.launch(installedID)
            #expect(platform.activeApplicationID == installedID)
            let fullText = String(repeating: "טקסט מלא🙂\n", count: 2000)
            for iteration in 0..<2 {
                let id = try inbox.begin()
                batchIDs.append(id)
                let provider = NSItemProvider(object: fullText as NSString)
                let item: HanlinShareItem = await withCheckedContinuation { continuation in
                    HanlinShareItemLoader.load(provider, store: inbox, batchID: id, ordinal: 0) {
                        continuation.resume(returning: $0)
                    }
                }
                _ = try inbox.commit(id, items: [item])
                UserDefaults.standard.set("awaiting-owned-callback", forKey: callbackPhaseKey)
                try await platform.submitShareBatch(id, to: target)
                if iteration == 0 {
                    // Same-package foreground VM still owns the isolate. Share
                    // actions are deliberately headless, so remain unstarted.
                    try await Task.sleep(for: .milliseconds(100))
                    let queued = try #require(try queue.receipt(for: id))
                    #expect(queued.status == .queued && queued.attempt == 0)
                    platform.dismissActiveApplication()
                }
                let deadline = ContinuousClock.now + .seconds(120)
                do {
                    while try queue.receipt(for: id)?.status.isTerminal != true {
                        try #require(ContinuousClock.now < deadline, "Actual Share action did not produce a terminal receipt")
                        try await Task.sleep(for: .milliseconds(25))
                    }
                } catch {
                    recordShareWaitFailure(error, iteration: iteration, batchID: id)
                    throw error
                }
                let receipt = try #require(try HanlinScriptExtensionStore().receipt(for: id))
                if !(receipt.status == .succeeded && receipt.attempt == 1) {
                    let fields: [String: Any] = [
                        "schemaVersion": 1, "phase": "terminal-receipt",
                        "processID": ProcessInfo.processInfo.processIdentifier, "iteration": iteration,
                        "invocationID": receipt.invocationID.uuidString.lowercased(),
                        "receiptStatus": receipt.status.rawValue, "receiptAttempt": receipt.attempt,
                        "receiptFailure": receipt.failure?.rawValue ?? "",
                        "receiptCancellationRequested": receipt.cancellationRequested,
                        "receiptHasResult": receipt.value != nil, "callbackPhase": observedCallbackPhase()
                    ]
                    if let data = try? JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys]),
                       data.count <= 4096 {
                        print("HANLIN_SHARE_TERMINAL_FAILURE " + String(decoding: data, as: UTF8.self))
                    } else {
                        print("HANLIN_SHARE_TERMINAL_FAILURE encoding_unavailable iteration=\(iteration)")
                    }

                    func terminalAuditOutcome(_ value: String) -> String {
                        switch value {
                        case "payload_too_large", "route_not_found", "capability_mismatch", "unauthorized",
                             "response_too_large", "success", "cancelled", "routeNotFound",
                             "capabilityMismatch", "payloadTooLarge", "responseTooLarge", "timedOut":
                            return value
                        default:
                            return value.hasPrefix("failure: ") ? "other-handler-error" : "unrecognized-audit-outcome"
                        }
                    }
                    let auditReadBeganAt = Date().timeIntervalSince1970
                    let brokerAudit = await HanlinMiniAppHost.shared.requestBroker.auditEvents()
                    let auditReadReturnedAt = Date().timeIntervalSince1970
                    let matchingAudit = brokerAudit.filter { $0.requestID == receipt.invocationID }
                    let auditRows: [[String: Any]] = matchingAudit.prefix(8).map { event in
                        [
                            "timestamp": event.timestamp.timeIntervalSince1970,
                            "requestID": event.requestID.uuidString.lowercased(),
                            "allowed": event.allowed, "payloadBytes": event.payloadBytes,
                            "callerMatches": event.caller.rawValue == "hanlin.host",
                            "targetMatches": event.target.rawValue == appID,
                            "actionMatches": event.action == target.actionID,
                            "finiteOutcome": terminalAuditOutcome(event.outcome)
                        ]
                    }
                    let auditFields: [String: Any] = [
                        "schemaVersion": 1,
                        "test": "AI_HLYTests/HanlinUnifiedHostServicesE2ETests/actualOwnedShareDispatchWaitsForTheVMAndPreservesResultsAcrossTwoSessions()",
                        "phase": "terminal-broker-audit",
                        "processID": ProcessInfo.processInfo.processIdentifier, "iteration": iteration,
                        "invocationID": receipt.invocationID.uuidString.lowercased(),
                        "receiptStatus": receipt.status.rawValue, "receiptAttempt": receipt.attempt,
                        "receiptFailure": receipt.failure?.rawValue ?? "",
                        "receiptHasResult": receipt.value != nil, "callbackPhase": observedCallbackPhase(),
                        "auditRetentionCount": brokerAudit.count, "auditMatchingCount": matchingAudit.count,
                        "auditRowsTruncated": matchingAudit.count - auditRows.count,
                        "readBeganAt": auditReadBeganAt, "readReturnedAt": auditReadReturnedAt,
                        "rows": auditRows
                    ]
                    let auditPrefix = "HANLIN_SHARE_TERMINAL_BROKER_AUDIT "
                    if let data = try? JSONSerialization.data(withJSONObject: auditFields, options: [.sortedKeys]),
                       data.count + auditPrefix.utf8.count + 1 <= 16_384 {
                        print(auditPrefix + String(decoding: data, as: UTF8.self))
                    } else {
                        print(auditPrefix + "encoding_unavailable")
                    }
                }
                #expect(receipt.status == .succeeded && receipt.attempt == 1)
                guard case .object(let result) = receipt.value,
                      case .object(let input) = result["input"], case .array(let items) = input["items"],
                      case .object(let shared) = items.first, case .array(let results) = result["results"] else {
                    Issue.record("Actual registered JavaScript action result was lost"); break
                }
                #expect(result["caller"] == .string("hanlin.host"))
                #expect(shared["text"] == .string(fullText))
                #expect(results.count == 5)
                for value in results {
                    guard case .object(let runtime) = value else { Issue.record("Missing runtime receipt"); continue }
                    #expect(runtime["exitCode"] == .integer(0))
                    #expect(runtime["wasCancelled"] == .bool(false))
                }
                // Identical batch cannot execute a second time after its real
                // result moved into Receipts; another target cannot replace it.
                try await platform.submitShareBatch(id, to: target)
                #expect(try queue.receipt(for: id) == receipt)
            }
            await platform.setEnabled(false, for: installedID)
            await #expect(throws: (any Error).self) {
                try await platform.submitShareBatch(UUID(), to: target)
            }
            await platform.uninstall(installedID)
        } catch {
            platform.dismissActiveApplication()
            await platform.uninstall(installedID)
            throw error
        }
    }
}
