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

/// Media acquisition is independent of live input and its original commit ACK.
/// Restricted hosts use only original bundled web resources and explicitly
/// supplied native images. Model strings never become native file/network loads.
public enum OpenUIMediaPolicy: Sendable, Hashable {
    case inherited
    case bundledOnly
}

/// A host may bundle its own versioned upstream library extension and supply
/// native mappings. These assets are trusted application code, never model output.
/// Local previews support only bundled SwiftUI mappings and an ephemeral original
/// state store. Custom assets/mappings and React are unavailable in local preview.
@MainActor public struct OpenUIRendererConfiguration {
    public let resourceDirectory: URL?
    public let policy: OpenUIRendererPolicy
    public let mediaPolicy: OpenUIMediaPolicy
    /// Already-resolved trusted host images, keyed by an exact symbolic identifier.
    /// A supplied model URL is only a lookup key; no resolver callback is invoked.
    public let bundledImages: [String: Image]
    /// Optional article-style presentation, rather than a dashboard.
    /// Local images are resolved by trusted host code, never by a model URL.
    public let editorialStyle: Bool
    public let bundledPreviewImage: ((String) -> Image?)?
    /// Receives only canonical continue_conversation. Validate its identity and
    /// update a local preview draft only. A missing callback disables the action.
    public let onPreviewAction: (@MainActor (PresentationAction) async throws -> Void)?
    public let nativeComponent: ((OpenUINativeElement, OpenUINativeActions) -> AnyView?)?
    public init(resourceDirectory: URL? = OpenUICatalogs.resourceDirectory,
                policy: OpenUIRendererPolicy = .live,
                onPreviewAction: (@MainActor (PresentationAction) async throws -> Void)? = nil,
                nativeComponent: ((OpenUINativeElement, OpenUINativeActions) -> AnyView?)? = nil,
                editorialStyle: Bool = false,
                bundledPreviewImage: ((String) -> Image?)? = nil,
                mediaPolicy: OpenUIMediaPolicy = .inherited,
                bundledImages: [String: Image] = [:]) {
        self.resourceDirectory = resourceDirectory
        self.policy = policy
        self.mediaPolicy = mediaPolicy
        self.bundledImages = bundledImages
        self.editorialStyle = editorialStyle
        self.bundledPreviewImage = bundledPreviewImage
        self.onPreviewAction = onPreviewAction
        self.nativeComponent = nativeComponent
    }
    public static var bundled: Self { .init(resourceDirectory: OpenUICatalogs.resourceDirectory) }

    var documentPageName: String {
        mediaPolicy == .bundledOnly ? "index-bundled-media.html" : "index.html"
    }

    var allowsPreviewAction: Bool { policy == .localPreview && onPreviewAction != nil }

    func supports(_ target: OpenUIRenderTarget) -> Bool {
        if mediaPolicy == .bundledOnly || policy == .localPreview {
            guard nativeComponent == nil,
                  let resourceDirectory, let bundled = OpenUICatalogs.resourceDirectory,
                  resourceDirectory.standardizedFileURL == bundled.standardizedFileURL else { return false }
        }
        return policy != .localPreview || target == .swiftui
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
    private let read: (PresentationValue?) -> PresentationValue?
    private let write: (PresentationValue) -> Void
    private let trigger: () -> Void
    init(read: @escaping (PresentationValue?) -> PresentationValue? = { $0 },
         write: @escaping (PresentationValue) -> Void, trigger: @escaping () -> Void) {
        self.read = read; self.write = write; self.trigger = trigger
    }
    /// Reads the original owner's synchronous pending value. Existing callers
    /// without a reader retain their supplied snapshot fallback; this action
    /// facade does not keep a second field-value store.
    public func value(fallback: PresentationValue? = nil) -> PresentationValue? { read(fallback) }
    public func setValue(_ value: PresentationValue) { write(value) }
    public func performAction() { trigger() }
}
#endif
