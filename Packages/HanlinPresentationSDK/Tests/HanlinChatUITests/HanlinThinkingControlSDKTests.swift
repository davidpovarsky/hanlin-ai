#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import Testing
import HanlinChatUI

@MainActor @Suite("Public SDK thinking/model controls")
struct HanlinThinkingControlSDKTests {
    @Test func hostAccentIsScopedAndExplicitOverrideWins() {
        let fallback = Color.blue
        let original = HanlinChatAppearance.original
        #expect(original.resolvedComposerControlAccent(fallback:fallback) == fallback)
        #expect(original.resolvedComposerControlAccent(hostAccent:.orange,fallback:fallback) == .orange)
        let green = HanlinChatAppearance(composerAccent:.green)
        let purple = HanlinChatAppearance(composerAccent:.purple)
        #expect(green.resolvedComposerControlAccent(hostAccent:.orange) == .green)
        #expect(purple.resolvedComposerControlAccent(hostAccent:.green) == .purple)
        #expect(green.resolvedComposerControlAccent(explicit:.red) == .red)
        let highlighted = HanlinChatAppearance(composerAccent:.green,composerHighlight:.orange)
        #expect(highlighted.resolvedComposerControlAccent() == .orange)
        #expect(original.resolvedComposerControlAccent(fallback:fallback) == fallback)
    }

    @Test func independentOverlayOwnsOnlyTransientPresentation() {
        let first = HanlinThinkingOverlayController()
        let second = HanlinThinkingOverlayController()
        let viewport = CGRect(x:0,y:0,width:700,height:900)
        let source = CGRect(x:580,y:820,width:44,height:44)
        first.present(reduceMotion:true,reduceTransparency:true)
        #expect(!first.isPresented)
        first.updateViewport(viewport)
        first.updateSource(source)
        first.present(reduceMotion:true,reduceTransparency:true)
        #expect(first.isPresented && !first.hasBackdrop)
        #expect(!second.isPresented)
        first.updateSource(source.offsetBy(dx:1,dy:0),reduceMotion:true)
        #expect(first.isPresented)
        first.updateSource(source.offsetBy(dx:8,dy:0),reduceMotion:true)
        #expect(!first.isPresented && !first.hasBackdrop)
        first.present(reduceMotion:true,reduceTransparency:true)
        first.updateViewport(CGRect(x:0,y:0,width:400,height:800),reduceMotion:true)
        #expect(!first.isPresented && !first.hasBackdrop)
    }

    @Test func standaloneNativeModelPresentationRejectsStaleDismissals() {
        let model = HanlinNativeModelPopoverState()
        let other = HanlinNativeModelPopoverState()
        model.present()
        let first = model.modelPresentationGeneration
        model.dismiss()
        model.present()
        let second = model.modelPresentationGeneration
        #expect(second != first)
        model.modelDidDismiss(presentationID:first)
        #expect(model.isModelPresented && !other.isModelPresented)
        model.modelDidDismiss(presentationID:second)
        #expect(!model.isModelPresented)
        #expect(HanlinNativeModelPopoverGeometry.size(in:.init(width:700,height:900)) == .init(width:286,height:324))
        #expect(HanlinNativeModelPopoverGeometry.size(in:.init(width:230,height:280)) == .init(width:210,height:252))
    }
}
#endif
