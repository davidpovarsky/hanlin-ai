/// Presentation-only styling for the original native controls. This is not a
/// persisted PresentationProfile ID, renderer selection or capability grant.
public enum HanlinComponentStyle: String, CaseIterable, Sendable {
    case native
    case suiss

    /// The pinned upstream package supports UIKit. Other platforms keep their
    /// native controls; availability does not imply a model-visible mapping.
    public var isAvailable: Bool {
        switch self {
        case .native:
            return true
        case .suiss:
            #if canImport(EsuissUI) && canImport(UIKit)
            return true
            #else
            return false
            #endif
        }
    }
}

public enum HanlinComponentButtonVariant: String, CaseIterable, Sendable {
    case primary
    case secondary
    case tertiary
}

public enum HanlinComponentInputKind: String, CaseIterable, Sendable {
    case text
    case email
    case password
    case number
    case url
}
