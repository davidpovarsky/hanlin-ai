# Hanlin A2UI charts catalog v1

The explicit chart extension connects the original A2UI processor to the shared
HanlinDataChart. It adds no renderer, chart engine, model store or action broker.
The published rich/v1 four-component catalog and the original media/Basic
catalogs stay unchanged.

| Contract | Value |
| --- | --- |
| Catalog ID | https://hanlin.ai/a2ui/catalogs/charts/v1 |
| Presentation reference | hanlin.a2ui.charts, version 1 |
| Component | DataChart |
| Original installation entry | HanlinChartCatalog.makeExtension() |
| Model guidance | HanlinChartCatalog.modelGuidance |
| Shared native view | HanlinDataChart from original source 6533128f556ce1859076244864b788cef4389aab |

## Install and bind the actual run

Install the extension with the original configuration. Include rich/v1 only when
that separate catalog is also required:

~~~swift
let catalogs = try HanlinA2UICatalogConfiguration(extensions: [
    HanlinChartCatalog.makeExtension(),
    HanlinRichCatalog.makeExtension()
])
let capabilities = try catalogs.rendererCapabilitiesJSON(includeInlineCatalogs: true)
~~~

The existing producer/profile owner advertises those exact installed capability
bytes and guidance. Call the original
HanlinA2UIPresentationConsumer.bindCatalogs(_:forRun:) before that run's first
live or replayed structured part. The same configuration governs complete-part
validation and persisted replay. Installing a view does not advertise it or grant
an agent permission to call a tool. Do not rebind a run after its catalog snapshot
has been frozen.

## Typed component inputs

| Input | Meaning |
| --- | --- |
| kind | bar, line, area, horizontalBar, pie or scatter |
| points | Original ordered array of typed source points |
| title | Optional literal or original bound string |
| height | Optional positive numeric geometry; the shared view bounds it to 120...640 points |
| isDonut | Optional boolean, used by the original pie renderer |
| selectedId | Optional original @path binding, whose actual current value must be a string or null |
| onSelect | Optional original Action; requires selectedId |

Each point supplies stable, nonempty id and seriesID values, string seriesLabel
and label, optional numeric value, and optional numeric x. Scatter uses value as
y and requires a finite x to display a point. Visible strings and numeric values
may use the original DynamicValue binding/function resolution. The adapter
does not coerce an object into a visible JSON string or a numeric string into
a measured number.

sourceIndex comes from the original array position. It is never reconstructed
from a display label, filtered row position, sorted order or selected index.
Keep IDs stable across updateComponents messages. Changes to numbers and labels
can use updateDataModel bindings on the same original Node.

Missing, null or nonnumeric numeric bindings remain nil. The original projection
reports rejectedPointCount and omits invalid measurements without making up zero.
Cartesian charts retain signed finite values and real zero; pie follows its
original nonnegative/finite rules. Duplicate identities are rejected by the same
shared projection. No new point-count cap or renderer truncation is introduced;
the original session and ingress budgets still apply.

An unresolved or wrong-type required label/title makes the component unavailable.
A supplied selectedId binding must already hold a string or explicit null:
initialize the data model to null for no selection. Missing, number, boolean,
array and object values do not become a guessed selection. A valid selected
string with no current point produces no highlight and no automatic action.

## Selection and original action authority

Without selectedId, the shared native chart owns its local selection/filter
state. With selectedId, its explicit user selection or clear writes the original
A2UI DataBinding<JSONValue>; clear writes actual JSON null. Reading this binding,
receiving data, restoring replay and filtering never execute its setter.

If onSelect is supplied, that same user setter calls the original resolved
Action after the binding write. The original SDK resolves the declared context
against its current data model at trigger time. The action keeps the original
component, surface, run and host authority. A source ID or display label is not
a tool route or permission.

A retained callback must still belong to the active, enabled leaf and the same
original Node. The adapter checks the full current points, kind, presentation
metadata, binding path and declared action against the displayed snapshot before
writing. A changed value, reordered source position, replaced Node, changed
action or binding path rejects the old callback even if a point ID is unchanged.
The native builder uses original Node identity for leaf lifetime; no global
registration or parallel event dispatcher is introduced.

The shared chart's explicit choices remain unchanged: native point selection for
line/scatter, cumulative pie selection, and the original accessible table when
stacked categorical geometry identifies multiple real source candidates. Local
filtering never chooses a point or sends an action.

History and closed results retain the original Surface disable and session relay
retirement. This chart does not use the media-only history enablement exception.
The existing host broker still decides whether a declared event is allowed,
requires consent or has a currently valid run owner.

## Protocol example

These are fixture values illustrating the original protocol, not a claim about
a live source or an approved action:

~~~jsonl
{"version":"1.0","createSurface":{"surfaceId":"chart-example","catalogId":"https://hanlin.ai/a2ui/catalogs/charts/v1"}}
{"version":"1.0","updateDataModel":{"surfaceId":"chart-example","path":"/","value":{"selected":null,"measured":12,"label":"Supplied sample"}}}
{"version":"1.0","updateComponents":{"surfaceId":"chart-example","components":[{"id":"root","component":"DataChart","kind":"line","title":"Source measurements","points":[{"id":"source-point-a","seriesID":"source-series","seriesLabel":"Measured series","label":{"@path":"/label"},"value":{"@path":"/measured"}},{"id":"source-point-b","seriesID":"source-series","seriesLabel":"Measured series","label":"Real zero","value":0}],"selectedId":{"@path":"/selected"},"onSelect":{"event":{"name":"inspect_selected_source","context":{"selected":{"@path":"/selected"}}}}}]}}
~~~

Use only actual source-supplied data in a product response. Remove onSelect when
the host has no approved action route; selection can still be local or bound.

## Integration and acceptance

The source owner composes the original Chart653 leaf with this adapter. The
existing requested internal HanlinA2UI -> HanlinRichUI graph edge is sufficient
for chart rendering. This topic edits no Package.swift, canonical dependency pin,
SDK producer or native harness. Existing rich/v1 separately requires its recorded
ChatUI/YouTube source closure.

Six focused original-session cases are authored: explicit admission/strict
schema, typed source binding/identity, nullable selection and original event
context, stale callback/source/action/path/leaf rejection, strict selection value
types/local-only mode, and session retirement/isolation. They invoke the actual
production adapter binding on real official SDK Nodes; they are not mounted
touch or gesture acceptance.

| Gate | Status for this adapter |
| --- | --- |
| Source review | Root and independent original-SDK peer review CLEAR for patch `0bab6b45`; this row is the only subsequent documentation change |
| Six original-session cases | AUTHORED_NOT_RUN |
| Mounted chart selection, scroll, RTL, Dynamic Type, VoiceOver | NOT_RUN on the combined candidate |
| Full App, physical device, release/ABI | Separate original-owner gates; no acceptance inferred |

The shared Chart653 Foundation nine-case result belongs to its original source
and does not automatically qualify this adapter or a new common candidate.
