import HanlinLocalization
import Foundation
import UIKit

/// Routing identifiers are persisted separately from the label shown to people.
/// Older custom models also appended their generated UUID to the display label;
/// clean that exact suffix at presentation time without rewriting saved history.
enum HanlinModelDisplayName {
    static func clean(_ value: String) -> String {
        let label = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let marker = label.range(of: "_repeat_", options: .backwards),
              UUID(uuidString: String(label[marker.upperBound...])) != nil else { return label }
        let original = String(label[..<marker.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        return original
    }

    static func resolve(displayName: String?, modelName: String?, fallback: String = String(localized: "Model", bundle: HanlinLocalization.bundle)) -> String {
        if let displayName, !displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let label = clean(displayName)
            if !label.isEmpty { return label }
        }
        if let modelName, !modelName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let label = clean(modelName)
            if !label.isEmpty { return label }
        }
        return fallback
    }

    /// The name above an answer, or an empty string when no model was recorded, as in a host's
    /// old chat: neither "Unknown" nor the model chosen now wrote that answer.
    static func answer(displayName: String?, modelName: String?, catalogName: String?) -> String {
        // An imported answer has only the model's ID; the catalog knows the name people see.
        let recorded = displayName == modelName ? catalogName ?? displayName : displayName
        return resolve(displayName: recorded, modelName: modelName, fallback: "")
    }
}

/// What the composer's model capsule draws. A missing symbol or asset draws nothing
/// in SwiftUI, without an error, so each case here ends in an icon that exists.
@MainActor
enum HanlinComposerModelCapsule {
    enum Icon: Equatable {
        case symbol(String)
        case asset(String)
    }

    static func icon(for model: AllModels) -> Icon {
        guard model.identity == "model" else {
            // `AllModels.icon` defaults to an empty string, not to nil.
            let name = model.icon ?? ""
            return .symbol(UIImage(systemName: name) == nil ? "circle.dotted.circle" : name)
        }
        if HanlinCoreAIModelCatalogAdapter.isNative(model) { return .symbol("cpu") }
        return .asset(existingAsset(getCompanyIcon(for: model.company ?? "Unknown")))
    }

    static func existingAsset(_ name: String) -> String {
        // The same two places `Image(hanlinAsset:)` looks in: the SDK, then the host.
        let exists = UIImage(named: name, in: HanlinLocalization.bundle, compatibleWith: nil) != nil
            || UIImage(named: name) != nil
        return exists ? name : "defaultIcon"
    }

    static func placeholder(isLoading: Bool) -> String {
        isLoading
            ? String(localized: "加载模型...", bundle: HanlinLocalization.bundle)
            : String(localized: "选择模型", bundle: HanlinLocalization.bundle)
    }
}
