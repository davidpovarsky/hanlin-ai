#if os(iOS) && canImport(CoreBluetooth) && canImport(UIKit)
import Foundation
import HanlinLocalization
import HanlinScriptDeviceServices
import SwiftUI

struct HanlinAppleBluetoothNativeAppView: View {
    let context: NativeAppContext
    var body: some View {
        Group {
            if let session = context.session {
                if HanlinAppleBluetoothRoute.isAccessorySetupRoute(context.initialRoute) {
                    HanlinAppleBluetoothAccessorySetupView(context: context, session: session)
                } else {
                    BluetoothBoundView(context: context, session: session)
                }
            } else {
                ContentUnavailableView(bluetoothText("unavailable"),
                    systemImage: "antenna.radiowaves.left.and.right",
                    description: Text(bluetoothText("sessionEnded")))
            }
        }
        .navigationTitle(HanlinAppleBluetoothRoute.isAccessorySetupRoute(context.initialRoute)
            ? RuntimeL10n.appleNative("accessorySetupNative.title") : bluetoothText("title"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct BluetoothBoundView: View {
    let context: NativeAppContext
    @ObservedObject var session: NativeAppSession
    @Environment(\.scenePhase) private var scenePhase
    @State private var controller: HanlinAppleBluetoothNativeAppController?
    @State private var isVisible = false
    @State private var setupError: String?

    var body: some View {
        Group {
            if let controller {
                Form {
                    BluetoothAvailabilitySection(controller: controller)
                    Section {
                        NavigationLink {
                            HanlinAppleBluetoothAccessorySetupView.overview(context: context, session: session)
                        } label: {
                            Label(RuntimeL10n.appleNative("accessorySetupNative.title"), systemImage: "plus.circle")
                        }
                        .disabled(!controller.canInteract)
                        .accessibilityIdentifier("hanlin-bluetooth-accessory-setup")
                    }
                    if let request = controller.initialRequest {
                        Section(bluetoothText("requestedOperation")) {
                            BluetoothRequestSummary(request: request)
                            Button(bluetoothText("runRequested")) { controller.beginInitialRequest() }
                                .buttonStyle(.borderedProminent)
                                .disabled(!controller.canRun(request.operation))
                                .accessibilityIdentifier("hanlin-bluetooth-run-requested")
                        }
                    }
                    BluetoothRequestEditor(controller: controller)
                    if controller.isWorking {
                        Section {
                            ProgressView(bluetoothText("working"))
                            Button(bluetoothText("cancel")) { controller.cancelCurrentOperation() }
                                .accessibilityIdentifier("hanlin-bluetooth-cancel")
                        }
                    }
                    if let receipt = controller.lastReceipt {
                        BluetoothReceiptSections(controller: controller, receipt: receipt)
                    }
                    if let error = controller.errorMessage {
                        Section(bluetoothText("operationIssue")) {
                            Text(error).accessibilityIdentifier("hanlin-bluetooth-error")
                        }
                    }
                    Section {
                        Text(bluetoothText("explicitAction")).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("hanlin-bluetooth-native-app")
            } else if let setupError {
                ContentUnavailableView(bluetoothText("unavailable"),
                    systemImage: "antenna.radiowaves.left.and.right", description: Text(setupError))
            } else {
                ProgressView(bluetoothText("loading"))
            }
        }
        .onAppear {
            isVisible = true
            updatePresentation()
            controller?.refreshAvailability()
        }
        .task(id: session.id) {
            do {
                controller?.cancel()
                controller = try HanlinAppleBluetoothNativeAppController(context: context)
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

    private func updatePresentation() {
        controller?.presentationChanged(visible: isVisible && !session.isClosed,
            foreground: scenePhase != .background, active: scenePhase == .active)
    }
}

private struct BluetoothAvailabilitySection: View {
    let controller: HanlinAppleBluetoothNativeAppController
    var body: some View {
        Section(bluetoothText("availability")) {
            if let capabilities = controller.capabilities {
                LabeledContent(bluetoothText("framework"),
                    value: bluetoothText(capabilities.frameworkAvailable ? "available" : "unavailable"))
                LabeledContent(bluetoothText("authorization"),
                    value: bluetoothText("authorization." + capabilities.authorization.rawValue))
                if !capabilities.usageDescriptionPresent {
                    Text(bluetoothText("configurationUnavailable")).font(.footnote).foregroundStyle(.secondary)
                }
                if capabilities.authorization == .notDetermined {
                    Button(bluetoothText("authorize")) { controller.requestAuthorization() }
                        .disabled(!controller.canRun(.requestAuthorization))
                        .accessibilityIdentifier("hanlin-bluetooth-authorize")
                }
                Text(bluetoothText("passiveStatus")).font(.footnote).foregroundStyle(.secondary)
            } else {
                Text(bluetoothText("statusNotObserved"))
            }
            Button(bluetoothText("refresh")) { controller.refreshAvailability() }
                .disabled(!controller.canInteract)
                .accessibilityIdentifier("hanlin-bluetooth-refresh")
        }
    }
}

private struct BluetoothRequestEditor: View {
    @Bindable var controller: HanlinAppleBluetoothNativeAppController

    var body: some View {
        Section(bluetoothText("newRequest")) {
            Picker(bluetoothText("operation"), selection: $controller.draft.operation) {
                ForEach(HanlinAppleBluetoothOperation.allCases.filter { $0 != .capabilities }, id: \.rawValue) { operation in
                    Text(bluetoothText("operation." + operation.rawValue)).tag(operation)
                }
            }
            .accessibilityIdentifier("hanlin-bluetooth-operation")
            .disabled(!controller.canInteract)

            editor(bluetoothText("timeout"), text: $controller.draft.timeoutSeconds, id: "timeout")
                .keyboardType(.decimalPad)
            Text(bluetoothText("nativeDefaults")).font(.footnote).foregroundStyle(.secondary)

            switch controller.draft.operation {
            case .capabilities:
                EmptyView()
            case .requestAuthorization:
                Text(bluetoothText("authorizationRequired")).font(.footnote)
            case .scan:
                serviceFilters
                editor(bluetoothText("maximumResults"), text: $controller.draft.maximumResults, id: "maximum-results")
                    .keyboardType(.numberPad)
                Text(bluetoothText("scanRequiresFilters")).font(.footnote).foregroundStyle(.secondary)
            case .discover:
                peripheral
                serviceFilters
                Text(bluetoothText("discoveryRequiresFilters")).font(.footnote).foregroundStyle(.secondary)
            case .readCharacteristic:
                characteristicIdentity
            case .writeCharacteristic:
                characteristicIdentity
                Text(bluetoothText("writeReview")).font(.footnote).foregroundStyle(.secondary)
                TextEditor(text: $controller.draft.valueBase64)
                    .font(.system(.body, design: .monospaced))
                    .frame(minHeight: 88, maxHeight: 180)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .disabled(!controller.canInteract)
                    .accessibilityLabel(bluetoothText("valueBase64"))
                    .accessibilityIdentifier("hanlin-bluetooth-write-base64")
            case .observeCharacteristic:
                characteristicIdentity
                editor(bluetoothText("maximumValues"), text: $controller.draft.maximumValues, id: "maximum-values")
                    .keyboardType(.numberPad)
                Text(bluetoothText("observationBounded")).font(.footnote).foregroundStyle(.secondary)
            }

            Button(bluetoothText("runNewRequest")) { controller.beginDraft() }
                .buttonStyle(.bordered)
                .disabled(!controller.canRun(controller.draft.operation))
                .accessibilityIdentifier("hanlin-bluetooth-run-new")
        }
    }

    private var peripheral: some View {
        editor(bluetoothText("peripheralID"), text: $controller.draft.peripheralID, id: "peripheral-id")
    }
    private var serviceFilters: some View {
        editor(bluetoothText("serviceFilters"), text: $controller.draft.serviceUUIDs, id: "service-filters")
    }
    private var characteristicIdentity: some View {
        Group {
            peripheral
            editor(bluetoothText("serviceUUID"), text: $controller.draft.serviceUUID, id: "service-uuid")
            editor(bluetoothText("characteristicUUID"), text: $controller.draft.characteristicUUID, id: "characteristic-uuid")
        }
    }
    private func editor(_ title: String, text: Binding<String>, id: String) -> some View {
        TextField(title, text: text)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .disabled(!controller.canInteract)
            .accessibilityIdentifier("hanlin-bluetooth-" + id)
    }
}

private struct BluetoothRequestSummary: View {
    let request: HanlinAppleBluetoothRequest
    var body: some View {
        LabeledContent(bluetoothText("operation"), value: bluetoothText("operation." + request.operation.rawValue))
        if let peripheral = request.peripheralID { BluetoothIdentifierRow(title: bluetoothText("peripheralID"), value: peripheral) }
        if let filters = request.serviceUUIDs { BluetoothIdentifierRow(title: bluetoothText("serviceFilters"), value: filters.joined(separator: ", ")) }
        if let service = request.serviceUUID { BluetoothIdentifierRow(title: bluetoothText("serviceUUID"), value: service) }
        if let characteristic = request.characteristicUUID { BluetoothIdentifierRow(title: bluetoothText("characteristicUUID"), value: characteristic) }
        if let timeout = request.timeoutSeconds { LabeledContent(bluetoothText("timeout"), value: timeout.formatted()) }
        if let limit = request.maximumResults { LabeledContent(bluetoothText("maximumResults"), value: String(limit)) }
        if let limit = request.maximumValues { LabeledContent(bluetoothText("maximumValues"), value: String(limit)) }
        if let value = request.valueBase64 {
            Text(bluetoothText("writeReview")).font(.footnote).foregroundStyle(.secondary)
            BluetoothValuePreview(value: value)
        }
    }
}

private struct BluetoothReceiptSections: View {
    let controller: HanlinAppleBluetoothNativeAppController
    let receipt: HanlinAppleBluetoothResult

    var body: some View {
        Section(bluetoothText("receipt")) {
            LabeledContent(bluetoothText("operation"), value: bluetoothText("operation." + receipt.operation.rawValue))
            LabeledContent(bluetoothText("termination"), value: bluetoothText("termination." + receipt.termination.rawValue))
                .accessibilityIdentifier("hanlin-bluetooth-termination")
            LabeledContent(bluetoothText("authorization"), value: bluetoothText("authorization." + receipt.authorization.rawValue))
            if let state = receipt.managerState {
                LabeledContent(bluetoothText("radioState"), value: bluetoothText("managerState." + state.rawValue))
            }
            if let identifier = receipt.peripheralID {
                BluetoothIdentifierRow(title: bluetoothText("peripheralID"), value: identifier)
            }
            if receipt.operation == .writeCharacteristic {
                LabeledContent(bluetoothText("writeStatus"), value: bluetoothText("writeState." + receipt.writeState.rawValue))
                    .accessibilityIdentifier("hanlin-bluetooth-write-status")
                if let bytes = receipt.writeByteCount { LabeledContent(bluetoothText("writeBytes"), value: String(bytes)) }
                if let limit = receipt.nativeMaximumWriteBytes { LabeledContent(bluetoothText("nativeWriteLimit"), value: String(limit)) }
                Text(bluetoothText("writeReceiptHint")).font(.footnote).foregroundStyle(.secondary)
            }
            if receipt.contextError != nil {
                Text(bluetoothText("contextChanged")).font(.footnote).foregroundStyle(.secondary)
            }
            if receipt.cleanupDeadlineExpired {
                Text(bluetoothText("cleanupUnconfirmed")).font(.footnote).foregroundStyle(.secondary)
            }
            DisclosureGroup(bluetoothText("details")) {
                LabeledContent(bluetoothText("startedAt"), value: receipt.startedAt.formatted(date: .abbreviated, time: .standard))
                LabeledContent(bluetoothText("finishedAt"), value: receipt.finishedAt.formatted(date: .abbreviated, time: .standard))
                fact("managerCreated", receipt.managerCreated)
                fact("connectionRequested", receipt.connectionRequested)
                fact("connectionEstablished", receipt.connectionEstablished)
                fact("disconnectRequested", receipt.disconnectRequested)
                fact("disconnectObserved", receipt.disconnectObserved)
                fact("scanStarted", receipt.scanStarted)
                fact("scanStopped", receipt.scanStopped)
                fact("notificationEnableRequested", receipt.notificationEnableRequested)
                fact("notificationEnabled", receipt.notificationEnabled)
                fact("notificationDisableRequested", receipt.notificationDisableRequested)
                fact("notificationDisableObserved", receipt.notificationDisableObserved)
                fact("writeCallback", receipt.writeCallbackObserved)
                errorDetail(receipt.nativeError, key: "nativeError")
                errorDetail(receipt.disconnectError, key: "disconnectError")
                errorDetail(receipt.contextError, key: "contextError")
            }
        }
        if !receipt.peripherals.isEmpty {
            Section(bluetoothText("peripherals")) {
                ForEach(receipt.peripherals, id: \.identifier) { peripheral in
                    DisclosureGroup(peripheral.name ?? peripheral.advertisedLocalName ?? peripheral.identifier) {
                        BluetoothIdentifierRow(title: bluetoothText("peripheralID"), value: peripheral.identifier)
                        if let localName = peripheral.advertisedLocalName {
                            LabeledContent(bluetoothText("advertisedName"), value: localName)
                        }
                        if let rssi = peripheral.rssiDBm {
                            LabeledContent(bluetoothText("signal"), value: String(rssi) + " dBm")
                        }
                        if let connectable = peripheral.isConnectableAdvertisement { fact("connectableAdvertisement", connectable) }
                        if !peripheral.advertisedServiceUUIDs.isEmpty {
                            BluetoothIdentifierRow(title: bluetoothText("advertisedServices"),
                                value: peripheral.advertisedServiceUUIDs.joined(separator: ", "))
                        }
                        Button(bluetoothText("selectPeripheral")) { controller.selectPeripheral(peripheral.identifier) }
                            .disabled(!controller.canInteract)
                    }
                }
            }
        }
        if !receipt.services.isEmpty {
            Section(bluetoothText("services")) {
                ForEach(Array(receipt.services.enumerated()), id: \.offset) { _, service in
                    DisclosureGroup(service.uuid) {
                        fact("primaryService", service.isPrimary)
                        ForEach(Array(service.characteristics.enumerated()), id: \.offset) { _, characteristic in
                            DisclosureGroup(characteristic.uuid) {
                                LabeledContent(bluetoothText("properties"),
                                    value: characteristic.properties.map { bluetoothText("property." + $0) }.joined(separator: ", "))
                                LabeledContent(bluetoothText("nativePropertyBits"), value: characteristic.nativePropertiesRawValue)
                                fact("isNotifying", characteristic.isNotifying)
                                Button(bluetoothText("selectCharacteristic")) {
                                    controller.selectCharacteristic(serviceUUID: service.uuid, characteristicUUID: characteristic.uuid)
                                }
                                .disabled(!controller.canInteract)
                            }
                        }
                    }
                }
            }
        }
        if !receipt.values.isEmpty {
            Section(bluetoothText("receivedValues")) {
                ForEach(receipt.values, id: \.sequence) { value in
                    DisclosureGroup(bluetoothText("value") + " " + String(value.sequence)) {
                        LabeledContent(bluetoothText("valueBytes"), value: String(value.byteCount))
                        LabeledContent(bluetoothText("receivedAt"), value: value.receivedAt.formatted(date: .abbreviated, time: .standard))
                        BluetoothValuePreview(value: value.valueBase64)
                    }
                }
            }
        }
    }

    private func fact(_ key: String, _ value: Bool) -> some View {
        LabeledContent(bluetoothText(key), value: bluetoothText(value ? "yes" : "no"))
    }
    @ViewBuilder
    private func errorDetail(_ error: HanlinAppleBluetoothNativeError?, key: String) -> some View {
        if let error { LabeledContent(bluetoothText(key), value: error.domain + " / " + error.code) }
    }
}

private struct BluetoothIdentifierRow: View {
    let title: String
    let value: String
    var body: some View {
        LabeledContent(title) {
            Text(value).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
        }
    }
}

private struct BluetoothValuePreview: View {
    let value: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(bluetoothText("valueBase64")).font(.caption).foregroundStyle(.secondary)
            Text(value.isEmpty ? bluetoothText("empty") : String(value.prefix(2_048)))
                .font(.system(.caption, design: .monospaced)).textSelection(.enabled)
            if value.count > 2_048 { Text(bluetoothText("previewLimited")).font(.caption).foregroundStyle(.secondary) }
        }
    }
}

private func bluetoothText(_ key: String) -> String {
    RuntimeL10n.appleNative("bluetoothNative." + key)
}
#endif
