import AI_Hanlin
import Foundation
import SwiftUI

/// Compile this file as an external module, without @testable import.
/// The fixture has no entry point and performs no network requests.
@MainActor
struct HanlinModelSelectionPublicClient: View {
    let application: HanlinApplicationContext
    @Binding var selectedModelID: UUID?

    var body: some View {
        VStack {
            HanlinModelPickerView(context: application, selection: $selectedModelID)
            HanlinApplicationPanelView(context: application, panel: .models)
            HanlinApplicationPanelView(context: application, panel: .providers)
        }
    }

    func configureAndSelectModel(conversationID: UUID) throws -> HanlinApplicationModel? {
        let provider = try application.createProvider(.init(
            identifier: "PUBLIC_CLIENT_FIXTURE",
            displayName: "Host provider",
            endpoint: URL(string: "https://example.invalid/v1/chat/completions")
        ))
        let model = try application.createModel(
            modelID: "host-model", displayName: "Host model", provider: provider.id,
            capabilities: .init(tools: true, reasoning: true), isHidden: true
        )
        _ = try application.setModelEnabled(true, forModel: model.id)
        _ = try application.selectModel(model.id, forConversation: conversationID)
        return try application.selectedModel(forConversation: conversationID)
    }
}
