#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(ContactsUI)
import Combine
import Contacts
import ContactsUI
import Foundation
import HanlinLocalization
import SwiftUI
import UIKit

struct HanlinAppleContactsView: View {
    let context: NativeAppContext

    var body: some View {
        Group {
            if let session = context.session {
                HanlinAppleContactsBoundView(context: context, session: session)
            } else {
                ContentUnavailableView(RuntimeL10n.appleNative("contactsNative.unavailable"),
                    systemImage: "person.crop.rectangle",
                    description: Text(RuntimeL10n.appleNative("contactsNative.sessionEnded")))
            }
        }
        .navigationTitle(RuntimeL10n.appleNative("contactsNative.title"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct HanlinAppleContactsBoundView: View {
    let context: NativeAppContext
    @ObservedObject var session: NativeAppSession
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var controller: HanlinAppleContactsController?
    @State private var isVisible = false
    @State private var setupError: String?
    @State private var showsPicker = false
    @State private var managesLimitedAccess = false

    var body: some View {
        Group {
            if let controller {
                VStack(spacing: 0) {
                    controls(controller)
                        .padding()
                    Divider()
                    if let presentation = controller.presentation {
                        HanlinAppleContactNativeView(presentation: presentation)
                            .id(ObjectIdentifier(presentation))
                            .accessibilityIdentifier("hanlin-contacts-native-detail")
                    } else if controller.isWorking {
                        ProgressView(RuntimeL10n.appleNative(controller.activity == .requestingAccess
                            ? "contactsNative.requestingAccess" : "contactsNative.loading"))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ContentUnavailableView(
                            RuntimeL10n.appleNative(controller.errorMessage == nil
                                ? "contactsNative.chooseTitle" : "contactsNative.unavailable"),
                            systemImage: "person.crop.rectangle",
                            description: Text(controller.errorMessage
                                ?? HanlinHostNames.current.naming(RuntimeL10n.appleNative("contactsNative.chooseHint"))))
                    }
                }
                .accessibilityIdentifier("hanlin-contacts-native-app")
            } else if let setupError {
                ContentUnavailableView(RuntimeL10n.appleNative("contactsNative.unavailable"),
                    systemImage: "person.crop.rectangle", description: Text(setupError))
            } else { ProgressView(RuntimeL10n.appleNative("contactsNative.loading")) }
        }
        .sheet(isPresented: $showsPicker) {
            HanlinAppleContactPicker { identifier in
                showsPicker = false
                if let identifier { controller?.selectFromPicker(identifier: identifier) }
            }
        }
        .contactAccessPicker(isPresented: $managesLimitedAccess) { identifiers in
            controller?.limitedAccessPickerDidDismiss(newlyAvailableIdentifiers: identifiers)
        }
        .onAppear {
            isVisible = true
            updatePresentation()
        }
        .task(id: session.id) {
            do {
                controller?.cancel()
                controller = try HanlinAppleContactsController(context: context)
                setupError = nil
                updatePresentation()
                controller?.open()
            } catch {
                controller?.cancel(); controller = nil
                setupError = error.localizedDescription
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                showsPicker = false; managesLimitedAccess = false
            }
            updatePresentation()
        }
        .onChange(of: session.isClosed) { _, closed in
            if closed {
                showsPicker = false; managesLimitedAccess = false
                controller?.cancel()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .CNContactStoreDidChange)
            .receive(on: RunLoop.main)) { _ in
                controller?.storeDidChange()
            }
        .onDisappear {
            isVisible = false
            showsPicker = false; managesLimitedAccess = false
            updatePresentation()
        }
    }

    @ViewBuilder
    private func controls(_ controller: HanlinAppleContactsController) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            LabeledContent(RuntimeL10n.appleNative("contactsNative.authorization"),
                value: RuntimeL10n.appleNative("contactsNative.authorization." + statusKey(controller)))
                .accessibilityIdentifier("hanlin-contacts-authorization-status")
            if controller.authorizationStatus == "limited" {
                Text(HanlinHostNames.current.naming(RuntimeL10n.appleNative("contactsNative.limitedHint")))
                    .font(.footnote).foregroundStyle(.secondary)
            }
            ViewThatFits(in: .horizontal) {
                HStack { primaryActions(controller) }
                VStack(alignment: .leading) { primaryActions(controller) }
            }
            if controller.canReviewSettings {
                Button(RuntimeL10n.appleNative("contactsNative.openSettings")) {
                    guard controller.canReviewSettings,
                          let url = URL(string: UIApplication.openSettingsURLString) else { return }
                    openURL(url)
                }
                .accessibilityIdentifier("hanlin-contacts-open-settings")
            }
        }
    }

    @ViewBuilder
    private func primaryActions(_ controller: HanlinAppleContactsController) -> some View {
        Button(RuntimeL10n.appleNative("contactsNative.choose")) {
            guard controller.canChoose else { return }
            showsPicker = true
        }
        .buttonStyle(.borderedProminent)
        .disabled(!controller.canChoose)
        .accessibilityIdentifier("hanlin-contacts-choose")
        if controller.authorizationStatus == "notDetermined" {
            Button(RuntimeL10n.appleNative("contactsNative.requestAccess")) { controller.requestAccess() }
                .disabled(!controller.canRequestAccess)
                .accessibilityIdentifier("hanlin-contacts-request-access")
        }
        if controller.authorizationStatus == "limited" {
            Button(RuntimeL10n.appleNative("contactsNative.manageAccess")) {
                guard controller.canManageLimitedAccess else { return }
                managesLimitedAccess = true
            }
            .disabled(!controller.canManageLimitedAccess)
            .accessibilityIdentifier("hanlin-contacts-manage-access")
        }
        Button {
            controller.refresh()
        } label: {
            Label(RuntimeL10n.appleNative("contactsNative.refresh"), systemImage: "arrow.clockwise")
        }
        .disabled(!controller.canInteract)
        .accessibilityIdentifier("hanlin-contacts-refresh")
    }

    private func updatePresentation() {
        controller?.presentationChanged(visible: isVisible && !session.isClosed,
            foreground: scenePhase != .background, active: scenePhase == .active)
    }

    private func statusKey(_ controller: HanlinAppleContactsController) -> String {
        let status = controller.authorizationStatus ?? "unknown"
        return ["authorized", "limited", "denied", "restricted", "notDetermined"].contains(status)
            ? status : "unknown"
    }
}
#endif
