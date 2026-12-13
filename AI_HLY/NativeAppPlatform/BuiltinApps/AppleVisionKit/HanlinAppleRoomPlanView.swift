#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(VisionKit) && canImport(UIKit)
import Foundation
import HanlinLocalization
import HanlinScriptDeviceServices
import QuickLook
import SwiftUI
import UIKit

/// The existing VisionKit app/session presents its original native RoomPlan controller.
/// No capture, permission prompt or export runs while this view is rendered.
struct HanlinAppleRoomPlanView: View {
    let context: NativeAppContext
    var overview = false

    var body: some View {
        Group {
            if let session = context.session {
                HanlinAppleRoomPlanBoundView(context: context, session: session, overview: overview)
                    .id(session.id)
            } else {
                ContentUnavailableView(text("unavailable"), systemImage: "viewfinder",
                                       description: Text(text("sessionEnded")))
            }
        }
        .navigationTitle(text("title"))
        .navigationBarTitleDisplayMode(.inline)
    }
    private func text(_ key: String) -> String { RuntimeL10n.appleNative("roomPlanNative." + key) }
}

private struct HanlinAppleRoomPlanBoundView: View {
    let context: NativeAppContext
    @ObservedObject var session: NativeAppSession
    let overview: Bool
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var controller: HanlinAppleRoomPlanController?
    @State private var isVisible = false
    @State private var setupError: String?
    @State private var previewURL: URL?
    @State private var previewTask: Task<Void, Never>?
    @State private var previewIdentity: UUID?
    @State private var fileError: String?

    var body: some View {
        Group {
            if let controller {
                Form {
                    availability(controller)
                    options(controller)
                    captureActions(controller)
                    if let receipt = controller.result {
                        nativeReceipt(receipt)
                        if let room = receipt.nativeResult.room, !receipt.resultWithheld { roomDetails(room) }
                        exports(receipt, controller: controller)
                    }
                    Section {
                        Text(text("explicitStartHint")).font(.footnote).foregroundStyle(.secondary)
                        Text(text("measurementHint")).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .background {
                    HanlinAppleVisionKitNativeAnchor { [weak controller] in controller?.attach($0) }
                        .frame(width: 0, height: 0)
                }
                .accessibilityIdentifier("hanlin-roomplan-native-app")
            } else if let setupError {
                ContentUnavailableView(text("unavailable"), systemImage: "viewfinder",
                                       description: Text(setupError))
            } else { ProgressView(text("loading")) }
        }
        .quickLookPreview($previewURL)
        .onAppear {
            isVisible = true; updatePresentation()
        }
        .task(id: session.id) {
            // A native modal can cover and reveal this same view. Preserve its
            // original in-flight owner and returned receipt across that reappearance.
            guard controller == nil else { updatePresentation(); return }
            do {
                controller = try HanlinAppleRoomPlanController(context: context, overview: overview)
                setupError = nil
                updatePresentation(); controller?.open()
            } catch {
                controller = nil; setupError = error.localizedDescription
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { retirePreview() }
            updatePresentation()
        }
        .onChange(of: controller?.isWorking) { _, working in
            if working == false { controller?.operationDidJoin() }
            else if working == true { retirePreview() }
        }
        .onChange(of: session.isClosed) { _, closed in
            if closed { retirePreview(); controller?.cancel() }
        }
        .onDisappear {
            isVisible = false; retirePreview(); updatePresentation()
        }
    }

    @ViewBuilder
    private func availability(_ controller: HanlinAppleRoomPlanController) -> some View {
        Section(text("availability")) {
            if let value = controller.capabilities {
                LabeledContent(text("platform"), value: yesNo(value.platformSupported))
                LabeledContent(text("hardware"), value: yesNo(value.hardwareSupported))
                LabeledContent(text("cameraPermission"), value: text("authorization." + value.cameraAuthorization.rawValue))
                if !value.cameraUsageDescriptionPresent { Text(text("cameraDeclarationMissing")).foregroundStyle(.secondary) }
                if value.requiresPhysicalDevice { Text(text("physicalDeviceRequired")).font(.footnote).foregroundStyle(.secondary) }
                if !value.platformSupported || !value.hardwareSupported {
                    Text(text("unsupported")).foregroundStyle(.secondary)
                }
            } else { Text(text("availabilityUnknown")).foregroundStyle(.secondary) }
            Button(text("refresh")) { controller.refreshAvailability() }
                .disabled(!controller.canInteract)
            if controller.canRequestCameraAccess {
                Button(text("allowCamera")) { controller.requestCameraAccess() }
                    .accessibilityIdentifier("hanlin-roomplan-permission")
            }
            if let value = controller.capabilities,
               value.cameraAuthorization == .denied || value.cameraAuthorization == .restricted {
                Button(text("settings")) {
                    guard controller.canInteract,
                          let url = URL(string: UIApplication.openSettingsURLString) else { return }
                    openURL(url)
                }.disabled(!controller.canInteract)
            }
        }
    }

    @ViewBuilder
    private func options(_ controller: HanlinAppleRoomPlanController) -> some View {
        Section(text("options")) {
            if controller.hasInitialRequest {
                requestSummary(controller.request)
                Text(text("sealedRequest")).font(.footnote).foregroundStyle(.secondary)
            } else {
                Picker(text("coaching"), selection: Binding(
                    get: { controller.coachingChoice }, set: { controller.chooseCoaching($0) })) {
                    ForEach(HanlinAppleRoomPlanController.OptionalFlag.allCases, id: \.self) { choice in
                        Text(text("choice." + choice.rawValue)).tag(choice)
                    }
                }.disabled(!controller.canEditOptions)
                Picker(text("model"), selection: Binding(
                    get: { controller.modelChoice }, set: { controller.chooseModel($0) })) {
                    ForEach(HanlinAppleRoomPlanController.OptionalFlag.allCases, id: \.self) { choice in
                        Text(text("choice." + choice.rawValue)).tag(choice)
                    }
                }.disabled(!controller.canEditOptions)
                Picker(text("exportFormats"), selection: Binding(
                    get: { controller.exportChoice }, set: { controller.chooseExports($0) })) {
                    ForEach(HanlinAppleRoomPlanController.ExportChoice.allCases, id: \.self) { choice in
                        Text(text("exports." + choice.rawValue)).tag(choice)
                    }
                }.disabled(!controller.canEditOptions)
                if controller.exportChoice.formats?.contains(.usdz) == true {
                    Picker(text("usdMode"), selection: Binding(
                        get: { controller.usdChoice }, set: { controller.chooseUSDMode($0) })) {
                        ForEach(HanlinAppleRoomPlanController.USDChoice.allCases, id: \.self) { choice in
                            Text(text("usd." + choice.rawValue)).tag(choice)
                        }
                    }.disabled(!controller.canEditOptions)
                }
                TextField(text("timeout"), text: Binding(
                    get: { controller.timeoutText }, set: { controller.setTimeoutText($0) }))
                    .keyboardType(.decimalPad).disabled(!controller.canEditOptions)
                    .accessibilityIdentifier("hanlin-roomplan-timeout")
                Text(text("defaultsHint")).font(.footnote).foregroundStyle(.secondary)
            }
            if let error = controller.configurationError { Text(error).foregroundStyle(.red) }
        }
    }

    @ViewBuilder
    private func requestSummary(_ request: HanlinAppleRoomPlanRequest) -> some View {
        LabeledContent(text("coaching"), value: optionalFlag(request.isCoachingEnabled))
        LabeledContent(text("model"), value: optionalFlag(request.isModelEnabled))
        LabeledContent(text("exportFormats"), value: request.exportFormats.map {
            $0.isEmpty ? text("exports.none") : $0.map { text("format." + $0.rawValue) }.joined(separator: ", ")
        } ?? text("exports.systemDefault"))
        LabeledContent(text("usdMode"), value: text("usd." + (request.usdMode?.rawValue ?? "systemDefault")))
        LabeledContent(text("timeout"), value: request.timeoutSeconds.map { String($0) } ?? text("choice.systemDefault"))
    }

    @ViewBuilder
    private func captureActions(_ controller: HanlinAppleRoomPlanController) -> some View {
        Section {
            Button(text("openCapture")) { controller.beginCapture() }
                .buttonStyle(.borderedProminent).disabled(!controller.canOpen)
                .accessibilityIdentifier("hanlin-roomplan-open")
            if controller.isWorking {
                if let progress = controller.latestProgress {
                    ProgressView(text("phase." + progress.phase.rawValue))
                    LabeledContent(text("observedAt"), value: progress.observedAt.formatted(date: .omitted, time: .standard))
                    if let format = progress.format {
                        LabeledContent(text("format"), value: text("format." + format.rawValue))
                    }
                } else { ProgressView(text("preparing")) }
                if controller.isCancellationRequested { Text(text("cancellationRequested")).foregroundStyle(.secondary) }
                Button(text("cancel")) { controller.cancelCurrentCapture() }
                    .disabled(controller.isCancellationRequested)
                    .accessibilityIdentifier("hanlin-roomplan-cancel")
            }
            if let error = controller.errorMessage {
                Text(error).foregroundStyle(.red).accessibilityIdentifier("hanlin-roomplan-error")
            }
        }
    }

    @ViewBuilder
    private func nativeReceipt(_ result: HanlinAppleRoomPlanHostResult) -> some View {
        Section(text("captureResult")) {
            let native = result.nativeResult
            LabeledContent(text("termination"), value: text("termination." + native.termination.rawValue))
            LabeledContent(text("finishedAt"), value: native.finishedAt.formatted(date: .abbreviated, time: .standard))
            if result.resultWithheld { Text(text("resultWithheld")).foregroundStyle(.secondary) }
            if native.projectionError != nil { Text(text("projectionIncomplete")).foregroundStyle(.secondary) }
            if native.cleanupDeadlineExpired { Text(text("cleanupUnconfirmed")).foregroundStyle(.secondary) }
            if native.room == nil && !result.resultWithheld { Text(text("noRoomResult")).foregroundStyle(.secondary) }
            DisclosureGroup(text("nativeObservations")) {
                LabeledContent(text("startRequested"), value: yesNo(native.startRequested))
                LabeledContent(text("captureStarted"), value: yesNo(native.nativeStartObserved))
                LabeledContent(text("stopRequested"), value: yesNo(native.stopRequested))
                LabeledContent(text("captureEnded"), value: yesNo(native.nativeEndObserved))
                LabeledContent(text("processingAccepted"), value: yesNo(native.nativeProcessingAccepted))
                LabeledContent(text("processingCompleted"), value: yesNo(native.nativeProcessingCompleted))
                LabeledContent(text("dismissalCompleted"), value: yesNo(native.dismissalCompleted))
                LabeledContent(text("cancellationObserved"), value: yesNo(native.cancellationObserved))
                if let error = native.nativeError { errorDetails(error, title: text("nativeError")) }
                if let error = native.contextError { errorDetails(error, title: text("contextError")) }
                if let error = native.projectionError { errorDetails(error, title: text("projectionError")) }
            }
            Text(text("noAutomaticRetry")).font(.footnote).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func roomDetails(_ room: HanlinAppleRoomPlanRoom) -> some View {
        Section(text("room")) {
            LabeledContent(text("identifier"), value: room.identifier).textSelection(.enabled)
            LabeledContent(text("story"), value: room.story)
            LabeledContent(text("walls"), value: String(room.walls.count))
            LabeledContent(text("doors"), value: String(room.doors.count))
            LabeledContent(text("windows"), value: String(room.windows.count))
            LabeledContent(text("openings"), value: String(room.openings.count))
            LabeledContent(text("floors"), value: String(room.floors.count))
            LabeledContent(text("objects"), value: String(room.objects.count))
            surfaceDetails(room.walls, title: text("walls"))
            surfaceDetails(room.doors, title: text("doors"))
            surfaceDetails(room.windows, title: text("windows"))
            surfaceDetails(room.openings, title: text("openings"))
            surfaceDetails(room.floors, title: text("floors"))
            if !room.objects.isEmpty {
                DisclosureGroup(text("objects")) {
                    ForEach(room.objects.indices, id: \.self) { index in
                        let object = room.objects[index]
                        VStack(alignment: .leading, spacing: 6) {
                            Text(object.category).font(.headline)
                            LabeledContent(text("identifier"), value: object.identifier).textSelection(.enabled)
                            LabeledContent(text("confidence"), value: text("confidence." + object.confidence.rawValue))
                            LabeledContent(text("dimensions"), value: dimensions(object.dimensionsMetres))
                            ForEach(object.attributes.indices, id: \.self) { offset in
                                let attribute = object.attributes[offset]
                                LabeledContent(attribute.shortIdentifier, value: attribute.rawValue)
                            }
                        }
                    }
                }
            }
            if !room.sections.isEmpty {
                DisclosureGroup(text("sections")) {
                    ForEach(room.sections.indices, id: \.self) { index in
                        let section = room.sections[index]
                        VStack(alignment: .leading, spacing: 6) {
                            Text(section.label).font(.headline)
                            LabeledContent(text("center"), value: section.center.map { String($0) }.joined(separator: ", "))
                            LabeledContent(text("story"), value: section.story)
                        }
                    }
                }
            }
            DisclosureGroup(text("coordinateDetails")) {
                LabeledContent(text("coordinateSpace"), value: room.coordinateSpace).textSelection(.enabled)
                LabeledContent(text("lengthUnit"), value: room.lengthUnit)
                LabeledContent(text("version"), value: room.version)
            }
        }
    }

    @ViewBuilder
    private func surfaceDetails(_ surfaces: [HanlinAppleRoomPlanSurface], title: String) -> some View {
        if !surfaces.isEmpty {
            DisclosureGroup(title) {
                ForEach(surfaces.indices, id: \.self) { index in
                    let surface = surfaces[index]
                    VStack(alignment: .leading, spacing: 6) {
                        Text(surface.category).font(.headline)
                        LabeledContent(text("identifier"), value: surface.identifier).textSelection(.enabled)
                        LabeledContent(text("confidence"), value: text("confidence." + surface.confidence.rawValue))
                        LabeledContent(text("dimensions"), value: dimensions(surface.dimensionsMetres))
                        if let isOpen = surface.doorIsOpen {
                            LabeledContent(text("doorOpen"), value: yesNo(isOpen))
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func exports(_ result: HanlinAppleRoomPlanHostResult, controller: HanlinAppleRoomPlanController) -> some View {
        Section(text("exportResults")) {
            if result.nativeResult.exports.isEmpty { Text(text("noExportReceipts")).foregroundStyle(.secondary) }
            ForEach(result.nativeResult.exports.indices, id: \.self) { index in
                let output = result.nativeResult.exports[index]
                VStack(alignment: .leading, spacing: 6) {
                    Text(text("format." + output.format.rawValue)).font(.headline)
                    LabeledContent(text("exportState"), value: text("exportState." + output.state.rawValue))
                    if let bytes = output.byteCount { LabeledContent(text("byteCount"), value: bytes) }
                    if let error = output.error { errorDetails(error, title: text("nativeError")) }
                }
            }
            ForEach(result.hostOutputs.indices, id: \.self) { index in
                let output = result.hostOutputs[index]
                VStack(alignment: .leading, spacing: 6) {
                    Text(text("format." + output.format.rawValue)).font(.headline)
                    if !result.resultWithheld, output.committed, let file = output.file {
                        Text(file.fileName).textSelection(.enabled)
                        Text(ByteCountFormatter.string(fromByteCount: Int64(file.byteCount), countStyle: .file))
                            .font(.caption).foregroundStyle(.secondary)
                        Button(text("preview")) { resolve(file) }
                            .disabled(previewTask != nil || !controller.canInteract)
                            .accessibilityIdentifier("hanlin-roomplan-preview-" + output.format.rawValue)
                    } else {
                        Text(text(output.committed ? "committedFileWithheld" : "fileNotRegistered"))
                            .foregroundStyle(.secondary)
                    }
                    if let error = output.registrationError { errorDetails(error, title: text("registrationError")) }
                }
            }
            if let fileError { Text(fileError).foregroundStyle(.red) }
        }
    }

    @ViewBuilder
    private func errorDetails(_ error: HanlinAppleRoomPlanNativeError, title: String) -> some View {
        LabeledContent(title, value: error.domain + " (" + error.code + ")").textSelection(.enabled)
    }
    private func resolve(_ file: NativeUIFileReference) {
        guard previewTask == nil, let controller, controller.canInteract else { return }
        let identity = UUID()
        previewIdentity = identity; fileError = nil
        previewTask = Task { @MainActor in
            defer { if previewIdentity == identity { previewTask = nil; previewIdentity = nil } }
            do {
                let url = try await controller.verifiedFileURL(file)
                try Task.checkCancellation()
                guard previewIdentity == identity, isVisible, !session.isClosed,
                      scenePhase == .active, controller.canInteract else { return }
                previewURL = url
            } catch {
                if previewIdentity == identity, isVisible, !session.isClosed, !(error is CancellationError) {
                    fileError = text("outputUnavailable")
                }
            }
        }
    }
    private func retirePreview() {
        previewIdentity = nil; previewTask?.cancel(); previewTask = nil
        previewURL = nil; fileError = nil
    }
    private func updatePresentation() {
        controller?.presentationChanged(visible: isVisible && !session.isClosed,
            foreground: scenePhase != .background, active: scenePhase == .active)
    }
    private func dimensions(_ values: [Double]) -> String { values.map { String($0) }.joined(separator: " × ") }
    private func yesNo(_ value: Bool) -> String { text(value ? "yes" : "no") }
    private func optionalFlag(_ value: Bool?) -> String {
        value.map { text($0 ? "choice.enabled" : "choice.disabled") } ?? text("choice.systemDefault")
    }
    private func text(_ key: String) -> String { RuntimeL10n.appleNative("roomPlanNative." + key) }
}
#endif
