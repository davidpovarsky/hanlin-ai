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
        #expect(HanlinSendGeometry.duration(milliseconds: 5000) == 2)
        #expect(HanlinSendGeometry.duration(milliseconds: .nan) == HanlinSendGeometry.duration)
    }

    @Test func physicalBubbleContourMatchesThroughoutFlight() {
        let bounds = CGRect(x: 0, y: 0, width: 120, height: 50)
        for rtl in [false, true] {
            let endpoint = HanlinMessageCorners.userMessage(rightToLeft: rtl)
            #expect(endpoint.layoutDirectionBehavior == .fixed)
            #expect(endpoint.bottomLeft == (rtl ? 5 : 20))
            #expect(endpoint.bottomRight == (rtl ? 20 : 5))
            #expect(endpoint.path(in: bounds).contains(CGPoint(x: 2, y: 48)) == rtl)
            #expect(endpoint.path(in: bounds).contains(CGPoint(x: 118, y: 48)) == !rtl)
            for i in 0...100 {
                let p = CGFloat(i) / 100
                let shape = HanlinMessageCorners.userMessage(rightToLeft: rtl, progress: p)
                #expect(shape.layoutDirectionBehavior == .fixed)
                #expect(rtl ? shape.bottomLeft <= shape.bottomRight : shape.bottomRight <= shape.bottomLeft)
                #expect(shape.topLeft == shape.topRight)
            }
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
