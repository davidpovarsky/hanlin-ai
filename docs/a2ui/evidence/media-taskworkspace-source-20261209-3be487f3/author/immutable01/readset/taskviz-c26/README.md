# TaskVisualizationKit

Native, interactive projections of application-owned tasks for GSD and Lorvex.

## Ownership

The host supplies current immutable snapshots and handles asynchronous domain commands. This package owns only presentation state: viewports, positions, selection, filters and display preferences. It never persists, syncs or duplicates tasks. Failed writes are shown to the user, and the view reconciles with the authoritative host snapshot.

Graph, Board, Timeline, Table and Network use the same task IDs and action callback. Timeline also contains a month/week Calendar view; Calendar is not a new task model or a sixth workspace presentation.

## Working with tasks

- **Graph:** edit directed prerequisite relationships, move nodes, pan and zoom, search the current task set, and focus a task or its related tasks. Local cycle checks receive the full workspace snapshot even when presentation filters hide nodes.
- **Board:** use the host's real lanes, collapse columns, move editable tasks between lanes and invoke task actions. On iOS, ordinary scrolling and system lift-and-drop use the native touch adapter described in [Upstream maintenance](docs/UPSTREAM_MAINTENANCE.md).
- **Timeline and Calendar:** view planned and due dates, navigate a month or week, select a day, and open or change tasks through the existing host commands. The agenda updates when the host adds, changes or removes a task. Calendar days respect the environment's calendar, time zone and first weekday.
- **Table:** inspect and act on tasks using the same canonical snapshot.
- **Network:** explore undirected relationships, search all current tasks, and focus a bounded neighborhood around any matching task. A large workspace does not make tasks outside the initial 250-node canvas unreachable.

The timeline pages large scheduled sets instead of silently truncating them. A calendar interval includes both its planned and due civil days. Reversed dates appear at their actual endpoints; the package does not invent a corrected schedule. Invalid dates are excluded from date geometry.

## Host integration

See [TaskWorkspaceModels.swift](Sources/TaskVisualizationKit/TaskWorkspaceModels.swift). Dependency IDs identify prerequisites, and directed edges go prerequisite → dependent. The host computes readiness and blocking against its complete domain graph, including prerequisites outside the displayed scope. GSD lanes remain its quadrants; Lorvex lanes remain its workflow states.

Pass current task values whenever the domain store changes. Every accepted command must use the host's original persistence, account scoping, validation and error behavior. UI cycle checks supplement fresh domain validation; they do not replace it. The host also owns undo and recurrence semantics.

A host can provide a binding to `TaskWorkspacePresentationState` to retain display preferences across openings and windows:

```swift
TaskWorkspaceView(
    snapshot: snapshot,
    initialPresentation: .timeline,
    presentationState: $presentationState,
    onAction: performTaskAction
)
```

The optional binding remains source compatible with existing callers. Hosts persisting this state must retain all three fields: `collapsedLaneIDs`, `timelineViewport` and `calendarPresentation`. Calendar preferences contain `displayMode`, `span`, `visibleDate` and `selectedDate`. Old encoded records without calendar preferences decode to the default Timeline/month state. These are display preferences only; changing them never writes a task.

Keep preference keys scoped to the original account and workspace identity. Reject stale account bindings, and merge only the changed preference fields when several windows share a record. Normalize calendar values with `TaskCalendarPresentationState.init` when validating a custom host record instead of rebuilding the older two-field state and discarding Calendar.

A host with a floating control can pass its measured frame in the global coordinate space through `graphBottomOverlayExclusionFrame`. Pass `nil` when the control is absent, in a toolbar, or hidden by a presented panel. The graph compares that frame with each original bottom overlay's measured, unshifted corner rectangle. Only an intersecting MiniMap or Controls panel moves up; the canvas, viewport, task positions and other workspace presentations keep their full available area. The component's own margin remains intact. Use the actual control frame before external host padding, rather than a launcher height or an assumed screen margin.

The optional argument defaults to `nil`, preserving existing callers. Geometry is recomputed when the canvas, host control, or original overlay size changes. A host obstruction outside the actual graph canvas (including one over its footer) reserves no space. In an extremely short canvas where a component cannot fit above the obstruction, it stays within the canvas; the host must resolve the remaining overlap. Native acceptance must check actual nonoverlap, original MiniMap touch-to-pan, full canvas dimensions, both text directions and window resizing. The `task-workspace.graph.minimap` accessibility frame describes the measured original MiniMap; pointer gestures still reach the original SwiftFlow component.

## Upstream dependencies

The exact revisions are recorded in `Package.swift` and `Package.resolved`:

| Library | Consumed repository | Revision |
| --- | --- | --- |
| SwiftFlow | [davidpovarsky/SwiftFlow](https://github.com/davidpovarsky/SwiftFlow), originating from aaurelions/SwiftFlow | `b8d018fbe8a7e154bbdc4aaab0dbacfae97ec280` |
| AdvancedKanban | [NerdSnipe-Inc/AdvancedKanban](https://github.com/NerdSnipe-Inc/AdvancedKanban) | `17c093670ca6198c9b86ed22cf9c7b0d5f527df9` |
| ForceGraph | [ianleon/ForceGraph](https://github.com/ianleon/ForceGraph) | `55354c76d179a3ebbe58199544442d5f5f10765c` |

Apple SwiftUI and Swift Charts provide the native timeline, calendar and table. The calendar and navigation additions preserve the existing upstream revisions. They do not copy vendor source or add an optional vendor persistence model. Keep the MIT and ForceGraph simulation ISC notices with the product.

## Update and acceptance policy

Change one upstream revision at a time, resolve and retain `Package.resolved`, run focused adapter checks and native UI acceptance, then publish the new package revision. Hosts pin the package too. Adapter changes belong here; app-specific data and mutations remain in their original services.

Focused package tests establish calendar projection, navigation, cycle validation and preference behavior. They do not establish iPhone/iPad gesture behavior or an application's durable writes. Final host acceptance must cover real task changes and reopen, failed writes, undo, account changes, multiple windows, RTL, accessibility, native scrolling, drag/drop and zoom. Keep each result attributed to its actual source and dependency revisions.
