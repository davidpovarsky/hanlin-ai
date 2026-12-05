#if os(iOS) && canImport(CoreBluetooth) && canImport(UIKit)
import Foundation
import HanlinLocalization
import HanlinScriptDeviceServices
import SwiftUI

@MainActor
struct HanlinAppleBluetoothAccessorySetupView: View {
    let context: NativeAppContext
    @ObservedObject var session: NativeAppSession
    @Environment(\.scenePhase) private var scenePhase
    @State private var controller: HanlinAppleBluetoothAccessorySetupController?
    @State private var isVisible = false
    @State private var setupError: String?
    @State private var removalReview: AccessorySetupRemovalReview?

    /// Navigation keeps the original app/session and supplies only the passive
    /// subroute. It does not construct a second app or a native accessory session.
    static func overview(context: NativeAppContext, session: NativeAppSession) -> Self {
        var routedContext = context
        routedContext.initialRoute = HanlinAppleBluetoothRoute.accessorySetupOverviewRoute
        return Self(context: routedContext, session: session)
    }

    var body: some View {
        Group {
            if let controller {
                Form {
                    AccessorySetupAvailabilitySection(controller: controller)
                    if let request = controller.visibleInitialRequest {
                        Section(accessorySetupText("requestedAction")) {
                            AccessorySetupRequestSummary(request: request)
                            Button(accessorySetupText("runRequested")) { reviewOrBegin(request, name: nil) }
                                .buttonStyle(.borderedProminent)
                                .disabled(!controller.canRunInitialRequest)
                                .accessibilityIdentifier("hanlin-accessory-setup-run-requested")
                        }
                    }
                    AccessorySetupProfilesSection(controller: controller)
                    Section(accessorySetupText("accessories")) {
                        Button(accessorySetupText("readAccessories")) { controller.readAccessories() }
                            .disabled(!controller.canRun(.accessories))
                            .accessibilityIdentifier("hanlin-accessory-setup-read")
                        Text(accessorySetupText("readExplicit")).font(.footnote).foregroundStyle(.secondary)
                    }
                    if controller.isWorking {
                        Section {
                            ProgressView(accessorySetupText("working"))
                            Button(bluetoothSharedText("cancel")) { controller.cancelCurrentOperation() }
                                .accessibilityIdentifier("hanlin-accessory-setup-cancel")
                        }
                    }
                    if let receipt = controller.lastReceipt {
                        AccessorySetupReceiptSections(controller: controller, receipt: receipt) { request, name in
                            reviewOrBegin(request, name: name)
                        }
                    }
                    if let error = controller.errorMessage {
                        Section(bluetoothSharedText("operationIssue")) {
                            Text(error).accessibilityIdentifier("hanlin-accessory-setup-error")
                        }
                    }
                    Section {
                        Text(accessorySetupText("explicitAction")).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("hanlin-accessory-setup-native-app")
            } else if let setupError {
                ContentUnavailableView(accessorySetupText("unavailable"),
                    systemImage: "antenna.radiowaves.left.and.right", description: Text(setupError))
            } else {
                ProgressView(accessorySetupText("loading"))
            }
        }
        .navigationTitle(accessorySetupText("title"))
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(accessorySetupText("removeTitle"),
            isPresented: Binding(
                get: { removalReview != nil && controller?.canInteract == true },
                set: { if !$0 { removalReview = nil } }),
            titleVisibility: .visible, presenting: removalReview) { review in
                Button(accessorySetupText("remove"), role: .destructive) {
                    // Revalidate the same live controller at the explicit action.
                    controller?.begin(request: review.request)
                    removalReview = nil
                }
                .disabled(controller?.canRun(.removeAccessory) != true)
                Button(accessorySetupText("keepAccessory"), role: .cancel) { removalReview = nil }
            } message: { review in
                Text(review.message)
            }
        .onAppear {
            isVisible = true
            updatePresentation()
            controller?.refreshAvailability()
        }
        .task(id: session.id) {
            if let controller { await controller.cancelAndWait() }
            guard !Task.isCancelled else { return }
            do {
                let next = try HanlinAppleBluetoothAccessorySetupController(context: context)
                controller = next
                setupError = nil
                updatePresentation()
                next.open()
            } catch {
                controller?.cancel()
                controller = nil
                setupError = error.localizedDescription
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { removalReview = nil }
            updatePresentation()
        }
        .onChange(of: session.isClosed) { _, closed in
            if closed { removalReview = nil; controller?.cancel() }
        }
        .onChange(of: controller?.isWorking) { _, working in
            if working == false { controller?.operationDidJoin() }
        }
        .onDisappear {
            removalReview = nil
            isVisible = false
            updatePresentation()
        }
    }

    private func reviewOrBegin(_ request: HanlinAppleAccessorySetupRequest, name: String?) {
        guard let controller, controller.canRun(request.operation) else { return }
        if request.operation == .removeAccessory {
            removalReview = .init(request: request, displayName: name)
        } else {
            controller.begin(request: request)
        }
    }

    private func updatePresentation() {
        controller?.presentationChanged(visible: isVisible && !session.isClosed,
            foreground: scenePhase != .background, active: scenePhase == .active)
    }
}

private struct AccessorySetupRemovalReview {
    let request: HanlinAppleAccessorySetupRequest
    let displayName: String?

    var message: String {
        let identity = [displayName, request.accessoryID].compactMap { $0 }.joined(separator: "\n")
        return identity + "\n\n" + accessorySetupText("removeReview")
    }
}

@MainActor
private struct AccessorySetupAvailabilitySection: View {
    let controller: HanlinAppleBluetoothAccessorySetupController

    var body: some View {
        Section(accessorySetupText("availability")) {
            if let capabilities = controller.capabilities {
                LabeledContent(accessorySetupText("platform"),
                    value: bluetoothSharedText(capabilities.platformSupported ? "available" : "unavailable"))
                if !capabilities.platformSupported {
                    Text(accessorySetupText("physicalDeviceRequired")).font(.footnote)
                }
                if !capabilities.configurationProvided || !capabilities.configurationValid {
                    Text(accessorySetupText("unconfigured"))
                        .accessibilityIdentifier("hanlin-accessory-setup-unconfigured")
                } else {
                    LabeledContent(accessorySetupText("configuredProducts"), value: String(capabilities.configuredProfileCount))
                }
                Text(accessorySetupText("passiveCheck")).font(.footnote).foregroundStyle(.secondary)
            } else {
                Text(accessorySetupText("statusUnknown"))
                    .accessibilityIdentifier("hanlin-accessory-setup-status-unknown")
            }
            Button(bluetoothSharedText("refresh")) { controller.refreshAvailability() }
                .disabled(!controller.canInteract)
                .accessibilityIdentifier("hanlin-accessory-setup-refresh")
        }
    }
}

@MainActor
private struct AccessorySetupProfilesSection: View {
    let controller: HanlinAppleBluetoothAccessorySetupController

    var body: some View {
        if !controller.visibleConfiguredProfiles.isEmpty {
            Section(accessorySetupText("products")) {
                ForEach(controller.visibleConfiguredProfiles, id: \.id) { profile in
                    Toggle(isOn: Binding(
                        get: { controller.selectedProfileIDs.contains(profile.id) },
                        set: { controller.selectProfile(profile.id, selected: $0) })) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(profile.displayName)
                                Text(profile.id).font(.caption.monospaced()).foregroundStyle(.secondary)
                            }
                        }
                        .disabled(!controller.canRun(.showPicker))
                        .accessibilityIdentifier("hanlin-accessory-setup-profile-" + profile.id)
                }
                Text(accessorySetupText("profileSelection")).font(.footnote).foregroundStyle(.secondary)
                Button(accessorySetupText("showPicker")) { controller.showPicker() }
                    .buttonStyle(.bordered)
                    .disabled(!controller.canShowPicker)
                    .accessibilityIdentifier("hanlin-accessory-setup-picker")
            }
        }
    }
}

private struct AccessorySetupRequestSummary: View {
    let request: HanlinAppleAccessorySetupRequest

    var body: some View {
        LabeledContent(bluetoothSharedText("operation"),
            value: accessorySetupText("operation." + request.operation.rawValue))
        if let profiles = request.profileIDs {
            ForEach(profiles, id: \.self) { identifier in
                LabeledContent(accessorySetupText("profileID")) {
                    Text(identifier).font(.body.monospaced()).textSelection(.enabled)
                }
            }
        }
        if let identifier = request.accessoryID {
            LabeledContent(bluetoothSharedText("peripheralID")) {
                Text(identifier).font(.body.monospaced()).textSelection(.enabled)
            }
        }
        if let timeout = request.timeoutSeconds {
            LabeledContent(bluetoothSharedText("timeout"), value: timeout.formatted())
        }
    }
}

@MainActor
private struct AccessorySetupReceiptSections: View {
    let controller: HanlinAppleBluetoothAccessorySetupController
    let receipt: HanlinAppleAccessorySetupResult
    let reviewOrBegin: @MainActor (HanlinAppleAccessorySetupRequest, String?) -> Void
    @State private var accessoryLimit = 32
    @State private var eventLimit = 32

    var body: some View {
        Section(bluetoothSharedText("receipt")) {
            LabeledContent(bluetoothSharedText("operation"),
                value: accessorySetupText("operation." + receipt.operation.rawValue))
            LabeledContent(accessorySetupText("termination"),
                value: accessorySetupText("termination." + receipt.termination.rawValue))
                .accessibilityIdentifier("hanlin-accessory-setup-termination")
            LabeledContent(accessorySetupText("effect"),
                value: accessorySetupText("effect." + receipt.effectState.rawValue))
                .accessibilityIdentifier("hanlin-accessory-setup-effect")
            LabeledContent(accessorySetupText("completion"),
                value: receipt.completionSucceeded.map { bluetoothSharedText($0 ? "yes" : "no") }
                    ?? accessorySetupText("notObserved"))
            Text(accessorySetupText("effectMeaning")).font(.footnote).foregroundStyle(.secondary)
            if receipt.contextError != nil {
                Text(accessorySetupText("contextEnded")).font(.footnote).foregroundStyle(.secondary)
            }
            if receipt.responseLimitExceeded {
                Text(accessorySetupText("responseLimit")).font(.footnote).foregroundStyle(.secondary)
            }
            if receipt.cleanupDeadlineExpired {
                Text(accessorySetupText("cleanupUnconfirmed")).font(.footnote).foregroundStyle(.secondary)
            }
            if let target = receipt.targetAccessoryID {
                LabeledContent(accessorySetupText("targetAccessory")) {
                    Text(target).font(.body.monospaced()).textSelection(.enabled)
                }
            }
            DisclosureGroup(bluetoothSharedText("details")) {
                LabeledContent(bluetoothSharedText("startedAt"),
                    value: receipt.startedAt.formatted(date: .abbreviated, time: .standard))
                LabeledContent(bluetoothSharedText("finishedAt"),
                    value: receipt.finishedAt.formatted(date: .abbreviated, time: .standard))
                fact("sessionCreated", receipt.sessionCreated)
                fact("activationObserved", receipt.activationObserved)
                fact("actionSubmitted", receipt.actionSubmitted)
                fact("completionObserved", receipt.completionObserved)
                fact("pickerPresented", receipt.pickerPresented)
                fact("pickerDismissed", receipt.pickerDismissed)
                fact("invalidationRequested", receipt.invalidationRequested)
                fact("invalidationObserved", receipt.invalidationObserved)
                fact("accessoryAdded", receipt.accessoryAddedObserved)
                fact("accessoryChanged", receipt.accessoryChangedObserved)
                fact("accessoryRemoved", receipt.accessoryRemovedObserved)
                errorDetail(receipt.nativeError, key: "nativeError")
                errorDetail(receipt.completionError, key: "completionError")
                errorDetail(receipt.contextError, key: "contextError")
            }
        }
        if receipt.contextError == nil {
            Section(accessorySetupText("accessories")) {
                LabeledContent(accessorySetupText("returnedAccessories"), value: String(receipt.accessories.count))
                if receipt.accessories.isEmpty {
                    Text(accessorySetupText("noAccessories"))
                } else {
                    ForEach(Array(receipt.accessories.prefix(accessoryLimit).enumerated()), id: \.offset) { _, accessory in
                        AccessorySetupAccessoryRow(accessory: accessory)
                        HStack {
                            Button(accessorySetupText("rename")) {
                                if let request = controller.requestForAccessory(.renameAccessory,
                                    identifier: accessory.bluetoothIdentifier) {
                                    reviewOrBegin(request, accessory.displayName)
                                }
                            }
                            .disabled(!controller.canRun(.renameAccessory))
                            Button(accessorySetupText("remove"), role: .destructive) {
                                if let request = controller.requestForAccessory(.removeAccessory,
                                    identifier: accessory.bluetoothIdentifier) {
                                    reviewOrBegin(request, accessory.displayName)
                                }
                            }
                            .disabled(!controller.canRun(.removeAccessory))
                        }
                    }
                    if accessoryLimit < receipt.accessories.count {
                        LabeledContent(accessorySetupText("shown"),
                            value: String(min(accessoryLimit, receipt.accessories.count)) + " / " + String(receipt.accessories.count))
                        Button(accessorySetupText("showMore")) {
                            accessoryLimit = min(receipt.accessories.count, accessoryLimit + 32)
                        }
                    }
                }
            }
            if !receipt.events.isEmpty {
                Section(accessorySetupText("events")) {
                    LabeledContent(accessorySetupText("returnedEvents"), value: String(receipt.events.count))
                    ForEach(Array(receipt.events.prefix(eventLimit).enumerated()), id: \.offset) { _, event in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(accessorySetupText("event." + event.kind.rawValue))
                            Text(event.receivedAt.formatted(date: .abbreviated, time: .standard))
                                .font(.caption).foregroundStyle(.secondary)
                            if let accessory = event.accessory { AccessorySetupAccessoryRow(accessory: accessory) }
                            LabeledContent(accessorySetupText("nativeEventType"), value: event.nativeTypeRawValue)
                                .font(.caption)
                            if let error = event.nativeError {
                                Text(error.domain + " · " + error.code).font(.caption.monospaced())
                            }
                        }
                    }
                    if eventLimit < receipt.events.count {
                        LabeledContent(accessorySetupText("shown"),
                            value: String(min(eventLimit, receipt.events.count)) + " / " + String(receipt.events.count))
                        Button(accessorySetupText("showMore")) {
                            eventLimit = min(receipt.events.count, eventLimit + 32)
                        }
                    }
                }
            }
        }
    }

    private func fact(_ key: String, _ value: Bool) -> some View {
        LabeledContent(accessorySetupText(key), value: bluetoothSharedText(value ? "yes" : "no"))
    }

    @ViewBuilder
    private func errorDetail(_ error: HanlinAppleBluetoothNativeError?, key: String) -> some View {
        if let error {
            LabeledContent(accessorySetupText(key)) {
                Text(error.domain + " · " + error.code).font(.caption.monospaced()).textSelection(.enabled)
            }
        }
    }
}

private struct AccessorySetupAccessoryRow: View {
    let accessory: HanlinAppleAccessorySetupAccessory
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(accessory.displayName)
            Text(accessory.bluetoothIdentifier).font(.body.monospaced()).textSelection(.enabled)
            LabeledContent(bluetoothSharedText("authorization"),
                value: accessorySetupText("authorization." + accessory.authorization.rawValue))
            LabeledContent(accessorySetupText("nativeAccessoryState"), value: accessory.nativeStateRawValue)
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

private func accessorySetupText(_ key: String) -> String {
    RuntimeL10n.appleNative("accessorySetupNative." + key)
}

private func bluetoothSharedText(_ key: String) -> String {
    RuntimeL10n.appleNative("bluetoothNative." + key)
}
#endif
