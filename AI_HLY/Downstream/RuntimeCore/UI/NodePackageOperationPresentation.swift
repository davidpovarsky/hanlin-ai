import Foundation

/// Local presentation ownership for the original Node package-manager screen.
/// This value never starts, cancels or describes a runtime transaction.
struct NodePackageOperationPresentation: Sendable {
    enum Action: String, CaseIterable, Sendable {
        case preview, install, uninstall, probe

        var changesInventory: Bool { self == .install || self == .uninstall }
    }

    struct Request: Sendable {
        let action: Action
        let packageName: String
        let version: String?

        init(action: Action, packageName: String, version: String? = nil) {
            self.action = action
            self.packageName = packageName
            self.version = version.flatMap { $0.isEmpty ? nil : $0 }
        }
    }

    struct Ticket: Equatable, Sendable {
        fileprivate let id = UUID()
        let request: Request

        fileprivate init(request: Request) { self.request = request }

        static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
    }

    struct RefreshTicket: Equatable, Sendable {
        fileprivate let id = UUID()
        fileprivate let operationID: UUID?

        fileprivate init(operationID: UUID?) { self.operationID = operationID }
    }

    enum InventoryState: Equatable, Sendable {
        case unread, stale, current, failed
    }

    private(set) var active: Ticket?
    private(set) var cancellationRequested = false
    private(set) var inventoryState: InventoryState = .unread
    private(set) var hasInventorySnapshot = false
    private var refresh: RefreshTicket?

    var isBusy: Bool { active != nil }
    var isRefreshing: Bool { refresh != nil }
    var hasCurrentInventory: Bool { inventoryState == .current }

    mutating func begin(_ request: Request) -> Ticket? {
        guard active == nil else { return nil }
        if refresh != nil || request.action.changesInventory {
            invalidateInventory()
        }
        refresh = nil
        let ticket = Ticket(request: request)
        active = ticket
        cancellationRequested = false
        return ticket
    }

    func isCurrent(_ ticket: Ticket) -> Bool { active == ticket }

    /// This records the request only. The owner retains its actual Task until it ends.
    mutating func requestCancellation() -> Ticket? {
        guard let active, !cancellationRequested else { return nil }
        cancellationRequested = true
        return active
    }

    @discardableResult
    mutating func finish(_ ticket: Ticket) -> Bool {
        guard isCurrent(ticket) else { return false }
        if refresh?.operationID == ticket.id {
            refresh = nil
            invalidateInventory()
        }
        active = nil
        cancellationRequested = false
        return true
    }

    mutating func beginRefresh(for owner: Ticket? = nil) -> RefreshTicket? {
        if let owner {
            guard isCurrent(owner) else { return nil }
        } else {
            guard active == nil else { return nil }
        }
        let ticket = RefreshTicket(operationID: owner?.id)
        refresh = ticket
        invalidateInventory()
        return ticket
    }

    func isCurrent(_ ticket: RefreshTicket) -> Bool {
        guard refresh == ticket else { return false }
        if let operationID = ticket.operationID { return active?.id == operationID }
        return active == nil
    }

    @discardableResult
    mutating func finishRefresh(_ ticket: RefreshTicket, succeeded: Bool) -> Bool {
        guard isCurrent(ticket) else { return false }
        refresh = nil
        if succeeded {
            hasInventorySnapshot = true
            inventoryState = .current
        } else {
            inventoryState = .failed
        }
        return true
    }

    private mutating func invalidateInventory() {
        inventoryState = hasInventorySnapshot ? .stale : .unread
    }
}
