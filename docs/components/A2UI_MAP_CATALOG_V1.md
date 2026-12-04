# Original A2UI maps/v1

## Exact installed profile

The catalog ID is `https://hanlin.ai/a2ui/catalogs/maps/v1` and its reference is
`hanlin.a2ui.maps@1`. It adds one component, `Map`, which delegates to the
original `HanlinRichUI.HanlinMapView`. The shared view's point-selection entry
is supplied by original source `44440de5c2236aefe4bd097e8ad8e384a6086065`.

Only explicit `hanlin.native-rich@2` opts into Rich@1, Charts@1 and Maps@1.
The existing `hanlin.native-rich@1` still admits only Rich@1 and Charts@1.
Standard, Research, unassigned legacy profiles and default selection are unchanged.
The original profile picker stores the exact ID/version; its existing authoring
owner owns distinct visible labels for these choices.

The original App selection resolves one immutable configuration from the approved
installed profile. It supplies model capability bytes, preparation, validation,
live surfaces, tool payloads and replay. A saved old or unavailable profile cannot
acquire Maps merely because its native view is installed. The model cannot choose
a different configuration through tool arguments. No Owner, record, dispatcher,
store, Package.swift or lockfile is added here.

## Source data

Each point requires a stable display occurrence `id`, a source `name` and real
numeric `latitude`/`longitude`. Names and numbers use the original DynamicValue
literal/binding/function boundary. Wrong types, absent required bindings and
invalid coordinates leave the component unavailable. No point is silently
dropped, stringified or replaced with zero. Array positions remain source indices.
Display IDs are not provider identifiers or action grants.

Optional routes have stable IDs. Optional name, distance in meters and expected
travel time in seconds preserve real values or actual null/absence. Geometry is
the complete ordered vertex array, absent or null when unavailable. A supplied
array needs at least two real coordinates. The adapter never joins endpoints,
invents route segments, truncates arrays or derives a provider from a label.
Original transport/session byte limits still apply.

`height` defaults to 240. Its schema and typed projection both admit only finite
values from 120 through 640 points, the original shared chart geometry range.
Out-of-range values, including extreme finite values such as `1e308`, are rejected
before layout. Only the view geometry is bounded; every source point and route
vertex remains intact.
`imageStyle` selects the existing shared map style. User-location permission,
provider lookup, search, directions and navigation are not catalog properties.

## Selection and approved actions

Optional `selectedId` is an original DataBinding whose current value is a
string or null. Without it, native selection remains local. The shared Map maps
only a uniquely owned actual native item to a source ID. Ambiguous current items
do not guess an occurrence; stale items/mounts cannot mutate the local binding.

The A2UI adapter additionally validates the original Node identity, full current
point/route source, height/style, binding path and mounted/enabled state. Local
selection and source cleanup update only the original data model. They dispatch
zero actions. Replay uses the original disabled Surface and sealed event relay.

Use an original explicit Basic Button when an action is wanted. The pinned
original v1 processor supports `@catalogId` per component, so Basic controls and
Map share the same Surface's original data model without a second catalog
registry or store. The following is illustrative input, not a real provider
result or authority grant:

```json
{"version":"1.0","createSurface":{"surfaceId":"map","catalogId":"https://hanlin.ai/a2ui/catalogs/maps/v1"}}
{"version":"1.0","updateDataModel":{"surfaceId":"map","path":"/","value":{"selected":null}}}
{"version":"1.0","updateComponents":{"surfaceId":"map","components":[
  {"id":"root","component":"Column","@catalogId":"https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json","children":["map-view","confirm"]},
  {"id":"map-view","component":"Map","@catalogId":"https://hanlin.ai/a2ui/catalogs/maps/v1","points":[{"id":"source-1","name":"Source point","latitude":31.778,"longitude":35.235}],"selectedId":{"@path":"/selected"}},
  {"id":"confirm","component":"Button","@catalogId":"https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json","child":"confirm-label","action":{"event":{"name":"confirm_map_point","context":{"selected":{"@path":"/selected"}}}}},
  {"id":"confirm-label","component":"Text","@catalogId":"https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json","text":"Confirm selected point"}
]}}
```

The original approved action broker owns the Button event. The display ID alone
does not authorize any Host operation.

## Validation status

| Gate | Status |
| --- | --- |
| Shared Foundation content eight original checks on c1ba | Executed PASS; separate source scope |
| Shared point-ID Map source and native fixtures | Public 44440 / 3d343; runtime NOT_RUN |
| Original maps catalog six session cases | Authored NOT_RUN |
| Original exact-profile four cases | Authored NOT_RUN |
| Existing unknown-version fixture | Version 2 becomes installed; refusal assertion retained with unknown 99 |
| Full native MapKit geometry/selection, touch/AX, App and device | NOT_RUN |

The six session cases cover explicit admission, complete geometry, strict binding
values, Basic Button composition with zero implicit events, current source/path/
mount rejection and original sealed/history behavior. The four profile cases
exercise real capability bytes, original Owner/Session/provider-fixture/live/
record/replay flow, unavailable saved profiles, and original tool/history receipt
admission. The provider fixture is deterministic and is not live-provider proof.
