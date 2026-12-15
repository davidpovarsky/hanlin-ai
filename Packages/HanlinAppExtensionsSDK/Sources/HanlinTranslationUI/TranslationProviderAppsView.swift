#if canImport(TranslationUIProvider)
import HanlinLocalization
// TranslationProviderAppsView.swift
// ChavrusaChatTranslationProvider

import HanlinPlatformContracts
import HanlinScriptExtensions
import SwiftUI

public struct TranslationProviderAppsView: View {
    @Bindable public var session: TranslationProviderSession
    @State private var apps: [HanlinTranslationCatalogEntry] = []
    @State private var isLoading: Bool = true

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    public init(session: TranslationProviderSession) {
        self.session = session
    }

    public var body: some View {
        ScrollView {
            if apps.isEmpty && !isLoading {
                ContentUnavailableView(
                    hanlin: "No Mini Apps Available",
                    systemImage: "square.grid.2x2",
                    description: Text("Install Script Mini Apps in Hanlin to use them here.", bundle: HanlinLocalization.bundle)
                )
                .padding(.top, 40)
            } else {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(apps) { entry in
                        let app = entry.app
                        Button {
                            session.path.append(.catalogApp(entry))
                        } label: {
                            HanlinMiniAppCardView(
                                title: app.displayName,
                                subtitle: app.summary ?? "",
                                accentHex: app.accentHex,
                                isBeta: app.isBeta,
                                iconSymbol: app.iconSymbol,
                                style: .compact
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
            }
        }
        .navigationTitle(Text("Mini Apps", bundle: HanlinLocalization.bundle))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            loadApps()
        }
    }

    private func loadApps() {
        isLoading = true
        defer { isLoading = false }
        apps = session.services.availableApps()
    }
}

#endif
