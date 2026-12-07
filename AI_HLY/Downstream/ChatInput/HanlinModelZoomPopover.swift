import SwiftUI
import SwiftData
import HanlinChatUI

// The app keeps its real catalog and navigation coordinator. Both the app
// and offline lab mount the single public SDK native sourceItem presenter.
extension HanlinComposerPopupCoordinator: HanlinModelPopoverPresentation {}

@MainActor
struct HanlinModelZoomPopover<Source: View, Content: View>: View {
    let presentation: HanlinComposerPopupCoordinator
    let presentationID: Int
    let contentSize: CGSize
    let onResizeCompleted: @MainActor (Int, CGSize) -> Void
    let onPresentationChange: (@MainActor (UUID, Bool) -> Void)?
    let source: Source
    let content: Content
    #if !HANLIN_UI_LAB
    @Environment(\.modelContext) private var modelContext
    #endif

    init(presentation: HanlinComposerPopupCoordinator, presentationID: Int, contentSize: CGSize,
         onResizeCompleted: @escaping @MainActor (Int, CGSize) -> Void,
         onPresentationChange: (@MainActor (UUID, Bool) -> Void)? = nil,
         @ViewBuilder source: () -> Source, @ViewBuilder content: () -> Content) {
        self.presentation = presentation
        self.presentationID = presentationID
        self.contentSize = contentSize
        self.onResizeCompleted = onResizeCompleted
        self.onPresentationChange = onPresentationChange
        self.source = source()
        self.content = content()
    }

    var body: some View {
        HanlinNativeModelPopover(presentation: presentation, presentationID: presentationID,
            contentSize: contentSize, onResizeCompleted: onResizeCompleted,
            onPresentationChange: onPresentationChange) {
                source
                    #if !HANLIN_UI_LAB
                    .modelContext(modelContext)
                    #endif
            } content: {
                content
                    #if !HANLIN_UI_LAB
                    .modelContext(modelContext)
                    #endif
            }
    }
}
