import AppIntents
import CryptoKit
import Foundation
import HanlinExtensionContracts
import HanlinPlatformContracts
import HanlinScriptContracts
import HanlinScriptExtensions
import HanlinTranslationUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Nonshipping system qualification UI. The actual store, envelope, queue,
/// native renderer, Share controller and result intent are original SDK code.
struct HanlinSystemShareLabView: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> HanlinSystemShareLabController {
        HanlinSystemShareLabController()
    }
    func updateUIViewController(_ controller: HanlinSystemShareLabController, context: Context) {}
}

struct HanlinActionsLabIntents: AppIntentsPackage {
    static var includedPackages: [any AppIntentsPackage.Type] {
        [HanlinScriptExtensionIntentsPackage.self, HanlinNativePresentationIntentsPackage.self]
    }
}

@MainActor
final class HanlinSystemShareLabController: UIViewController {
    private let status = UILabel()
    private let receiptStatus = UILabel()
    private var receiptObservationTask: Task<Void, Never>?
    private var receiptObservation: [String: Any]?
    private var store: HanlinScriptExtensionStore?
    private var identity: HanlinScriptExtensionIdentity?
    private var publishedProgram: Data?
    private var evidence: [[String: Any]] = []
    private let inputText = "שלום from system Share"
    private var isSharing = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        let title = UILabel()
        title.text = "MiniApps System Share Lab"
        title.font = .preferredFont(forTextStyle: .title2)
        status.numberOfLines = 0
        status.accessibilityIdentifier = "qa.share.status"
        receiptStatus.accessibilityIdentifier = "qa.share.receiptObservation"
        receiptStatus.numberOfLines = 0
        let share = UIButton(type: .system)
        share.setTitle("Share a MiniApp request", for: .normal)
        share.accessibilityIdentifier = "qa.share.open"
        share.addTarget(self, action: #selector(openMiniApp), for: .touchUpInside)
        let ordinary = UIButton(type: .system)
        ordinary.setTitle("Share ordinary JSON", for: .normal)
        ordinary.accessibilityIdentifier = "qa.share.ordinary"
        ordinary.addTarget(self, action: #selector(openOrdinary), for: .touchUpInside)
        let stack = UIStackView(arrangedSubviews: [title, status, receiptStatus, share, ordinary])
        
        for (title, identifier, action) in [
            ("Probe durable success winner", "qa.share.probe.success", #selector(probeSuccess)),
            ("Probe cancellation winner", "qa.share.probe.cancel", #selector(probeCancel)),
            ("Probe original persistence failure", "qa.share.probe.failure", #selector(probeFailure))
        ] {
            let button = UIButton(type: .system)
            button.setTitle(title, for: .normal)
            button.accessibilityIdentifier = identifier
            button.addTarget(self, action: action, for: .touchUpInside)
            stack.addArrangedSubview(button)
        }

        stack.axis = .vertical
        stack.spacing = 20
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor),
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 28)
        ])
        do {
            let documents = try FileManager.default.url(for: .documentDirectory,
                in: .userDomainMask, appropriateFor: nil, create: true)
            let previous = documents.appending(path: "system-share-results.json")
            if let data = try? Data(contentsOf: previous),
               let values = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
                evidence = values
            }
            try seedOriginalPublication(); status.text = "Ready"
        }
        catch { status.text = "PREPARATION ERROR \(error)" }
    }

    private func seedOriginalPublication() throws {
        let configuration = try HanlinExtensionHostConfiguration.load()
        let current = try HanlinScriptExtensionStore(hostConfiguration: configuration)
        let identity = HanlinScriptExtensionIdentity(
            installedPackageID: try .init(validating: "installed.system.share.qa"),
            packageID: try .init(validating: "package.system.share.qa"),
            generation: 1, entrypointID: "intents.systemShare")
        let javaScript = """
        (props, environment) => React.createElement(VStack, {},
          React.createElement(Text, {}, "System Share counter"),
          React.createElement(Text, {}, environment.presentation.inputText),
          React.createElement(Button, {target: "choose", onPress: () => {
            const count = (props.count || 0) + 1;
            return {...props, count,
              __hanlinPresentationEffect: {output: {
                count, inputText: environment.presentation.inputText,
                seed: environment.presentation.parameters.seed,
                invocationID: environment.presentation.sessionID
              }}};
          }}, React.createElement(Text, {}, "Choose value")),
          React.createElement(Text, {}, "Count " + String(props.count || 0))
        )
        """
        let sourceHash = SHA256.hash(data: Data(javaScript.utf8))
            .map { String(format: "%02x", $0) }.joined()
        let program = HanlinWidgetProgram(engine: .expo,
            sourceSHA256: sourceHash, compilerSHA256: sourceHash,
            javaScript: javaScript,
            actions: [.init(id: "choose", kind: .expoCallback)],
            families: ["systemLarge"])
        let bytes = try JSONEncoder().encode(program)
        publishedProgram = bytes
        let artifact = try current.storeArtifact(data: bytes,
            installedPackageID: identity.installedPackageID, generation: identity.generation)
        try current.save(.init(schemaVersion: 2, generatedAt: .now,
            intentEntities: [.init(identity: identity, id: "action.systemShare",
                displayName: "System Share Counter", appID: try .init(validating: "app.system.share.qa"),
                nativePresentation: .init(engine: .expo, programRef: artifact.ref,
                                          programSHA256: artifact.sha256))]))
        self.store = current
        self.identity = identity
    }


    private func seedProbePublication(id: UUID, store: HanlinScriptExtensionStore) throws -> HanlinScriptExtensionIdentity {
        guard let bytes = publishedProgram else { throw CocoaError(.fileReadUnknown) }
        let identity = HanlinScriptExtensionIdentity(
            installedPackageID: try .init(validating: "installed.system.probe.\(id.uuidString.lowercased())"),
            packageID: try .init(validating: "package.system.share.qa"),
            generation: 1, entrypointID: "intents.systemShare")
        let artifact = try store.storeArtifact(data: bytes,
            installedPackageID: identity.installedPackageID, generation: 1)
        try store.save(.init(schemaVersion: 2, generatedAt: .now,
            intentEntities: [.init(identity: identity, id: "action.systemShare",
                displayName: "System Terminal Winner Probe",
                appID: try .init(validating: "app.system.share.qa"),
                nativePresentation: .init(engine: .expo, programRef: artifact.ref,
                                          programSHA256: artifact.sha256))]))
        return identity
    }

    @objc private func probeSuccess() { presentShare(ordinary: false, probe: "successWins") }
    @objc private func probeCancel() { presentShare(ordinary: false, probe: "cancelWins") }
    @objc private func probeFailure() { presentShare(ordinary: false, probe: "persistFailure") }

    @objc private func openMiniApp() { presentShare(ordinary: false) }
    @objc private func openOrdinary() { presentShare(ordinary: true) }

    private func presentShare(ordinary: Bool, probe: String? = nil) {
        guard !isSharing, let store, let identity else { return }
        do {
            let id = UUID()
            let directory = FileManager.default.temporaryDirectory
                .appending(path: "system-share-\(id.uuidString)", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data: Data
            let name: String
            if ordinary {
                data = Data(#"{"note":"ordinary JSON preserved","count":73}"#.utf8)
                name = "ordinary-\(id.uuidString).json"
            } else {
                var invocationIdentity = identity
                if probe != nil { invocationIdentity = try seedProbePublication(id: id, store: store) }
                let parameters: HanlinValue = probe.map { .object(["seed": .integer(41), "qaProbe": .string($0)]) } ?? .object(["seed": .integer(41)])
                let request = try HanlinSharedMiniAppRequest.prepare(
                    identity: invocationIdentity, actionID: "action.systemShare", inputText: inputText,
                    parameters: parameters, store: store,
                    invocationID: id, expiresAt: .now.addingTimeInterval(600))
                data = try request.encoded()
                name = HanlinSharedMiniAppRequest.filename
                guard try store.receipt(for: id) == nil else {
                    throw NSError(domain: "SystemShareFixture", code: 1,
                        userInfo: [NSLocalizedDescriptionKey: "Preparing a request created a receipt."])
                }
            }
            let url = directory.appending(path: name)
            try data.write(to: url, options: .atomic)
            let activity = UIActivityViewController(activityItems: [url], applicationActivities: nil)
            activity.popoverPresentationController?.sourceView = view
            activity.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: 120, width: 1, height: 1)
            activity.completionWithItemsHandler = { [weak self] activityType, completed, items, error in
                Task { @MainActor in
                    await self?.finished(id: id, ordinary: ordinary, probe: probe,
                        activityType: activityType?.rawValue, completed: completed,
                        items: items ?? [], error: error, input: data, fileURL: url)
                }
            }
            isSharing = true
            if !ordinary { observeOriginalReceipt(id: id, store: store) }
            status.text = "Sharing \(ordinary ? "ordinary JSON" : id.uuidString)"
            present(activity, animated: true)
        } catch { status.text = "SHARE ERROR \(error)" }
    }


    private func observeOriginalReceipt(id: UUID, store: HanlinScriptExtensionStore) {
        receiptObservationTask?.cancel()
        receiptObservation = nil
        receiptStatus.text = "No terminal receipt observed"
        receiptObservationTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                do {
                    if let receipt = try store.receipt(for: id),
                       ![.queued, .running].contains(receipt.status) {
                        let path = store.root.appending(path: "ResumeQueue/Receipts/\(id.uuidString.lowercased()).json")
                        let bytes = try Data(contentsOf: path)
                        let observation: [String: Any] = [
                            "invocationID": id.uuidString,
                            "receiptID": receipt.invocationID.uuidString,
                            "receiptStatus": receipt.status.rawValue,
                            "observedAt": Date.now.timeIntervalSince1970,
                            "beforeActivityCompletion": self.isSharing,
                            "originalRecordSHA256": SHA256.hash(data: bytes)
                                .map { String(format: "%02x", $0) }.joined(),
                            "originalRecordUTF8": String(decoding: bytes, as: UTF8.self)
                        ]
                        self.receiptObservation = observation
                        self.receiptStatus.text =
                            "RECEIPT \(receipt.status.rawValue) beforeActivityCompletion=\(self.isSharing) id=\(id.uuidString)"
                        let documents = try FileManager.default.url(for: .documentDirectory,
                            in: .userDomainMask, appropriateFor: nil, create: true)
                        let file = documents.appending(path: "receipt-observation-\(id.uuidString).json")
                        try JSONSerialization.data(withJSONObject: observation, options: [.sortedKeys, .prettyPrinted])
                            .write(to: file, options: .atomic)
                        return
                    }
                } catch {
                    self.receiptStatus.text = "RECEIPT OBSERVATION ERROR \(error)"
                    return
                }
                do { try await Task.sleep(for: .milliseconds(100)) }
                catch { return }
            }
        }
    }

    private func finished(id: UUID, ordinary: Bool, probe: String?, activityType: String?,
                          completed: Bool, items: [Any], error: Error?,
                          input: Data, fileURL: URL) async {
        isSharing = false
        var record: [String: Any] = [
            "invocationID": id.uuidString, "ordinary": ordinary, "completed": completed,
            "returnedItemCount": items.count, "inputFile": fileURL.lastPathComponent,
            "inputSHA256": SHA256.hash(data: input).map { String(format: "%02x", $0) }.joined(),
            "observedAt": Date.now.timeIntervalSince1970
        ]
        record["activityType"] = activityType
        record["probe"] = probe
        record["error"] = error.map { String(describing: $0) }
        var returns: [[String: Any]] = []
        for item in items {
            if let extensionItem = item as? NSExtensionItem {
                for provider in extensionItem.attachments ?? [] {
                    var entry: [String: Any] = ["types": provider.registeredTypeIdentifiers]
                    entry["suggestedName"] = provider.suggestedName
                    if let type = provider.registeredTypeIdentifiers.first {
                        do {
                            let bytes: Data = try await withCheckedThrowingContinuation { continuation in
                                _ = provider.loadDataRepresentation(forTypeIdentifier: type) { data, error in
                                    if let error { continuation.resume(throwing: error) }
                                    else if let data { continuation.resume(returning: data) }
                                    else { continuation.resume(throwing: CocoaError(.fileReadUnknown)) }
                                }
                            }
                            entry["bytes"] = bytes.count
                            entry["utf8"] = String(data: bytes, encoding: .utf8)
                        } catch { entry["error"] = String(describing: error) }
                    }
                    returns.append(entry)
                }
            } else {
                returns.append(["type": String(reflecting: type(of: item)),
                                "description": String(describing: item)])
            }
        }
        record["returnedItems"] = returns
        record["receiptObservationBeforeCallback"] = receiptObservation
        receiptObservationTask?.cancel()
        receiptObservationTask = nil
        do {
            guard let store else { throw CocoaError(.fileReadUnknown) }
            let receipt = try store.receipt(for: id)
            record["receiptStatus"] = receipt.map { String(describing: $0.status) }
            record["receiptID"] = receipt?.invocationID.uuidString
            if ordinary {
                guard receipt == nil else { throw NSError(domain: "SystemShareFixture", code: 5) }
                status.text = completed ? "ORDINARY COMPLETE; no invocation" : "ORDINARY CANCELLED"
            } else if probe == "persistFailure" {
                guard !completed, receipt?.status == .failed else {
                    throw NSError(domain: "SystemShareFixture", code: 20,
                        userInfo: [NSLocalizedDescriptionKey: "Persistence failure became completion or cancellation."])
                }
                var unexpectedlySucceeded = false
                do {
                    _ = try await HanlinGetInvocationResultIntent(invocationID: id).perform()
                    unexpectedlySucceeded = true
                } catch {
                    record["failedGetError"] = String(describing: error)
                }
                guard !unexpectedlySucceeded else { throw NSError(domain: "SystemShareFixture", code: 21) }
                status.text = "PERSISTENCE FAILURE receipt=failed"
            } else if completed {
                // This is an in-process call of the actual background intent.
                // It is deliberately not labeled Apple Shortcuts execution.
                let result = try await HanlinGetInvocationResultIntent(invocationID: id).perform()
                guard let file = result.value else { throw NSError(domain: "SystemShareFixture", code: 6) }
                let bytes = file.data
                record["getIntentDispatch"] = "in-process actual perform; not Shortcuts"
                record["getFilename"] = file.filename
                record["getUTF8"] = String(data: bytes, encoding: .utf8)
                guard let output = try JSONSerialization.jsonObject(with: bytes) as? [String: Any],
                      let count = output["count"] as? Int,
                      let outputText = output["inputText"] as? String,
                      let outputSeed = output["seed"] as? Int,
                      let outputID = output["invocationID"] as? String,
                      outputText == inputText, outputSeed == 41,
                      outputID == id.uuidString, receipt?.status == .succeeded else {
                    throw NSError(domain: "SystemShareFixture", code: 2,
                        userInfo: [NSLocalizedDescriptionKey: "Exact confirmed output did not roundtrip."])
                }
                let next = count * 10
                record["nextStepValue"] = next
                status.text = "COMPLETE count=\(count) next=\(next) receipt=succeeded returned=\(items.count)"
            } else {
                var cancelledReadReturned = false
                do {
                    _ = try await HanlinGetInvocationResultIntent(invocationID: id).perform()
                    cancelledReadReturned = true
                } catch {
                    guard error is CancellationError else { throw error }
                    record["cancelledGetError"] = String(describing: error)
                }
                guard !cancelledReadReturned else {
                    throw NSError(domain: "SystemShareFixture", code: 3,
                        userInfo: [NSLocalizedDescriptionKey: "Cancelled invocation returned a successful result."])
                }
                guard receipt?.status == .cancelled else {
                    throw NSError(domain: "SystemShareFixture", code: 4,
                        userInfo: [NSLocalizedDescriptionKey: "Cancellation completion preceded its receipt."])
                }
                status.text = "CANCELLED receipt=cancelled"
            }
        } catch {
            record["verificationError"] = String(describing: error)
            status.text = "RESULT ERROR \(error)"
        }
        record["statusLabel"] = status.text
        evidence.append(record)
        do {
            let url = try FileManager.default.url(for: .documentDirectory, in: .userDomainMask,
                appropriateFor: nil, create: true).appending(path: "system-share-results.json")
            try JSONSerialization.data(withJSONObject: evidence, options: [.sortedKeys, .prettyPrinted])
                .write(to: url, options: .atomic)
        } catch { status.text = "EVIDENCE ERROR \(error)" }
        print("SYSTEM_SHARE_RESULT " + (status.text ?? "missing"))
    }
}
