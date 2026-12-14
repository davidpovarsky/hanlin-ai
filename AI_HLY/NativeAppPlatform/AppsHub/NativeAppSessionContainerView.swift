import HanlinChatUI
import HanlinLocalization
import SwiftData
import SwiftUI

struct NativeAppSessionContainerView: View {
    let request: NativeAppLaunchRequest
    private let mountObserver: HanlinHostNativeUIMountObserver?
    private let onClose: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL

    @StateObject private var session: NativeAppSession

    init(request: NativeAppLaunchRequest, mountObserver: HanlinHostNativeUIMountObserver? = nil,
         onClose: (() -> Void)? = nil) {
        self.request = request
        self.mountObserver = mountObserver
        self.onClose = onClose
        _session = StateObject(
            wrappedValue: NativeAppSession(
                id: request.id,
                appID: request.appID,
                presentationStyle: request.presentationStyle,
                initialRoute: request.initialRoute
            )
        )
    }

    private var context: NativeAppContext {
        NativeAppContext(
            localeIdentifier: Locale.current.identifier,
            modelContext: modelContext,
            openURL: { url in openURL(url) },
            session: session
        )
    }

    @MainActor
    private func close() {
        guard !session.isClosed else { return }
        session.close()
        if let onClose {
            onClose()
        } else {
            dismiss()
        }
    }

    var body: some View {
        Group {
            // A mounted module cannot acknowledge a route addressed to another app.
            if request.initialRoute.map({ $0.appID == request.appID }) ?? true,
               let module = NativeAppRegistry.shared.module(id: request.appID) {
                NavigationStack {
                    module.makeRootView(context: context, route: request.initialRoute)
                        .background {
                            if !session.isClosed, let mountObserver {
                                mountObserver
                            }
                        }
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button(hanlin: "Close") {
                                    close()
                                }
                                .accessibilityIdentifier("hanlin-native-app-close")
                            }
                        }
                }
                .environment(\.nativeAppSession, session)
            } else {
                NavigationStack {
                    ContentUnavailableView(
                        hanlin: "App Not Found",
                        systemImage: "questionmark.app",
                        description: Text(request.appID)
                    )
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button(hanlin: "Close") {
                                close()
                            }
                            .accessibilityIdentifier("hanlin-native-app-close")
                        }
                    }
                }
            }
        }
        .onDisappear {
            session.close()
        }
    }
}
