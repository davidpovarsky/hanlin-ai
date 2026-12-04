# Shared native data charts

HanlinDataChart is the original non-polar OpenUI chart implementation exposed as
one reusable SwiftUI view. It lives in HanlinRichUI; its immutable data and pure
projection live in HanlinPresentationKit. Original RadarChart and RadialChart
continue to use NativeOpenUIPolarChart. This API creates no evaluator, renderer
registry, state store, network loader, action dispatcher, or model capability.

## Public contract

HanlinDataChartKind has bar, line, area, horizontalBar, pie, and scatter cases.

HanlinDataChartPoint contains:

- id: a nonempty stable identity in the owning source/component.
- sourceIndex: the point's unique position in the original, unfiltered point
  sequence. It is never a page, filter or sorted-row position.
- seriesID: a stable source-series identity, distinct from its visible label.
- seriesLabel and label: source-supplied display text.
- value: the measured value, or the y coordinate for scatter.
- x: the measured x coordinate for scatter.

The initializer is:

~~~swift
HanlinDataChartPoint(
    id: String,
    sourceIndex: Int,
    seriesID: String,
    seriesLabel: String,
    label: String,
    value: Double?,
    x: Double? = nil
)
~~~

Missing numeric data stays nil. Supplying a string, null, object or unfinished
stream value does not produce a synthetic zero. Finite signed numbers and real
zero are preserved for Cartesian charts. Pie sectors require nonnegative finite
values; a zero sector remains accessible as data but occupies no angular
selection interval. An unrepresentable pie total is reported as unavailable
without rescaling the supplied values.

HanlinDataChartProjection(kind:points:hiddenGroupIDs:) validates identities,
preserves source order, exposes every admitted point and its original index,
and reports rejectedPointCount. Duplicate point IDs or source indices reject
all ambiguous occurrences. A seriesID cannot refer to different visible series
labels in the same source snapshot. Hidden group IDs are presentation state:
series IDs for Cartesian charts and individual point IDs for pie slices.
The groups array retains hidden groups so the user can show them again.
There is no silent point-count cap.

The original evaluated OpenUI protocol can use:

~~~swift
HanlinDataChartProjection(
    openUITypeName: String,
    properties: [String: PresentationValue],
    hiddenGroupIDs: Set<String> = []
)
~~~

This initializer reads the original labels/series/Series.props.values,
datasets/ScatterSeries.props.points/ScatterPoint.props, and pie values shapes.
It does not evaluate expressions or replace the original parser. Existing
source positions produce stable IDs. Complex label objects are not serialized
into visible text; an unlabeled slot uses its original one-based ordinal.
Unsupported names, including the original polar charts, return nil.

## Shared view and selection

~~~swift
HanlinDataChart(
    kind: HanlinDataChartKind,
    points: [HanlinDataChartPoint],
    title: String = "",
    height: Double = 220,
    isDonut: Bool = false,
    selection: Binding<String?>? = nil,
    onSelectPoint: ((HanlinDataChartPoint?) -> Void)? = nil
)
~~~

Without a binding, the view owns only its local selection ID and filter/display
state. A binding, when supplied, remains authoritative even when its value is
nil. The callback receives the original admitted point, or nil after an
explicit clear action. Selecting the already-selected identity does not emit a
second event. Rendering, incoming data, filtering, replay, disappearing points,
and an externally changed binding never invoke the callback.

Line and scatter taps select a real point through Apple Charts coordinate
conversion. Pie uses Apple's cumulative sector-selection API. Bar, horizontal
bar, and area charts retain their original stacking semantics: a categorical
tap with several real source candidates expands the original accessible table
for explicit row selection. It never guesses a series using an unstacked
endpoint or invents an aggregate point. A single real candidate can be selected
directly. The table is the same HanlinDataTable used by both rich renderers;
its search, sorting, paging and source identities are preserved.

A caller can keep selection local:

~~~swift
import SwiftUI
import HanlinPresentationKit
import HanlinRichUI

struct ChartPanel: View {
    let points: [HanlinDataChartPoint]
    @State private var selectedPointID: String?

    var body: some View {
        HanlinDataChart(
            kind: .line,
            points: points,
            selection: $selectedPointID
        )
    }
}
~~~

A host that forwards onSelectPoint to an action must use its existing
component/surface/run identity and original permission/action broker. The view
does not grant tool authority. The host retains the actual source identity and
mount lifetime; it must not reuse a binding from a retired surface or infer an
action route from a display label.

## Rendering and accessibility

All marks remain native Apple Charts. Separate line and area series retain
seriesID even when their visible labels are equal. Filtering retains the full
color domain so showing or hiding a group does not reassign its colors.
Fallback names for unnamed groups use group order, not a source point's offset.

Native menus, toggles, selectable text, and the shared table provide explicit
44-point controls and a data alternative to visual chart selection. Controls
wrap at narrow widths; the surrounding chat retains its scroll drag for the
categorical/Cartesian tap overlay. Text and controls inherit the host's
language, layout direction, Dynamic Type, color scheme and accessibility
environment. No timer or explicit animation is introduced.

Only chart geometry is bounded: valid requested heights are clamped to
120...640 points, and invalid/nonfinite heights use 220. This does not cap or
modify the data. DataChart.xcstrings contains EN, HE and zh-Hans strings.

## A2UI integration and validation boundaries

The existing A2UI catalog owner supplies typed schemas and ComponentImplementation
glue, using original binding/state resolution and the existing action broker.
It should construct these points from the actual admitted source and retain
stable IDs through updates. Installing this view does not publish a catalog to
the model. The same installed catalog configuration must be bound to the real
run before live/replay processing and used for advertised capabilities.

This source depends on the original shared Table leaf 7e5f9c9039ce82b64e84f22d136db903fcf8eec3.
It changes no Package.swift, dependency pin, or original catalog ID.

The nine projection test cases cover signed/missing data, ambiguous identities,
stable filtering and categorical candidates, pie selection and overflow,
scatter coordinates, original evaluated protocol shapes, hidden object labels,
and 1,101 source points with a removed selection. A portable Foundation result
covers those exact source cases only. It does not establish mounted Charts,
touch, scroll, VoiceOver, Dynamic Type, iPhone/iPad, shared App, device, or
release acceptance.

Apple API references:
- https://developer.apple.com/documentation/charts/chartproxy
- https://developer.apple.com/documentation/charts/chartproxy/plotframe
- https://developer.apple.com/documentation/swiftui/view/chartangleselection(value:)
