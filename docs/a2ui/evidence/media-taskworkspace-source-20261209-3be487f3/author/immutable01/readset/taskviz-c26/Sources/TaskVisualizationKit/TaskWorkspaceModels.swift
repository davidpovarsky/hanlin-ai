import Foundation

public enum TaskWorkspacePresentation: String, CaseIterable, Codable, Sendable {
    case graph, board, timeline, network, table
}

public enum TaskVisualTone: String, Codable, Sendable {
    case neutral, blue, green, orange, red, purple
}

/// A projection of an existing task. The host remains the only source of truth.
public struct VisualTask: Identifiable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var subtitle: String
    public var laneID: String
    public var isCompleted: Bool
    public var isBlocked: Bool
    public var isReadOnly: Bool
    public var isReady: Bool
    public var dueDate: Date?
    public var plannedDate: Date?
    public var estimatedMinutes: Int?
    /// IDs of prerequisites. Render edges from these IDs towards this task.
    public var dependencyIDs: [String]
    public var subtaskCount: Int
    public var completedSubtaskCount: Int

    public init(id: String, title: String, subtitle: String = "", laneID: String,
                isCompleted: Bool = false, isBlocked: Bool = false, isReadOnly: Bool = false, isReady: Bool? = nil,
                dueDate: Date? = nil, plannedDate: Date? = nil, estimatedMinutes: Int? = nil,
                dependencyIDs: [String] = [], subtaskCount: Int = 0, completedSubtaskCount: Int = 0) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.laneID = laneID
        self.isCompleted = isCompleted
        self.isBlocked = isBlocked
        self.isReadOnly = isReadOnly
        self.isReady = isReady ?? (!isCompleted && !isBlocked && !isReadOnly)
        self.dueDate = dueDate
        self.plannedDate = plannedDate
        self.estimatedMinutes = estimatedMinutes
        self.dependencyIDs = dependencyIDs
        self.subtaskCount = subtaskCount
        self.completedSubtaskCount = completedSubtaskCount
    }
}

public struct VisualTaskLane: Identifiable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var tone: TaskVisualTone
    public init(id: String, title: String, tone: TaskVisualTone = .neutral) {
        self.id = id
        self.title = title
        self.tone = tone
    }
}

public struct TaskWorkspaceSnapshot: Equatable, Sendable {
    public var title: String
    public var tasks: [VisualTask]
    public var lanes: [VisualTaskLane]
    public var warnings: [String]
    public var allowsPlannedDate: Bool
    public init(title: String, tasks: [VisualTask], lanes: [VisualTaskLane],
                warnings: [String] = [], allowsPlannedDate: Bool = false) {
        self.title = title
        self.tasks = tasks
        self.lanes = lanes
        self.warnings = warnings
        self.allowsPlannedDate = allowsPlannedDate
    }
}

public enum TaskWorkspaceAction: Sendable {
    case openTask(String)
    case createTask
    case setCompleted(taskID: String, completed: Bool)
    case moveTask(taskID: String, laneID: String)
    case setDueDate(taskID: String, date: Date?)
    case setPlannedDate(taskID: String, date: Date?)
    case addDependency(prerequisiteID: String, dependentID: String)
    case removeDependency(prerequisiteID: String, dependentID: String)
}

/// Presentation validation only; the app must repeat validation against fresh persisted data.
public enum TaskWorkspaceGraph {
    public static func canConnect(prerequisiteID: String, dependentID: String, tasks: [VisualTask]) -> Bool {
        guard prerequisiteID != dependentID else { return false }
        let byID = Dictionary(tasks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        guard byID[prerequisiteID] != nil, let dependent = byID[dependentID],
              !dependent.isReadOnly, !dependent.dependencyIDs.contains(prerequisiteID) else { return false }
        var pending = [prerequisiteID]
        var visited = Set<String>()
        while let current = pending.popLast() {
            if current == dependentID { return false }
            if visited.insert(current).inserted {
                pending.append(contentsOf: byID[current]?.dependencyIDs ?? [])
            }
        }
        return true
    }
}
