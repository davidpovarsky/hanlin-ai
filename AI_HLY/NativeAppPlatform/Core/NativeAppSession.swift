import Combine
import Foundation

@MainActor
final class NativeAppSession: ObservableObject, Identifiable {
    let id: UUID
    let appID: String
    let presentationStyle: NativeAppPresentationStyle
    let initialRoute: NativeAppRoute?
    let createdAt: Date

    @Published private(set) var isClosed = false

    private var activeTasks: [UUID: Task<Void, Never>] = [:]

    init(
        id: UUID = UUID(),
        appID: String,
        presentationStyle: NativeAppPresentationStyle,
        initialRoute: NativeAppRoute? = nil
    ) {
        self.id = id
        self.appID = appID
        self.presentationStyle = presentationStyle
        self.initialRoute = initialRoute
        self.createdAt = Date()
    }

    @discardableResult
    func track(_ task: Task<Void, Never>) -> UUID {
        let token = UUID()
        guard !isClosed else {
            task.cancel()
            return token
        }
        activeTasks[token] = task
        return token
    }

    /// Releases a completed operation without cancelling its successful task.
    func finishTask(_ token: UUID) {
        activeTasks[token] = nil
    }

    func cancelTask(_ token: UUID) {
        let task = activeTasks.removeValue(forKey: token)
        task?.cancel()
    }

    func cancelAllTasks() {
        // Cancellation handlers can reenter the original owner synchronously.
        // Detach the current set before notifying any task.
        let tasks = Array(activeTasks.values)
        activeTasks.removeAll()
        for task in tasks { task.cancel() }
    }

    func close() {
        guard !isClosed else { return }
        isClosed = true
        cancelAllTasks()
    }
}
