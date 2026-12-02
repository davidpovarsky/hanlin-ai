# Original OpenUI Boolean group parity

This unit corrects the existing SwiftUI renderer for the original
`CheckBoxGroup` and `SwitchGroup` components. It adds no catalog, renderer,
state store, public API, package dependency, or generated JavaScript asset.

## Behavior and cause

The pinned original React UI 0.18.9 components compute an aggregate by visiting
every declared item. Each name uses its stored non-null value, its own
`defaultChecked`, or `false`, in that order. An edit changes one key in that
complete aggregate. Consequently, an untouched sibling with a true default is
included in the submitted value, removed names disappear, and the last declared
default wins when two items share a name. Empty names remain declared keys.

The previous native branch copied only the stored object before changing the
edited key. That omitted untouched defaults and retained undeclared keys.
Its displayed value also treated `PresentationValue.null` as a stored value,
and duplicate items could display different defaults.

The existing native branch now uses one pure aggregate implementation for both
display defaults and edit payloads. Stored false remains false; explicit null
falls through; only declared keys survive an edit. The binding still reads the
original runtime's pending-aware properties at invocation time, so it does not
add another state owner or capture a stale value dictionary. Defaults remain
display-only until an actual edit. Original streaming, live/local-preview,
form wrapper, action, validation, and generation ownership remain unchanged.

Each item now displays its supplied description alongside the original label.
It remains a native Toggle with a stable identifier made from the original
component type, node ID, and item index; the index distinguishes repeated names.

## Scope

The production change is confined to
`Packages/HanlinPresentationSDK/Sources/HanlinRichUI/NativeOpenUINode.swift`.
The four other paths are a new SDK test file, a new app UI test file, a focused
Node test file, and this document. Existing selection/chart tests and assertions
are preserved. Shared producer/editor files, catalog schemas, generated
resources, lockfiles, project graph, pins, and public APIs are untouched.

The source baseline is `b8ee1d2a61201d448e3974b24dc9acc3349fc2fa`.
The isolated author branch is `hanlin/pro-ui-sdk-openui-boolean-groups`.
The original grant and the recorded successor author transfer remain in the
PRO-01 BooleanGroup evidence directory.

## Executed source verification

| Evidence | Actual scope | Result |
| --- | --- | --- |
| Six focused Node tests | Exact authored SDK/app programs, original parser and runtime, complete values and canonical actions, form namespaces, streaming/default behavior | Six distinct passes, zero failures/skips, from the original 2026-12-02 00:44 UTC run; reused after the successor handoff |
| Original callback oracle | Exact hash-pinned `getAggregate` bodies from both original React components | 24 observations inside one of the six Node tests; not 24 additional tests and not mounted React |
| Exact production Foundation probe | Byte-extracted production `booleanGroupValues` and its helper, compiled with the unchanged original `PresentationValue` | All 24 original callback observations matched on Linux Swift 6.4.3 |
| Swift frontend parsing | The changed production file and the two new Swift test files | Three successful syntax parses; Apple modules were not resolved or typechecked |
| Existing source33 Node tests | 13 selection/chart, nine input-order, and 18 preview cases with unchanged relevant JS/runtime/dependency/fixture inputs | Reused verified evidence for 40 distinct cases; not rerun |

The six-test raw log is `node-01.log` (SHA-256
`5ce01a9c9b92c0dc157c8d050765c274663f9c19304a9c9574e7b0a9154276eb`).
The original callback oracle is `original-aggregate-oracle-01.json`
(`0b9faa13622470414c7a16569603cbfd90b64220611b92292f41ce9fe986e43f`).
The source production probe is `portable-production-01/RESULT.json`
(`4ee8f105f77537d70c5ca6306b2640520b6e6ac9a6daf828dd35e279c8f879ab`).
These are source and portable runtime results. None establishes SwiftUI,
React DOM, screenshot, performance, or physical-device acceptance.

No installation, asset rebuild, broad suite rerun, Mac job, archive transfer,
publication, or producer mutation was performed for this unit.

## Authored native checks — not executed

`OpenUINativeBooleanGroupTests` contains nine methods and 12 source-derived
invocations: five pure projection/input-owner checks, three methods parameterized
over the two original group types, and one independent-form namespace method.

The React cases mount the public SDK block with the bundled original React
renderer, query the real Radix controls, click the original component and submit
button, and require the actual Swift state and canonical action payload.
Their selectors were inspected against the exact pinned original component
source. The native consumer cases use the existing public
`nativeComponent` observation and `OpenUINativeActions` seams and return nil,
so the bundled native view stays in place. Their public actions issue the real
input-owner sequence; they do not fabricate private edit acknowledgements.
These cases prove the public consumer path only when executed. They do not
substitute for an actual native Toggle gesture.

`HanlinOpenUINativeBooleanGroupUITests` provides two original-app methods,
English and Hebrew. The planned phone and tablet matrix therefore has four
method executions. Each method requests Large and Accessibility XXXL text,
uses the original agent editor/Home preview, taps both native group types,
checks all declared values and descriptions, submits an observable action,
changes duplicate and empty names, rotates, edits the preview draft, and
reopens the original preview. Screenshots are retained at the action, landscape,
and reopened checkpoints. The existing passive Dynamic Type probe is enabled
for these same runs. At the mounted preview, landscape, and reopened-preview
checkpoints, the test requires a fresh raw readback from one unambiguous
`hanlin-dynamic-type-runtime` element: schema 1, status ready, the actual
window category matching the requested UIKit category, and the actual SwiftUI
category `large` or `accessibility5`. The original preview screen and Home must
remain mounted; the finite window frame must contain the preview and have the
actual checkpoint orientation. Raw JSON is retained with the screenshot
evidence. Missing, ambiguous, unmounted, wrong-category or invalid-geometry
observations fail and preserve the last actual readback plus the accessibility
hierarchy. A requested launch value or a pre-preview observation cannot pass.

This is an effective-category requirement, not proof of every rendered font,
layout boundary, or performance property. The original broader Dynamic Type
qualification remains separate. All of these new native observations remain
**NOT_RUN** until the actual app run supplies evidence.

The original passive probe is mounted in the MainTab workspace background,
before the Settings full-screen cover and subsequent model/editor sheets.
Source inspection cannot establish that its accessibility element remains
queryable while the original preview is presented. That visibility is an
explicit native prerequisite. The test must fail if it is unavailable; any
required placement correction belongs to the original producer owner.
This unit changes neither the probe, its placement, nor any Dynamic Type trait.

### Actual conditional preview contract

The original P02 editor at
`b1ac9aea75db8c542c3a74337697749d59663943` creates the preview draft field only
when `previewPrompt` is nonempty. Its source hash is
`2aff6bac8500726745c4b8770023bc6e846147df3e2370390cd39fb036f3ade8`.
The test therefore requires absence before the first submit gesture while the
original preview screen and Home stay mounted. An inverted observation fails
if a draft appears or either original container disappears. After the genuine
valid action, the exact draft field must appear and contain the evaluated
marker/value text. Later keyboard, orientation, and revisit checks retain that
positive readback. The test neither seeds a draft nor changes the producer.

The native app route still requires P02's real
`hanlin-agent-home-preview-screen` identifier and the original accepted editor
and Home implementation. A missing route or identifier is a failing
prerequisite, not a reason to skip assertions or synthesize a host.
PRO-03 owns actual target membership, discovered selectors, exact admitted
source, Apple compilation, simulator execution, consumer impact, screenshots,
and any physical-device obligations. All native cases remain **NOT_RUN**.

## Evidence and handoff

The durable source/evidence packet lives under
`/mnt/development/projects/evidence/hanlin-pro-coordination-20261201/PRO-01/openui-native-boolean-groups/`.
It preserves the original author drafts and Node results, the successor
transfer, the conditional-preview repair, complete original callback bodies,
the byte-extracted production probe, parse logs, source hashes, the incremental
Git bundle, and a native request with explicit unexecuted gates.

A passing pure input-owner test establishes that owner's sequence behavior.
It does not claim that two UI gestures occurred before an acknowledgement.
Mounted React callback settlement, actual native Toggle interactions and
complete cross-renderer traces remain native acceptance work.

## Original React metadata contract follow-up — 2026-12-02

The first Google Chromium DOM attempt mounted the unchanged bundled React
renderer and used a real pointer gesture. The declared Boolean aggregate was
correct, but the runner incorrectly required the native renderer's string
`componentType` in the React state wrapper. The actual state contained
`componentType: null`. That attempt remains **FAILED**; the failed packet and
its original authoring sources are preserved without modification.

The pinned original React `useStateField` path explicitly passes an undefined
component type to its field setter. The setter stores
`{ value, componentType: undefined }`. The existing state encoder maps the
undefined field to null, whereas the original action's JSON serialization
omits the undefined property. The native adapter separately records the actual
component type name. These are renderer-specific metadata shapes around the
same complete field value:

| Observation after an edit | Exact field wrapper |
| --- | --- |
| Original React state received by the Host | `{ "value": aggregate, "componentType": null }` |
| Original React submitted action | `{ "value": aggregate }`; `componentType` absent |
| Original native state/action | `{ "value": aggregate, "componentType": groupType }` |

The existing mounted-React SDK method now requires the exact null-bearing
state wrapper. Its action check requires the exact value-only wrapper. The
shared assertion selects this expectation from the fixture's actual React
target; native fixtures retain their original exact typed-wrapper assertion.
Original test declarations, programs, seeds, aggregate values, native actions,
identity checks and unrelated assertions remain unchanged. No production
renderer, serializer, state owner, public API, generated asset or dependency is
changed for this correction.

The bounded source diagnosis is recorded in
`PRO-01/openui-google-dom-component-metadata-diagnosis-20261202/` (manifest
`bb6a6bd2280725923f5e8b04520fa26769e4ea7a426a00a44de35bf7d9b60071`).
The preserved first attempt's manifest is
`d618f17b279f84bb4f6bd465e1cbc35335850815db0a7e68a476bc58b6e87e9c`.
A separate DOM successor packet corrects these same strict expectations and
adds an explicit state-generation check, preserving all original assets and
fixtures. Its execution and results are recorded separately by the root.
A corrected expectation alone is not a passing observation.

The two source-derived mounted-React SDK cases remain **NOT_RUN** until
PRO-03 supplies actual Apple compilation, discovery and WKWebView results.
Original native cases and app UI obligations remain separate. The unchanged
portable Node/aggregate evidence retains its original scope and is not rerun.
This follow-up establishes no native/React metadata equality, WKWebView parity,
physical-device acceptance or complete BOOL-04 acceptance; that gate remains
open pending the original required runtime evidence.
