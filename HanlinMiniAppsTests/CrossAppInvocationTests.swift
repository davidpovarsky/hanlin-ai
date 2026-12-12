import Foundation
import XCTest
import UIKit
import SwiftUI
import HanlinTextStudioMiniApp
import HanlinMiniAppsBridge
@testable import HanlinMiniApps

@MainActor
final class CrossAppInvocationTests: XCTestCase {
    private func fixture() throws -> (URL, MiniAppBridgeStore) {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        return (root, try MiniAppBridgeStore(containerURL: root))
    }
    private func request(_ text: String, operation: MiniAppOperation = .replaceSelection) -> MiniAppInvocation {
        .init(appID: "nativeapp.textstudio",
              source: .init(appID: "com.example.source", displayName: "Original",
                            documentID: UUID().uuidString, documentText: text),
              inputs: [.init(kind: .text, text: text)], operation: operation,
              callbacks: .init(success: URL(string: "original://miniapps/return"),
                               error: URL(string: "original://miniapps/error"),
                               cancel: URL(string: "original://miniapps/cancel")))
    }
    func testCompletionIsSavedBeforeSourceOpensAndSurvivesColdRestore() async throws {
        let (root, store) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let original = request("שלום 👨‍👩‍👧")
        _ = try store.enqueue(original)
        var calls = 0
        let session = HanlinExternalMiniAppSession(requestID: original.id, store: store) { url in
            calls += 1
            XCTAssertEqual(try? store.result(id: original.id)?.text, "חדש 🚀")
            XCTAssertEqual(URLComponents(url: url, resolvingAgainstBaseURL: false)?.host, "miniapps")
            return true
        }
        try session.restoreRequest()
        try await session.complete(.string("חדש 🚀"))
        XCTAssertEqual(calls, 1)
        let cold = HanlinExternalMiniAppSession(requestID: original.id,
            store: try MiniAppBridgeStore(containerURL: root), openSource: { _ in true })
        try cold.restoreRequest()
        XCTAssertEqual(cold.result?.text, "חדש 🚀")
        XCTAssertEqual(cold.result?.operation, .replaceSelection)
        XCTAssertNil(cold.view, "Completed invocations must not execute again.")
    }
    func testTwoWindowsKeepTheirOwnInputOutputAndCallbacks() async throws {
        let (root, store) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let first = request("ראשון"), second = request("שני", operation: .insert)
        _ = try store.enqueue(first); _ = try store.enqueue(second)
        let a = HanlinExternalMiniAppSession(requestID: first.id, store: store, openSource: { _ in true })
        let b = HanlinExternalMiniAppSession(requestID: second.id, store: store, openSource: { _ in true })
        try a.restoreRequest(); try b.restoreRequest()
        let context = try await b.perform("miniapps.context", payload: "{}")
        XCTAssertEqual(try JSONDecoder().decode(MiniAppInvocation.self, from: Data(context.utf8)), second)
        _ = try await b.perform("miniapps.complete", payload: #""B""#)
        _ = try await a.perform("miniapps.complete", payload: #""A""#)
        XCTAssertEqual(try store.result(id: first.id)?.text, "A")
        XCTAssertEqual(try store.result(id: second.id)?.text, "B")
        XCTAssertEqual(try store.result(id: second.id)?.operation, .insert)
    }
    func testCancelAndDisplayDoneReturnNoDocumentMutation() async throws {
        let (root, store) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let cancelled = request("do not insert"), viewed = request("view only")
        _ = try store.enqueue(cancelled); _ = try store.enqueue(viewed)
        let a = HanlinExternalMiniAppSession(requestID: cancelled.id, store: store, openSource: { _ in true })
        let b = HanlinExternalMiniAppSession(requestID: viewed.id, store: store, openSource: { _ in true })
        try a.restoreRequest(); try b.restoreRequest()
        await a.cancel(); await b.done()
        XCTAssertEqual(try store.result(id: cancelled.id)?.status, .cancelled)
        XCTAssertEqual(try store.result(id: viewed.id)?.operation, .display)
        XCTAssertTrue(try store.result(id: viewed.id)?.items.isEmpty == true)
    }
    func testActualProducerAttachmentOperationsPreserveBytes() async throws {
        let (root, store) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let original = request("")
        _ = try store.enqueue(original)
        let session = HanlinExternalMiniAppSession(requestID: original.id, store: store, openSource: { _ in true })
        try session.restoreRequest()
        let bytes = Data((0...255).map(UInt8.init))
        let payload = String(decoding: try JSONEncoder().encode(
            ["base64": bytes.base64EncodedString(), "name": "מקור.bin", "typeIdentifier": "public.data"]), as: UTF8.self)
        let encoded = try await session.perform("miniapps.writeAttachment", payload: payload)
        let item = try JSONDecoder().decode(MiniAppContent.self, from: Data(encoded.utf8))
        let id = try XCTUnwrap(item.attachmentID)
        let read = try await session.perform("miniapps.readAttachment", payload: "{\"id\":\"\(id.uuidString)\"}")
        let result = try JSONDecoder().decode([String: String].self, from: Data(read.utf8))
        XCTAssertEqual(Data(base64Encoded: try XCTUnwrap(result["base64"])), bytes)
        XCTAssertEqual(item.name, "מקור.bin")
    }
    func testUnavailableCallbackRetainsResultForSourceRecovery() async throws {
        let (root, store) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let original = request("")
        _ = try store.enqueue(original)
        var openCalls = 0
        let session = HanlinExternalMiniAppSession(requestID: original.id, store: store, openSource: { _ in
            openCalls += 1
            XCTAssertEqual(try? store.result(id: original.id)?.text, "retained")
            return false
        })
        try session.restoreRequest()
        let completion = try await session.perform("miniapps.complete", payload: #""retained""#)
        XCTAssertEqual(completion, #"{"ok":true}"#, "Completion acknowledges the saved result, independently of opening its source.")
        let response = try await session.perform("miniapps.return", payload: "{}")
        let acknowledgement = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: Data(response.utf8)) as? [String: Any])
        XCTAssertEqual(acknowledgement["ok"] as? Bool, false,
                       "A failed actual open callback must not return an unconditional success acknowledgement.")
        XCTAssertEqual(acknowledgement["requested"] as? Bool, true)
        XCTAssertEqual(acknowledgement["opened"] as? Bool, false)
        XCTAssertEqual(acknowledgement["status"] as? String, "failed")
        XCTAssertEqual(openCalls, 1)
        XCTAssertEqual(try store.pendingResults(sourceAppID: original.source.appID).map(\.text), ["retained"])
        XCTAssertNotNil(session.error)
        XCTAssertFalse(session.returning)

        // A source also needs its error callback if the chosen catalog app
        // disappears before the producer opens the request.
        let unavailable = MiniAppInvocation(appID: "missing-" + UUID().uuidString,
            source: original.source, callbacks: original.callbacks)
        try store.enqueue(unavailable)
        var errorCallbacks: [URL] = []
        let failedLaunch = HanlinExternalMiniAppSession(requestID: unavailable.id, store: store) { url in
            errorCallbacks.append(url)
            XCTAssertEqual(try? store.result(id: unavailable.id)?.status, .error)
            return false
        }
        await failedLaunch.load()
        let savedError = try XCTUnwrap(try store.result(id: unavailable.id))
        XCTAssertEqual(savedError.status, .error)
        XCTAssertEqual(errorCallbacks, [try XCTUnwrap(unavailable.callbackURL(for: savedError))])
        let cold = HanlinExternalMiniAppSession(requestID: unavailable.id, store: store) { _ in
            XCTFail("Restoring a saved error must not automatically reopen its callback.")
            return false
        }
        try cold.restoreRequest()
        XCTAssertEqual(cold.result, savedError)
        XCTAssertTrue(try store.pendingResults(sourceAppID: original.source.appID).contains(savedError))
    }

    func testConflictingCompletionIsRejectedWhileIdenticalRetryRemainsIdempotent() async throws {
        let (root, store) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let original = request("original")
        _ = try store.enqueue(original)
        let session = HanlinExternalMiniAppSession(requestID: original.id, store: store) { _ in
            XCTFail("Saving a result must not open its callback before miniapps.return.")
            return false
        }
        try session.restoreRequest()
        let first = try await session.perform("miniapps.complete", payload: #""first""#)
        XCTAssertEqual(first, #"{"ok":true}"#)
        let saved = try XCTUnwrap(store.result(id: original.id))
        let retry = try await session.perform("miniapps.complete", payload: #""first""#)
        XCTAssertEqual(retry, first)

        do {
            _ = try await session.perform("miniapps.complete", payload: #""different""#)
            XCTFail("A conflicting output must not receive a successful completion acknowledgement.")
        } catch let error as MiniAppBridgeError {
            XCTAssertEqual(error, .conflictingResult)
        }
        XCTAssertEqual(try store.result(id: original.id), saved)
        XCTAssertEqual(session.result, saved)
        XCTAssertEqual(try store.pendingResults(sourceAppID: original.source.appID), [saved])
    }

    func testByteDistinctEquivalentCompletionIsRejectedWithoutOpeningItsCallback() async throws {
        let (root, store) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let original = request("original")
        try store.enqueue(original)
        let session = HanlinExternalMiniAppSession(requestID: original.id, store: store) { _ in
            XCTFail("A rejected completion must not open the source callback.")
            return false
        }
        try session.restoreRequest()
        let first = "a\u{0301}\u{0323}", reordered = "a\u{0323}\u{0301}"
        XCTAssertEqual(first, reordered)
        XCTAssertNotEqual(Data(first.utf8), Data(reordered.utf8))
        func payload(_ value: String) throws -> String {
            String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
        }
        let accepted = try await session.perform("miniapps.complete", payload: payload(first))
        XCTAssertEqual(accepted, #"{"ok":true}"#)
        let repeated = try await session.perform("miniapps.complete", payload: payload(first))
        XCTAssertEqual(repeated, accepted)
        do {
            try await session.complete(.string(reordered))
            XCTFail("Canonical String equality cannot acknowledge a byte-distinct durable result.")
        } catch let error as MiniAppBridgeError {
            XCTAssertEqual(error, .conflictingResult)
        }
        XCTAssertEqual(Data(try XCTUnwrap(store.result(id: original.id)).text.utf8), Data(first.utf8))
        XCTAssertEqual(Data(try XCTUnwrap(session.result).text.utf8), Data(first.utf8))
        let cold = HanlinExternalMiniAppSession(requestID: original.id,
            store: try MiniAppBridgeStore(containerURL: root), openSource: { _ in false })
        try cold.restoreRequest()
        XCTAssertEqual(Data(try XCTUnwrap(cold.result).text.utf8), Data(first.utf8))
        XCTAssertNil(cold.view)
    }

    func testStaleSessionCannotAcknowledgeCompletionAfterAnotherSessionCancels() async throws {
        let (root, store) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let original = request("original")
        _ = try store.enqueue(original)
        let active = HanlinExternalMiniAppSession(requestID: original.id, store: store, openSource: { _ in true })
        let stale = HanlinExternalMiniAppSession(requestID: original.id, store: store, openSource: { _ in true })
        try active.restoreRequest()
        try stale.restoreRequest()
        _ = try await active.perform("miniapps.cancel", payload: "{}")
        let cancelled = try XCTUnwrap(store.result(id: original.id))
        XCTAssertEqual(cancelled.status, .cancelled)

        do {
            _ = try await stale.perform("miniapps.complete", payload: #""late result""#)
            XCTFail("An output from a stale session cannot replace or acknowledge a cancelled invocation.")
        } catch let error as MiniAppBridgeError {
            XCTAssertEqual(error, .conflictingResult)
        }
        XCTAssertEqual(stale.result, cancelled)
        XCTAssertEqual(try store.result(id: original.id), cancelled)
        let cold = HanlinExternalMiniAppSession(requestID: original.id,
            store: try MiniAppBridgeStore(containerURL: root), openSource: { _ in true })
        try cold.restoreRequest()
        XCTAssertEqual(cold.result, cancelled)
        XCTAssertNil(cold.view)
    }

    func testTextStudioWindowsRestoreTheirOwnDrafts() throws {
        let suite = "MiniAppsTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let a = UserDefaultsTextStudioStorage(defaults: defaults, keyPrefix: "request-A.")
        let b = UserDefaultsTextStudioStorage(defaults: defaults, keyPrefix: "request-B.")
        a.setPersistentString("ראשון", forKey: "draft")
        b.setPersistentString("שני 👨‍👩‍👧", forKey: "draft")
        let coldA = UserDefaultsTextStudioStorage(defaults: defaults, keyPrefix: "request-A.")
        XCTAssertEqual(coldA.persistentString(forKey: "draft"), "ראשון")
        XCTAssertEqual(b.persistentString(forKey: "draft"), "שני 👨‍👩‍👧")
        XCTAssertNil(defaults.string(forKey: "draft"), "Shared invocations must preserve ordinary TextStudio draft.")
        a.setPersistentString("", forKey: "draft")
        XCTAssertEqual(coldA.persistentString(forKey: "draft"), "", "An intentionally empty restored draft is still a draft.")
    }

    func testReusingValueWindowKeepsItsInvocationBindingCurrent() {
        let first = UUID(), second = UUID()
        var sceneIdentity: UUID? = first
        let binding = Binding<UUID?>(get: { sceneIdentity }, set: { sceneIdentity = $0 })
        let window = HanlinMiniAppsWindow(requestID: binding)
        XCTAssertEqual(window.externalRequestID, first)
        window.externalRequestID = second
        XCTAssertEqual(sceneIdentity, second,
            "Reusing a window must update the WindowGroup value used for focus and restoration.")
        XCTAssertEqual(window.externalRequestID, second)
        window.externalRequestID = nil
        XCTAssertNil(sceneIdentity, "Closing the invocation must clear the same scene identity.")
    }

    func testRemovingInvocationOwnerCancelsWhileSessionIsStillRetained() throws {
        let (root, store) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let original = request("close this invocation")
        _ = try store.enqueue(original)
        let session = HanlinExternalMiniAppSession(
            requestID: original.id, store: store, openSource: { _ in true })
        try session.restoreRequest()
        var owner: HanlinExternalMiniAppLifetime? = .init(session: session)
        weak var weakOwner = owner
        owner = nil
        XCTAssertNil(weakOwner)
        XCTAssertEqual(try store.result(id: original.id)?.status, .cancelled,
            "Removing the view owner must persist cancellation even if async work retains the session.")
        XCTAssertNil(session.request)
        XCTAssertNil(session.view)
    }

    func testActualIncomingRequestsCreateDistinctIPadScenes() async throws {
        XCTAssertEqual(UIDevice.current.userInterfaceIdiom, .pad, "This scope requires the actual iPad destination.")
        let store = try MiniAppBridgeStore()
        let before = Set(UIApplication.shared.connectedScenes.map { $0.session.persistentIdentifier })
        let first = request("scene one"), second = request("scene two")
        let firstURL = try store.enqueue(first), secondURL = try store.enqueue(second)
        for url in [firstURL, secondURL] {
            let opened = await withCheckedContinuation { continuation in
                UIApplication.shared.open(url, options: [:]) { continuation.resume(returning: $0) }
            }
            XCTAssertTrue(opened, "The shipping URL scheme must accept the durable invocation.")
        }
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(30))
        while clock.now < deadline {
            let createdCount = Set(UIApplication.shared.connectedScenes.map { $0.session.persistentIdentifier })
                .subtracting(before).count
            if createdCount >= 2 { break }
            try await Task.sleep(for: .milliseconds(100))
        }
        let created = UIApplication.shared.connectedScenes.filter { !before.contains($0.session.persistentIdentifier) }
        XCTAssertGreaterThanOrEqual(created.count, 2)
        for scene in created {
            UIApplication.shared.requestSceneSessionDestruction(scene.session, options: nil)
        }
    }

    func testRetiredLoadOperationCannotAffectReloadedPendingInvocation() async throws {
        let (root, store) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let original = request("pending input")
        try store.enqueue(original)
        let seed = try store.writeAttachment(Data([1, 2, 3]), name: "original.bin")
        let seedID = try XCTUnwrap(seed.attachmentID)
        let attachmentDirectory = try store.attachmentURL(id: seedID).deletingLastPathComponent()
        let originalFiles = try FileManager.default.contentsOfDirectory(atPath: attachmentDirectory.path).sorted()
        var openCalls = 0
        let session = HanlinExternalMiniAppSession(requestID: original.id, store: store) { _ in
            openCalls += 1
            return true
        }
        let firstGeneration = try XCTUnwrap(session.beginLoad())
        XCTAssertNil(session.beginLoad(), "An already-loading session must not create another generation.")
        try session.restoreRequest()
        let retired = session.makeLoadCallbacks(for: firstGeneration)
        session.discardCancelledLoad(firstGeneration)
        session.endLoad(firstGeneration)
        XCTAssertNil(session.request)
        XCTAssertFalse(session.loading)
        XCTAssertNil(try store.result(id: original.id))
        XCTAssertEqual(try store.pendingRequests(), [original])

        let currentGeneration = try XCTUnwrap(session.beginLoad())
        try session.restoreRequest()
        let current = session.makeLoadCallbacks(for: currentGeneration)
        session.discardCancelledLoad(firstGeneration)
        session.endLoad(firstGeneration)
        XCTAssertTrue(session.loading, "A retired load's cleanup must not reset the new load.")
        XCTAssertEqual(session.request, original)
        XCTAssertNil(session.beginLoad(), "A restored request must retain its current generation.")
        session.endLoad(currentGeneration)

        let attachmentPayload = String(decoding: try JSONEncoder().encode(
            ["base64": Data([4, 5, 6]).base64EncodedString(), "name": "new.bin"]), as: UTF8.self)
        let staleOperations = [
            ("miniapps.context", "{}"),
            ("miniapps.readAttachment", "{\"id\":\"\(seedID.uuidString)\"}"),
            ("miniapps.writeAttachment", attachmentPayload),
            ("miniapps.complete", #""retired output""#),
            ("miniapps.cancel", "{}"),
            ("miniapps.return", "{}")
        ]
        for (operation, payload) in staleOperations {
            do {
                _ = try await retired.operation(operation, payload)
                XCTFail("The retired load must not dispatch \(operation).")
            } catch is CancellationError {}
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: attachmentDirectory.path).sorted(),
                       originalFiles)
        XCTAssertNil(try store.result(id: original.id))
        XCTAssertEqual(openCalls, 0)

        let context = try await current.operation("miniapps.context", "{}")
        XCTAssertEqual(try JSONDecoder().decode(MiniAppInvocation.self, from: Data(context.utf8)), original)
        let encoded = try await current.operation("miniapps.writeAttachment", attachmentPayload)
        let added = try JSONDecoder().decode(MiniAppContent.self, from: Data(encoded.utf8))
        XCTAssertEqual(try Data(contentsOf: store.attachmentURL(id: XCTUnwrap(added.attachmentID))), Data([4, 5, 6]))
        let saved = try await current.operation("miniapps.complete", #""current output""#)
        XCTAssertEqual(saved, #"{"ok":true}"#)
        do {
            _ = try await retired.operation("miniapps.return", "{}")
            XCTFail("A retired callback must not open the current generation's saved result.")
        } catch is CancellationError {}
        XCTAssertEqual(openCalls, 0)
        _ = try await current.operation("miniapps.return", "{}")
        XCTAssertEqual(openCalls, 1)
        XCTAssertEqual(try store.result(id: original.id)?.text, "current output")
    }

    func testRetiredNativeCompletionCannotPublishForReloadedInvocation() async throws {
        let (root, store) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let original = request("native input")
        try store.enqueue(original)
        var openCalls = 0
        let session = HanlinExternalMiniAppSession(requestID: original.id, store: store) { _ in
            openCalls += 1
            XCTAssertEqual(try? store.result(id: original.id)?.text, "current native output")
            return true
        }
        let firstGeneration = try XCTUnwrap(session.beginLoad())
        try session.restoreRequest()
        let retired = session.makeLoadCallbacks(for: firstGeneration)
        session.discardCancelledLoad(firstGeneration)
        session.endLoad(firstGeneration)
        let currentGeneration = try XCTUnwrap(session.beginLoad())
        try session.restoreRequest()
        let current = session.makeLoadCallbacks(for: currentGeneration)
        session.endLoad(currentGeneration)

        do {
            try await retired.complete(.string("retired native output"))
            XCTFail("The native completion closure must retain its originating load.")
        } catch is CancellationError {}
        XCTAssertNil(try store.result(id: original.id))
        XCTAssertEqual(openCalls, 0)
        try await current.complete(.string("current native output"))
        let saved = try XCTUnwrap(store.result(id: original.id))
        XCTAssertEqual(saved.requestID, original.id)
        XCTAssertEqual(saved.text, "current native output")
        XCTAssertEqual(openCalls, 1)
        do {
            try await retired.complete(.string("another retired output"))
            XCTFail("A retained native callback must remain retired after the new result commits.")
        } catch is CancellationError {}
        XCTAssertEqual(try store.result(id: original.id), saved)
        XCTAssertEqual(openCalls, 1)
    }

    func testUICancelAndCloseInvalidateEscapedLoadCallbacks() async throws {
        for closesOwner in [false, true] {
            let (root, store) = try fixture()
            defer { try? FileManager.default.removeItem(at: root) }
            let original = request("cancelled input")
            try store.enqueue(original)
            var openCalls = 0
            let session = HanlinExternalMiniAppSession(requestID: original.id, store: store) { _ in
                openCalls += 1
                return true
            }
            let generation = try XCTUnwrap(session.beginLoad())
            try session.restoreRequest()
            let callbacks = session.makeLoadCallbacks(for: generation)
            session.endLoad(generation)
            if closesOwner { session.close() } else { await session.cancel() }
            let cancelled = try XCTUnwrap(store.result(id: original.id))
            XCTAssertEqual(cancelled.status, .cancelled)
            let opensAfterRetirement = openCalls
            let filesAfterRetirement = try FileManager.default.contentsOfDirectory(atPath: store.rootURL.path).sorted()
            for (operation, payload) in [
                ("miniapps.writeAttachment", #"{"base64":"AQI=","name":"retired.bin"}"#),
                ("miniapps.complete", #""retired""#),
                ("miniapps.return", "{}")
            ] {
                do {
                    _ = try await callbacks.operation(operation, payload)
                    XCTFail("Retired UI ownership must reject \(operation).")
                } catch is CancellationError {}
            }
            do {
                try await callbacks.complete(.string("retired"))
                XCTFail("Retired UI ownership must reject native completion.")
            } catch is CancellationError {}
            XCTAssertEqual(try store.result(id: original.id), cancelled)
            XCTAssertEqual(openCalls, opensAfterRetirement)
            XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: store.rootURL.path).sorted(),
                           filesAfterRetirement)
        }
    }

    func testCurrentLoadCallbacksPreserveExactRetryAndReturnAcknowledgement() async throws {
        let (root, store) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let original = request("original")
        try store.enqueue(original)
        var openCalls = 0
        let session = HanlinExternalMiniAppSession(requestID: original.id, store: store) { _ in
            openCalls += 1
            return false
        }
        let generation = try XCTUnwrap(session.beginLoad())
        try session.restoreRequest()
        let callbacks = session.makeLoadCallbacks(for: generation)
        session.endLoad(generation)
        let first = "a\u{0301}\u{0323}", reordered = "a\u{0323}\u{0301}"
        XCTAssertEqual(first, reordered)
        XCTAssertNotEqual(Data(first.utf8), Data(reordered.utf8))
        let payload = String(decoding: try JSONEncoder().encode(first), as: UTF8.self)
        let accepted = try await callbacks.operation("miniapps.complete", payload)
        let repeated = try await callbacks.operation("miniapps.complete", payload)
        XCTAssertEqual(accepted, #"{"ok":true}"#)
        XCTAssertEqual(repeated, accepted)
        do {
            try await callbacks.complete(.string(reordered))
            XCTFail("A current callback must preserve the original byte-distinct result conflict.")
        } catch let error as MiniAppBridgeError {
            XCTAssertEqual(error, .conflictingResult)
        }
        XCTAssertEqual(Data(try XCTUnwrap(store.result(id: original.id)).text.utf8), Data(first.utf8))
        XCTAssertEqual(openCalls, 0)
        let encoded = try await callbacks.operation("miniapps.return", "{}")
        let acknowledgement = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: Data(encoded.utf8)) as? [String: Any])
        XCTAssertEqual(acknowledgement["ok"] as? Bool, false)
        XCTAssertEqual(acknowledgement["opened"] as? Bool, false)
        XCTAssertEqual(acknowledgement["requested"] as? Bool, true)
        XCTAssertEqual(acknowledgement["status"] as? String, "failed")
        XCTAssertEqual(openCalls, 1)
        XCTAssertEqual(Data(try XCTUnwrap(store.result(id: original.id)).text.utf8), Data(first.utf8))
    }

    func testBoundCancelKeepsOriginalGenerationAndTerminalContract() async throws {
        let (root, store) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let original = request("cancel operation")
        try store.enqueue(original)
        var opened: [URL] = []
        let session = HanlinExternalMiniAppSession(requestID: original.id, store: store) { url in
            opened.append(url)
            return true
        }
        let generation = try XCTUnwrap(session.beginLoad())
        try session.restoreRequest()
        let callbacks = session.makeLoadCallbacks(for: generation)
        session.endLoad(generation)
        let acknowledgement = try await callbacks.operation("miniapps.cancel", "{}")
        XCTAssertEqual(acknowledgement, #"{"ok":true}"#)
        let cancelled = try XCTUnwrap(store.result(id: original.id))
        XCTAssertEqual(cancelled.status, .cancelled)
        XCTAssertTrue(opened.isEmpty)
        let context = try await callbacks.operation("miniapps.context", "{}")
        XCTAssertEqual(try JSONDecoder().decode(MiniAppInvocation.self, from: Data(context.utf8)), original)
        do {
            _ = try await callbacks.operation("miniapps.complete", #""not the cancelled result""#)
            XCTFail("The original terminal result must still reject a conflicting completion.")
        } catch let error as MiniAppBridgeError {
            XCTAssertEqual(error, .conflictingResult)
        }
        _ = try await callbacks.operation("miniapps.return", "{}")
        XCTAssertEqual(opened, [try XCTUnwrap(original.callbackURL(for: cancelled))])
        XCTAssertEqual(try store.result(id: original.id), cancelled)
    }

    func testSynchronousSourceOpenReentrancyPreservesCommittedWinner() async throws {
        for returnsThroughOperation in [false, true] {
            let (root, store) = try fixture()
            defer { try? FileManager.default.removeItem(at: root) }
            let original = request("input")
            try store.enqueue(original)
            weak var retainedSession: HanlinExternalMiniAppSession?
            var openCalls = 0
            let session = HanlinExternalMiniAppSession(requestID: original.id, store: store) { _ in
                openCalls += 1
                XCTAssertEqual(try? store.result(id: original.id)?.text, "committed")
                retainedSession?.close()
                return true
            }
            retainedSession = session
            let generation = try XCTUnwrap(session.beginLoad())
            try session.restoreRequest()
            let callbacks = session.makeLoadCallbacks(for: generation)
            session.endLoad(generation)
            if returnsThroughOperation {
                _ = try await callbacks.operation("miniapps.complete", #""committed""#)
                let encoded = try await callbacks.operation("miniapps.return", "{}")
                let acknowledgement = try XCTUnwrap(
                    try JSONSerialization.jsonObject(with: Data(encoded.utf8)) as? [String: Any])
                XCTAssertEqual(acknowledgement["opened"] as? Bool, true)
                XCTAssertEqual(acknowledgement["status"] as? String, "opened")
            } else {
                try await callbacks.complete(.string("committed"))
            }
            let saved = try XCTUnwrap(store.result(id: original.id))
            XCTAssertEqual(saved.status, .success)
            XCTAssertEqual(saved.text, "committed")
            XCTAssertEqual(session.result, saved)
            XCTAssertNil(session.request)
            XCTAssertEqual(openCalls, 1)
        }
    }

    @MainActor
    private final class DeferredSourceOpen {
        private let started: XCTestExpectation
        private var outcome: Bool?
        private var continuation: CheckedContinuation<Bool, Never>?

        init(started: XCTestExpectation) { self.started = started }

        func open() async -> Bool {
            started.fulfill()
            return await withCheckedContinuation { continuation in
                if let outcome { continuation.resume(returning: outcome) }
                else { self.continuation = continuation }
            }
        }

        func finish(_ opened: Bool) {
            guard outcome == nil else { return }
            outcome = opened
            let pending = continuation
            continuation = nil
            pending?.resume(returning: opened)
        }
    }

    func testAwaitedSourceOpenAfterClosePreservesCommittedWinner() async throws {
        for returnsThroughOperation in [false, true] {
            let (root, store) = try fixture()
            defer { try? FileManager.default.removeItem(at: root) }
            let original = request("input")
            try store.enqueue(original)
            let started = expectation(description: "The original source-open callback has begun.")
            let gate = DeferredSourceOpen(started: started)
            var openCalls = 0
            let session = HanlinExternalMiniAppSession(requestID: original.id, store: store) { _ in
                openCalls += 1
                XCTAssertEqual(try? store.result(id: original.id)?.text, "committed")
                return await gate.open()
            }
            let generation = try XCTUnwrap(session.beginLoad())
            try session.restoreRequest()
            let callbacks = session.makeLoadCallbacks(for: generation)
            session.endLoad(generation)
            let completion = Task { @MainActor in
                if returnsThroughOperation {
                    _ = try await callbacks.operation("miniapps.complete", #""committed""#)
                    let encoded = try await callbacks.operation("miniapps.return", "{}")
                    let acknowledgement = try XCTUnwrap(
                        try JSONSerialization.jsonObject(with: Data(encoded.utf8)) as? [String: Any])
                    XCTAssertEqual(acknowledgement["opened"] as? Bool, true)
                    XCTAssertEqual(acknowledgement["status"] as? String, "opened")
                } else {
                    try await callbacks.complete(.string("committed"))
                }
            }
            defer {
                gate.finish(false)
                completion.cancel()
            }
            await fulfillment(of: [started], timeout: 3)
            let saved = try XCTUnwrap(store.result(id: original.id))
            XCTAssertEqual(saved.status, .success)
            XCTAssertEqual(saved.text, "committed")
            session.close()
            gate.finish(true)
            try await completion.value
            XCTAssertEqual(try store.result(id: original.id), saved)
            XCTAssertEqual(session.result, saved)
            XCTAssertNil(session.request)
            XCTAssertFalse(session.returning)
            XCTAssertEqual(openCalls, 1)
        }
    }

    func testCancelledBoundCallerCannotMutateCurrentInvocationAndCanRetry() async throws {
        for operation in [
            "miniapps.context", "miniapps.readAttachment", "miniapps.writeAttachment",
            "miniapps.complete", "miniapps.cancel", "miniapps.return", "native.complete"
        ] {
            let (root, store) = try fixture()
            defer { try? FileManager.default.removeItem(at: root) }
            let original = request("pending input")
            try store.enqueue(original)
            let seedBytes = Data([1, 2, 3])
            let seed = try store.writeAttachment(seedBytes, name: "original.bin")
            let seedID = try XCTUnwrap(seed.attachmentID)
            let seedURL = try store.attachmentURL(id: seedID)
            let attachmentDirectory = seedURL.deletingLastPathComponent()
            let originalFiles = try FileManager.default.contentsOfDirectory(atPath: attachmentDirectory.path).sorted()
            var openCalls = 0
            let session = HanlinExternalMiniAppSession(requestID: original.id, store: store) { _ in
                openCalls += 1
                return true
            }
            let generation = try XCTUnwrap(session.beginLoad())
            try session.restoreRequest()
            let callbacks = session.makeLoadCallbacks(for: generation)
            session.endLoad(generation)
            let attachmentPayload = String(decoding: try JSONEncoder().encode(
                ["base64": Data([4, 5, 6]).base64EncodedString(), "name": "new.bin"]), as: UTF8.self)
            let payload = switch operation {
            case "miniapps.readAttachment": "{\"id\":\"\(seedID.uuidString)\"}"
            case "miniapps.writeAttachment": attachmentPayload
            case "miniapps.complete": #""current output""#
            default: "{}"
            }
            // Both tasks use MainActor: cancel before yielding to the child,
            // without changing the invocation's still-current load generation.
            let cancelledCaller = Task { @MainActor in
                XCTAssertTrue(Task.isCancelled)
                if operation == "native.complete" {
                    try await callbacks.complete(.string("current output"))
                } else {
                    _ = try await callbacks.operation(operation, payload)
                }
            }
            cancelledCaller.cancel()
            do {
                try await cancelledCaller.value
                XCTFail("A cancelled bound caller must not dispatch \(operation).")
            } catch is CancellationError {}
            XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: attachmentDirectory.path).sorted(),
                           originalFiles)
            XCTAssertEqual(try Data(contentsOf: seedURL), seedBytes)
            XCTAssertNil(try store.result(id: original.id))
            XCTAssertNil(session.result)
            XCTAssertEqual(try store.pendingRequests(), [original])
            XCTAssertEqual(session.request, original)
            XCTAssertFalse(session.loading)
            XCTAssertFalse(session.returning)
            XCTAssertNil(session.error)
            XCTAssertEqual(openCalls, 0)

            XCTAssertFalse(Task.isCancelled, "Cancelling one caller must not cancel its owner.")
            let context = try await callbacks.operation("miniapps.context", "{}")
            XCTAssertEqual(try JSONDecoder().decode(MiniAppInvocation.self, from: Data(context.utf8)), original)
            let read = try await callbacks.operation("miniapps.readAttachment", "{\"id\":\"\(seedID.uuidString)\"}")
            let decoded = try JSONDecoder().decode([String: String].self, from: Data(read.utf8))
            XCTAssertEqual(Data(base64Encoded: try XCTUnwrap(decoded["base64"])), seedBytes)
            let written = try await callbacks.operation("miniapps.writeAttachment", attachmentPayload)
            let item = try JSONDecoder().decode(MiniAppContent.self, from: Data(written.utf8))
            XCTAssertEqual(try Data(contentsOf: store.attachmentURL(id: XCTUnwrap(item.attachmentID))), Data([4, 5, 6]))
            if operation == "native.complete" {
                try await callbacks.complete(.string("current output"))
            } else {
                let acknowledgement = try await callbacks.operation(
                    operation == "miniapps.cancel" ? "miniapps.cancel" : "miniapps.complete",
                    operation == "miniapps.cancel" ? "{}" : #""current output""#)
                XCTAssertEqual(acknowledgement, #"{"ok":true}"#)
            }
            let saved = try XCTUnwrap(store.result(id: original.id))
            XCTAssertEqual(saved.requestID, original.id)
            XCTAssertEqual(saved.status, operation == "miniapps.cancel" ? .cancelled : .success)
            if operation != "miniapps.cancel" { XCTAssertEqual(saved.text, "current output") }
            XCTAssertEqual(session.result, saved)
            XCTAssertEqual(openCalls, operation == "native.complete" ? 1 : 0)
            if operation == "miniapps.return" {
                let returned = try await callbacks.operation("miniapps.return", "{}")
                let acknowledgement = try XCTUnwrap(
                    try JSONSerialization.jsonObject(with: Data(returned.utf8)) as? [String: Any])
                XCTAssertEqual(acknowledgement["opened"] as? Bool, true)
                XCTAssertEqual(acknowledgement["status"] as? String, "opened")
                XCTAssertEqual(openCalls, 1)
            }
            XCTAssertEqual(try store.result(id: original.id), saved)
        }
    }
}
