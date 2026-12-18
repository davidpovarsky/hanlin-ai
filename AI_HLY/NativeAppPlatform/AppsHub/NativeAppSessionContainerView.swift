import HanlinLocalization
import SwiftData
import SwiftUI

struct NativeAppSessionContainerView: View {
    let request: NativeAppLaunchRequest

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL

    @StateObject private var session: NativeAppSession

    init(request: NativeAppLaunchRequest) {
        self.request = request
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

    var body: some View {
        Group {
            if let module = NativeAppRegistry.shared.module(id: request.appID) {
                NavigationStack {
                    module.makeRootView(context: context, route: request.initialRoute)
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                closeButton(identifier: "hanlin-miniapps-app-close")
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
                            closeButton(identifier: "hanlin-miniapps-app-unavailable-close")
                        }
                    }
                }
            }
        }
        .onDisappear {
            session.close()
        }
    }

    private func closeButton(identifier: String) -> some View {
        Button(role: .close) {
            session.close()
            dismiss()
        }
        .accessibilityLabel(Text("Close", bundle: HanlinLocalization.bundle))
        .accessibilityIdentifier(identifier)
    }
}
