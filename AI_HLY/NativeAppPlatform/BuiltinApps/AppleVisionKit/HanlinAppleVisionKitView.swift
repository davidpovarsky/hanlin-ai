#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(VisionKit) && canImport(UIKit)
import Foundation
import HanlinLocalization
import HanlinScriptDeviceServices
import QuickLook
import SwiftUI
import UIKit

struct HanlinAppleVisionKitView: View {
    let context: NativeAppContext
    var body: some View {
        Group {
            if let session = context.session {
                if HanlinAppleVisionKitRoute.isRoomPlanRoute(context.initialRoute) {
                    HanlinAppleRoomPlanView(context: context)
                } else {
                    HanlinAppleVisionKitBoundView(context: context, session: session)
                }
            } else {
                ContentUnavailableView(text("unavailable"), systemImage: "doc.viewfinder",
                                       description: Text(text("sessionEnded")))
            }
        }
        .navigationTitle(HanlinAppleVisionKitRoute.isRoomPlanRoute(context.initialRoute)
            ? RuntimeL10n.appleNative("roomPlanNative.title") : text("title"))
        .navigationBarTitleDisplayMode(.inline)
    }
    private func text(_ key: String) -> String { RuntimeL10n.appleNative("visionKitNative." + key) }
}

private struct HanlinAppleVisionKitBoundView: View {
    let context: NativeAppContext
    @ObservedObject var session: NativeAppSession
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var controller: HanlinAppleVisionKitController?
    @State private var isVisible = false
    @State private var setupError: String?
    @State private var previewURL: URL?
    @State private var isResolvingFile = false
    @State private var fileError: String?

    var body: some View {
        Group {
            if let controller {
                Form {
                    Section {
                        NavigationLink {
                            HanlinAppleRoomPlanView(context: context, overview: true)
                        } label: {
                            Label(RuntimeL10n.appleNative("roomPlanNative.title"), systemImage: "viewfinder")
                        }
                        .disabled(session.isClosed || controller.isWorking)
                        .accessibilityIdentifier("hanlin-visionkit-room-capture")
                    }
                    Section(text("availability")) {
                        LabeledContent(text("documentMode"),
                            value: text(controller.capabilities?.documentCameraSupported == true ? "available" : "unavailable"))
                        LabeledContent(text("dataMode"),
                            value: text(controller.capabilities?.dataScannerAvailable == true ? "available" : "unavailable"))
                        if let authorization = controller.capabilities?.cameraAuthorization {
                            LabeledContent(text("cameraPermission"), value: text("authorization." + authorization.rawValue))
                        }
                        Button(text("refresh")) { controller.refreshAvailability() }.disabled(controller.isWorking)
                        if controller.canRequestCameraAccess {
                            Button(text("allowCamera")) { controller.requestCameraAccess() }
                                .accessibilityIdentifier("hanlin-visionkit-permission")
                        }
                        if let authorization = controller.capabilities?.cameraAuthorization,
                           [HanlinAppleVisionKitCameraAuthorization.denied, .restricted].contains(authorization) {
                            Button(text("settings")) {
                                guard controller.canInteract, let url = URL(string: UIApplication.openSettingsURLString) else { return }
                                openURL(url)
                            }
                        }
                    }
                    Section {
                        if !controller.hasInitialRequest {
                            Picker(text("mode"), selection: Binding(get: { controller.mode }, set: { controller.chooseMode($0) })) {
                                Text(text("documentMode")).tag(HanlinAppleVisionKitController.Mode.document)
                                Text(text("dataMode")).tag(HanlinAppleVisionKitController.Mode.data)
                            }.disabled(!controller.canInteract)
                            if controller.mode == .document {
                                Picker(text("documentOutput"), selection: Binding(
                                    get: { controller.documentOutput }, set: { controller.chooseDocumentOutput($0) })) {
                                    ForEach(HanlinAppleVisionKitDocumentOutput.allCases, id: \.self) { output in
                                        Text(text("output." + output.rawValue)).tag(output)
                                    }
                                }.disabled(!controller.canInteract)
                            }
                        } else {
                            requestSummary(controller.request)
                            Text(text("reviewRequest")).font(.footnote).foregroundStyle(.secondary)
                        }
                        Button(text(controller.mode == .document ? "openDocumentCamera" : "openDataScanner")) {
                            controller.beginScan()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(!controller.canOpen)
                        .accessibilityIdentifier("hanlin-visionkit-open")
                        if controller.isWorking {
                            ProgressView(text("working"))
                            Button(text("cancel")) { controller.cancelCurrentScan() }
                        }
                        if let message = controller.errorMessage {
                            Text(message).foregroundStyle(.red).accessibilityIdentifier("hanlin-visionkit-error")
                        }
                    }
                    if let result = controller.documentResult {
                        Section(text("documentResult")) {
                            if let native = result.nativeResult {
                                LabeledContent(text("pageCount"), value: String(native.nativePageCount))
                                if !native.nativeTitle.isEmpty { Text(native.nativeTitle).textSelection(.enabled) }
                            }
                            let saved = result.hostOutputs.filter(\.committed).count
                            LabeledContent(text("savedFiles"), value: "\(saved) / \(result.expectedOutputCount)")
                            if result.resultWithheld { Text(text("sessionEnded")) }
                            else if saved < result.expectedOutputCount { Text(text("publicationIncomplete")).foregroundStyle(.secondary) }
                            ForEach(Array(result.hostOutputs.enumerated()), id: \.offset) { _, output in
                                if let file = output.file {
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text(file.fileName).font(.headline)
                                        Text(ByteCountFormatter.string(fromByteCount: Int64(file.byteCount), countStyle: .file))
                                            .font(.caption).foregroundStyle(.secondary)
                                        Button(text("preview")) { resolve(file) }.disabled(isResolvingFile || !controller.canInteract)
                                    }
                                } else if !output.committed {
                                    Text(text("fileNotSaved")).foregroundStyle(.secondary)
                                }
                            }
                            if let fileError { Text(fileError).foregroundStyle(.red) }
                        }
                    }
                    if let result = controller.dataResult {
                        Section(text("dataResult")) {
                            if !result.nativeSnapshotReceived { Text(text("noSnapshotReceived")) }
                            else if let snapshot = result.snapshot { snapshotView(snapshot) }
                        }
                    }
                    Section {
                        Text(text("explicitStartHint")).font(.footnote).foregroundStyle(.secondary)
                        Text(text("captureLimitsHint")).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .background {
                    HanlinAppleVisionKitNativeAnchor { [weak controller] in controller?.attach($0) }
                        .frame(width: 0, height: 0)
                }
                .accessibilityIdentifier("hanlin-visionkit-native-app")
            } else if let setupError {
                ContentUnavailableView(text("unavailable"), systemImage: "doc.viewfinder", description: Text(setupError))
            } else { ProgressView(text("loading")) }
        }
        .quickLookPreview($previewURL)
        .onAppear {
            isVisible = true
            updatePresentation()
            controller?.refreshAvailability()
        }
        .task(id: session.id) {
            do {
                controller?.cancel()
                controller = try HanlinAppleVisionKitController(context: context)
                setupError = nil
                updatePresentation()
                controller?.open()
            } catch {
                controller?.cancel(); controller = nil
                setupError = error.localizedDescription
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { previewURL = nil }
            updatePresentation()
            if phase == .active { controller?.refreshAvailability() }
        }
        .onChange(of: session.isClosed) { _, closed in
            if closed { previewURL = nil; controller?.cancel() }
        }
        .onDisappear {
            isVisible = false
            previewURL = nil
            updatePresentation()
        }
    }

    @ViewBuilder
    private func requestSummary(_ request: HanlinAppleVisionKitRoute.Request) -> some View {
        switch request {
        case .document(let value):
            LabeledContent(text("mode"), value: text("documentMode"))
            LabeledContent(text("documentOutput"), value: text("output." + (value.output ?? .imagesAndPDF).rawValue))
            LabeledContent(text("imageFormat"), value: (value.imageFormat ?? .jpeg).rawValue.uppercased())
        case .data(let value):
            LabeledContent(text("mode"), value: text("dataMode"))
            LabeledContent(text("quality"), value: text("quality." + (value.qualityLevel ?? .balanced).rawValue))
            if let languages = value.textLanguages, !languages.isEmpty {
                LabeledContent(text("languages"), value: languages.joined(separator: ", "))
            }
            if let types = value.dataTypes {
                LabeledContent(text("dataTypes"), value: types.map { text("dataType." + $0.rawValue) }.joined(separator: ", "))
            }
        }
    }

    @ViewBuilder
    private func snapshotView(_ snapshot: HanlinAppleVisionKitDataSnapshot) -> some View {
        LabeledContent(text("recognizedItems"), value: String(snapshot.items.count))
        if snapshot.isIncomplete {
            LabeledContent(text("omittedItems"), value: String(snapshot.omittedItemCount))
            Text(text("snapshotIncomplete")).font(.footnote).foregroundStyle(.secondary)
        }
        if snapshot.items.isEmpty { Text(text("emptySnapshot")) }
        ForEach(snapshot.items, id: \.id) { item in
            VStack(alignment: .leading, spacing: 6) {
                Text(text("dataType." + item.kind.rawValue)).font(.headline)
                Text(item.transcript ?? item.payloadStringValue ?? text("noPayload")).textSelection(.enabled)
                LabeledContent(text("confidence"), value: item.confidence.formatted(.percent.precision(.fractionLength(1))))
                if let symbology = item.symbology { Text(symbology).font(.caption).foregroundStyle(.secondary) }
            }
        }
    }

    private func resolve(_ file: NativeUIFileReference) {
        guard !isResolvingFile, let controller else { return }
        isResolvingFile = true; fileError = nil
        Task { @MainActor in
            defer { isResolvingFile = false }
            do { previewURL = try await controller.verifiedFileURL(file) }
            catch { fileError = text("outputUnavailable") }
        }
    }
    private func updatePresentation() {
        controller?.presentationChanged(visible: isVisible && !session.isClosed,
            foreground: scenePhase != .background, active: scenePhase == .active)
    }
    private func text(_ key: String) -> String { RuntimeL10n.appleNative("visionKitNative." + key) }
}
#endif
