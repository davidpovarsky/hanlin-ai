#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(MusicKit)
import Foundation
import HanlinLocalization
import SwiftUI
import UIKit

struct HanlinAppleMusicView: View {
    let context: NativeAppContext
    @Environment(\.scenePhase) private var scenePhase
    @State private var controller: HanlinAppleMusicController?
    @State private var boundSessionID: UUID?
    @State private var isVisible = false
    @State private var setupError: String?

    var body: some View {
        Group {
            if let controller { HanlinAppleMusicAccessView(controller: controller) }
            else if let setupError {
                ContentUnavailableView(RuntimeL10n.appleNative("musicNative.unavailable"),
                    systemImage: "music.note", description: Text(setupError))
            } else { ProgressView(RuntimeL10n.appleNative("musicNative.loading")) }
        }
        .navigationTitle(RuntimeL10n.appleNative("musicNative.title"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            isVisible = true
            updatePresentation()
        }
        .task(id: context.session?.id) {
            isVisible = true
            do {
                if controller == nil || boundSessionID != context.session?.id {
                    controller?.cancel()
                    controller = try HanlinAppleMusicController(context: context)
                    boundSessionID = context.session?.id
                }
                setupError = nil
                updatePresentation()
                controller?.open()
            } catch {
                controller?.cancel(); controller = nil
                setupError = error.localizedDescription
            }
        }
        .onChange(of: scenePhase) { _, _ in updatePresentation() }
        .onDisappear {
            isVisible = false
            updatePresentation()
        }
    }

    private func updatePresentation() {
        controller?.presentationChanged(visible: isVisible, foreground: scenePhase != .background,
            active: scenePhase == .active)
    }
}

private struct HanlinAppleMusicAccessView: View {
    let controller: HanlinAppleMusicController
    @Environment(\.openURL) private var openURL

    var body: some View {
        Form {
            Section {
                Text(HanlinHostNames.current.naming(RuntimeL10n.appleNative("musicNative.purpose")))
                    .foregroundStyle(.secondary)
            }
            Section(RuntimeL10n.appleNative("musicNative.authorization")) {
                LabeledContent(RuntimeL10n.appleNative("musicNative.authorization"),
                    value: RuntimeL10n.appleNative("musicNative.authorization." + authorizationKey))
                    .accessibilityIdentifier("hanlin-music-authorization-status")
                if controller.access.canRequestAuthorization {
                    Button(RuntimeL10n.appleNative("musicNative.requestAccess")) { controller.requestAccess() }
                        .disabled(!controller.canRequestAccess)
                        .accessibilityIdentifier("hanlin-music-request-access")
                }
                if controller.access.shouldReviewSettings {
                    Text(RuntimeL10n.appleNative("musicNative.settingsHint"))
                        .font(.footnote).foregroundStyle(.secondary)
                    Button(RuntimeL10n.appleNative("musicNative.openSettings")) {
                        guard controller.canReviewSettings,
                              let url = URL(string: UIApplication.openSettingsURLString) else { return }
                        openURL(url)
                    }
                    .disabled(!controller.canReviewSettings)
                    .accessibilityIdentifier("hanlin-music-open-settings")
                }
                if controller.access.authorizationRequestReceipt != nil {
                    Label(RuntimeL10n.appleNative("musicNative.requestAcknowledged"),
                        systemImage: "checkmark.circle")
                        .font(.footnote)
                        .accessibilityIdentifier("hanlin-music-authorization-receipt")
                }
            }
            Section(RuntimeL10n.appleNative("musicNative.subscription")) {
                if let subscription = controller.access.subscription {
                    capability("catalogPlayback", value: subscription.canPlayCatalogContent)
                    capability("cloudLibrary", value: subscription.hasCloudLibraryEnabled)
                    capability("canSubscribe", value: subscription.canBecomeSubscriber)
                } else {
                    Text(RuntimeL10n.appleNative(controller.access.canReadSubscription
                        ? "musicNative.unknown" : "musicNative.subscriptionRequiresAccess"))
                        .foregroundStyle(.secondary)
                }
            }
            Section {
                Button {
                    controller.refresh()
                } label: {
                    Label(RuntimeL10n.appleNative("musicNative.refresh"), systemImage: "arrow.clockwise")
                }
                .disabled(!controller.canInteract)
                .accessibilityIdentifier("hanlin-music-refresh")
                if controller.isWorking {
                    ProgressView(RuntimeL10n.appleNative(controller.activity == .requestingAccess
                        ? "musicNative.requestingAccess" : "musicNative.loading"))
                }
            }
            if let error = controller.errorMessage {
                Section(RuntimeL10n.appleNative("musicNative.operationIssue")) {
                    Text(error).font(.footnote).textSelection(.enabled)
                }
            }
            if !controller.access.warnings.isEmpty {
                Section {
                    ForEach(Array(controller.access.warnings.enumerated()), id: \.offset) { _, warning in
                        Text(warning).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .accessibilityIdentifier("hanlin-music-native-access")
    }

    private var authorizationKey: String {
        switch controller.access.authorization {
        case .notDetermined: "notDetermined"
        case .authorized: "authorized"
        case .denied: "denied"
        case .restricted: "restricted"
        case .unknown: "unknown"
        }
    }

    private func capability(_ key: String, value: Bool) -> some View {
        LabeledContent(RuntimeL10n.appleNative("musicNative." + key),
            value: RuntimeL10n.appleNative(value ? "musicNative.yes" : "musicNative.no"))
    }
}
#endif
