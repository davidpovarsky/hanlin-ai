#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(CoreNFC) && canImport(UIKit)
import Foundation
import HanlinLocalization
import HanlinScriptDeviceServices
import SwiftUI

struct HanlinAppleNFCView: View {
    let context: NativeAppContext
    var body: some View {
        Group {
            if let session = context.session {
                HanlinAppleNFCBoundView(context: context, session: session)
            } else {
                ContentUnavailableView(text("unavailable"), systemImage: "wave.3.right.circle",
                    description: Text(text("sessionEnded")))
            }
        }
        .navigationTitle(text("title"))
        .navigationBarTitleDisplayMode(.inline)
    }
    private func text(_ key: String) -> String { RuntimeL10n.appleNative("nfcNative." + key) }
}

private struct HanlinAppleNFCBoundView: View {
    let context: NativeAppContext
    @ObservedObject var session: NativeAppSession
    @Environment(\.scenePhase) private var scenePhase
    @State private var controller: HanlinAppleNFCController?
    @State private var isVisible = false
    @State private var setupError: String?

    var body: some View {
        Group {
            if let controller {
                Form {
                    Section(text("availability")) {
                        LabeledContent(text("nativeReader"), value: text(
                            controller.capabilities?.readingAvailable == true ? "available" : "unavailable"))
                        if let capabilities = controller.capabilities,
                           capabilities.platformSupported && !capabilities.usageDescriptionPresent {
                            Text(text("configurationUnavailable")).font(.footnote).foregroundStyle(.secondary)
                        }
                        Button(text("refresh")) { controller.refreshAvailability() }
                            .disabled(!controller.canInteract)
                            .accessibilityIdentifier("hanlin-nfc-refresh")
                    }
                    Section(text("request")) {
                        LabeledContent(text("operation"),
                            value: text(controller.request.operation == .writeNDEF ? "write" : "read"))
                        LabeledContent(text("timeout"),
                            value: controller.request.effectiveTimeout().formatted() + " " + text("seconds"))
                        if let message = controller.request.message {
                            LabeledContent(text("recordCount"), value: String(message.records.count))
                            Text(text("writeReview")).font(.footnote).foregroundStyle(.secondary)
                            records(message)
                        }
                        Button(text(controller.request.operation == .writeNDEF ? "writeTag" : "scanTag")) {
                            controller.begin()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(!controller.canStart)
                        .accessibilityIdentifier("hanlin-nfc-start")
                        if controller.isWorking {
                            ProgressView(text("working"))
                            Button(text("cancel")) { controller.cancelCurrentOperation() }
                                .accessibilityIdentifier("hanlin-nfc-cancel")
                        }
                    }
                    if let receipt = controller.lastReceipt {
                        Section(text("receipt")) {
                            LabeledContent(text("termination"), value: text("termination." + receipt.termination.rawValue))
                                .accessibilityIdentifier("hanlin-nfc-termination")
                            if receipt.operation == .writeNDEF {
                                LabeledContent(text("writeStatus"), value: text("writeState." + receipt.writeState.rawValue))
                                    .accessibilityIdentifier("hanlin-nfc-write-status")
                                Text(text("writeReceiptHint")).font(.footnote).foregroundStyle(.secondary)
                            }
                            if let size = receipt.nativeMessageLength {
                                LabeledContent(text("messageBytes"),
                                    value: ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file))
                            }
                            if let capacity = receipt.capacityBytes {
                                LabeledContent(text("tagCapacity"),
                                    value: ByteCountFormatter.string(fromByteCount: Int64(capacity), countStyle: .file))
                            }
                            if receipt.contextError != nil {
                                Text(text(receipt.operation == .readNDEF ? "readWithheld" : "contextChanged"))
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                            if !receipt.nativeInvalidationObserved {
                                Text(text("cleanupUnconfirmed")).font(.footnote).foregroundStyle(.secondary)
                            }
                            if let message = receipt.message {
                                LabeledContent(text("recordCount"), value: String(message.records.count))
                                if message.records.isEmpty { Text(text("emptyMessage")) }
                                records(message)
                            }
                            DisclosureGroup(text("details")) {
                                LabeledContent(text("sessionBegan"), value: yesNo(receipt.sessionBegan))
                                LabeledContent(text("sessionActive"), value: yesNo(receipt.sessionBecameActive))
                                LabeledContent(text("invalidationObserved"), value: yesNo(receipt.nativeInvalidationObserved))
                                if receipt.operation == .writeNDEF {
                                    LabeledContent(text("writeCallback"), value: yesNo(receipt.writeCallbackObserved))
                                }
                                errorDetail(receipt.nativeError, key: "nativeError")
                                errorDetail(receipt.nativeInvalidationError, key: "invalidationError")
                            }
                        }
                    }
                    if let error = controller.errorMessage {
                        Section(text("operationIssue")) {
                            Text(error).font(.footnote).accessibilityIdentifier("hanlin-nfc-error")
                        }
                    }
                    Section {
                        Text(text("explicitAction")).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("hanlin-nfc-native-app")
            } else if let setupError {
                ContentUnavailableView(text("unavailable"), systemImage: "wave.3.right.circle",
                                       description: Text(setupError))
            } else { ProgressView(text("loading")) }
        }
        .onAppear {
            isVisible = true
            updatePresentation()
            controller?.refreshAvailability()
        }
        .task(id: session.id) {
            do {
                controller?.cancel()
                controller = try HanlinAppleNFCController(context: context)
                setupError = nil
                updatePresentation()
                controller?.open()
            } catch {
                controller?.cancel(); controller = nil
                setupError = error.localizedDescription
            }
        }
        .onChange(of: scenePhase) { _, _ in updatePresentation() }
        .onChange(of: controller?.isWorking) { _, working in
            if working == false { controller?.operationDidJoin() }
        }
        .onChange(of: session.isClosed) { _, closed in
            if closed { controller?.cancel() }
        }
        .onDisappear {
            isVisible = false
            updatePresentation()
        }
    }

    @ViewBuilder
    private func records(_ message: HanlinAppleNFCMessage) -> some View {
        ForEach(Array(message.records.enumerated()), id: \.offset) { index, record in
            DisclosureGroup(text("record") + " " + String(index + 1)) {
                LabeledContent(text("recordFormat"), value: String(record.typeNameFormat))
                recordField("recordType", record.typeBase64)
                recordField("recordIdentifier", record.identifierBase64)
                recordField("recordPayload", record.payloadBase64)
            }
        }
    }

    @ViewBuilder
    private func recordField(_ key: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(text(key)).font(.caption).foregroundStyle(.secondary)
            Text(value.isEmpty ? text("empty") : String(value.prefix(2_048)))
                .font(.system(.caption, design: .monospaced)).textSelection(.enabled)
            if value.count > 2_048 {
                Text(text("previewLimited")).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func errorDetail(_ value: HanlinAppleNFCNativeError?, key: String) -> some View {
        if let value {
            LabeledContent(text(key), value: value.domain + " / " + String(value.code))
        }
    }

    private func updatePresentation() {
        controller?.presentationChanged(visible: isVisible && !session.isClosed,
            foreground: scenePhase != .background, active: scenePhase == .active)
    }
    private func text(_ key: String) -> String { RuntimeL10n.appleNative("nfcNative." + key) }
    private func yesNo(_ value: Bool) -> String { text(value ? "yes" : "no") }
}
#endif
