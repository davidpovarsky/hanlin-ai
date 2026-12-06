import Foundation

/// AI adapters refine the original native presentation contract. The standalone
/// product keeps the same screens, sessions and capabilities without an AI model.
@MainActor
protocol NativeAppAssistantProviding: NativeAppModule {
    /// Thin AI adapters. These must reuse the same Core services as the full app.
    func assistantTools(context: NativeAppContext) -> [NativeTool]

    /// Compact UI providers that can render app data inside chat.
    func chatCards(context: NativeAppContext) -> [NativeChatCardProvider]

}

extension NativeAppAssistantProviding {
    func assistantTools(context: NativeAppContext) -> [NativeTool] { [] }
    func chatCards(context: NativeAppContext) -> [NativeChatCardProvider] { [] }

}

// Preserve the original AI consumer API through existential dispatch. The
// original UI-only modules keep their existing empty adapter defaults.
extension NativeAppModule {
    func assistantTools(context: NativeAppContext) -> [NativeTool] {
        guard let provider = self as? any NativeAppAssistantProviding else { return [] }
        return provider.assistantTools(context: context)
    }

    func chatCards(context: NativeAppContext) -> [NativeChatCardProvider] {
        guard let provider = self as? any NativeAppAssistantProviding else { return [] }
        return provider.chatCards(context: context)
    }
}

@MainActor
protocol NativeChatCardProvider {
    var id: String { get }
    var title: String { get }
}

extension NativeAppSefariaAppModule: NativeAppAssistantProviding {
    func assistantTools(context: NativeAppContext) -> [NativeTool] {
        NativeAppSefariaExports.assistantTools(context: context)
    }

    func chatCards(context: NativeAppContext) -> [NativeChatCardProvider] {
        [NativeAppSefariaChatCardProvider()]
    }
}

extension NativeAppSefariaExports {
    static func assistantTools(context: NativeAppContext) -> [NativeTool] {
        [
            SefariaAssistantSearchTool(service: searchService()),
            SefariaAssistantSourceTool(service: sourceService())
        ]
    }
}

extension NativeAppTextStudioAppModule: NativeAppAssistantProviding {
    func assistantTools(context: NativeAppContext) -> [NativeTool] {
        NativeAppTextStudioExports.assistantTools(context: context)
    }

    func chatCards(context: NativeAppContext) -> [NativeChatCardProvider] {
        [NativeAppTextStudioChatCardProvider()]
    }
}

extension NativeAppTextStudioExports {
    static func assistantTools(context: NativeAppContext) -> [NativeTool] {
        [
            NativeAppTextStudioAnalyzeTool(service: service()),
            NativeAppTextStudioTransformTool(service: service())
        ]
    }
}

extension NativeAppWikipediaAppModule: NativeAppAssistantProviding {
    func assistantTools(context: NativeAppContext) -> [NativeTool] {
        NativeAppWikipediaExports.assistantTools(context: context)
    }

    func chatCards(context: NativeAppContext) -> [NativeChatCardProvider] {
        [NativeAppWikipediaChatCardProvider()]
    }
}

extension NativeAppWikipediaExports {
    static func assistantTools(context: NativeAppContext) -> [NativeTool] {
        [
            WikipediaAssistantSearchTool(service: searchService()),
            WikipediaAssistantSummaryTool(service: summaryService())
        ]
    }
}

extension NativeAppRegistry {
    func allAssistantTools() -> [NativeTool] {
        let context = NativeAppContext()
        return allAssistantTools(context: context)
    }

    func allAssistantTools(context: NativeAppContext) -> [NativeTool] {
        allAssistantToolsWithOwners(context: context).map { $0.tool }
    }

    func allAssistantToolsWithOwners(context: NativeAppContext) -> [(tool: NativeTool, sourceApp: NativeAppManifest)] {
        ensureBuiltinsRegistered()
        return allModules().flatMap { module in
            module.assistantTools(context: context).map { (tool: $0, sourceApp: module.manifest) }
        }
    }
}
