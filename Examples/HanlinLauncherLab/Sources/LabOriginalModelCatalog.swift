#if HANLIN_UI_LAB
import Foundation

/// View-data substitutes only. No provider secrets, SwiftData store, refresh,
/// inference engine or native model admission. The shared original picker
/// consumes these exact fields, with stable identity for its sample rows.
struct AllModels {
    let choice: LabModelChoice
    let id: UUID
    let position: Int?
    let company: String?
    var name: String? { choice.rawValue }
    var displayName: String? { choice.title }
    var presentationName: String { choice.title }
    var identity: String? { "model" }
    var icon: String? { choice.symbol }
    var isHidden: Bool { false }
    var supportsToolUse: Bool { choice.supportsTools }
    var supportsMultimodal: Bool { choice.supportsVision }
    var supportsReasoning: Bool { choice.supportsThinking }
    var hasVerifiedImageOutput: Bool { false }
    var supportsVoiceGen: Bool { false }
    var catalogPriceTier: Int16 { 1 } // no price claim in the demo
}

struct APIKeys {
    enum Origin { case custom }
    let name: String?
    let company: String?
    let isHidden = false
    let from: Origin = .custom
}

enum LabOriginalModelCatalog {
    static let rows: [AllModels] = LabModelChoice.allCases.enumerated().map { i, choice in
        .init(choice: choice, id: UUID(), position: i,
              company: choice == .local ? "LOCAL" : (choice.provider == "Hanlin" ? "CUSTOM_HANLIN_DEMO" : "CUSTOM_STUDIO_DEMO"))
    }
    static let providers: [APIKeys] = [
        .init(name: "Hanlin · Demo",company:"CUSTOM_HANLIN_DEMO"),
        .init(name: "Studio · Demo",company:"CUSTOM_STUDIO_DEMO"),
        .init(name: "Local · Demo",company:"LOCAL")
    ]
}

/// The fixture catalog contains no CoreAI runtime resources. This explicit
/// lab-only catalog admission adapter never asserts device/runtime support.
enum HanlinCoreAIModelCatalogAdapter {
    static func isNative(_ model: AllModels) -> Bool { false }
    static let runtimeAvailable = false
}
#endif
