import Foundation
import HanlinExternalBridge
import HanlinPlatformContracts
import SwiftUI
import Testing
@testable import HanlinExternalBridgeUI

private let referenceDate = Date(timeIntervalSince1970: 1_800_000_000)

private func snapshot(
    _ phase: HanlinBridgeConnectionPhase,
    expiry: Date? = referenceDate.addingTimeInterval(30)
) -> HanlinBridgeConnectionSnapshot {
    HanlinBridgeConnectionSnapshot(
        phase: phase,
        leaseExpiresAt: expiry,
        appDisplayName: "Notebook",
        deviceDisplayName: "iPad"
    )
}

@Test
func inactivePhasesNeverShowAnActiveStripEvenWithFutureLease() {
    for phase in [HanlinBridgeConnectionPhase.disabled, .disconnected, .connecting, .reconnecting, .failed] {
        let presentation = BridgePresentation(snapshot: snapshot(phase), now: referenceDate)
        #expect(!presentation.showsStrip)
        #expect(!presentation.mayRequestPermissions)
        #expect(!presentation.animates(reduceMotion: false))
    }
}

@Test
func leaseExpiryHidesConnectedAndBusyWithoutAnotherSnapshot() {
    for phase in [HanlinBridgeConnectionPhase.connected, .busy] {
        let value = snapshot(phase)
        #expect(BridgePresentation(snapshot: value, now: referenceDate).showsStrip)
        let expired = BridgePresentation(snapshot: value, now: referenceDate.addingTimeInterval(30))
        #expect(!expired.showsStrip)
        #expect(expired.status == .expired)
        #expect(expired.prefersRetry)
        #expect(!expired.mayRequestPermissions)
        #expect(!expired.animates(reduceMotion: false))
    }
}

@Test
func missingLeaseDoesNotClaimConnection() {
    let value = BridgePresentation(snapshot: snapshot(.connected, expiry: nil), now: referenceDate)
    #expect(value.status == .disconnected)
    #expect(!value.showsStrip)
    #expect(value.mayConnect)
}

@Test
func reducedMotionAndIdleConnectionHaveNoMotion() {
    let busy = BridgePresentation(snapshot: snapshot(.busy), now: referenceDate)
    #expect(busy.animates(reduceMotion: false))
    #expect(!busy.animates(reduceMotion: true))
    let connected = BridgePresentation(snapshot: snapshot(.connected), now: referenceDate)
    #expect(connected.showsStrip)
    #expect(!connected.animates(reduceMotion: false))
}

@Test
func connectingAndReconnectingOfferCancellationWithoutClaimingConnection() {
    for phase in [HanlinBridgeConnectionPhase.connecting, .reconnecting] {
        let value = BridgePresentation(snapshot: snapshot(phase), now: referenceDate)
        #expect(value.mayDisconnect)
        #expect(!value.mayConnect)
        #expect(!value.showsStrip)
    }
}

@Test
func unknownErrorsAndAuditMessagesAreNeverPresentedVerbatim() {
    #expect(BridgePresentation.errorCopy(for: nil) == nil)
    #expect(BridgePresentation.errorCopy(for: "transportFailure") == .connectionUnavailable)
    #expect(BridgePresentation.errorCopy(for: "unresolvedWrite") == .writeNeedsReview)
    #expect(BridgePresentation.errorCopy(for: "Bearer private-token private document") == .actionFailed)
    #expect(BridgePresentation.auditCopy(for: "private contents") == .recorded)
    #expect(BridgePresentation.auditCopy(for: "unresolvedWrite") == .needsReview)
}

@Test
func leaseScheduleIncludesExactExpiryWithoutContinualPolling() {
    let future = referenceDate.addingTimeInterval(0.25)
    let schedule = BridgeLeaseSchedule(expiry: future)
    #expect(schedule.entries(from: referenceDate, mode: .normal) == [referenceDate, future])
    #expect(schedule.entries(from: future, mode: .normal) == [future])
    #expect(BridgeLeaseSchedule(expiry: nil).entries(from: referenceDate, mode: .lowFrequency) == [referenceDate])
}

@Test
func everyUserFacingKeyHasEnglishAndHebrewTranslations() {
    for key in BridgeCopy.allCases {
        let english = key.text(in: Locale(identifier: "en"))
        let hebrew = key.text(in: Locale(identifier: "he-IL"))
        #expect(!english.isEmpty && english != key.key)
        #expect(!hebrew.isEmpty && hebrew != key.key)
        #expect(hebrew != english)
    }
    #expect(BridgeCopy.settings.text(in: Locale(identifier: "fr")) == BridgeCopy.settings.text(in: Locale(identifier: "en")))
}

@Test @MainActor
func permissionActionsRequestOriginalHostWithExactDesiredValue() async throws {
    var selectionRequests: [Bool] = []
    var writeRequests: [Bool] = []
    let actions = HanlinBridgeSettingsActions(
        requestSelectionAccess: { selectionRequests.append($0) },
        requestWriteAccess: { writeRequests.append($0) }
    )
    try await actions.perform(.selection(true))
    try await actions.perform(.writes(false))
    #expect(selectionRequests == [true])
    #expect(writeRequests == [false])
}

@Test @MainActor
func unavailableActionDoesNotInvokeAnotherAuthorityCallback() async {
    var invoked = false
    let actions = HanlinBridgeSettingsActions(connect: { invoked = true })
    #expect(!actions.supports(.revoke))
    do {
        try await actions.perform(.revoke)
        Issue.record("Unavailable action unexpectedly succeeded")
    } catch {
        #expect(error is BridgeUIActionError)
    }
    #expect(!invoked)
}

@Test
func disconnectAndRevocationCanInterruptPendingWork() {
    #expect(BridgeSettingsRequest.disconnect.canBegin(while: .connect))
    #expect(BridgeSettingsRequest.revoke.canBegin(while: .selection(true)))
    #expect(!BridgeSettingsRequest.revoke.canBegin(while: .revoke))
    #expect(!BridgeSettingsRequest.writes(true).canBegin(while: .connect))
    #expect(!BridgeSettingsRequest.selection(false).requiresLiveConnection)
    #expect(!BridgeSettingsRequest.writes(false).requiresLiveConnection)
    #expect(BridgeSettingsRequest.writes(true).requiresLiveConnection)
}

@Test
func bridgeAppearanceWithoutColorsKeepsTheOriginalLook() {
    let appearance = HanlinBridgeAppearance().inheriting(.original)
    #expect(appearance.tint == .accentColor)
    #expect(appearance.colors == .original)
}

@Test
func bridgeAppearanceTakesTheHostsColorsButKeepsAnExplicitTint() {
    let host = HanlinHostColors(background: .brown, surface: .orange, accent: .purple)
    let inherited = HanlinBridgeAppearance().inheriting(host)
    #expect(inherited.tint == .purple)
    #expect(inherited.secondaryTint == .purple.opacity(0.35))
    #expect(inherited.colors == host)
    let explicit = HanlinBridgeAppearance(tint: .green, colors: .init(surface: .white)).inheriting(host)
    #expect(explicit.tint == .green)
    #expect(explicit.colors.surface == .white && explicit.colors.background == .brown)
}
