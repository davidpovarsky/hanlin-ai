import Foundation
import Testing
#if canImport(AI_Hanlin)
@testable import AI_Hanlin
#elseif canImport(NodePackagePresentationComponent)
@testable import NodePackagePresentationComponent
#endif

struct NodePackagesPresentationTests {
    typealias Presentation = NodePackageOperationPresentation

    struct Input: Sendable {
        let name: String
        let version: String?
    }

    @Test(arguments: [
        Input(name: "alpha", version: nil),
        Input(name: "@scope/pkg", version: ""),
        Input(name: " two words ", version: "  next "),
        Input(name: "שלום", version: "גרסה"),
        Input(name: "e\u{301}", version: "\u{E9}"),
        Input(name: "\u{E9}", version: "e\u{301}"),
        Input(name: "", version: "")
    ])
    func actionRetainsExactCapturedInput(_ input: Input) throws {
        var name = input.name
        var version = input.version
        let request = Presentation.Request(action: .install, packageName: name, version: version)
        name = "later form edit"
        version = "later version"
        var state = Presentation()
        let actualBegin1 = state.begin(request)
        let ticket = try #require(actualBegin1)
        #expect(Data(ticket.request.packageName.utf8) == Data(input.name.utf8))
        let expectedVersion = input.version.flatMap { $0.isEmpty ? nil : $0 }
        #expect(ticket.request.version.map { Data($0.utf8) } == expectedVersion.map { Data($0.utf8) })
        #expect(name == "later form edit")
        #expect(version == "later version")
    }

    @Test(arguments: Presentation.Action.allCases)
    func cancellationKeepsTheActiveOperationUntilItActuallyEnds(_ action: Presentation.Action) throws {
        var state = Presentation()
        let actualBegin2 = state.begin(.init(action: action, packageName: "first"))
        let ticket = try #require(actualBegin2)
        let requested = state.requestCancellation()
        #expect(requested == ticket)
        #expect(state.isBusy)
        #expect(state.cancellationRequested)
        #expect(state.isCurrent(ticket))
        let replacement = state.begin(.init(action: .install, packageName: "replacement"))
        #expect(replacement == nil)
        let actualRequestCancellation3 = state.requestCancellation()
        #expect(actualRequestCancellation3 == nil)
        #expect(state.active == ticket)
        let actualFinish4 = state.finish(ticket)
        #expect(actualFinish4)
        #expect(!state.isBusy)
        #expect(!state.cancellationRequested)
        let actualBegin5 = state.begin(.init(action: .preview, packageName: "next"))
        #expect(actualBegin5 != nil)
    }

    @Test
    func returnedSuccessAfterCancellationStillBelongsToItsRequest() throws {
        var state = Presentation()
        let actualBegin6 = state.begin(.init(action: .install, packageName: "committed"))
        let ticket = try #require(actualBegin6)
        _ = state.requestCancellation()
        // Cancellation requested alone is not a returned error or proof of rollback.
        let mayPublishReturnedResult = state.isCurrent(ticket)
        #expect(mayPublishReturnedResult)
        let actualFinish7 = state.finish(ticket)
        #expect(actualFinish7)
        let actualRequestCancellation8 = state.requestCancellation()
        #expect(actualRequestCancellation8 == nil)
    }

    @Test(arguments: Presentation.Action.allCases)
    func oldCompletionCannotRetireTheNextOperation(_ action: Presentation.Action) throws {
        var state = Presentation()
        let actualBegin9 = state.begin(.init(action: action, packageName: "same"))
        let old = try #require(actualBegin9)
        let actualFinish10 = state.finish(old)
        #expect(actualFinish10)
        let actualBegin11 = state.begin(.init(action: action, packageName: "same"))
        let current = try #require(actualBegin11)
        let oldIsCurrent = state.isCurrent(old)
        #expect(!oldIsCurrent)
        let actualFinish12 = state.finish(old)
        #expect(!actualFinish12)
        #expect(state.active == current)
        #expect(state.isBusy)
    }

    @Test
    func unreadAndLoadingInventoryAreNeverSuccessfulEmptyReads() throws {
        var state = Presentation()
        #expect(!state.hasCurrentInventory)
        #expect(!state.hasInventorySnapshot)
        let actualBeginRefresh13 = state.beginRefresh()
        let read = try #require(actualBeginRefresh13)
        #expect(state.isRefreshing)
        #expect(!state.hasCurrentInventory)
        let actualFinishRefresh14 = state.finishRefresh(read, succeeded: true)
        #expect(actualFinishRefresh14)
        #expect(state.hasCurrentInventory)
        #expect(state.hasInventorySnapshot)
        #expect(!state.isRefreshing)
    }

    @Test(arguments: [false, true])
    func failedRefreshNeverQualifiesEmptyAndRetainsPriorSnapshotKnowledge(_ hasPriorSnapshot: Bool) throws {
        var state = Presentation()
        if hasPriorSnapshot {
            let actualBeginRefresh15 = state.beginRefresh()
            let previous = try #require(actualBeginRefresh15)
            let actualFinishRefresh16 = state.finishRefresh(previous, succeeded: true)
            #expect(actualFinishRefresh16)
        }
        let actualBeginRefresh17 = state.beginRefresh()
        let read = try #require(actualBeginRefresh17)
        let actualFinishRefresh18 = state.finishRefresh(read, succeeded: false)
        #expect(actualFinishRefresh18)
        #expect(state.inventoryState == .failed)
        #expect(!state.hasCurrentInventory)
        #expect(state.hasInventorySnapshot == hasPriorSnapshot)
        let actualBeginRefresh19 = state.beginRefresh()
        let retry = try #require(actualBeginRefresh19)
        let actualFinishRefresh20 = state.finishRefresh(retry, succeeded: true)
        #expect(actualFinishRefresh20)
        #expect(state.hasCurrentInventory)
    }

    @Test(arguments: [false, true])
    func onlyTheLatestPassiveReadCanPublish(_ obsoleteSucceeded: Bool) throws {
        var state = Presentation()
        let actualBeginRefresh21 = state.beginRefresh()
        let obsolete = try #require(actualBeginRefresh21)
        let actualBeginRefresh22 = state.beginRefresh()
        let latest = try #require(actualBeginRefresh22)
        let actualFinishRefresh23 = state.finishRefresh(obsolete, succeeded: obsoleteSucceeded)
        #expect(!actualFinishRefresh23)
        #expect(state.isRefreshing)
        #expect(!state.hasCurrentInventory)
        let actualFinishRefresh24 = state.finishRefresh(latest, succeeded: true)
        #expect(actualFinishRefresh24)
        let actualFinishRefresh25 = state.finishRefresh(obsolete, succeeded: false)
        #expect(!actualFinishRefresh25)
        #expect(state.hasCurrentInventory)
    }

    @Test(arguments: Presentation.Action.allCases)
    func startingAnActionInvalidatesAnEarlierPassiveRead(_ action: Presentation.Action) throws {
        var state = Presentation()
        let actualBeginRefresh26 = state.beginRefresh()
        let read = try #require(actualBeginRefresh26)
        let actualBegin27 = state.begin(.init(action: action, packageName: "active"))
        let ticket = try #require(actualBegin27)
        let actualFinishRefresh28 = state.finishRefresh(read, succeeded: true)
        #expect(!actualFinishRefresh28)
        #expect(!state.hasCurrentInventory)
        #expect(state.isCurrent(ticket))
        let actualBeginRefresh29 = state.beginRefresh()
        #expect(actualBeginRefresh29 == nil)
    }

    struct InventoryExpectation: Sendable {
        let action: Presentation.Action
        let preservesCurrent: Bool
    }

    @Test(arguments: [
        InventoryExpectation(action: .preview, preservesCurrent: true),
        InventoryExpectation(action: .probe, preservesCurrent: true),
        InventoryExpectation(action: .install, preservesCurrent: false),
        InventoryExpectation(action: .uninstall, preservesCurrent: false)
    ])
    func onlyMutationsInvalidateACompletedInventorySnapshot(_ expected: InventoryExpectation) throws {
        var state = Presentation()
        let actualBeginRefresh30 = state.beginRefresh()
        let read = try #require(actualBeginRefresh30)
        let actualFinishRefresh31 = state.finishRefresh(read, succeeded: true)
        #expect(actualFinishRefresh31)
        let actualBegin32 = state.begin(.init(action: expected.action, packageName: "package"))
        let ticket = try #require(actualBegin32)
        #expect(state.hasCurrentInventory == expected.preservesCurrent)
        #expect(state.hasInventorySnapshot)
        let actualFinish33 = state.finish(ticket)
        #expect(actualFinish33)
        #expect(state.hasCurrentInventory == expected.preservesCurrent)
    }

    @Test
    func passiveRefreshCannotDisplaceAnOwnedActionRead() throws {
        var state = Presentation()
        let actualBegin34 = state.begin(.init(action: .install, packageName: "package"))
        let ticket = try #require(actualBegin34)
        let actualBeginRefresh35 = state.beginRefresh(for: ticket)
        let read = try #require(actualBeginRefresh35)
        let actualBeginRefresh36 = state.beginRefresh()
        #expect(actualBeginRefresh36 == nil)
        #expect(state.isCurrent(read))
        let actualFinishRefresh37 = state.finishRefresh(read, succeeded: false)
        #expect(actualFinishRefresh37)
        #expect(state.isCurrent(ticket))
        #expect(state.isBusy)
        #expect(state.inventoryState == .failed)
    }

    @Test
    func successfulOwnedReadDoesNotEndPendingCancellation() throws {
        var state = Presentation()
        let actualBegin38 = state.begin(.init(action: .uninstall, packageName: "package"))
        let ticket = try #require(actualBegin38)
        _ = state.requestCancellation()
        let actualBeginRefresh39 = state.beginRefresh(for: ticket)
        let read = try #require(actualBeginRefresh39)
        let actualFinishRefresh40 = state.finishRefresh(read, succeeded: true)
        #expect(actualFinishRefresh40)
        #expect(state.hasCurrentInventory)
        #expect(state.isBusy)
        #expect(state.cancellationRequested)
        let actualFinish41 = state.finish(ticket)
        #expect(actualFinish41)
        #expect(state.hasCurrentInventory)
        #expect(!state.isBusy)
    }

    @Test
    func finishedActionCannotPublishAnUnfinishedInventoryRead() throws {
        var state = Presentation()
        let actualBegin42 = state.begin(.init(action: .install, packageName: "old"))
        let old = try #require(actualBegin42)
        let actualBeginRefresh43 = state.beginRefresh(for: old)
        let oldRead = try #require(actualBeginRefresh43)
        let actualFinish44 = state.finish(old)
        #expect(actualFinish44)
        let actualBegin45 = state.begin(.init(action: .install, packageName: "new"))
        let current = try #require(actualBegin45)
        let actualBeginRefresh46 = state.beginRefresh(for: current)
        let currentRead = try #require(actualBeginRefresh46)
        let actualFinishRefresh47 = state.finishRefresh(oldRead, succeeded: true)
        #expect(!actualFinishRefresh47)
        let actualBeginRefresh48 = state.beginRefresh(for: old)
        #expect(actualBeginRefresh48 == nil)
        #expect(state.isCurrent(currentRead))
        let actualFinishRefresh49 = state.finishRefresh(currentRead, succeeded: true)
        #expect(actualFinishRefresh49)
        #expect(state.isCurrent(current))
    }
}
