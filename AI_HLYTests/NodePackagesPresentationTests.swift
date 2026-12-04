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
        let ticket = try #require(state.begin(request))
        #expect(Data(ticket.request.packageName.utf8) == Data(input.name.utf8))
        let expectedVersion = input.version.flatMap { $0.isEmpty ? nil : $0 }
        #expect(ticket.request.version.map { Data($0.utf8) } == expectedVersion.map { Data($0.utf8) })
        #expect(name == "later form edit")
        #expect(version == "later version")
    }

    @Test(arguments: Presentation.Action.allCases)
    func cancellationKeepsTheActiveOperationUntilItActuallyEnds(_ action: Presentation.Action) throws {
        var state = Presentation()
        let ticket = try #require(state.begin(.init(action: action, packageName: "first")))
        let requested = state.requestCancellation()
        #expect(requested == ticket)
        #expect(state.isBusy)
        #expect(state.cancellationRequested)
        #expect(state.isCurrent(ticket))
        let replacement = state.begin(.init(action: .install, packageName: "replacement"))
        #expect(replacement == nil)
        #expect(state.requestCancellation() == nil)
        #expect(state.active == ticket)
        #expect(state.finish(ticket))
        #expect(!state.isBusy)
        #expect(!state.cancellationRequested)
        #expect(state.begin(.init(action: .preview, packageName: "next")) != nil)
    }

    @Test
    func returnedSuccessAfterCancellationStillBelongsToItsRequest() throws {
        var state = Presentation()
        let ticket = try #require(state.begin(.init(action: .install, packageName: "committed")))
        _ = state.requestCancellation()
        // Cancellation requested alone is not a returned error or proof of rollback.
        let mayPublishReturnedResult = state.isCurrent(ticket)
        #expect(mayPublishReturnedResult)
        #expect(state.finish(ticket))
        #expect(state.requestCancellation() == nil)
    }

    @Test(arguments: Presentation.Action.allCases)
    func oldCompletionCannotRetireTheNextOperation(_ action: Presentation.Action) throws {
        var state = Presentation()
        let old = try #require(state.begin(.init(action: action, packageName: "same")))
        #expect(state.finish(old))
        let current = try #require(state.begin(.init(action: action, packageName: "same")))
        let oldIsCurrent = state.isCurrent(old)
        #expect(!oldIsCurrent)
        #expect(!state.finish(old))
        #expect(state.active == current)
        #expect(state.isBusy)
    }

    @Test
    func unreadAndLoadingInventoryAreNeverSuccessfulEmptyReads() throws {
        var state = Presentation()
        #expect(!state.hasCurrentInventory)
        #expect(!state.hasInventorySnapshot)
        let read = try #require(state.beginRefresh())
        #expect(state.isRefreshing)
        #expect(!state.hasCurrentInventory)
        #expect(state.finishRefresh(read, succeeded: true))
        #expect(state.hasCurrentInventory)
        #expect(state.hasInventorySnapshot)
        #expect(!state.isRefreshing)
    }

    @Test(arguments: [false, true])
    func failedRefreshNeverQualifiesEmptyAndRetainsPriorSnapshotKnowledge(_ hasPriorSnapshot: Bool) throws {
        var state = Presentation()
        if hasPriorSnapshot {
            let previous = try #require(state.beginRefresh())
            #expect(state.finishRefresh(previous, succeeded: true))
        }
        let read = try #require(state.beginRefresh())
        #expect(state.finishRefresh(read, succeeded: false))
        #expect(state.inventoryState == .failed)
        #expect(!state.hasCurrentInventory)
        #expect(state.hasInventorySnapshot == hasPriorSnapshot)
        let retry = try #require(state.beginRefresh())
        #expect(state.finishRefresh(retry, succeeded: true))
        #expect(state.hasCurrentInventory)
    }

    @Test(arguments: [false, true])
    func onlyTheLatestPassiveReadCanPublish(_ obsoleteSucceeded: Bool) throws {
        var state = Presentation()
        let obsolete = try #require(state.beginRefresh())
        let latest = try #require(state.beginRefresh())
        #expect(!state.finishRefresh(obsolete, succeeded: obsoleteSucceeded))
        #expect(state.isRefreshing)
        #expect(!state.hasCurrentInventory)
        #expect(state.finishRefresh(latest, succeeded: true))
        #expect(!state.finishRefresh(obsolete, succeeded: false))
        #expect(state.hasCurrentInventory)
    }

    @Test(arguments: Presentation.Action.allCases)
    func startingAnActionInvalidatesAnEarlierPassiveRead(_ action: Presentation.Action) throws {
        var state = Presentation()
        let read = try #require(state.beginRefresh())
        let ticket = try #require(state.begin(.init(action: action, packageName: "active")))
        #expect(!state.finishRefresh(read, succeeded: true))
        #expect(!state.hasCurrentInventory)
        #expect(state.isCurrent(ticket))
        #expect(state.beginRefresh() == nil)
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
        let read = try #require(state.beginRefresh())
        #expect(state.finishRefresh(read, succeeded: true))
        let ticket = try #require(state.begin(.init(action: expected.action, packageName: "package")))
        #expect(state.hasCurrentInventory == expected.preservesCurrent)
        #expect(state.hasInventorySnapshot)
        #expect(state.finish(ticket))
        #expect(state.hasCurrentInventory == expected.preservesCurrent)
    }

    @Test
    func passiveRefreshCannotDisplaceAnOwnedActionRead() throws {
        var state = Presentation()
        let ticket = try #require(state.begin(.init(action: .install, packageName: "package")))
        let read = try #require(state.beginRefresh(for: ticket))
        #expect(state.beginRefresh() == nil)
        #expect(state.isCurrent(read))
        #expect(state.finishRefresh(read, succeeded: false))
        #expect(state.isCurrent(ticket))
        #expect(state.isBusy)
        #expect(state.inventoryState == .failed)
    }

    @Test
    func successfulOwnedReadDoesNotEndPendingCancellation() throws {
        var state = Presentation()
        let ticket = try #require(state.begin(.init(action: .uninstall, packageName: "package")))
        _ = state.requestCancellation()
        let read = try #require(state.beginRefresh(for: ticket))
        #expect(state.finishRefresh(read, succeeded: true))
        #expect(state.hasCurrentInventory)
        #expect(state.isBusy)
        #expect(state.cancellationRequested)
        #expect(state.finish(ticket))
        #expect(state.hasCurrentInventory)
        #expect(!state.isBusy)
    }

    @Test
    func finishedActionCannotPublishAnUnfinishedInventoryRead() throws {
        var state = Presentation()
        let old = try #require(state.begin(.init(action: .install, packageName: "old")))
        let oldRead = try #require(state.beginRefresh(for: old))
        #expect(state.finish(old))
        let current = try #require(state.begin(.init(action: .install, packageName: "new")))
        let currentRead = try #require(state.beginRefresh(for: current))
        #expect(!state.finishRefresh(oldRead, succeeded: true))
        #expect(state.beginRefresh(for: old) == nil)
        #expect(state.isCurrent(currentRead))
        #expect(state.finishRefresh(currentRead, succeeded: true))
        #expect(state.isCurrent(current))
    }
}
