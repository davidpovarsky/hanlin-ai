#if canImport(SwiftUI) && (canImport(UIKit) || canImport(AppKit))
import SwiftUI
import HanlinLocalization
import HanlinPresentationKit

/// The bundled native renderer can present local, ephemeral previews without
/// acquiring data or entering the host's production action callback.
public enum OpenUIRendererPolicy: Sendable, Equatable {
    case live
    case localPreview

    var bridgeValue: String { self == .live ? "live" : "localPreview" }
}

/// A host may bundle its own versioned upstream library extension and supply
/// native mappings. These assets are trusted application code, never model output.
/// Local previews support only bundled SwiftUI mappings and an ephemeral original
/// state store. Custom assets/mappings and React are unavailable in local preview.
@MainActor public struct OpenUIRendererConfiguration {
    public let resourceDirectory: URL?
    public let policy: OpenUIRendererPolicy
    /// Receives only canonical continue_conversation. Validate its identity and
    /// update a local preview draft only. A missing callback disables the action.
    public let onPreviewAction: (@MainActor (PresentationAction) async throws -> Void)?
    public let nativeComponent: ((OpenUINativeElement, OpenUINativeActions) -> AnyView?)?
    public init(resourceDirectory: URL? = OpenUICatalogs.resourceDirectory,
                policy: OpenUIRendererPolicy = .live,
                onPreviewAction: (@MainActor (PresentationAction) async throws -> Void)? = nil,
                nativeComponent: ((OpenUINativeElement, OpenUINativeActions) -> AnyView?)? = nil) {
        self.resourceDirectory = resourceDirectory
        self.policy = policy
        self.onPreviewAction = onPreviewAction
        self.nativeComponent = nativeComponent
    }
    public static var bundled: Self { .init(resourceDirectory: OpenUICatalogs.resourceDirectory) }

    var allowsPreviewAction: Bool { policy == .localPreview && onPreviewAction != nil }

    func supports(_ target: OpenUIRenderTarget) -> Bool {
        guard policy == .localPreview else { return true }
        guard target == .swiftui, nativeComponent == nil,
              let resourceDirectory, let bundled = OpenUICatalogs.resourceDirectory else { return false }
        return resourceDirectory.standardizedFileURL == bundled.standardizedFileURL
    }

    func validatePreviewAction(_ action: PresentationAction) throws {
        guard allowsPreviewAction, action.name == "action",
              action.parameters["event"]?.object?["type"]?.string == "continue_conversation" else {
            throw OpenUILocalPreviewError.unavailable
        }
    }
}

enum OpenUILocalPreviewError: LocalizedError {
    case unavailable
    var errorDescription: String? {
        String(localized: "Preview unavailable", table: "AgentPresentation", bundle: HanlinLocalization.bundle)
    }
}

public struct OpenUINativeElement: Sendable {
    public let id: String
    public let typeName: String
    public let properties: [String: PresentationValue]
    public let isEnabled: Bool
}

@MainActor public struct OpenUINativeActions {
    private let write: (PresentationValue) -> Void
    private let trigger: () -> Void
    init(write: @escaping (PresentationValue) -> Void, trigger: @escaping () -> Void) {
        self.write = write; self.trigger = trigger
    }
    public func setValue(_ value: PresentationValue) { write(value) }
    public func performAction() { trigger() }
}
#endif
