import Foundation
import HanlinLocalization

enum HanlinComposerCapabilityError: LocalizedError {
    case unavailable(String), invalid(String), toolsUnsupported

    var errorDescription: String? {
        switch self {
        case .unavailable(let title): String(localized:
            "The attached capability ‘\(title)’ is unavailable or changed. Select it again.",
            table: "ComposerCapabilityErrors", bundle: HanlinLocalization.bundle)
        case .invalid(let reason): reason
        case .toolsUnsupported: String(localized:
            "Choose a model that supports tools to send these capability attachments.",
            table: "ComposerCapabilityErrors", bundle: HanlinLocalization.bundle)
        }
    }
}
