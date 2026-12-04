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
            _ = try await session.perform("miniapps.complete", payload: payload(reordered))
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
}
