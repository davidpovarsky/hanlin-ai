import Foundation
import SwiftUI
import Testing
@testable import HanlinChatUI

@Suite("Shared original message preview geometry")
struct HanlinMessagePreviewMetricsTests {
    @Test func narrowAndShortHostViewportWinsOverPreferredSize() {
        let value = HanlinMessagePreviewMetrics.fitting(
            preferredWidth: 800, windowWidth: 320, windowHeight: 240)
        #expect(value?.width == 272)
        #expect(value?.height == 160)
    }

    @Test func detachedInvalidOrNonfiniteViewportDoesNotPresent() {
        #expect(HanlinMessagePreviewMetrics.fitting(
            preferredWidth: 400, windowWidth: .nan, windowHeight: 800) == nil)
        #expect(HanlinMessagePreviewMetrics.fitting(
            preferredWidth: 400, windowWidth: 48, windowHeight: 800) == nil)
        #expect(HanlinMessagePreviewMetrics.fitting(
            preferredWidth: 400, windowWidth: 800, windowHeight: 80) == nil)
        #expect(HanlinMessagePreviewMetrics.fitting(
            preferredWidth: .infinity, windowWidth: 1024, windowHeight: 1366)?.width == 480)
    }
}

#if canImport(UIKit)
@MainActor
@Suite("Shared original message action host authority")
struct HanlinMessageActionTests {
    @Test func unavailableHostServicesNeverCreateMenuEntries() {
        let empty = HanlinMessageActions()
        #expect(empty.userMenu.isEmpty)
        #expect(empty.assistantMenu().isEmpty)
        let readOnly = HanlinMessageActions(copy: {}, select: {})
        #expect(readOnly.userMenu.map(\.id) == ["copy", "select"])
        #expect(readOnly.assistantMenu().map(\.id) == ["copy", "select"])
    }

    @Test func menusRetainTheirCreatingHostCallbacks() {
        var firstCalls = 0
        var secondCalls = 0
        let first = HanlinMessageActions(copy: { firstCalls += 1 })
        let second = HanlinMessageActions(copy: { secondCalls += 1 })
        first.userMenu.first?.perform()
        #expect(firstCalls == 1)
        #expect(secondCalls == 0)
        second.assistantMenu().first?.perform()
        #expect(firstCalls == 1)
        #expect(secondCalls == 1)
    }

    @Test func currentHostStateControlsTranslationAndSourceBoundSaving() {
        let actions = HanlinMessageActions(translate: {}, savePersonal: {})
        let unavailable = actions.assistantMenu(state: .init(isTranslating: true, canSavePersonal: false))
        #expect(unavailable.map(\.isEnabled) == [false, false])
        let allDefaultActionsEnabled = actions.assistantMenu().allSatisfy(\.isEnabled)
        #expect(allDefaultActionsEnabled)
        #expect(unavailable.map(\.id) == ["translate", "save-personal"])
    }
}

@Suite("Sent message transition geometry")
struct HanlinSendGeometryTests {
    @Test func sendDurationClampsAndUsesMilliseconds() {
        #expect(HanlinSendGeometry.duration(milliseconds: 100) == 0.25)
        #expect(HanlinSendGeometry.duration(milliseconds: 650) == 0.65)
        #expect(HanlinSendGeometry.duration(milliseconds: 2000) == 2)
        #expect(HanlinSendGeometry.duration(milliseconds: 5000) == 2.5)
        #expect(HanlinSendGeometry.duration(milliseconds: .nan) == HanlinSendGeometry.duration)
    }

    @Test func physicalBubbleContourMatchesThroughoutFlight() {
        let bounds = CGRect(x: 0, y: 0, width: 120, height: 50)
        for rtl in [false, true] {
            let endpoint = HanlinMessageCorners.userMessage(rightToLeft: rtl)
            #expect(endpoint.layoutDirectionBehavior == .fixed)
            #expect(endpoint.bottomLeft == (rtl ? 20 : 5))
            #expect(endpoint.bottomRight == (rtl ? 5 : 20))
            #expect(endpoint.path(in: bounds).contains(CGPoint(x: 2, y: 48)) == !rtl)
            #expect(endpoint.path(in: bounds).contains(CGPoint(x: 118, y: 48)) == rtl)
            for i in 0...100 {
                let p = CGFloat(i) / 100
                let shape = HanlinMessageCorners.userMessage(rightToLeft: rtl, progress: p)
                #expect(shape.layoutDirectionBehavior == .fixed)
                #expect(rtl ? shape.bottomRight <= shape.bottomLeft : shape.bottomLeft <= shape.bottomRight)
                #expect(shape.topLeft == shape.topRight)
            }
        }
    }

    @Test func messageDirectionUsesFirstStrongNotAppLanguage() {
        #expect(HanlinMessageDirection.isRightToLeft("?! 123 שלום hello", fallback: false))
        #expect(!HanlinMessageDirection.isRightToLeft("🙂 hello שלום", fallback: true))
        #expect(HanlinMessageDirection.isRightToLeft("مرحبا", fallback: false))
        #expect(HanlinMessageDirection.isRightToLeft("123🙂", fallback: true))
        #expect(!HanlinMessageDirection.isRightToLeft("123🙂", fallback: false))
    }

    @Test func liquidPinchIsContinuousAndLandsOnExactOriginalContour() {
        let composer = CGRect(x: 20, y: 600, width: 720, height: 66)
        let source = CGRect(x: 570, y: 618, width: 130, height: 28)
        let destination = CGRect(x: 580, y: 120, width: 150, height: 48)
        for rtl in [true,false] {
            var previous = source.midY
            var sawBridge = false
            for i in 0...1000 {
                let p = CGFloat(i)/1000
                let g = HanlinLiquidSendGeometry(source: source, destination: destination,
                    composer: composer, rightToLeft: rtl, progress: p)
                #expect(g.bubble.midY <= previous+0.001)
                #expect(g.bubble.width.isFinite && g.bubble.height.isFinite)
                #expect(g.bubble.height > 0)
                if let bridge = g.bridge {
                    sawBridge = true
                    #expect(p < HanlinLiquidSendGeometry.separation)
                    #expect(bridge.boundingRect.maxY > composer.minY)
                    #expect(bridge.boundingRect.minY < g.bubble.maxY)
                    #expect(g.fillProgress == 0)
                }
                if i == 0 { #expect(g.bubble == source) }
                if i == 1000 {
                    #expect(g.bubble == destination)
                    #expect(g.bridge == nil && g.fillProgress == 1)
                    #expect(g.contour.bottomRight == (rtl ? 5 : 20))
                    #expect(g.contour.bottomLeft == (rtl ? 20 : 5))
                }
                previous = g.bubble.midY
            }
            #expect(sawBridge)
        }
    }

    @Test func liquidSourceTracksActualComposerAfterKeyboardGeometryChanges() {
        let previous = CGRect(x: 40, y: 600, width: 650, height: 60)
        let current = CGRect(x: 40, y: 670, width: 650, height: 60)
        let source = CGRect(x: 480, y: 618, width: 100, height: 24)
        #expect(HanlinLiquidSendGeometry.rebaseSource(source, from: previous, to: current) ==
            CGRect(x: 480, y: 688, width: 100, height: 24))
    }

    @Test func composerAndBudHaveOneExteriorContourBeforeSeparation() {
        let composer = CGRect(x: 20, y: 600, width: 720, height: 66)
        let source = CGRect(x: 570, y: 618, width: 130, height: 28)
        let destination = CGRect(x: 580, y: 120, width: 150, height: 48)
        for rtl in [true, false] {
            for i in 0..<420 {
                let p = CGFloat(i)/1000
                let g = HanlinLiquidSendGeometry(source: source, destination: destination,
                    composer: composer, rightToLeft: rtl, progress: p)
                let outline = g.materialOutline(composer: composer)
                var subpaths = 0
                outline.forEach { element in
                    if case .move = element { subpaths += 1 }
                }
                #expect(subpaths == 1, "one exterior at progress \(p)")
                #expect(outline.contains(CGPoint(x: composer.midX, y: composer.midY)))
                #expect(outline.contains(CGPoint(x: g.bubble.midX, y: g.bubble.midY)))
            }
            let detached = HanlinLiquidSendGeometry(source: source, destination: destination,
                composer: composer, rightToLeft: rtl, progress: 0.6).materialOutline(composer: composer)
            var components = 0
            detached.forEach { if case .move = $0 { components += 1 } }
            #expect(components == 2)
            let finished = HanlinLiquidSendGeometry(source: source, destination: destination,
                composer: composer, rightToLeft: rtl, progress: 1).materialOutline(composer: composer)
            #expect(finished.boundingRect == composer)
        }
    }

    @Test func arrivalUsesRealTargetCenterWithoutRelayout() {
        let predicted = CGRect(x: 680, y: 150, width: 70, height: 42)
        let live = CGRect(x: 664, y: 142, width: 70, height: 42)
        #expect(HanlinSendGeometry.arrivalFrame(predicted: predicted, actual: live, progress: 0.5) == predicted)
        #expect(HanlinSendGeometry.arrivalFrame(predicted: predicted, actual: live, progress: 1) == live)
        for i in 0...100 {
            let p = CGFloat(i)/100
            let corrected = HanlinSendGeometry.arrivalFrame(predicted: predicted, actual: live, progress: p)
            #expect(corrected.size == predicted.size)
            #expect(corrected.minX >= live.minX && corrected.minX <= predicted.minX)
        }
    }

    @Test func textLayoutFitsWithoutChangingItsMeasuredLineWidth() {
        let final = CGSize(width: 75, height: 42)
        #expect(HanlinSendGeometry.textScale(destination: final, current: final) == 1)
        #expect(HanlinSendGeometry.textScale(destination: final, current: CGSize(width: 60, height: 42)) == 0.8)
        #expect(HanlinSendGeometry.textScale(destination: final, current: CGSize(width: 75, height: 21)) == 0.5)
        for i in 0...100 {
            let p = CGFloat(i)/100
            let current = CGSize(width: 55+20*p, height: 28+14*p)
            let scale = HanlinSendGeometry.textScale(destination: final, current: current)
            #expect(final.width*scale <= current.width+0.001)
            #expect(final.height*scale <= current.height+0.001)
        }
    }

    @Test func eachCapabilityUsesPrimaryFlightAndExactEndpoint() {
        let primarySource = CGRect(x: 570, y: 618, width: 130, height: 28)
        let primaryDestination = CGRect(x: 580, y: 120, width: 150, height: 48)
        let source = CGRect(x: 590, y: 550, width: 130, height: 44)
        let destination = CGRect(x: 610, y: 81, width: 120, height: 32)
        let composer = CGRect(x: 20, y: 600, width: 720, height: 66)
        for i in 0...1000 {
            let p = CGFloat(i)/1000
            let g = HanlinLiquidSendGeometry(source: primarySource, destination: primaryDestination,
                composer: composer, rightToLeft: true, progress: p)
            let chip = HanlinSendGeometry.companionFrame(from: source, to: destination,
                primarySource: primarySource, primaryDestination: primaryDestination,
                primaryFrame: g.bubble, progress: p)
            #expect(chip.midY < g.bubble.midY)
            #expect(chip.width > 0 && chip.height > 0)
            if i == 0 { #expect(chip == source) }
            if i == 1000 { #expect(chip == destination) }
        }
    }

    @Test func preservesPreviousTailAndReservesReplySpace() {
        let viewport: CGFloat = 640
        let height: CGFloat = 70
        let anchor = HanlinSendGeometry.anchor(viewport: viewport, messageHeight: height)
        #expect(abs(anchor * (viewport - height) - 56) < 0.001)
        #expect(HanlinSendGeometry.anchor(viewport: 300, messageHeight: 400) == 0)
        #expect(HanlinSendGeometry.reserve(viewport: 640, userHeight: 70, replyHeight: 40, composer: 100) == 458)
        #expect(HanlinSendGeometry.reserve(viewport: 640, userHeight: 70, replyHeight: 550, composer: 100) == 100)
    }

    @Test func interpolatesAndClampsAllFourRectCoordinates() {
        let source = CGRect(x: 40, y: 600, width: 240, height: 28)
        let destination = CGRect(x: 180, y: 100, width: 120, height: 48)
        #expect(HanlinSendGeometry.frame(from: source, to: destination, progress: -1) == source)
        #expect(HanlinSendGeometry.frame(from: source, to: destination, progress: 0.5) ==
            CGRect(x: 110, y: 350, width: 180, height: 38))
        #expect(HanlinSendGeometry.frame(from: source, to: destination, progress: 2) == destination)
    }
}
#endif
