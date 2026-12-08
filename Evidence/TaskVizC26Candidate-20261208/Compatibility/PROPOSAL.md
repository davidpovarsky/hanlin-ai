# TaskVisualizationKit c26: compatibility and bounded intake proposal

## Decision and evidence boundary

The candidate `c26ea9b07345e0950d2849830bb6e8883016d626` is source-compatible with Hanlin's existing optional TaskWorkspace adapter at `1d1c0af12e51eb3e3a47da7a84a7ea29f63b9fd1`. No adapter, public model, action contract, catalog or storage replacement is needed for this change. This is a read-only source review and an intake proposal. No dependency pin, source file, native build, simulator or test was changed or run by this reviewer.

The exact supplied product patch `080b918d2914735f5e3c489b93b065d6423e73d84483e8dec0b5d87a9cae0d11` matches the original repository's full-index Git diff from `6492b3bc8c72f1cd8d83f1443df73f0d98b839a0` to c26. The base is an actual ancestor. The owner handoff gate `485d70d7f7e659eb5733c84ec1b180dcc8c31d6a5dc2415c8f1c562fffdd631a` reports the already accepted original 11/11 geometry tests with receipt `5d895917c6ca121b516c1215c88f8d526378b5096e9a413d785f54ca4169aff2`. Those tests were not repeated.

The same gate preserves the real GSD host UI failure: full-canvas assertion 163 failed at 779.5 < 789.0. Only the first floating style reached the original containment assertion 158. Other launcher styles, canonical editor, Hebrew, iPhone, MiniMap drag and resize were not reached. c26 is not general host UI acceptance.

## Original source changes

| Original file | Change | Consumer implication |
| --- | --- | --- |
| TaskGraphOverlayGeometry.swift | Rejects Core Graphics infinite/null rectangles; bounds physical-pixel clearance; includes horizontal and vertically swept positions when checking an obstruction. | Keeps original overlay size and physical corner coordinates. An obstruction covering the canvas remains a real limitation. |
| TaskGraphView.swift | Reads the original global canvas frame with the single-value onGeometryChange modifier; applies one physical pixel of clearance; describes the measured original Controls rectangle in accessibility. | Requires mounted layout and accessibility verification. It introduces no replacement action or task runtime. |
| TaskGraphOverlayGeometryTests.swift | Adds source regressions for recorded fractional bounds, constrained space and collisions introduced by baseline movement. | Existing owner native results are reused only for their exact geometry scope. |

The entire public TaskWorkspaceView, TaskWorkspaceModels, TaskWorkspacePresentationState, original action-frame measurement, Package.swift and both en/he localization resources are byte-identical to 6492. The new accessibility label already exists in the original resources, including Hebrew. SwiftFlow, AdvancedKanban and ForceGraph revisions and deployment requirements remain unchanged.

Apple's current primary documentation lists the used single-value onGeometryChange API from iOS/iPadOS 16 and macOS 13. This fits Kit's unchanged iOS17/macOS14 minimum and Hanlin's iOS27/macOS26 minimum. This documents availability; it does not replace compiling the exact consumer with its actual SDK/toolchain.

Source: https://developer.apple.com/documentation/swiftui/view/ongeometrychange(for:of:action:).md

## Existing Hanlin ownership and pin

The original `HanlinTaskVisualizationUI` product in `Packages/HanlinPresentationSDK` is the consumer. Its three original files remain the integration authority:

| File | Existing responsibility |
| --- | --- |
| HanlinTaskWorkspaceCatalog.swift | Explicit optional A2UI catalog registration, original schema and native builder, five original presentation modes, host-provided workspace identity. |
| HanlinTaskWorkspaceSource.swift | Typed snapshot, host-owned presentation state, original global overlay exclusion rectangle, active-session authority and asynchronous durable action acknowledgment. |
| HanlinA2UITaskWorkspaceView.swift | Original TaskWorkspaceView, two-way mode binding, stale node/path/source and snapshot fences, mount lease and session identity. |

The adapter forwards `graphBottomOverlayExclusionFrame` unchanged. The host must supply the current obstruction rectangle in the same global coordinate space and clear it when the obstruction disappears. The source does not reserve extra canvas space.

Both the canonical PresentationSDK manifest and generated root manifest currently pin 6492. The full tracked `*Package.resolved` search at Hanlin1d1 found no task-visualization-kit entry. This is a missing resolved-lock proof for this optional dependency, not evidence that eight unrelated lock files should be changed.

The catalog remains explicitly installed by a suitable native host. This pin change must not advertise TaskWorkspace as a JavaScript, Snippet or Share component. Those surfaces need their own engine/profile and lifecycle qualification.

## Proposed minimal intake

1. Obtain the original owner's delivery agreement for this exact c26 source and preserve the handoff's still-failing GSD host gate. Do not absorb an unreviewed host footer draft or rewrite the geometry to mask that host failure.
2. In a new isolated Hanlin candidate, change only the original TaskVisualizationKit revision in `Packages/HanlinPresentationSDK/Package.swift`. Regenerate the root Package and graph receipt through the original generator using fresh source-bound evaluation for the changed leaf. Do not hand-edit the generated root graph or create a second dependency authority.
3. Resolve the actual consumer graph using the existing authorized resolver and source cache. Preserve all other pins; retain the exact c26 plus unchanged transitive revision records in the original owner-selected lock/provenance artifacts. Do not populate unrelated application lock files just to manufacture coverage.
4. Compile the complete original `HanlinTaskVisualizationUI` target and its actual native consumer against c26, retaining the original package resources and module identity. Existing 11 geometry cases do not need another run solely to restate their already valid result.
5. Qualify the mounted original consumer on its own frozen source/host cut. Keep its receipts distinct from GSD and from older wrapper contract results. Only then update the release owner's pin and acceptance map for that specific host scope.

No new renderer, task list, persistence layer, callback transport, catalog or shipping application is part of this intake.

## Remaining mounted-host acceptance

The next hosted gate must establish actual rendering and behavior through the original catalog/native view, not only construct a source or compare geometry values.

- Verify the real canvas and original Controls/MiniMap frames after layout with no obstruction and with the host's actual global obstruction rectangle. Assert containment and non-overlap without shrinking the original component or changing the acceptance threshold. The known GSD footer discrepancy stays open until its owning host source fixes and proves it.
- Exercise both host-to-view and view-to-host presentation changes across graph, board, timeline, network and table. Confirm the existing state binding retains host values and does not emit a task operation merely for selecting a mode.
- Perform original zoom/fit, MiniMap navigation/drag and a task action using observed native controls. Preserve native hit handling; an accessibility rectangle by itself is not an action-success result.
- Repeat the relevant layout observations in Hebrew/RTL and English, on iPad and iPhone, after window resize and with the host's actual footer/toolbar mode. Preserve untested cases as NOT_RUN.
- Hold the original host action acknowledgment, verify pending UI without an early success, then release a real committed result. Also cover host rejection, cancellation and stale mount/session callbacks. Reuse the existing adapter's tests and host fixture where they address the exact behavior; do not replace the authority with a mock task store.
- Confirm accessibility child identifiers, localized labels and focus remain usable, including the measured controls descriptor. Record appearance/geometry stability during the same resize exercise rather than inventing an unrelated performance suite.

No Shortcuts next-step result, Snippet acceptance, Share-extension acceptance or physical-device result is implied by these native workspace gates.

## Ownership and current work

The original TaskVisualizationKit owner retains its repository and GSD host footer source. Root retains Hanlin graph/release integration. Presentation retains the optional TaskWorkspace consumer and its separate lower19 simulator assignment. This reviewer owns only these read-only compatibility receipts. Native11 request-file prepare03 remains unused and unrelated; new Otz24GiB remaining allocation must be verified before any later native admission.
