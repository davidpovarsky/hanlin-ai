# Original Apple Maps result presentation producer

## Source boundary and released dependencies

This three-file producer leaf is based on the frozen integration source
`0e630e901a40bf0c47abae670a4c653ff791af28` (tree
`ec82868e84cdaa577514d40cee1ca4181885d116`). It adds only:

- `AI_HLY/Downstream/HostServices/Tools/AppleNativeTool+MapsPresentation.swift`
- `AI_HLYTests/HanlinAppleMapsPresentationTests.swift`
- This document.

The integration base does not yet include the following released dependencies.
The integration owner composes their reviewed deltas; this producer leaf does
not merge old owner branches or edit their files:

| Dependency | Exact source identity |
| --- | --- |
| `HanlinPresentationKit.HanlinMapContent` and coordinate/point/route values | Commit `c1ba766519ddec7290f3386663d04948f00a9344`; `Packages/HanlinPresentationSDK/Sources/HanlinPresentationKit/Maps/HanlinMapContent.swift`, blob `5390ffbc9af6be418595ad9d1204f02d3e63e8de`, SHA256 `2395415636dfdd2b02a40645f3900e70d55a710dc2de5e4b41dd91d4f76bad20` |
| Original `NativeUIBlock.mapPresentation` optional field | Commit `6c286ed5ccd04179c43c44a3a6e05bebebd1d046`; `Packages/HanlinPresentationSDK/Sources/HanlinAgentActivityCore/NativeUI/NativeUIBlock.swift`, blob `c17a4dc6ae5fbf5c01968c9ead5c3b726f5ac38f`, SHA256 `9d8e402086270588f1597b917fabbfff6e9cae2d3f7c2e889f56dbf84af55a93` |

FINAL01 retains the shared model, original native Map view and display delegates.
The completion root retains the central `AppleNativeTool.swift` result-building
hunk, including native DTO decoding, original text and action authority. The
App's original `NativeUIBlock` typealias remains unchanged.

## Producer API

The two nonisolated static, side-effect-free helpers on the original
`AppleNativeTool` are:

```swift
static func mapPresentationContent(
    from result: HanlinMapOperationResult
) -> HanlinMapContent?

static func attachingMapPresentation(
    to block: NativeUIBlock,
    from result: HanlinMapOperationResult
) -> NativeUIBlock
```

The input is the original native service's result. The helpers do not accept
model-authored URLs, perform searches, resolve provider identifiers, derive
coordinates from text, open actions, change permissions or create a receipt.
The central producer first constructs its existing `.card` with the same
native text, scalar values, list items, route children and per-item Open actions.
It may decode the returned native JSON through the existing
`HanlinAppleJSONValueTransport.decodedDTOData(HanlinMapOperationResult.self, from:)`
codec, which preserves the original ETA date contract, then attach the display
value. An optional decode/display failure must leave the actual operation
result and existing card available. This leaf does not add that central call.

Each native item receives an occurrence ID based on its original array
position, separately from its actual optional provider identifier. Repeated or
missing provider identifiers and identical names do not merge items. Missing
native names retain the original card's empty-string presentation. Routes also
keep their original array positions and independent occurrence IDs; identical
names, distances or durations do not merge routes.

Coordinates use the shared validated initializer. Native route distances in
meters and expected travel times in seconds are copied unchanged. Every supplied
polyline coordinate remains in its original order, without capping, simplifying,
clamping or interpolation. Missing geometry remains `nil`. The original service
already returns actual source/destination items for directions and ETA; those
points do not imply a connecting route when geometry was not requested.

Empty results and results containing only category/URL/route metadata have no
map canvas. If any supplied point, geometry or measurement fails the shared
display contract, the entire optional map display is omitted instead of dropping
or renumbering individual rows. The existing result/card remains intact. On a
card that already has display data, the helper replaces or clears only that
optional field, avoiding stale geometry after a changed result. Non-card values
are returned unchanged.

## Tests and acceptance status

Six original App test methods contain **16 planned executions**:

- Repeated and missing provider identity, same-name locations, original source
  positions and deterministic occurrence IDs.
- Two equal-measurement routes, a complete 1,103-coordinate polyline and a
  second route whose geometry remains absent.
- Directions and ETA endpoint items without invented route geometry (two cases).
- Invalid point latitude/longitude, invalid route latitude, negative native
  distance/duration and empty/single-point geometry (seven cases). These check
  that the original native DTO and complete existing card remain unchanged.
- Empty search/nearby, categories and URL-only results (four cases), including
  clearing an older display without changing any other block field.
- A valid display added while preserving original card identity, text,
  per-item action URLs, copy action, children, expansion settings and file
  metadata.

Fixtures use the original public Codable `HanlinMapOperationResult` and the
original DTO codec. They do not simulate a MapKit operation, send a network
query, open a URL or fabricate service execution evidence.

**App typecheck and all 16 executions: NOT_RUN.** Grammar/diff verification, if
recorded in the source receipt, is syntax-only and is not an App acceptance.
The shared model's earlier eight Foundation checks are reused with their
original scope and are not rerun or claimed as producer acceptance. The released
optional-field codec checks and renderer/UI gates remain with their original
owners. No native job or simulator is allocated to this leaf.

After the integration owner composes the exact released dependencies and adds
the central hook, the original compatible App gate must execute
`HanlinAppleMapsPresentationTests`. Actual Map touch/selection, expandable card,
per-item Open behavior, accessibility, RTL/LTR and physical-device acceptance
remain separate original UI gates.

Source/ownership receipts are under
`/mnt/development/projects/evidence/hanlin-completion-a88b616f/maps-presentation/`.

## Root integration — 4 December 2026, 10:02 UTC

The released shared source is now composed in the isolated completion branch.
Root independently read the original handoff, public verification receipt and
full released source/deltas. Every existing destination preimage was exactly
equal to the original release parent; every resulting blob was verified equal
to its released postimage. No whole older owner branch was merged.

- c1ba766519ddec7290f3386663d04948f00a9344 → root96a721836b3641aead33fcecc73266fe84826f2b:
  the original chat wrapper, shared model, single native Map view and model tests.
- 6c286ed5ccd04179c43c44a3a6e05bebebd1d046 → rootc0e4a5832aa530fe2b835d6896249ac22222bc7a:
  original optional mapPresentation field and its three codec tests.
- f2313179dcfeabd5ed0fc036dd12d6d97e6025f0 → root6edead1f0834245e88b87d066919b8e9f2724dc6:
  exact two original card delegates, preserving their original actions and
  expansion semantics and using the same shared HanlinMapView.
- Producerb9bafb037fd09ff4ee4c62e15c1ed372e5084e98 → root52c503c8678d0ea457427f129c9bd3c5b603fea4:
  exact three producer files described above.

The original AppleNativeTool.maps branch now first constructs its unchanged
card, decodes its completed original result through
HanlinAppleJSONValueTransport.decodedDTOData, and attaches only the optional
typed map field. Optional decode/geometry validation failure returns the same
original card. Native service, transport receipt, scalar rows, complete route
children, per-item Maps URLs and copy action are unchanged.

Both original compact and expanded card paths now receive this field through
the released delegates. No second renderer, native Map operation, provider
lookup or action is added by the producer. Source identities and per-file blob
verification are retained in ROOT-RELEASED-DEPENDENCIES-INTAKE-01.json; the
central hunk and original-source grammar checks are recorded separately.

This closes source composition, not native/App interaction acceptance. The
producer's six methods /16 App executions and the shared original card codec
tests remain NOT_RUN until their original compatible App/SDK gate executes.
Original shared-map native/UI acceptance and physical device requirements
remain with their original owners; no duplicate build or test was launched.
